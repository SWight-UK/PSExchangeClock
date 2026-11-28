BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Providers\ProviderAdapter.ps1')

    $script:reviewedSource = New-DataSource -SourceId 'fixture-feed' -Name 'Fixture Feed' `
        -CapabilityClass 'market-history' -Attribution 'Fixture provider' `
        -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
        -TermsReviewedAtUtc ([DateTimeOffset]::Parse('2026-11-14T00:00:00Z')) `
        -ApprovedUses @{ Display = $true; Cache = $true }
    $script:capabilities = New-ProviderCapabilities -Source $reviewedSource `
        -SupportedInstrumentIds @('eur-usd') -Intervals @('1h', '1d') -HistoryDepth '5y'
}

Describe 'Provider adapter boundary' {
    It 'declares capabilities and rejects undeclared instruments and intervals' {
        Test-ProviderCapability -Capabilities $capabilities -InstrumentId 'eur-usd' -Interval '1d' -Use display |
            Should -BeTrue
        Test-ProviderCapability -Capabilities $capabilities -InstrumentId 'unknown' -Interval '1d' -Use display |
            Should -BeFalse
        Test-ProviderCapability -Capabilities $capabilities -InstrumentId 'eur-usd' -Interval '1m' -Use display |
            Should -BeFalse
    }

    It 'normalizes successful and partial records and applies source rights' {
        $now = [DateTimeOffset]::Parse('2026-11-14T12:00:00Z')
        $record = [pscustomobject]@{ instrumentId = 'eur-usd'; value = 1.08 }
        $result = New-ProviderResult -Capabilities $capabilities -RequestedUse display `
            -RetrievedAtUtc $now -SourceTimestampUtc $now.AddMinutes(-1) `
            -Freshness live -Records @($record)
        $partial = New-ProviderResult -Capabilities $capabilities -RequestedUse display `
            -RetrievedAtUtc $now -Freshness partial -Records @($record) -Warnings @('One interval is missing.')

        $result.sourceId | Should -Be 'fixture-feed'
        $result.records.Count | Should -Be 1
        $partial.freshness | Should -Be 'partial'
        $partial.warnings | Should -Contain 'One interval is missing.'
        {
            New-ProviderResult -Capabilities $capabilities -RequestedUse redistribution `
                -RetrievedAtUtc $now -Freshness live -Records @($record)
        } | Should -Throw
    }

    It 'requires an explicit reason for empty results' {
        $now = [DateTimeOffset]::UtcNow
        {
            New-ProviderResult -Capabilities $capabilities -RequestedUse display `
                -RetrievedAtUtc $now -Freshness unavailable -Records @()
        } | Should -Throw

        $empty = New-ProviderResult -Capabilities $capabilities -RequestedUse display `
            -RetrievedAtUtc $now -Freshness unavailable -Records @() -EmptyResultReason no-data
        $empty.emptyResultReason | Should -Be 'no-data'
    }

    It 'preserves cancellation and distinct failure kinds without exposing provider details' {
        $source = [System.Threading.CancellationTokenSource]::new()
        $source.Cancel()
        { Assert-ProviderRequestActive -CancellationToken $source.Token } | Should -Throw

        $timeout = New-ProviderFailure -FailureType timeout
        $authentication = New-ProviderFailure -FailureType authentication -HasEligibleCache
        $timeout.failureType | Should -Be 'timeout'
        $authentication.failureType | Should -Be 'authentication'
        $authentication.freshness | Should -Be 'cached'
        $timeout.userMessage | Should -Not -Be $authentication.userMessage
    }
}
