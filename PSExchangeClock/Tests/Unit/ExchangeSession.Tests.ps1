BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\ExchangeSession.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\ExchangeSessionService.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Application\MarketOverviewService.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')

    $script:newYorkExchange = New-Exchange `
        -ExchangeId 'XNYS' `
        -Name 'New York Stock Exchange' `
        -Region 'North America' `
        -TimeZoneId 'Eastern Standard Time' `
        -SourceId 'exchange-schedule' `
        -OpenTimeLocal '09:30' `
        -CloseTimeLocal '16:00'
}

Describe 'Exchange sessions' {
    It 'converts local open times using the exchange time zone across both DST transitions' {
        $afterSpringChange = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z'))
        $afterFallChange = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-11-02T15:00:00Z'))

        $afterSpringChange.localTime.ToString('HH:mm') | Should -Be '10:00'
        $afterSpringChange.openAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-09T13:30:00Z'))
        $afterFallChange.localTime.ToString('HH:mm') | Should -Be '10:00'
        $afterFallChange.openAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-11-02T14:30:00Z'))
    }

    It 'distinguishes pre-market, open, break, closed, holiday, and weekend states' {
        $beforeOpen = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T13:00:00Z'))
        $open = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z'))
        $breakExchange = New-Exchange -ExchangeId 'XTKS' -Name 'Tokyo Stock Exchange' `
            -Region 'Asia' -TimeZoneId 'Tokyo Standard Time' -SourceId 'exchange-schedule' `
            -OpenTimeLocal '09:00' -CloseTimeLocal '15:30' `
            -BreakStartLocal '11:30' -BreakEndLocal '12:30'
        $break = Get-ExchangeSessionState -Exchange $breakExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-01-05T03:00:00Z'))
        $closed = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T21:00:00Z'))
        $holiday = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z')) `
            -HolidayDates @('2026-03-09')
        $weekend = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-07T14:00:00Z'))

        $beforeOpen.state | Should -Be 'pre-market'
        $open.state | Should -Be 'open'
        $break.state | Should -Be 'break'
        $closed.state | Should -Be 'closed'
        $holiday.state | Should -Be 'holiday'
        $weekend.state | Should -Be 'closed'
    }

    It 'provides the next scheduled boundary across session states, breaks, weekends, and holidays' {
        $beforeOpen = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T13:00:00Z'))
        $open = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z'))
        $afterClose = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T21:00:00Z'))
        $weekend = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-07T14:00:00Z'))
        $holiday = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z')) `
            -HolidayDates @('2026-03-09')
        $breakExchange = New-Exchange -ExchangeId 'XTKS' -Name 'Tokyo Stock Exchange' `
            -Region 'Asia' -TimeZoneId 'Tokyo Standard Time' -SourceId 'exchange-schedule' `
            -OpenTimeLocal '09:00' -CloseTimeLocal '15:30' `
            -BreakStartLocal '11:30' -BreakEndLocal '12:30'
        $break = Get-ExchangeSessionState -Exchange $breakExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-01-05T03:00:00Z'))

        $beforeOpen.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-09T13:30:00Z'))
        $beforeOpen.nextBoundaryType | Should -Be 'open'
        $open.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-09T20:00:00Z'))
        $open.nextBoundaryType | Should -Be 'close'
        $afterClose.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-10T13:30:00Z'))
        $weekend.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-09T13:30:00Z'))
        $holiday.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-10T13:30:00Z'))
        $break.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-01-05T03:30:00Z'))
        $break.nextBoundaryType | Should -Be 'reopen'
    }

    It 'uses a date-specific close boundary before, at, and after the early close' {
        $overrides = @{ '2026-12-24' = '13:00' }
        $beforeClose = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-24T17:59:00Z')) `
            -EarlyCloseOverrides $overrides -HolidayCoverageStatus verified `
            -EarlyCloseCoverageStatus unverified
        $atClose = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-24T18:00:00Z')) `
            -EarlyCloseOverrides $overrides -HolidayCoverageStatus verified
        $afterClose = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-24T18:01:00Z')) `
            -EarlyCloseOverrides $overrides -HolidayCoverageStatus verified
        $regularSession = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-23T20:30:00Z')) `
            -EarlyCloseOverrides $overrides -HolidayCoverageStatus verified
        $holiday = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-24T17:59:00Z')) `
            -HolidayDates @('2026-12-24') -EarlyCloseOverrides $overrides `
            -HolidayCoverageStatus verified

        $beforeClose.state | Should -Be 'open'
        $beforeClose.isEarlyClose | Should -BeTrue
        $beforeClose.closeTimeLocal | Should -Be '13:00'
        $beforeClose.earlyCloseCoverageStatus | Should -Be 'unverified'
        $beforeClose.closeAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-12-24T18:00:00Z'))
        $beforeClose.nextBoundaryAtUtc | Should -Be $beforeClose.closeAtUtc
        $atClose.state | Should -Be 'closed'
        $afterClose.state | Should -Be 'closed'
        $regularSession.isEarlyClose | Should -BeFalse
        $regularSession.closeTimeLocal | Should -Be '16:00'
        $regularSession.closeAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-12-23T21:00:00Z'))
        $holiday.state | Should -Be 'holiday'
        $holiday.isEarlyClose | Should -BeFalse
    }

    It 'marks an otherwise scheduled open state unknown when holiday coverage is unverified' {
        $session = Get-ExchangeSessionState -Exchange $newYorkExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z')) `
            -HolidayCoverageStatus unverified

        $session.state | Should -Be 'unknown'
        $session.holidayCoverageStatus | Should -Be 'unverified'
        $session.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-03-09T20:00:00Z'))
    }

    It 'does not require source-rights approval to use verified holiday coverage metadata' {
        $status = Get-CalendarCoverageStatus -CalendarMetadata @{
            sourceId = 'exchange-holidays'
            coverageStatus = 'verified'
        }

        $status | Should -Be 'verified'
    }

    It 'anchors an overnight session to its opening date' {
        $overnightExchange = New-Exchange -ExchangeId 'OVN' -Name 'Overnight Fixture' `
            -Region 'Fixture' -TimeZoneId 'UTC' -SourceId 'fixture' `
            -OpenTimeLocal '22:00' -CloseTimeLocal '02:00'
        $session = Get-ExchangeSessionState -Exchange $overnightExchange `
            -AtUtc ([DateTimeOffset]::Parse('2026-01-06T01:00:00Z'))

        $session.state | Should -Be 'open'
        $session.sessionDate | Should -Be ([DateTime]::Parse('2026-01-05'))
        $session.openAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-01-05T22:00:00Z'))
        $session.closeAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-01-06T02:00:00Z'))
    }

    It 'rejects invalid time-zone IDs and malformed local schedules' {
        {
            New-Exchange -ExchangeId 'BAD' -Name 'Bad Zone' -Region 'Fixture' `
                -TimeZoneId 'Missing Standard Time' -SourceId 'fixture' `
                -OpenTimeLocal '09:00' -CloseTimeLocal '17:00'
        } | Should -Throw

        {
            New-Exchange -ExchangeId 'BAD' -Name 'Bad Schedule' -Region 'Fixture' `
                -TimeZoneId 'UTC' -SourceId 'fixture' `
                -OpenTimeLocal '9am' -CloseTimeLocal '17:00'
        } | Should -Throw
    }

    It 'loads the exchange catalog and holiday data from local files without refreshing a provider' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $sessions = @(Get-ExchangeSessionCatalog `
            -ExchangeDataPath (Join-Path $moduleRoot 'Data\exchange-data.json') `
            -HolidayDataPath (Join-Path $moduleRoot 'Data\holidays.json') `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z')))

        $expectedIds = @(
            'XNYS', 'XNAS', 'XLON', 'XPAR', 'XTKS', 'XSHG', 'XHKG', 'XTSE', 'XETR', 'XASX',
            'XBOM', 'XNSE', 'XKRX', 'XSWX', 'XJSE', 'BVMF', 'XMEX', 'XSES', 'XTAI', 'XMOS'
        )
        $sessions.Count | Should -Be 20
        @($sessions.exchangeId | Select-Object -Unique).Count | Should -Be 20
        foreach ($expectedId in $expectedIds) {
            $sessions.exchangeId | Should -Contain $expectedId
        }
        $sessions | Where-Object exchangeId -eq 'XNYS' | ForEach-Object {
            $_.state | Should -Be 'unknown'
            $_.scheduledState | Should -Be 'open'
            $_.holidayCoverageStatus | Should -Be 'unverified'
        }
        ($sessions | Where-Object exchangeId -eq 'XNYS').region | Should -Be 'North America'
        ($sessions | Where-Object exchangeId -eq 'XNYS').sourceId | Should -Be 'exchange-data-catalog'
    }

    It 'contains the supplied provisional full-day closures for all supported exchanges' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $holidayCatalog = Get-Content -LiteralPath (Join-Path $moduleRoot 'Data\holidays.json') -Raw |
            ConvertFrom-Json -AsHashtable
        $expectedClosures = [ordered]@{
            XNYS = @('2026-12-25', '2027-01-01')
            XNAS = @('2026-12-25', '2027-01-01')
            XLON = @('2026-12-25', '2026-12-28', '2027-01-01')
            XPAR = @('2026-12-25', '2027-01-01')
            XTKS = @('2026-12-31', '2027-01-01')
            XSHG = @('2027-01-01')
            XHKG = @('2026-12-25', '2027-01-01')
            XTSE = @('2026-12-25', '2026-12-28', '2027-01-01')
            XETR = @('2026-12-24', '2026-12-25', '2026-12-31', '2027-01-01')
            XASX = @('2026-12-25', '2026-12-28', '2027-01-01')
            XBOM = @('2026-12-25', '2027-01-01')
            XNSE = @('2026-12-25', '2027-01-01')
            XKRX = @('2026-12-25', '2026-12-30', '2026-12-31', '2027-01-01')
            XSWX = @('2026-12-24', '2026-12-25', '2026-12-31', '2027-01-01')
            XJSE = @('2026-12-25', '2027-01-01')
            BVMF = @('2026-12-24', '2026-12-25', '2026-12-31', '2027-01-01')
            XMEX = @('2026-12-24', '2026-12-25', '2026-12-31', '2027-01-01')
            XSES = @('2026-12-25', '2027-01-01')
            XTAI = @('2026-12-25', '2027-01-01')
            XMOS = @('2027-01-01')
        }

        $holidayCatalog['_metadata'].coverageStatus | Should -Be 'unverified'
        foreach ($exchangeId in $expectedClosures.Keys) {
            @($holidayCatalog[$exchangeId]) | Should -Be @($expectedClosures[$exchangeId])
        }
    }

    It 'loads only supplied exact-time early-close entries in exchange-local time' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $earlyCloseCatalog = Get-Content -LiteralPath (Join-Path $moduleRoot 'Data\early-closes.json') -Raw |
            ConvertFrom-Json -AsHashtable
        $expectedEntries = @{
            XNYS = @{ '2026-12-24' = '13:00' }
            XNAS = @{ '2026-12-24' = '13:00' }
            XLON = @{ '2026-12-24' = '12:30'; '2026-12-31' = '12:30' }
            XPAR = @{ '2026-12-24' = '14:05'; '2026-12-31' = '14:05' }
            XTSE = @{ '2026-12-24' = '13:00' }
        }
        $exchangeCatalog = Get-Content -LiteralPath (Join-Path $moduleRoot 'Data\exchange-data.json') -Raw |
            ConvertFrom-Json

        $actualExchangeIds = @($earlyCloseCatalog.Keys | Where-Object { $_ -notin @('_metadata', '_comment') } | Sort-Object)
        $actualExchangeIds -join ',' | Should -Be 'XLON,XNAS,XNYS,XPAR,XTSE'
        foreach ($exchangeId in $expectedEntries.Keys) {
            $exchange = $exchangeCatalog.Exchanges | Where-Object Code -eq $exchangeId
            $actualOverrides = Get-EarlyCloseOverridesForExchange `
                -EarlyCloseCalendar $earlyCloseCatalog -ExchangeId $exchangeId `
                -OpenTimeLocal $exchange.OpenTimeLocal -CloseTimeLocal $exchange.CloseTimeLocal
            foreach ($date in $expectedEntries[$exchangeId].Keys) {
                $actualOverrides[$date] | Should -Be $expectedEntries[$exchangeId][$date]
            }
        }
        foreach ($exchangeId in @('XHKG', 'XASX', 'XSES')) {
            $earlyCloseCatalog.Contains($exchangeId) | Should -BeFalse
        }
    }

    It 'rejects an early-close time that is not earlier than the regular close' {
        $invalidCalendar = @{
            XNYS = @(
                @{ date = '2026-12-24'; closeTimeLocal = '16:00' }
            )
        }

        {
            Get-EarlyCloseOverridesForExchange -EarlyCloseCalendar $invalidCalendar `
                -ExchangeId 'XNYS' -OpenTimeLocal '09:30' -CloseTimeLocal '16:00'
        } | Should -Throw
    }

    It 'applies seeded early closes through the session catalog using exchange-local zones' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $exchangeDataPath = Join-Path $moduleRoot 'Data\exchange-data.json'
        $holidayDataPath = Join-Path $moduleRoot 'Data\holidays.json'
        $newYorkSessions = @(Get-ExchangeSessionCatalog `
            -ExchangeDataPath $exchangeDataPath -HolidayDataPath $holidayDataPath `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-24T17:59:00Z')) `
            -HolidayCoverageStatus verified -EarlyCloseCoverageStatus unverified)
        $parisSessions = @(Get-ExchangeSessionCatalog `
            -ExchangeDataPath $exchangeDataPath -HolidayDataPath $holidayDataPath `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-24T13:04:00Z')) `
            -HolidayCoverageStatus verified -EarlyCloseCoverageStatus unverified)
        $newYork = $newYorkSessions | Where-Object exchangeId -eq 'XNYS'
        $paris = $parisSessions | Where-Object exchangeId -eq 'XPAR'
        $unconfiguredExchanges = $newYorkSessions | Where-Object exchangeId -in @('XHKG', 'XASX', 'XSES')

        $newYork.isEarlyClose | Should -BeTrue
        $newYork.closeTimeLocal | Should -Be '13:00'
        $newYork.closeAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-12-24T18:00:00Z'))
        $newYork.nextBoundaryAtUtc | Should -Be $newYork.closeAtUtc
        $newYork.earlyCloseCoverageStatus | Should -Be 'unverified'
        $paris.isEarlyClose | Should -BeTrue
        $paris.closeTimeLocal | Should -Be '14:05'
        $paris.closeAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-12-24T13:05:00Z'))
        @($unconfiguredExchanges | Where-Object isEarlyClose).Count | Should -Be 0
    }

    It 'applies listed closure dates while retaining unverified coverage status' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $sessions = @(Get-ExchangeSessionCatalog `
            -ExchangeDataPath (Join-Path $moduleRoot 'Data\exchange-data.json') `
            -HolidayDataPath (Join-Path $moduleRoot 'Data\holidays.json') `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-25T15:00:00Z')))
        $newYorkSession = $sessions | Where-Object exchangeId -eq 'XNYS'

        $newYorkSession.state | Should -Be 'holiday'
        $newYorkSession.holidayCoverageStatus | Should -Be 'unverified'
    }

    It 'fails explicitly when the local exchange catalog is unavailable' {
        {
            Get-ExchangeSessionCatalog -ExchangeDataPath 'missing-exchanges.json' `
                -HolidayDataPath 'missing-holidays.json' -AtUtc [DateTimeOffset]::UtcNow
        } | Should -Throw
    }

    It 'shows all 20 curated exchanges from the default register while keeping holiday coverage uncertain' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $snapshot = Get-MarketOverviewScheduleSnapshot `
            -ExchangeDataPath (Join-Path $moduleRoot 'Data\exchange-data.json') `
            -HolidayDataPath (Join-Path $moduleRoot 'Data\holidays.json') `
            -SourceRegisterPath (Join-Path $moduleRoot 'Data\data-source-register.json') `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z'))

        $snapshot.displayAllowed | Should -BeTrue
        $snapshot.sessions.Count | Should -Be 20
        $snapshot.statusMessage | Should -Match 'Holiday coverage: unverified'
        $snapshot.statusMessage | Should -Match 'Early-close coverage: unverified'
        $snapshot.attribution | Should -Match 'estimates'
        ($snapshot.sessions | Where-Object exchangeId -eq 'XNYS').state | Should -Be 'unknown'

        $earlyCloseSnapshot = Get-MarketOverviewScheduleSnapshot `
            -ExchangeDataPath (Join-Path $moduleRoot 'Data\exchange-data.json') `
            -HolidayDataPath (Join-Path $moduleRoot 'Data\holidays.json') `
            -SourceRegisterPath (Join-Path $moduleRoot 'Data\data-source-register.json') `
            -AtUtc ([DateTimeOffset]::Parse('2026-12-24T17:59:00Z'))
        $newYorkSession = $earlyCloseSnapshot.sessions | Where-Object exchangeId -eq 'XNYS'
        $newYorkSession.isEarlyClose | Should -BeTrue
        $newYorkSession.nextBoundaryAtUtc | Should -Be ([DateTimeOffset]::Parse('2026-12-24T18:00:00Z'))
        $newYorkSession.earlyCloseCoverageStatus | Should -Be 'unverified'
    }

    It 'does not return exchange records when schedule display rights are unreviewed' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $registerPath = Join-Path $TestDrive 'unreviewed-source-register.json'
        [pscustomobject]@{
            schemaVersion = 1
            sources = @(
                [pscustomobject]@{
                    sourceId = 'exchange-data-catalog'; name = 'Fixture'; capabilityClass = 'exchange-schedule'
                    attribution = 'Fixture'; quotaPolicy = 'Not applicable'
                    termsReviewStatus = 'unreviewed'; termsReviewedAtUtc = $null
                    approvedUses = [pscustomobject]@{
                        Display = $false; Cache = $false; Retention = $false
                        CommercialUse = $false; Redistribution = $false
                    }
                    credentialReference = $null
                }
            )
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $registerPath
        $snapshot = Get-MarketOverviewScheduleSnapshot `
            -ExchangeDataPath (Join-Path $moduleRoot 'Data\exchange-data.json') `
            -HolidayDataPath (Join-Path $moduleRoot 'Data\holidays.json') `
            -SourceRegisterPath $registerPath `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z'))

        $snapshot.displayAllowed | Should -BeFalse
        $snapshot.sessions.Count | Should -Be 0
        $snapshot.statusMessage | Should -Match 'terms-unreviewed'
    }

    It 'returns attributed schedule records when display rights are explicitly approved' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $registerPath = Join-Path $TestDrive 'approved-source-register.json'
        [pscustomobject]@{
            schemaVersion = 1
            sources = @(
                [pscustomobject]@{
                    sourceId = 'exchange-data-catalog'
                    name = 'Fixture exchange schedule'
                    capabilityClass = 'exchange-schedule'
                    attribution = 'Approved fixture attribution'
                    quotaPolicy = 'Not applicable'
                    termsReviewStatus = 'reviewed'
                    termsReviewedAtUtc = '2026-03-01T00:00:00Z'
                    approvedUses = [pscustomobject]@{
                        Display = $true
                        Cache = $false
                        Retention = $false
                        CommercialUse = $false
                        Redistribution = $false
                    }
                    credentialReference = $null
                }
            )
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $registerPath

        $snapshot = Get-MarketOverviewScheduleSnapshot `
            -ExchangeDataPath (Join-Path $moduleRoot 'Data\exchange-data.json') `
            -HolidayDataPath (Join-Path $moduleRoot 'Data\holidays.json') `
            -SourceRegisterPath $registerPath `
            -AtUtc ([DateTimeOffset]::Parse('2026-03-09T14:00:00Z'))

        $snapshot.displayAllowed | Should -BeTrue
        $snapshot.sessions.Count | Should -BeGreaterThan 10
        ($snapshot.sessions | Where-Object exchangeId -eq 'XNYS').sourceAttribution |
            Should -Be 'Approved fixture attribution'
    }
}
