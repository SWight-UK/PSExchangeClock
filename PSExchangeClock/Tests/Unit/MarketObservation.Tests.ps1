BeforeAll {
    $domainPath = Join-Path $PSScriptRoot '..\..\Private\Domain\MarketObservation.ps1'
    . $domainPath
}

Describe 'MarketObservation validation' {
    BeforeEach {
        $script:observedAt = [DateTimeOffset]::Parse('2026-11-13T16:00:00-05:00')
        $script:retrievedAt = [DateTimeOffset]::Parse('2026-11-13T21:00:05Z')
        $script:baseObservation = @{
            InstrumentId = 'eur-usd'
            SourceId = 'fixture-fx'
            ObservedAtUtc = $observedAt
            RetrievedAtUtc = $retrievedAt
            Interval = '1d'
            Open = 1.08
            High = 1.10
            Low = 1.07
            Close = 1.09
            Volume = 100
            VolumeUnit = 'contracts'
            Currency = 'USD'
            Freshness = 'cached'
        }
    }

    It 'normalizes source and retrieval timestamps without changing their instants' {
        $observation = New-MarketObservation @baseObservation

        $observation.observedAtUtc | Should -Be $observedAt.ToUniversalTime()
        $observation.retrievedAtUtc | Should -Be $retrievedAt.ToUniversalTime()
        $observation.freshness | Should -Be 'cached'
        $observation.volumeUnit | Should -Be 'contracts'
        $observation.observationId | Should -Not -BeNullOrEmpty
    }

    It 'rejects invalid OHLC values, value-less records, and adjusted records without a basis' {
        $invalidRange = $baseObservation.Clone()
        $invalidRange.High = 1.06
        { New-MarketObservation @invalidRange } | Should -Throw

        $noValues = @{
            InstrumentId = 'eur-usd'
            SourceId = 'fixture-fx'
            ObservedAtUtc = $observedAt
            RetrievedAtUtc = $retrievedAt
            Interval = '1d'
        }
        { New-MarketObservation @noValues } | Should -Throw

        $adjusted = $baseObservation.Clone()
        $adjusted.IsAdjusted = $true
        { New-MarketObservation @adjusted } | Should -Throw
    }

    It 'requires a known volume unit and explicit proxy identity' {
        $unknownVolume = $baseObservation.Clone()
        $unknownVolume.Remove('VolumeUnit')
        { New-MarketObservation @unknownVolume } | Should -Throw

        $proxy = $baseObservation.Clone()
        $proxy.IsProxy = $true
        { New-MarketObservation @proxy } | Should -Throw
    }
}
