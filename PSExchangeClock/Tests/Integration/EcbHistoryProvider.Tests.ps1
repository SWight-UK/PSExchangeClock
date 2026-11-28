BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\MarketObservation.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\Instrument.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Providers\ProviderAdapter.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Providers\MarketHistoryProvider.ps1')

    $script:coverageFirstFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\ECB-USD-EUR-Synthetic-Coverage-First.csv'
    ) -Raw
    $script:coverageLastFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\ECB-USD-EUR-Synthetic-Coverage-Last.csv'
    ) -Raw
    $script:historyFixture = Get-Content -LiteralPath (
        Join-Path $PSScriptRoot '..\Fixtures\Providers\ECB-USD-EUR-Synthetic-History.csv'
    ) -Raw

    function New-EcbTestTransport {
        param([pscustomobject]$State)

        $capturedState = $State
        {
            param($Uri, $TimeoutSeconds, $CancellationToken)
            $capturedState.Calls++
            $capturedState.Uris.Add([uri]$Uri)
            if ($capturedState.Calls -gt $capturedState.Payloads.Count) {
                throw 'Fixture transport has no response for this request.'
            }
            $capturedState.Payloads[$capturedState.Calls - 1]
        }.GetNewClosure()
    }
}

Describe 'ECB direct historical FX adapter' {
    BeforeEach {
        $script:nowUtc = [DateTimeOffset]::Parse('2026-11-15T18:00:00Z')
        $script:source = New-DataSource -SourceId 'ecb-reference-rates' `
            -Name 'European Central Bank' -CapabilityClass 'reference-fx' `
            -Attribution 'ECB statistics' `
            -QuotaPolicy 'Fixture transport' -TermsReviewStatus reviewed `
            -TermsReviewedAtUtc $nowUtc.AddDays(-1) `
            -ApprovedUses @{
                Display = $true
                Cache = $true
                Retention = $true
                CommercialUse = $true
                Redistribution = $true
            }
        $script:instrument = New-Instrument -InstrumentId 'eur-usd' `
            -Symbol 'EUR/USD' -ProviderSymbol 'EUR/USD' `
            -DisplayName 'Euro / US Dollar' -AssetClass forex `
            -QuoteCurrency USD -Unit 'USD per EUR' `
            -SourceIds @('ecb-reference-rates')
        $script:request = [pscustomobject]@{
            range = '1w'
            startUtc = [DateTimeOffset]::Parse('2026-11-09T00:00:00Z')
            endUtc = [DateTimeOffset]::Parse('2026-11-13T23:59:59Z')
            interval = '1d'
            sourceId = 'ecb-reference-rates'
            isSupported = $true
            reason = $null
        }
        $script:coverageState = [pscustomobject]@{
            Calls = 0
            Uris = [System.Collections.Generic.List[uri]]::new()
            Payloads = @($script:coverageFirstFixture, $script:coverageLastFixture)
        }
        $script:coverageTransport = New-EcbTestTransport -State $coverageState
        $script:capability = [pscustomobject]@{
            InstrumentId = 'eur-usd'
            SourceId = 'ecb-reference-rates'
            UpstreamSourceIds = @()
            BaseCurrency = 'EUR'
            QuoteCurrency = 'USD'
            Intervals = @('1d')
            HistoryStartUtc = [DateTimeOffset]::Parse('1999-01-04T00:00:00Z')
            HistoryEndUtc = [DateTimeOffset]::Parse('2026-11-13T23:59:59Z')
            IsSupported = $true
            Reason = $null
        }
    }

    It 'discovers direct ECB pair coverage using first and last observations' {
        $coverage = Get-EcbHistoricalCoverage -Instrument $instrument -Sources @($source) `
            -RetrievedAtUtc $nowUtc -Transport $coverageTransport

        $coverageState.Calls | Should -Be 2
        $coverageState.Uris[0].Host | Should -Be 'data-api.ecb.europa.eu'
        $coverageState.Uris[0].AbsolutePath | Should -Be '/service/data/EXR/D.USD.EUR.SP00.A'
        $coverageState.Uris[0].Query | Should -Match 'firstNObservations=1'
        $coverageState.Uris[1].Query | Should -Match 'lastNObservations=1'
        $coverage.InstrumentId | Should -Be 'eur-usd'
        $coverage.SourceId | Should -Be 'ecb-reference-rates'
        $coverage.HistoryStartUtc | Should -Be ([DateTimeOffset]::Parse('1999-01-04T00:00:00Z'))
        $coverage.HistoryEndUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-13T23:59:59Z'))
        $coverage.Intervals | Should -Contain '1d'
    }

    It 'requests and normalizes only the selected ECB series and date range' {
        $state = [pscustomobject]@{
            Calls = 0
            Uris = [System.Collections.Generic.List[uri]]::new()
            Payloads = @($script:historyFixture)
        }
        $result = Get-EcbHistoricalRates -Instrument $instrument -Request $request `
            -Capability $capability -Sources @($source) -RetrievedAtUtc $nowUtc `
            -Transport (New-EcbTestTransport -State $state)

        $state.Calls | Should -Be 1
        $state.Uris[0].AbsolutePath | Should -Be '/service/data/EXR/D.USD.EUR.SP00.A'
        $state.Uris[0].Query | Should -Match 'startPeriod=2026-11-09'
        $state.Uris[0].Query | Should -Match 'endPeriod=2026-11-13'
        $state.Uris[0].Query | Should -Match 'format=csvdata'
        $result.sourceId | Should -Be 'ecb-reference-rates'
        $result.freshness | Should -Be 'delayed'
        $result.records.Count | Should -Be 3
        $result.records[0].value | Should -Be ([decimal]::Parse(
                '1.1550',
                [System.Globalization.CultureInfo]::InvariantCulture
            ))
        $result.records[0].observedAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-09T00:00:00Z'))
        $result.records[0].timestampPrecision | Should -Be 'date'
        $result.warnings | Should -Contain 'ECB observations are date-only; UTC midnight is a date anchor, not a publication time.'
    }

    It 'accepts the dataflow-prefixed KEY returned by the live ECB API' {
        $state = [pscustomobject]@{
            Calls = 0
            Uris = [System.Collections.Generic.List[uri]]::new()
            Payloads = @($script:historyFixture -replace '(?m)^D\.USD\.EUR', 'EXR.D.USD.EUR')
        }
        $result = Get-EcbHistoricalRates -Instrument $instrument -Request $request `
            -Capability $capability -Sources @($source) -RetrievedAtUtc $nowUtc `
            -Transport (New-EcbTestTransport -State $state)

        $result.records.Count | Should -Be 3
    }

    It 'does not query the ECB API when display or persistence rights are denied' {
        $deniedSource = New-DataSource -SourceId 'ecb-reference-rates' `
            -Name 'European Central Bank' -CapabilityClass 'reference-fx' `
            -Attribution 'ECB statistics' -QuotaPolicy 'Fixture transport' `
            -TermsReviewStatus reviewed -TermsReviewedAtUtc $nowUtc.AddDays(-1) `
            -ApprovedUses @{ Display = $true; Cache = $false; Retention = $true }
        $coverageState.Payloads = @($coverageFirstFixture, $coverageLastFixture)

        {
            Get-EcbHistoricalCoverage -Instrument $instrument -Sources @($deniedSource) `
                -RetrievedAtUtc $nowUtc -Transport $coverageTransport
        } | Should -Throw '*rights*'
        $coverageState.Calls | Should -Be 0

        $rateState = [pscustomobject]@{
            Calls = 0
            Uris = [System.Collections.Generic.List[uri]]::new()
            Payloads = @($script:historyFixture)
        }
        {
            Get-EcbHistoricalRates -Instrument $instrument -Request $request `
                -Capability $capability -Sources @($deniedSource) -RetrievedAtUtc $nowUtc `
                -Transport (New-EcbTestTransport -State $rateState)
        } | Should -Throw '*rights*'
        $rateState.Calls | Should -Be 0
    }

    It 'reports no queryable history without inventing coverage bounds' {
        $emptyState = [pscustomobject]@{
            Calls = 0
            Uris = [System.Collections.Generic.List[uri]]::new()
            Payloads = @(
                "KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE`n",
                $coverageLastFixture
            )
        }
        $coverage = Get-EcbHistoricalCoverage -Instrument $instrument -Sources @($source) `
            -RetrievedAtUtc $nowUtc -Transport (New-EcbTestTransport -State $emptyState)

        $coverage.IsSupported | Should -BeFalse
        $coverage.HistoryStartUtc | Should -BeNullOrEmpty
        $coverage.HistoryEndUtc | Should -BeNullOrEmpty
        $coverage.Reason | Should -Match 'no queryable history'
        $emptyState.Calls | Should -Be 1
    }

    It 'returns an explicit unavailable result when a valid range has no observations' {
        $state = [pscustomobject]@{
            Calls = 0
            Uris = [System.Collections.Generic.List[uri]]::new()
            Payloads = @("KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE`n")
        }
        $result = Get-EcbHistoricalRates -Instrument $instrument -Request $request `
            -Capability $capability -Sources @($source) -RetrievedAtUtc $nowUtc `
            -Transport (New-EcbTestTransport -State $state)

        $result.freshness | Should -Be 'unavailable'
        $result.emptyResultReason | Should -Be 'no-data'
        @($result.records).Count | Should -Be 0
        $result.sourceTimestampUtc | Should -BeNullOrEmpty
    }

    It 'honors cancellation before issuing an ECB request' {
        $cancellation = [System.Threading.CancellationTokenSource]::new()
        $cancellation.Cancel()

        {
            Get-EcbHistoricalCoverage -Instrument $instrument -Sources @($source) `
                -RetrievedAtUtc $nowUtc -Transport $coverageTransport `
                -CancellationToken $cancellation.Token
        } | Should -Throw '*cancelled*'
        $coverageState.Calls | Should -Be 0
    }

    It 'rejects malformed, mismatched, duplicate, non-positive, and out-of-range records' {
        $invalidCsv = @(
            "FREQ,CURRENCY`nD,USD`n"
            "KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE`nD.USD.EUR.SP00.A,D,GBP,EUR,SP00,A,2026-11-09,1.15`n"
            "KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE`nD.USD.EUR.SP00.A,D,USD,EUR,SP00,A,not-a-date,1.15`n"
            "KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE`nD.USD.EUR.SP00.A,D,USD,EUR,SP00,A,2026-11-09,0`n"
            "KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE`nD.USD.EUR.SP00.A,D,USD,EUR,SP00,A,2026-11-08,1.15`n"
            "KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE`nD.USD.EUR.SP00.A,D,USD,EUR,SP00,A,2026-11-09,1.15`nD.USD.EUR.SP00.A,D,USD,EUR,SP00,A,2026-11-09,1.16`n"
        )
        foreach ($csv in $invalidCsv) {
            $state = [pscustomobject]@{
                Calls = 0
                Uris = [System.Collections.Generic.List[uri]]::new()
                Payloads = @($csv)
            }
            {
                Get-EcbHistoricalRates -Instrument $instrument -Request $request `
                    -Capability $capability -Sources @($source) -RetrievedAtUtc $nowUtc `
                    -Transport (New-EcbTestTransport -State $state)
            } | Should -Throw
            $state.Calls | Should -Be 1
        }
    }
}
