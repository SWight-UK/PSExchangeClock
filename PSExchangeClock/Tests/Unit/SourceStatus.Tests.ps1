BeforeAll {
    $domainPath = Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1'
    . $domainPath
}

Describe 'SourceStatus lifecycle' {
    BeforeEach {
        $script:attempt = [DateTimeOffset]::Parse('2026-11-14T12:00:00Z')
        $script:initial = New-SourceStatus -SourceId 'fixture-feed'
    }

    It 'records a successful refresh and transitions to a cached value without losing its last-success time' {
        $live = Set-SourceStatus -Current $initial -Status live -AttemptedAtUtc $attempt -RefreshSucceeded
        $failedAt = $attempt.AddMinutes(1)
        $cached = Set-SourceStatus -Current $live -Status cached -AttemptedAtUtc $failedAt `
            -ErrorMessage 'Request timed out' -HasEligibleCache

        $live.status | Should -Be 'live'
        $live.lastSuccessUtc | Should -Be $attempt
        $cached.status | Should -Be 'cached'
        $cached.lastAttemptUtc | Should -Be $failedAt
        $cached.lastSuccessUtc | Should -Be $attempt
        $cached.errorCategory | Should -Be 'timeout'
    }

    It 'accepts delayed and partial states only for successful refreshes' {
        $delayed = Set-SourceStatus -Current $initial -Status delayed -AttemptedAtUtc $attempt -RefreshSucceeded
        $partial = Set-SourceStatus -Current $initial -Status partial -AttemptedAtUtc $attempt -RefreshSucceeded

        $delayed.status | Should -Be 'delayed'
        $partial.status | Should -Be 'partial'
        { Set-SourceStatus -Current $initial -Status live -AttemptedAtUtc $attempt } | Should -Throw
    }

    It 'does not promote a failed refresh to live or cached without eligible cached data' {
        { Set-SourceStatus -Current $initial -Status live -AttemptedAtUtc $attempt } | Should -Throw
        { Set-SourceStatus -Current $initial -Status cached -AttemptedAtUtc $attempt -ErrorMessage 'timeout' } |
            Should -Throw

        $unavailable = Set-SourceStatus -Current $initial -Status unavailable -AttemptedAtUtc $attempt `
            -ErrorMessage 'API token=example-secret was rejected'

        $unavailable.status | Should -Be 'unavailable'
        $unavailable.lastSuccessUtc | Should -BeNullOrEmpty
        $unavailable.errorCategory | Should -Be 'authentication'
        ($unavailable | ConvertTo-Json -Compress) | Should -Not -Match 'example-secret'
    }
}

Describe 'DataSource rights and credential metadata' {
    It 'defaults every use to unapproved and stores only an opaque credential reference' {
        $source = New-DataSource -SourceId 'fixture-feed' -Name 'Fixture Feed' `
            -CapabilityClass 'market-history' -Attribution 'Fixture provider' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus unreviewed `
            -CredentialReference 'fixture-feed:api'

        $source.approvedUses.Display | Should -BeFalse
        $source.approvedUses.Cache | Should -BeFalse
        $source.credentialReference | Should -Be 'fixture-feed:api'
        $source.PSObject.Properties.Name | Should -Not -Contain 'credential'
    }

    It 'requires reviewed terms before approving source uses' {
        {
            New-DataSource -SourceId 'fixture-feed' -Name 'Fixture Feed' `
                -CapabilityClass 'market-history' -Attribution 'Fixture provider' `
                -QuotaPolicy 'Local fixture' -TermsReviewStatus unreviewed `
                -ApprovedUses @{ Display = $true }
        } | Should -Throw
    }
}
