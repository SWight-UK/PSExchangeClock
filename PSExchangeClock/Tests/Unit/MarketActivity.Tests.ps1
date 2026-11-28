BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\MarketActivity.ps1')
}

Describe 'Market activity normalization' {
    It 'preserves source, unit, interval, timestamps, freshness, and proxy identity' {
        $observedAt = [DateTimeOffset]::Parse('2026-11-14T12:00:00Z')
        $retrievedAt = $observedAt.AddSeconds(3)
        $activity = New-MarketActivity -ExchangeId 'XNYS' -SourceId 'fixture-volume' `
            -Value 1250000 -Unit 'shares' -Interval '1 day' `
            -ObservedAtUtc $observedAt -RetrievedAtUtc $retrievedAt -Freshness delayed `
            -IsProxy -ProxyLabel 'SPY ETF volume proxy'

        $activity.exchangeId | Should -Be 'XNYS'
        $activity.sourceId | Should -Be 'fixture-volume'
        $activity.value | Should -Be 1250000
        $activity.unit | Should -Be 'shares'
        $activity.interval | Should -Be '1 day'
        $activity.freshness | Should -Be 'delayed'
        $activity.isProxy | Should -BeTrue
        $activity.proxyLabel | Should -Be 'SPY ETF volume proxy'
        $activity.observedAtUtc | Should -Be $observedAt
        $activity.retrievedAtUtc | Should -Be $retrievedAt
    }

    It 'rejects negative values and an unlabeled proxy' {
        $timestamp = [DateTimeOffset]::UtcNow

        {
            New-MarketActivity -ExchangeId 'XNYS' -SourceId 'fixture-volume' `
                -Value -1 -Unit 'shares' -Interval '1 day' `
                -ObservedAtUtc $timestamp -RetrievedAtUtc $timestamp
        } | Should -Throw

        {
            New-MarketActivity -ExchangeId 'XNYS' -SourceId 'fixture-volume' `
                -Value 1 -Unit 'shares' -Interval '1 day' `
                -ObservedAtUtc $timestamp -RetrievedAtUtc $timestamp -IsProxy
        } | Should -Throw
    }
}
