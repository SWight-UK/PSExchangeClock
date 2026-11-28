BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Application\Diagnostics.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\DashboardMarketRefresh.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\MapFeedRefresh.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')

    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $dashboardPath = Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'
    $tokens = $null; $errors = $null
    $dashboardAst = [System.Management.Automation.Language.Parser]::ParseFile(
        $dashboardPath, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) { throw 'Dashboard script has PowerShell parse errors.' }
    $failureFunction = $dashboardAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Set-NewsRefreshFailure'
        }, $true)
    if (-not $failureFunction) { throw 'Dashboard news failure handler was not found.' }
    . ([scriptblock]::Create($failureFunction.Extent.Text))
}

Describe 'Cross-view source resilience' {
    It 'keeps one provider failure isolated and preserves all last-success timestamps' {
        $timestamp = [datetime]::UtcNow.AddMinutes(-12)
        $fxCache = @{
            Data = @([pscustomobject]@{ Currency = 'EUR'; Rate = 0.9 })
            LastFetch = $timestamp; Status = 'Fetched'; Error = $null
        }
        $otherMarketCache = @{
            Data = @([pscustomobject]@{ Symbol = 'BTC'; Price = 100 })
            LastFetch = $timestamp; Status = 'Fetched'; Error = $null
        }
        $mapCache = @{
            Data = @([pscustomobject]@{ Name = 'Cached event' })
            LastFetch = $timestamp; Status = 'Fetched'; Error = $null
        }
        $script:newsCache = @{
            Data = @([pscustomobject]@{ Title = 'Cached headline' })
            LastFetch = $timestamp; Status = 'Live'; Error = $null
        }
        $script:txtStatus = [System.Windows.Controls.TextBlock]::new()

        Set-DashboardMarketRefreshFailure -Cache $fxCache `
            -Message 'HTTP 429: API token=fixture-secret' -SensitiveValues @('fixture-secret')
        Set-LiveMapRefreshFailure -Cache $mapCache -Message 'Map source timed out.'
        Set-NewsRefreshFailure -Message 'News request failed with API token=fixture-secret.'

        $fxCache.Status | Should -Be 'Cached'
        $fxCache.LastFetch | Should -Be $timestamp
        $fxCache.Error | Should -Not -Match 'fixture-secret|token=fixture-secret'
        $otherMarketCache.Status | Should -Be 'Fetched'
        $otherMarketCache.LastFetch | Should -Be $timestamp
        @($otherMarketCache.Data)[0].Symbol | Should -Be 'BTC'
        $mapCache.Status | Should -Be 'Cached'
        $mapCache.LastFetch | Should -Be $timestamp
        $script:newsCache.Status | Should -Be 'Cached'
        $script:newsCache.LastFetch | Should -Be $timestamp
        $script:newsCache.Error | Should -Not -Match 'fixture-secret|token=fixture-secret'
    }

    It 'classifies rate limits and uses only the supported freshness states' {
        $attempt = [DateTimeOffset]::UtcNow
        $initial = New-SourceStatus -SourceId 'fixture-feed'
        $success = Set-SourceStatus -Current $initial -Status delayed `
            -AttemptedAtUtc $attempt -RefreshSucceeded
        $rateLimited = Set-SourceStatus -Current $success -Status cached `
            -AttemptedAtUtc $attempt.AddMinutes(1) -ErrorMessage 'HTTP 429 rate limit' `
            -HasEligibleCache

        $rateLimited.errorCategory | Should -Be 'rate-limit'
        $rateLimited.lastSuccessUtc | Should -Be $attempt
        $rateLimited.status | Should -BeIn @('live', 'delayed', 'cached', 'partial', 'unavailable')

        $allowedStatuses = @('live', 'delayed', 'cached', 'partial', 'unavailable')
        $successfulStatuses = @(
            foreach ($status in @('live', 'delayed', 'partial')) {
                (Set-SourceStatus -Current $initial -Status $status `
                    -AttemptedAtUtc $attempt -RefreshSucceeded).status
            }
        )
        $successfulStatuses | Should -Be @('live', 'delayed', 'partial')
        $rateLimited.status | Should -BeIn $allowedStatuses
    }

    It 'reports unavailable when there is no eligible last-known value' {
        $marketCache = @{ Data = $null; LastFetch = [datetime]::MinValue; Status = 'Unavailable' }
        $mapCache = @{ Data = $null; LastFetch = [datetime]::MinValue; Status = 'Unavailable' }
        $script:newsCache = @{
            Data = @(); LastFetch = [datetime]::MinValue; Status = 'Unavailable'; Error = $null
        }
        $script:txtStatus = [System.Windows.Controls.TextBlock]::new()

        Set-DashboardMarketRefreshFailure -Cache $marketCache -Message 'Provider unavailable.'
        Set-LiveMapRefreshFailure -Cache $mapCache -Message 'Map source unavailable.'
        Set-NewsRefreshFailure -Message 'News source unavailable.'

        $marketCache.Status | Should -Be 'Unavailable'
        $mapCache.Status | Should -Be 'Unavailable'
        $script:newsCache.Status | Should -Be 'Unavailable'
        $marketCache.LastFetch | Should -Be ([datetime]::MinValue)
        $mapCache.LastFetch | Should -Be ([datetime]::MinValue)
        $script:newsCache.LastFetch | Should -Be ([datetime]::MinValue)
    }
}

Describe 'Dashboard exchange schedule rights' {
    BeforeAll {
        foreach ($name in @('Get-ExchangeStatus', 'Check-Notifications')) {
            $definition = $dashboardAst.Find({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
                }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
        function Get-ExchangeLocalTime { param($Exchange) [datetime]'2026-03-09T12:00:00' }
        $script:fixtureExchange = [pscustomobject]@{
            Code = 'XNYS'; TimeZoneId = 'UTC'; OpenTimeLocal = '09:00'; CloseTimeLocal = '12:20'
            LunchBreakStart = $null; LunchBreakEnd = $null
        }
    }

    BeforeEach {
        $holidays = @{ XNYS = @('2026-03-09') }
        $script:scheduleDisplayDecision = [pscustomobject]@{ allowed = $true; reason = $null }
        $script:holidayCoverageVerified = $false
    }

    It 'shows schedule unavailable instead of a countdown when schedule display is not approved' {
        $script:scheduleDisplayDecision = [pscustomobject]@{ allowed = $false; reason = 'terms-unreviewed' }

        $status = Get-ExchangeStatus -Exchange $script:fixtureExchange

        $status.Status | Should -Be 'Unavailable'
        $status.TimeRemaining | Should -BeNullOrEmpty
    }

    It 'ignores unverified holiday dates and labels regular-hours status as an estimate' {
        $status = Get-ExchangeStatus -Exchange $script:fixtureExchange

        $status.Status | Should -Be 'ClosingSoon'
        $status.Text | Should -Match '\(est\.\)$'
        $status.IsEstimate | Should -BeTrue
    }

    It 'applies holiday dates only when holiday coverage is verified' {
        $script:holidayCoverageVerified = $true

        $status = Get-ExchangeStatus -Exchange $script:fixtureExchange

        $status.Status | Should -Be 'Holiday'
        $status.IsEstimate | Should -BeFalse
    }

    It 'qualifies close notifications that rely on unverified holiday coverage' {
        $script:sent = @()
        function Send-Notification { param($Title, $Message) $script:sent += $Message }
        $chkNotify30 = [pscustomobject]@{ IsChecked = $true }
        $chkNotify15 = [pscustomobject]@{ IsChecked = $true }
        $chkNotify5 = [pscustomobject]@{ IsChecked = $true }
        $script:notificationsFired = @{}
        $row = [pscustomobject]@{ Code = 'XNYS'; Symbol = 'NYSE'; DisplayName = 'New York Stock Exchange' }

        Check-Notifications -Row $row -StatusInfo (Get-ExchangeStatus -Exchange $script:fixtureExchange)

        $script:sent.Count | Should -Be 1
        $script:sent[0] | Should -Match 'closes in 30 minutes \(estimated from regular hours; holidays not verified\)'
    }
}