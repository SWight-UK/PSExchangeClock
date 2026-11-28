BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\MarketMapLayers.ps1')
    $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $tokens = $null; $errors = $null
    $dashboardAst = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'), [ref]$tokens, [ref]$errors)
    $drawDataCenters = $dashboardAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Draw-DataCenters'
        }, $true)
    if (-not $drawDataCenters) { throw 'Draw-DataCenters was not found.' }
    . ([scriptblock]::Create($drawDataCenters.Extent.Text))
    function Convert-LatLonToCanvas {
        param($Lat, $Lon, $Width, $Height)
        @{ X = 100.0; Y = 80.0; Visible = $true }
    }

    $script:approvedMapSource = New-DataSource -SourceId 'fixture-map' -Name 'Fixture map' `
        -CapabilityClass 'fixture-map' -Attribution 'Fixture map attribution' `
        -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
        -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
        -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true; Redistribution = $true }
    $script:deniedTimeZoneSource = New-DataSource -SourceId 'fixture-timezones' -Name 'Fixture time zones' `
        -CapabilityClass 'fixture-timezones' -Attribution 'Unreviewed source' `
        -QuotaPolicy 'Not reviewed' -TermsReviewStatus unreviewed
}

Describe 'Market map layer gating' {
    It 'keeps requested layers independent while suppressing a denied time-zone layer' {
        $exchangeAvailability = Get-MarketMapLayerAvailability `
            -Sources @($approvedMapSource, $deniedTimeZoneSource) -SourceId 'fixture-map'
        $timeZoneAvailability = Get-MarketMapLayerAvailability `
            -Sources @($approvedMapSource, $deniedTimeZoneSource) -SourceId 'fixture-timezones'

        $visible = Get-MarketMapVisibleLayers -ExchangeLocationsRequested $true `
            -FinancialCentresRequested $false -TimeZoneBoundariesRequested $true `
            -ExchangeLocationsAllowed $exchangeAvailability.allowed `
            -FinancialCentresAllowed $exchangeAvailability.allowed `
            -TimeZoneBoundariesAllowed $timeZoneAvailability.allowed

        $visible.ExchangeLocations | Should -BeTrue
        $visible.FinancialCentres | Should -BeFalse
        $visible.TimeZoneBoundaries | Should -BeFalse
        $timeZoneAvailability.reason | Should -Be 'terms-unreviewed'
    }

    It 'allows financial centres without requiring exchange markers to be visible' {
        $visible = Get-MarketMapVisibleLayers -ExchangeLocationsRequested $false `
            -FinancialCentresRequested $true -TimeZoneBoundariesRequested $false `
            -ExchangeLocationsAllowed $true -FinancialCentresAllowed $true `
            -TimeZoneBoundariesAllowed $false

        $visible.ExchangeLocations | Should -BeFalse
        $visible.FinancialCentres | Should -BeTrue
        $visible.TimeZoneBoundaries | Should -BeFalse
    }

    It 'shows approved exchange locations on startup and keeps the layer independently toggleable' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $dashboardText = Get-Content -LiteralPath (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1') -Raw
        $checkBoxXaml = [regex]::Match($dashboardText, '<CheckBox x:Name="chkExchangeLocations"[^>]*/>').Value
        $checkBoxXaml | Should -Not -BeNullOrEmpty
        $checkBoxXaml = $checkBoxXaml.Replace('<CheckBox ',
            '<CheckBox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" ')
        $checkBox = [System.Windows.Markup.XamlReader]::Parse($checkBoxXaml)
        $checkBox.IsChecked | Should -BeTrue
        $dashboardText | Should -Match '\$chkExchangeLocations\.IsChecked = \[bool\]\$exchangeLocationsAvailability\.allowed'

        $register = Import-SourceRightsRegister -Path (Join-Path $moduleRoot 'Data\data-source-register.json')
        $availability = Get-MarketMapLayerAvailability -Sources $register.sources -SourceId 'project-map-locations'
        $availability.allowed | Should -BeTrue
        $checkBox.IsChecked = [bool]$availability.allowed

        $visibleFor = {
            param([bool]$Requested)
            Get-MarketMapVisibleLayers -ExchangeLocationsRequested $Requested `
                -FinancialCentresRequested $true -TimeZoneBoundariesRequested $false `
                -ExchangeLocationsAllowed $availability.allowed -FinancialCentresAllowed $true `
                -TimeZoneBoundariesAllowed $false
        }
        (& $visibleFor ([bool]$checkBox.IsChecked)).ExchangeLocations | Should -BeTrue
        $checkBox.IsChecked = $false
        $hidden = & $visibleFor ([bool]$checkBox.IsChecked)
        $hidden.ExchangeLocations | Should -BeFalse
        $hidden.FinancialCentres | Should -BeTrue
        $checkBox.IsChecked = $true
        (& $visibleFor ([bool]$checkBox.IsChecked)).ExchangeLocations | Should -BeTrue
    }

    It 'allows cached data under display and persistence rights without requiring redistribution' {
        $imageSource = New-DataSource -SourceId 'fixture-image' -Name 'Fixture image' `
            -CapabilityClass 'fixture-image' -Attribution 'Fixture image credit' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
            -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
            -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true; Redistribution = $false }

        $availability = Get-MarketMapPersistentSourceAvailability `
            -Sources @($imageSource) -SourceId 'fixture-image'
        $bundledLayerAvailability = Get-MarketMapLayerAvailability `
            -Sources @($imageSource) -SourceId 'fixture-image'

        $availability.allowed | Should -BeTrue
        $availability.attribution | Should -Be 'Fixture image credit'
        $bundledLayerAvailability.allowed | Should -BeFalse
    }

    It 'does not display a cached image when current display or persistence rights are denied' {
        $imagePath = Join-Path $TestDrive 'cached-map.jpg'
        [System.IO.File]::WriteAllText($imagePath, 'fixture')
        $deniedImageSource = New-DataSource -SourceId 'fixture-image-denied' -Name 'Fixture image' `
            -CapabilityClass 'fixture-image' -Attribution 'Fixture image credit' `
            -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
            -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
            -ApprovedUses @{ Display = $true; Cache = $false; Retention = $true; Redistribution = $false }

        $availablePath = Get-MarketMapAvailableCachedImagePath `
            -Sources @($deniedImageSource) -SourceId 'fixture-image-denied' -Path $imagePath

        $availablePath | Should -BeNullOrEmpty
    }

    It 'validates curated financial-centre coordinates, exchange references, and attribution' {
        $centres = @(
            [pscustomobject]@{
                Id = 'new-york'; Name = 'New York'; Latitude = 40.7; Longitude = -74.0
                ExchangeIds = @('XNYS'); SourceId = 'fixture-map'
                Attribution = 'Curated fixture'; CurationStatus = 'curated'
            }
        )

        $validated = @(Get-MarketMapValidatedFinancialCentres -Centres $centres `
            -ExchangeIds @('XNYS'))

        $validated.Count | Should -Be 1
        $validated[0].Id | Should -Be 'new-york'
        $validated[0].Attribution | Should -Be 'Curated fixture'
        {
            Get-MarketMapValidatedFinancialCentres -Centres @(
                [pscustomobject]@{
                    Id = 'invalid'; Name = 'Invalid'; Latitude = 91; Longitude = 0
                    ExchangeIds = @('MISSING'); SourceId = 'fixture-map'
                    Attribution = ''; CurationStatus = 'curated'
                }
            ) -ExchangeIds @('XNYS')
        } | Should -Throw
    }

    It 'validates exchange marker identifiers and geographic coordinates' {
        $exchanges = @(
            [pscustomobject]@{
                Code = 'XNYS'; DisplayName = 'New York Stock Exchange'
                Latitude = 40.7069; Longitude = -74.0113
            }
        )

        $validated = @(Get-MarketMapValidatedExchangeLocations -Exchanges $exchanges)

        $validated.Count | Should -Be 1
        $validated[0].Code | Should -Be 'XNYS'
        {
            Get-MarketMapValidatedExchangeLocations -Exchanges @(
                [pscustomobject]@{
                    Code = 'XNYS'; DisplayName = 'New York Stock Exchange'
                    Latitude = [double]::NaN; Longitude = -74.0113
                }
            )
        } | Should -Throw
    }

    It 'validates every bundled financial-centre reference against the existing exchange catalog' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $exchangeCatalog = Get-Content (Join-Path $moduleRoot 'Data\exchange-data.json') -Raw |
            ConvertFrom-Json
        $locationCatalog = Get-Content `
            (Join-Path $moduleRoot 'Data\overlays\exchange-locations.json') -Raw | ConvertFrom-Json
        $exchangeLocations = @(
            foreach ($exchange in $exchangeCatalog.Exchanges) {
                [pscustomobject]@{
                    Code = $exchange.Code; DisplayName = $exchange.Name
                }
            }
        )
        $mapLocations = @(Get-MarketMapValidatedExchangeLocations -Exchanges $locationCatalog.Locations)
        $financialCentreCatalog = Get-Content `
            (Join-Path $moduleRoot 'Data\overlays\financial-centres.json') -Raw | ConvertFrom-Json

        $validatedCentres = @(Get-MarketMapValidatedFinancialCentres `
            -Centres $financialCentreCatalog.Centres -ExchangeIds @($mapLocations.Code))

        $mapLocations.Count | Should -Be 20
        @($mapLocations.Code | Where-Object { $_ -notin $exchangeLocations.Code }).Count | Should -Be 0
        $locationCatalog._metadata.sourceId | Should -Be 'project-map-locations'
        $validatedCentres.Count | Should -BeGreaterThan 0
        $financialCentreCatalog._metadata.sourceId | Should -Be 'project-map-locations'
        $financialCentreCatalog._metadata.coverage | Should -Match 'not a comprehensive'
    }

    It 'validates the bundled U.S. datacenter snapshot and its ODbL attribution' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $catalog = Get-Content `
            (Join-Path $moduleRoot 'Data\overlays\datacenters.json') -Raw | ConvertFrom-Json
        $register = Import-SourceRightsRegister -Path (Join-Path $moduleRoot 'Data\data-source-register.json')
        $validated = @(Get-MarketMapValidatedDataCenters -DataCenters $catalog.dataCenters)
        $availability = Get-MarketMapLayerAvailability `
            -Sources $register.sources -SourceId 'im3-data-center-atlas'

        $catalog._metadata.sourceId | Should -Be 'im3-data-center-atlas'
        $catalog._metadata.coverage | Should -Match 'United States only'
        $catalog._metadata.license | Should -Match 'ODbL'
        $catalog._metadata.recordCount | Should -Be 237
        $validated.Count | Should -Be 237
        @($validated | Where-Object Type -eq 'point').Count | Should -Be 105
        @($validated | Where-Object Type -eq 'campus').Count | Should -Be 132
        $availability.allowed | Should -BeTrue
        $availability.attribution | Should -Match 'OpenStreetMap contributors'
        $availability.attribution | Should -Match 'ODbL 1.0'
        {
            Get-MarketMapValidatedDataCenters -DataCenters @(
                [pscustomobject]@{
                    Id = 'bad'; Name = 'Invalid'; Type = 'building'; Latitude = 0; Longitude = 0
                }
            )
        } | Should -Throw
    }

    It 'renders datacenter markers with type, location, and source attribution in the tooltip' {
        $canvasMap = [System.Windows.Controls.Canvas]::new()
        $script:dataCenterData = @(
            Get-MarketMapValidatedDataCenters -DataCenters @(
                [pscustomobject]@{
                    Id = 'campus/fixture'; Name = 'Fixture Campus'; Type = 'campus'
                    Latitude = 38.9; Longitude = -77.0; State = 'DC'
                    County = 'District of Columbia'; Operator = 'Fixture Operator'
                }
            )
        )

        Draw-DataCenters -Width 400 -Height 200

        $canvasMap.Children.Count | Should -Be 1
        $marker = $canvasMap.Children[0]
        $marker | Should -BeOfType ([System.Windows.Shapes.Ellipse])
        $marker.ToolTip | Should -Match 'Fixture Campus'
        $marker.ToolTip | Should -Match 'campus record'
        $marker.ToolTip | Should -Match 'Fixture Operator'
        $marker.ToolTip | Should -Match 'OpenStreetMap contributors \(ODbL 1\.0\)'
        $marker.IsHitTestVisible | Should -BeTrue
    }

    It 'describes layer source, coverage, update timing, and accuracy for approved and denied sources' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $register = Import-SourceRightsRegister -Path (Join-Path $moduleRoot 'Data\data-source-register.json')
        $dataCenters = Get-MarketMapLayerAvailability -Sources $register.sources -SourceId 'im3-data-center-atlas'

        $text = Get-MarketMapLayerDescription -Availability $dataCenters -Coverage 'United States only' `
            -Timing 'static snapshot' -Accuracy 'centroids'
        $text | Should -Match '^Source and reuse: .*\(ODbL 1\.0\)\. Coverage: United States only\. Updates: static snapshot\. Accuracy: centroids\.$'

        $denied = Get-MarketMapLayerAvailability -Sources $register.sources -SourceId 'bbc-business'
        Get-MarketMapLayerDescription -Availability $denied -Coverage 'x' -Timing 'y' -Accuracy 'z' |
            Should -Match '^Unavailable: source rights are not approved'

        $dashboardText = Get-Content -LiteralPath (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1') -Raw
        foreach ($control in @('chkExchangeLocations', 'chkFinancialCentres', 'chkTZBoundaries', 'chkDatacenters')) {
            $dashboardText | Should -Match "\`$$control\.ToolTip = Get-MarketMapLayerDescription"
        }
        $dashboardText | Should -Match 'AutomationProperties\]::SetHelpText\(\$layerControl, \[string\]\$layerControl\.ToolTip\)'
    }

    It 'makes financial-centre marker details reachable by pointer' {
        $drawCentres = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Draw-FinancialCentres'
            }, $true)
        . ([scriptblock]::Create($drawCentres.Extent.Text))
        $canvasMap = [System.Windows.Controls.Canvas]::new()

        Draw-FinancialCentres -Width 400 -Height 200 -Centres @(
            [pscustomobject]@{ Name = 'Fixture Centre'; Latitude = 1.0; Longitude = 2.0; ExchangeIds = @('XNYS'); Attribution = 'Fixture attribution' }
        )

        $canvasMap.Children[0].IsHitTestVisible | Should -BeTrue
        $canvasMap.Children[0].ToolTip | Should -Match 'Fixture Centre'
    }

    It 'allows only reviewed public sources for the added news and map overlays' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $register = Import-SourceRightsRegister -Path (Join-Path $moduleRoot 'Data\data-source-register.json')

        foreach ($sourceId in @(
                'eia-today-in-energy', 'federal-reserve-press-releases',
                'ecb-press-news', 'sec-press-releases', 'project-map-locations',
                'usgs-earthquakes', 'nasa-earth-at-night',
                'natural-earth-data', 'wri-global-power-plants', 'im3-data-center-atlas'
            )) {
            (Get-SourcePolicyDecision -Sources $register.sources -SourceId $sourceId -Use display).allowed |
                Should -BeTrue
        }
        foreach ($bundledLayer in @('submarine-cable-routes', 'conflict-zones-snapshot')) {
            (Get-MarketMapLayerAvailability -Sources $register.sources -SourceId $bundledLayer).allowed |
                Should -BeTrue
        }
        (Get-SourcePolicyDecision -Sources $register.sources -SourceId 'submarine-cable-routes' -Use commercialUse).allowed |
            Should -BeFalse

        $image = Get-MarketMapPersistentSourceAvailability -Sources $register.sources -SourceId 'nasa-earth-at-night'
        $image.allowed | Should -BeTrue
        $image.attribution | Should -Match '2012'

        $blueMarble = Get-MarketMapPersistentSourceAvailability `
            -Sources $register.sources -SourceId 'nasa-blue-marble'
        $blueMarble.allowed | Should -BeTrue
        $blueMarble.attribution | Should -Match 'NASA/GSFC'
        (Get-SourcePolicyDecision -Sources $register.sources `
            -SourceId 'exchange-data-catalog' -Use display).allowed | Should -BeTrue
        (Get-SourcePolicyDecision -Sources $register.sources `
            -SourceId 'exchange-holidays' -Use display).allowed | Should -BeFalse
    }

    It 'isolates malformed or missing catalog failures to the affected layers' {
        $canvasMap = [System.Windows.Controls.Canvas]::new()
        $failures = @{}
        $malformedPath = Join-Path $TestDrive 'exchange-locations.json'
        Set-Content -LiteralPath $malformedPath -Value '{ "Locations": [ { "Code": ' -Encoding utf8
        $script:dataCenterData = $null

        $exchange = Invoke-MarketMapLayerRender -LayerName 'exchange locations' -Failures $failures -Render {
            Get-Content -LiteralPath $malformedPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        }
        $centres = Invoke-MarketMapLayerRender -LayerName 'financial centres' -Failures $failures -Render {
            Get-Content -LiteralPath (Join-Path $TestDrive 'missing-centres.json') -Raw -ErrorAction Stop
        }
        # Draw-DataCenters resolves its catalog relative to the test folder, where no catalog exists.
        $dataCenters = Invoke-MarketMapLayerRender -LayerName 'datacentres' -Failures $failures -Render {
            Draw-DataCenters -Width 400 -Height 200
        }
        $unrelated = Invoke-MarketMapLayerRender -LayerName 'day/night' -Failures $failures -Render {
            $canvasMap.Children.Add([System.Windows.Shapes.Rectangle]::new()) | Out-Null
        }

        $exchange.Succeeded | Should -BeFalse
        $centres.Succeeded | Should -BeFalse
        $dataCenters.Succeeded | Should -BeFalse
        $unrelated.Succeeded | Should -BeTrue
        $canvasMap.Children.Count | Should -Be 1
        @($failures.Keys | Sort-Object) | Should -Be @('datacentres', 'exchange locations', 'financial centres')

        $status = Get-MarketMapLayerStatusText -UnavailableLayers @('submarine cables') -Failures $failures
        $status | Should -Match '1 map layer\(s\) unavailable'
        $status | Should -Match 'could not be loaded: datacentres \(.+\); exchange locations \(.+\); financial centres \(.+\)'

        $script:dataCenterData = @(
            Get-MarketMapValidatedDataCenters -DataCenters @(
                [pscustomobject]@{
                    Id = 'campus/recovered'; Name = 'Recovered Campus'; Type = 'campus'
                    Latitude = 40.0; Longitude = -75.0; State = 'PA'; County = 'Fixture'; Operator = $null
                }
            )
        )
        $null = Invoke-MarketMapLayerRender -LayerName 'datacentres' -Failures $failures -Render {
            Draw-DataCenters -Width 400 -Height 200
        }
        $failures.ContainsKey('datacentres') | Should -BeFalse
    }

    It 'routes exchange, financial-centre, and datacenter rendering through the per-layer guard' {
        $initializeWorldMap = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Initialize-WorldMap'
            }, $true)
        $text = $initializeWorldMap.Extent.Text
        $text | Should -Match "Invoke-MarketMapLayerRender -LayerName 'exchange locations'"
        $text | Should -Match "Invoke-MarketMapLayerRender -LayerName 'financial centres'"
        $text | Should -Match "'datacentres' = @\{"
        $text | Should -Match 'Invoke-MarketMapLayerRender -LayerName \$overlayName'
        $text | Should -Match '\$txtMapLayerStatus\.Text = Get-MarketMapLayerStatusText'
    }

    It 'gates the UCDP-attributed conflict-zone snapshot on its source rights' {
        $moduleRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $register = Import-SourceRightsRegister -Path (Join-Path $moduleRoot 'Data\data-source-register.json')

        $availability = Get-MarketMapLayerAvailability -Sources $register.sources -SourceId 'conflict-zones-snapshot'
        $availability.allowed | Should -BeTrue
        $availability.attribution | Should -Match 'UCDP.*CC BY 4\.0'
        $bundled = Get-Content -LiteralPath (Join-Path $moduleRoot 'Data\overlays\conflict-zones.json') -Raw | ConvertFrom-Json
        $bundled.meta.source | Should -Match '^UCDP Georeferenced Event Dataset'

        $dashboardPath = Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1'
        $dashboardText = Get-Content -LiteralPath $dashboardPath -Raw
        $dashboardText | Should -Match '\$chkConflictZones\.IsEnabled = \$conflictZonesAvailability\.allowed'
        $dashboardText | Should -Match 'Enabled = \$conflictZonesAvailability\.allowed -and \$chkConflictZones -and \$chkConflictZones\.IsChecked'
        $dashboardText | Should -Match "'conflict zones'"
    }
}
Describe 'Market map zoom and unavailable-layer wording' {
    It 'keeps dashboard script state out of GetNewClosure event handlers' {
        # A closure's $script: scope is its own dynamic module, so zoom/projection writes would be lost.
        $dashboardPath = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'Public\New-StockExchangeCountdownDashboard.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($dashboardPath, [ref]$null, [ref]$null)
        $offending = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                        $node.Member.Value -eq 'GetNewClosure' -and
                        $node.Expression -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -and
                        $node.Expression.Find({
                                param($inner)
                                $inner -is [System.Management.Automation.Language.VariableExpressionAst] -and
                                    $inner.VariablePath.IsScript
                            }, $true)
                }, $true) | ForEach-Object { $_.Extent.StartLineNumber })
        $offending | Should -BeNullOrEmpty
    }
    It 'clamps back-side globe points onto the horizon so continents keep a closed outline' {
        $globeFunction = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Convert-LatLonToGlobe'
            }, $true)
        . ([scriptblock]::Create($globeFunction.Extent.Text))
        $script:globeCenterLat = 0; $script:globeCenterLon = 0

        $hidden = Convert-LatLonToGlobe -Lat 0 -Lon 120 -Width 200 -Height 200
        $hidden.Visible | Should -BeFalse
        $hidden.X | Should -Be -1000

        $limb = Convert-LatLonToGlobe -Lat 0 -Lon 120 -Width 200 -Height 200 -ClampToLimb
        $limb.Visible | Should -BeFalse
        $limb.OnLimb | Should -BeTrue
        [Math]::Round($limb.X, 6) | Should -Be 192
        [Math]::Round($limb.Y, 6) | Should -Be 100
    }

    It 'keeps markers and line widths at a constant on-screen size across zoom changes and redraws' {
        $canvas = [System.Windows.Controls.Canvas]::new()
        $marker = [System.Windows.Shapes.Ellipse]::new(); $marker.Width = 10; $marker.Height = 10; $marker.StrokeThickness = 1
        $background = [System.Windows.Shapes.Ellipse]::new(); $background.Width = 400; $background.Height = 400; $background.StrokeThickness = 1
        $line = [System.Windows.Shapes.Polyline]::new(); $line.StrokeThickness = 0.5
        $label = [System.Windows.Controls.TextBlock]::new()
        $triangle = [System.Windows.Shapes.Polygon]::new(); $triangle.Tag = 'map-point-marker'
        foreach ($point in @('10,10', '16,10', '13,4')) { $triangle.Points.Add([System.Windows.Point]::Parse($point)) }
        $smallCountry = [System.Windows.Shapes.Polygon]::new()
        foreach ($point in @('50,50', '60,50', '55,40')) { $smallCountry.Points.Add([System.Windows.Point]::Parse($point)) }
        foreach ($child in @($marker, $background, $line, $label, $triangle, $smallCountry)) { [void]$canvas.Children.Add($child) }

        Update-MarketMapZoomCompensation -Canvas $canvas -Zoom 4 -PreviousZoom 1
        $marker.RenderTransform.ScaleX | Should -Be 0.25
        $label.RenderTransform.ScaleY | Should -Be 0.25
        $triangle.RenderTransform.CenterX | Should -Be 13
        $smallCountry.RenderTransform.Value.IsIdentity | Should -BeTrue
        $line.StrokeThickness | Should -Be 0.125
        $background.StrokeThickness | Should -Be 0.25

        Update-MarketMapZoomCompensation -Canvas $canvas -Zoom 2 -PreviousZoom 4
        $marker.RenderTransform.ScaleX | Should -Be 0.5
        $line.StrokeThickness | Should -Be 0.25
        $marker.StrokeThickness | Should -Be 1

        Update-MarketMapZoomCompensation -Canvas $canvas -Zoom 1 -PreviousZoom 2
        $marker.RenderTransform.ScaleX | Should -Be 1
        $line.StrokeThickness | Should -Be 0.5
    }

    It 'reads pan positions from the unscaled container and recompensates after map redraws' {
        $dashboardText = Get-Content -LiteralPath (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1') -Raw
        $dashboardText | Should -Not -Match '\$mapDragStart = \$e\.GetPosition\(\$canvasMap\)'
        $dashboardText | Should -Match '\$mousePos = \$e\.GetPosition\(\$canvasMap\.Parent\)'
        $initialize = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Initialize-WorldMap'
            }, $true)
        $initialize.Extent.Text | Should -Match 'Update-MarketMapZoomCompensation -Canvas \$canvasMap -Zoom \$script:mapZoom -PreviousZoom 1\.0'
    }

    It 'describes unavailable sources in plain language: <Reason>' -TestCases @(
        @{ Reason = 'terms-unreviewed'; Expected = 'awaiting licence review' }
        @{ Reason = 'terms-restricted'; Expected = "licence doesn't allow display" }
        @{ Reason = 'right-not-approved:Redistribution'; Expected = "licence doesn't allow bundling the data" }
        @{ Reason = 'source-unknown'; Expected = 'source not registered' }
    ) {
        param($Reason, $Expected)
        ConvertTo-SourceRightsPlainReason -Reason $Reason | Should -Be $Expected
    }

    It 'labels each disabled layer control with its reason' {
        $dashboardText = Get-Content -LiteralPath (Join-Path $moduleRoot 'Public\New-StockExchangeCountdownDashboard.ps1') -Raw
        foreach ($control in @('chkTZBoundaries', 'chkSubmarineCables', 'chkVolcanoes', 'chkNaturalEvents', 'chkConflictZones')) {
            $dashboardText | Should -Match "Control = \`$$control; Availability ="
        }
        $dashboardText | Should -Match 'ConvertTo-SourceRightsPlainReason -Reason \$layerReason\.Availability\.reason'
    }
}
