BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')

    function New-TestSourceRegistry {
        param(
            [string]$TermsReviewStatus = 'reviewed',
            [string]$Attribution = 'Fixture source attribution',
            [hashtable]$ApprovedUses = @{
                Display = $true
                Cache = $true
                Retention = $true
                CommercialUse = $true
                Redistribution = $true
            }
        )

        [pscustomobject]@{
            schemaVersion = 1
            sources = @(
                [pscustomobject]@{
                    sourceId = 'fixture-source'
                    name = 'Fixture Source'
                    attribution = $Attribution
                    termsReviewStatus = $TermsReviewStatus
                    termsReviewedAtUtc = if ($TermsReviewStatus -eq 'reviewed') {
                        [DateTimeOffset]::Parse('2026-11-14T00:00:00Z')
                    }
                    else {
                        $null
                    }
                    approvedUses = [pscustomobject]@{
                        Display = [bool]$ApprovedUses.Display
                        Cache = [bool]$ApprovedUses.Cache
                        Retention = [bool]$ApprovedUses.Retention
                        CommercialUse = [bool]$ApprovedUses.CommercialUse
                        Redistribution = [bool]$ApprovedUses.Redistribution
                    }
                }
            )
        }
    }
}

Describe 'Source rights policy' {
    It 'allows only reviewed uses with an explicit approval and attribution' {
        $registry = New-TestSourceRegistry

        foreach ($use in @('display', 'cache', 'retention', 'commercialUse', 'redistribution')) {
            $decision = Get-SourcePolicyDecision -Sources @($registry.sources) `
                -SourceId 'fixture-source' -Use $use
            $decision.allowed | Should -BeTrue
        }

        $display = Get-SourcePolicyDecision -Sources @($registry.sources) `
            -SourceId 'fixture-source' -Use display
        $display.attribution | Should -Be 'Fixture source attribution'
    }

    It 'denies unreviewed, missing, and explicitly denied rights' {
        $unreviewed = New-TestSourceRegistry -TermsReviewStatus unreviewed
        $restricted = New-TestSourceRegistry -TermsReviewStatus restricted
        $deniedUse = New-TestSourceRegistry -ApprovedUses @{
            Display = $true
            Cache = $false
            Retention = $true
            CommercialUse = $false
            Redistribution = $true
        }

        (Get-SourcePolicyDecision -Sources @($unreviewed.sources) -SourceId 'fixture-source' -Use display).allowed |
            Should -BeFalse
        (Get-SourcePolicyDecision -Sources @($restricted.sources) -SourceId 'fixture-source' -Use display).reason |
            Should -Be 'terms-restricted'
        (Get-SourcePolicyDecision -Sources @($deniedUse.sources) -SourceId 'fixture-source' -Use cache).allowed |
            Should -BeFalse
        (Get-SourcePolicyDecision -Sources @($deniedUse.sources) -SourceId 'fixture-source' -Use commercialUse).allowed |
            Should -BeFalse
    }

    It 'fails closed for missing sources and missing attribution' {
        $registry = New-TestSourceRegistry
        $noAttribution = New-TestSourceRegistry -Attribution ''

        (Get-SourcePolicyDecision -Sources @($registry.sources) -SourceId 'missing-source' -Use display).allowed |
            Should -BeFalse
        (Get-SourcePolicyDecision -Sources @($noAttribution.sources) -SourceId 'fixture-source' -Use display).allowed |
            Should -BeFalse
        (Get-SourcePolicyDecision -Sources @($noAttribution.sources) -SourceId 'fixture-source' -Use export).allowed |
            Should -BeFalse
    }

    It 'requires all underlying rights for persistence, export, and briefing' {
        $registry = New-TestSourceRegistry
        $source = $registry.sources[0]
        $source.approvedUses.Redistribution = $false

        (Get-SourcePolicyDecision -Sources @($registry.sources) -SourceId 'fixture-source' -Use persistence).allowed |
            Should -BeTrue
        (Get-SourcePolicyDecision -Sources @($registry.sources) -SourceId 'fixture-source' -Use export).allowed |
            Should -BeFalse
        (Get-SourcePolicyDecision -Sources @($registry.sources) -SourceId 'fixture-source' -Use briefing).allowed |
            Should -BeFalse
    }

    It 'requires commercial-use approval before source data can enter a briefing' {
        $registry = New-TestSourceRegistry -ApprovedUses @{
            Display = $true
            Cache = $true
            Retention = $true
            CommercialUse = $false
            Redistribution = $true
        }

        (Get-SourcePolicyDecision -Sources @($registry.sources) `
            -SourceId 'fixture-source' -Use display).allowed | Should -BeTrue
        (Get-SourcePolicyDecision -Sources @($registry.sources) `
            -SourceId 'fixture-source' -Use briefing).allowed | Should -BeFalse
    }

    It 'loads only the reviewed, attributed sources and keeps restricted data disabled' {
        $registerPath = Join-Path $PSScriptRoot '..\..\Data\data-source-register.json'
        $register = Import-SourceRightsRegister -Path $registerPath

        $register.schemaVersion | Should -Be 1
        $register.sources.Count | Should -BeGreaterThan 0
        $approvedSources = @(
            'ecb-reference-rates', 'eia-today-in-energy', 'federal-reserve-press-releases',
            'usgs-earthquakes', 'natural-earth-data',
            'wri-global-power-plants', 'project-map-locations', 'im3-data-center-atlas',
            'exchange-data-catalog', 'timezone-boundaries', 'conflict-zones-snapshot'
        )
        $limitedSources = @(
            'ecb-press-news', 'sec-press-releases', 'nasa-earth-at-night', 'nasa-blue-marble',
            'coinmarketcap-basic', 'nist-news', 'nasa-news-releases', 'census-press-releases',
            'smithsonian-volcanoes', 'gdacs', 'nasa-eonet', 'submarine-cable-routes',
            'boe-news', 'bea-news-releases', 'npr-business', 'npr-technology', 'npr-news', 'dw-news', 'dw-business', 'pbs-newshour',
            'fred', 'alpha-vantage'
        )
        $commercialSources = @('coinmarketcap-basic', 'gdacs', 'nasa-eonet')
        $redistributableSources = @('submarine-cable-routes')
        $reviewedSources = @($approvedSources + $limitedSources + 'coingecko')
        $restrictedSources = @('twelve-data', 'bbc-business', 'cnbc-markets')
        foreach ($source in $register.sources) {
            $expectedStatus = if ($source.sourceId -in $reviewedSources) { 'reviewed' }
            elseif ($source.sourceId -in $restrictedSources) { 'restricted' }
            else { 'unreviewed' }
            $source.termsReviewStatus | Should -Be $expectedStatus
            foreach ($use in @('display', 'cache', 'retention', 'commercialUse', 'redistribution')) {
                $isApproved = $source.sourceId -in $approvedSources -or
                    ($source.sourceId -in $limitedSources -and
                    ($use -in @('display', 'cache', 'retention') -or
                    ($source.sourceId -in $commercialSources -and $use -eq 'commercialUse') -or
                    ($source.sourceId -in $redistributableSources -and $use -eq 'redistribution')))
                (Get-SourcePolicyDecision -Sources @($register.sources) `
                    -SourceId $source.sourceId -Use $use).allowed |
                    Should -Be $isApproved
            }
        }

        $timeZoneSource = $register.sources | Where-Object sourceId -eq 'timezone-boundaries'
        $timeZoneSource.attribution | Should -Match 'OpenStreetMap contributors \(ODbL\)'
        (Get-SourcePolicyDecision -Sources @($register.sources) `
            -SourceId 'bbc-business' -Use display).reason | Should -Be 'terms-restricted'

        (Get-SourcePolicyDecision -Sources @($register.sources) `
            -SourceId 'coingecko' -Use display).reason | Should -Be 'right-not-approved:Display'
        (Get-SourcePolicyDecision -Sources @($register.sources) `
            -SourceId 'twelve-data' -Use display).reason | Should -Be 'terms-restricted'
    }
}
