BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Persistence\CacheStore.ps1')

    $script:root = Join-Path ([System.IO.Path]::GetTempPath()) "PSExchangeClock-Cache-$([guid]::NewGuid().ToString('N'))"
    $script:source = New-DataSource -SourceId 'fixture-feed' -Name 'Fixture Feed' `
        -CapabilityClass 'market-history' -Attribution 'Fixture provider' `
        -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
        -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) -ApprovedUses @{ Cache = $true; Retention = $true }
    $script:timestamp = [DateTimeOffset]::Parse('2026-11-14T12:00:00Z')
    $script:key = New-CacheKey -SourceId 'fixture-feed' -DataKind history `
        -InstrumentId 'eur-usd' -Interval '1d'
}

AfterAll {
    if (Test-Path -LiteralPath $root) {
        Remove-Item -LiteralPath $root -Recurse -Force
    }
}

Describe 'CacheStore identity, bounds, and rights' {
    It 'creates stable keys that differ by source, instrument, and interval' {
        $same = New-CacheKey -SourceId 'fixture-feed' -DataKind history `
            -InstrumentId 'eur-usd' -Interval '1d'
        $otherSource = New-CacheKey -SourceId 'other-feed' -DataKind history `
            -InstrumentId 'eur-usd' -Interval '1d'
        $otherInterval = New-CacheKey -SourceId 'fixture-feed' -DataKind history `
            -InstrumentId 'eur-usd' -Interval '1h'

        $same | Should -Be $key
        $otherSource | Should -Not -Be $key
        $otherInterval | Should -Not -Be $key
    }

    It 'persists a provenance envelope and returns expired records as explicitly stale' {
        $store = New-CacheStore -Directory $root -MaximumEntries 10 -MaximumBytes 100000
        $record = [pscustomobject]@{ instrumentId = 'eur-usd'; close = 1.08 }
        Set-CacheRecord -Store $store -CacheKey $key -Source $source -Payload $record `
            -FetchedAtUtc $timestamp -SourceTimestampUtc $timestamp.AddMinutes(-1) `
            -ExpiresAtUtc $timestamp.AddMinutes(1) -PayloadVersion '1'

        $cached = Get-CacheRecord -Store $store -CacheKey $key -Source $source `
            -NowUtc $timestamp.AddSeconds(30)
        $expired = Get-CacheRecord -Store $store -CacheKey $key -Source $source `
            -NowUtc $timestamp.AddMinutes(2)

        $cached.status | Should -Be 'cached'
        $cached.payload.instrumentId | Should -Be 'eur-usd'
        $cached.sourceTimestampUtc | Should -Be $timestamp.AddMinutes(-1)
        $expired.status | Should -Be 'expired'
        $expired.isExpired | Should -BeTrue
        $expired.payload.close | Should -Be 1.08
    }

    It 'enforces rights on write and read and evicts old entries when bounded' {
        $store = New-CacheStore -Directory $root -MaximumEntries 1 -MaximumBytes 100000
        $otherKey = New-CacheKey -SourceId 'fixture-feed' -DataKind history `
            -InstrumentId 'gbp-usd' -Interval '1d'
        $record = [pscustomobject]@{ instrumentId = 'eur-usd'; close = 1.08 }
        Set-CacheRecord -Store $store -CacheKey $key -Source $source -Payload $record `
            -FetchedAtUtc $timestamp -SourceTimestampUtc $timestamp `
            -ExpiresAtUtc $timestamp.AddHours(1) -PayloadVersion '1'
        Set-CacheRecord -Store $store -CacheKey $otherKey -Source $source -Payload $record `
            -FetchedAtUtc $timestamp.AddMinutes(1) -SourceTimestampUtc $timestamp `
            -ExpiresAtUtc $timestamp.AddHours(1) -PayloadVersion '1'

        $miss = Get-CacheRecord -Store $store -CacheKey $key -Source $source -NowUtc $timestamp
        $allowed = Get-CacheRecord -Store $store -CacheKey $otherKey -Source $source -NowUtc $timestamp
        $deniedSource = New-DataSource -SourceId 'fixture-feed' -Name 'Fixture Feed' `
            -CapabilityClass 'market-history' -Attribution 'Fixture provider' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus unreviewed

        $miss.status | Should -Be 'miss'
        $allowed.status | Should -Be 'cached'
        (Get-CacheRecord -Store $store -CacheKey $otherKey -Source $deniedSource -NowUtc $timestamp).status |
            Should -Be 'denied'
        {
            Set-CacheRecord -Store $store -CacheKey $key -Source $deniedSource -Payload $record `
                -FetchedAtUtc $timestamp -SourceTimestampUtc $timestamp `
                -ExpiresAtUtc $timestamp.AddHours(1) -PayloadVersion '1'
        } | Should -Throw

        {
            Set-CacheRecord -Store $store -CacheKey $key -Source $source `
                -Payload ([pscustomobject]@{ apiKey = 'do-not-cache' }) `
                -FetchedAtUtc $timestamp -SourceTimestampUtc $timestamp `
                -ExpiresAtUtc $timestamp.AddHours(1) -PayloadVersion '1'
        } | Should -Throw '*prohibited field*'
    }

    It 'denies persistence when cache is approved but retention is not' {
        $store = New-CacheStore -Directory $root -MaximumEntries 10 -MaximumBytes 100000
        $cacheOnlySource = New-DataSource -SourceId 'fixture-feed' -Name 'Fixture Feed' `
            -CapabilityClass 'market-history' -Attribution 'Fixture provider' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
            -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) -ApprovedUses @{ Cache = $true }
        $record = [pscustomobject]@{ instrumentId = 'eur-usd'; close = 1.08 }

        {
            Set-CacheRecord -Store $store -CacheKey $key -Source $cacheOnlySource -Payload $record `
                -FetchedAtUtc $timestamp -SourceTimestampUtc $timestamp `
                -ExpiresAtUtc $timestamp.AddHours(1) -PayloadVersion '1'
        } | Should -Throw '*not approved for caching*'
        (Get-CacheRecord -Store $store -CacheKey $key -Source $cacheOnlySource `
            -NowUtc $timestamp).status | Should -Be 'denied'
    }

    It 'rejects a single record larger than the configured byte bound' {
        $smallStore = New-CacheStore -Directory (Join-Path $root 'small') `
            -MaximumEntries 2 -MaximumBytes 1024
        $largeRecord = [pscustomobject]@{ content = 'x' * 2048 }

        {
            Set-CacheRecord -Store $smallStore -CacheKey $key -Source $source -Payload $largeRecord `
                -FetchedAtUtc $timestamp -SourceTimestampUtc $timestamp `
                -ExpiresAtUtc $timestamp.AddHours(1) -PayloadVersion '1'
        } | Should -Throw '*configured maximum*'
    }
}
