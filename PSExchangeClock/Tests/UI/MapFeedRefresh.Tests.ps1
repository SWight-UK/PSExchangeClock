BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName System.Drawing.Common
    $bitmap = [System.Drawing.Bitmap]::new(1, 1)
    $imageStream = [System.IO.MemoryStream]::new()
    try {
        $bitmap.Save($imageStream, [System.Drawing.Imaging.ImageFormat]::Jpeg)
        $fixtureJpeg = [convert]::ToBase64String($imageStream.ToArray())
    }
    finally { $bitmap.Dispose(); $imageStream.Dispose() }
    foreach ($file in @('RefreshCoordinator', 'Diagnostics', 'MapFeedRefresh')) {
        . (Join-Path $PSScriptRoot "..\..\Private\Application\$file.ps1")
    }
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourceStatus.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Domain\SourcePolicy.ps1')
    $path = Join-Path $PSScriptRoot '..\..\Public\New-StockExchangeCountdownDashboard.ps1'
    $tokens = $null; $errors = $null
    $dashboardAst = [System.Management.Automation.Language.Parser]::ParseFile(
        (Resolve-Path $path), [ref]$tokens, [ref]$errors)
    foreach ($name in @('Draw-MapFeedStatus', 'Draw-NaturalEvents')) {
        $function = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
            }, $true)
        . ([scriptblock]::Create($function.Extent.Text))
    }
    $definitions = @(
        foreach ($name in @('Invoke-LiveFeedFetch', 'Get-NaturalEvents', 'Get-NaturalEventFeedDefinitions')) {
            $function = $dashboardAst.Find({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
                }, $true)
            if (-not $function) { throw "Map function $name was not found." }
            $function.Extent.Text
        }
        foreach ($name in @('ConvertTo-SanitizedDiagnosticText', 'Save-MapImageFile')) {
            "function $name { $((Get-Command $name).Definition) }"
        }
    ) -join "`n"
    function Wait-FixtureMap {
        $deadline = [datetime]::UtcNow.AddSeconds(5)
        do {
            $null = Receive-LiveMapRefresh -State $state
            $pending = @($state.Entries.Values | Where-Object Request).Count
            if ($pending) { Start-Sleep -Milliseconds 10 }
        } while ($pending -and [datetime]::UtcNow -lt $deadline)
        if ($pending) { throw 'Fixture map refresh did not complete within five seconds.' }
    }
    function New-TestMapSourceRegister {
        $sourceIds = @(
            'usgs-earthquakes', 'smithsonian-volcanoes', 'gdacs',
            'nasa-eonet', 'nasa-earth-at-night', 'nasa-blue-marble'
        )
        [pscustomobject]@{
            schemaVersion = 1
            sources = @(
                foreach ($sourceId in $sourceIds) {
                    New-DataSource -SourceId $sourceId -Name $sourceId `
                        -CapabilityClass 'fixture-map-data' -Attribution "Fixture $sourceId" `
                        -QuotaPolicy 'Local fixture' -TermsReviewStatus reviewed `
                        -TermsReviewedAtUtc ([DateTimeOffset]::UtcNow) `
                        -ApprovedUses @{ Display = $true; Cache = $true; Retention = $true }
                }
            )
        }
    }
    $fixtures = @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    if ($Uri -like '*usgs*') {
        return [pscustomobject]@{ features = @([pscustomobject]@{
            geometry = [pscustomobject]@{ coordinates = @(10.0, 20.0, 5.0) }
            properties = [pscustomobject]@{ mag = 3.0; place = 'Fixture earthquake'; time = 1794693600000L }
        }) }
    }
    if ($Uri -like '*volcano*') {
        return [pscustomobject]@{ features = @([pscustomobject]@{
            geometry = [pscustomobject]@{ coordinates = @(40.0, 30.0) }
            properties = [pscustomobject]@{ VolcanoName = 'Fixture volcano'; StartDate = '20251123'; ExplosivityIndexMax = 2 }
        }) }
    }
    throw 'Fixture source failure'
}
'@
}

Describe 'Background live map acquisition' {
    BeforeEach {
        $state = New-LiveMapRefreshState -Definitions ($definitions + $fixtures) `
            -DataDirectory $TestDrive -ImageDirectory $TestDrive `
            -SourceRegister (New-TestMapSourceRegister)
    }
    AfterEach {
        if ($state.Coordinator) { Close-RefreshCoordinator -Coordinator $state.Coordinator }
        $script:mapRefreshState = $null
    }

    It 'fetches only selected layers and deduplicates repeated redraw requests' {
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes')
        $request = $state.Entries.Earthquakes.Request
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes')
        [object]::ReferenceEquals($request, $state.Entries.Earthquakes.Request) | Should -BeTrue
        $state.Entries.Volcanoes.Request | Should -BeNullOrEmpty
        Wait-FixtureMap
        $state.Entries.Earthquakes.Cache.Data[0].Place | Should -Be 'Fixture earthquake'
        $state.Entries.Earthquakes.Cache.Status | Should -Be 'Fetched'
    }

    It 'blocks unreviewed feeds and clears data cached before rights were denied' {
        $register = New-TestMapSourceRegister
        $register.sources = @(
            @($register.sources | Where-Object sourceId -ne 'smithsonian-volcanoes')
            New-DataSource -SourceId 'smithsonian-volcanoes' -Name 'smithsonian-volcanoes' `
                -CapabilityClass 'fixture-map-data' -Attribution 'Fixture volcanoes' `
                -QuotaPolicy 'Local fixture' -TermsReviewStatus unreviewed
        )
        $state.SourceRegister = $register
        $state.Entries.Volcanoes.Cache.Data = @(@{ Name = 'Previously cached' })
        $state.Entries.Volcanoes.Cache.LastFetch = [datetime]::UtcNow.AddMinutes(-1)

        Request-LiveMapRefresh -State $state -EnabledLayers @('Volcanoes')

        $state.Entries.Volcanoes.Request | Should -BeNullOrEmpty
        $state.Entries.Volcanoes.Cache.Data | Should -BeNullOrEmpty
        $state.Entries.Volcanoes.Cache.Status | Should -Be 'Unavailable'
        $state.Entries.Volcanoes.Cache.Error | Should -Match 'rights are approved'
    }

    It 'fetches USGS earthquakes with the reviewed source permissions' {
        $state.SourceRegister = Import-SourceRightsRegister `
            -Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'Data\data-source-register.json')

        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes')
        Wait-FixtureMap

        $state.Entries.Earthquakes.Cache.Status | Should -Be 'Fetched'
        $state.Entries.Earthquakes.Cache.Data[0].Place | Should -Be 'Fixture earthquake'
    }

    It 'respects source polling floors for volcanoes and natural events' {
        $sixHoursAgo = [datetime]::UtcNow.AddHours(-6)
        $state.Entries.Volcanoes.Cache.LastFetch = $sixHoursAgo
        $state.Entries.NaturalEvents.Cache.LastFetch = [datetime]::UtcNow.AddMinutes(-10)
        $state.Entries.Earthquakes.Cache.LastFetch = [datetime]::UtcNow.AddMinutes(-10)

        Request-LiveMapRefresh -State $state -EnabledLayers @('Volcanoes', 'NaturalEvents', 'Earthquakes')

        $state.Entries.Volcanoes.Request | Should -BeNullOrEmpty
        $state.Entries.NaturalEvents.Request | Should -BeNullOrEmpty
        $state.Entries.Earthquakes.Request | Should -Not -BeNullOrEmpty
        Wait-FixtureMap
    }

    It 'retains earthquake timestamps after failure while another layer succeeds' {
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes')
        Wait-FixtureMap
        $timestamp = [datetime]::UtcNow.AddMinutes(-10)
        $state.Entries.Earthquakes.Cache.LastFetch = $timestamp
        $state.Entries.Earthquakes.Cache.LastAttempt = [datetime]::MinValue
        $state.Definitions += @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction, $UserAgent)
    if ($Uri -like '*usgs*') { throw 'Fixture unavailable' }
    [pscustomobject]@{ features = @([pscustomobject]@{
                geometry = [pscustomobject]@{ coordinates = @(40.0, 30.0) }
                properties = [pscustomobject]@{ VolcanoName = 'Fixture volcano'; StartDate = '20240101'; ExplosivityIndexMax = 2 }
            }) }
}
'@
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes', 'Volcanoes')
        Wait-FixtureMap
        $state.Entries.Earthquakes.Cache.Status | Should -Be 'Cached'
        $state.Entries.Earthquakes.Cache.LastFetch | Should -Be $timestamp
        $state.Entries.Earthquakes.Cache.Data[0].Place | Should -Be 'Fixture earthquake'
        $state.Entries.Volcanoes.Cache.Status | Should -Be 'Fetched'
        $state.Entries.Volcanoes.Cache.Data[0].Name | Should -Match '^Fixture volcano'
    }

    It 'does not invent volcano markers on an unavailable source' {
        $state.Definitions += "function Invoke-RestMethod { throw 'Fixture unavailable' }"
        Request-LiveMapRefresh -State $state -EnabledLayers @('Volcanoes')
        Wait-FixtureMap
        $state.Entries.Volcanoes.Cache.Status | Should -Be 'Unavailable'
        $state.Entries.Volcanoes.Cache.Data | Should -BeNullOrEmpty
        $state.Entries.Volcanoes.Cache.Error | Should -Not -BeNullOrEmpty
    }

    It 'cancels a disabled layer asynchronously and does not apply its late result' {
        $state.Definitions += @'

function Invoke-RestMethod {
    Start-Sleep -Seconds 3
    [pscustomobject]@{ features = @() }
}
'@
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes')
        $request = $state.Entries.Earthquakes.Request
        $elapsed = [System.Diagnostics.Stopwatch]::StartNew()
        Request-LiveMapRefresh -State $state -EnabledLayers @()
        $elapsed.Stop()
        $elapsed.Elapsed.TotalMilliseconds | Should -BeLessThan 250
        Wait-FixtureMap
        $request.StopReason | Should -Be 'cancelled'
        $state.Entries.Earthquakes.Cache.LastFetch | Should -Be ([datetime]::MinValue)
        $state.Entries.Earthquakes.Cache.Data | Should -BeNullOrEmpty
    }

    It 'caches a successful empty feed instead of repeatedly requesting it during rotation' {
        $state.Definitions += "function Invoke-RestMethod { [pscustomobject]@{ features = @() } }"
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes')
        Wait-FixtureMap
        $timestamp = $state.Entries.Earthquakes.Cache.LastFetch
        1..10 | ForEach-Object { Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes') }
        $state.Entries.Earthquakes.Request | Should -BeNullOrEmpty
        $state.Entries.Earthquakes.Cache.Status | Should -Be 'Fetched'
        $state.Entries.Earthquakes.Cache.LastFetch | Should -Be $timestamp
    }

    It 'maps ongoing Smithsonian GVP eruptions from the WFS GeoJSON feed' {
        $state.Definitions += @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction, $UserAgent)
    if ($Uri -notlike '*ContinuingEruption=true*' -or $UserAgent -notlike 'PSExchangeClock*') { throw 'Unexpected volcano request' }
    [pscustomobject]@{ features = @(
        [pscustomobject]@{
            geometry = [pscustomobject]@{ coordinates = @(-76.4, 2.32) }
            properties = [pscustomobject]@{ VolcanoName = 'Fixture GVP volcano'; StartDate = '20251123'; ExplosivityIndexMax = 2 }
        },
        [pscustomobject]@{ geometry = [pscustomobject]@{ coordinates = @() }; properties = [pscustomobject]@{ VolcanoName = 'No geometry' } }
    ) }
}
'@
        Request-LiveMapRefresh -State $state -EnabledLayers @('Volcanoes')
        Wait-FixtureMap
        $state.Entries.Volcanoes.Cache.Status | Should -Be 'Fetched'
        @($state.Entries.Volcanoes.Cache.Data).Count | Should -Be 1
        $state.Entries.Volcanoes.Cache.Data[0].Name | Should -Be 'Fixture GVP volcano (erupting since 2025-11-23, VEI 2)'
        $state.Entries.Volcanoes.Cache.Data[0].Lat | Should -Be 2.32
        $state.Entries.Volcanoes.Cache.Data[0].AlertLevel | Should -Be 'Ongoing eruption'
    }

    It 'preserves failed natural sources with their original retrieval time in a partial refresh' {
        [System.IO.File]::WriteAllText((Join-Path $TestDrive 'map-event-feeds.json'), @'
{"MaximumEvents":75,"Feeds":[
{"Name":"Fixture A","Url":"https://fixture.invalid/A","Format":"Json","Enabled":true},
{"Name":"Fixture B","Url":"https://fixture.invalid/B","Format":"Json","Enabled":true}]}
'@)
        $state.Definitions += @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    $id = $Uri.Substring($Uri.Length - 1)
    [pscustomobject]@{ events = @([pscustomobject]@{
        id = $id; title = "Fixture $id"; link = $Uri
        geometry = @([pscustomobject]@{ coordinates = @(10.0,20.0); date = '2026-11-14T00:00:00Z' })
        categories = @([pscustomobject]@{ title = 'Fixture event' })
    }) }
}
'@
        Request-LiveMapRefresh -State $state -EnabledLayers @('NaturalEvents')
        Wait-FixtureMap
        $original = $state.Entries.NaturalEvents.Cache.Data | Where-Object Source -eq 'Fixture A'
        $original | Should -Not -BeNullOrEmpty
        $state.Entries.NaturalEvents.Cache.LastAttempt = [datetime]::MinValue
        $state.Entries.NaturalEvents.Cache.LastFetch = [datetime]::MinValue
        $state.Definitions += @'

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $ErrorAction)
    if ($Uri.EndsWith('/A')) {
        return [pscustomobject]@{ events = @(
            [pscustomobject]@{
                id = 'A'; title = 'Incomplete Fixture A'; link = $Uri
                geometry = @([pscustomobject]@{ coordinates = @(10.0,20.0); date = '2026-11-14T00:00:00Z' })
                categories = @([pscustomobject]@{ title = 'Fixture event' })
            },
            [pscustomobject]@{
                id = 'broken'; title = 'Malformed event'; link = $Uri
                geometry = @([pscustomobject]@{ coordinates = @(10.0,20.0); date = 'invalid fixture date' })
                categories = @([pscustomobject]@{ title = 'Fixture event' })
            }
        ) }
    }
    [pscustomobject]@{ events = @([pscustomobject]@{
        id = 'B'; title = 'Updated Fixture B'; link = $Uri
        geometry = @([pscustomobject]@{ coordinates = @(10.0,20.0); date = '2026-11-14T00:00:00Z' })
        categories = @([pscustomobject]@{ title = 'Fixture event' })
    }) }
}
'@
        Request-LiveMapRefresh -State $state -EnabledLayers @('NaturalEvents')
        Wait-FixtureMap
        $state.Entries.NaturalEvents.Cache.Status | Should -Be 'Partial'
        $cached = $state.Entries.NaturalEvents.Cache.Data | Where-Object Source -eq 'Fixture A'
        @($cached).Count | Should -Be 1
        $cached.Title | Should -Be 'Fixture A'
        $cached.SourceCached | Should -BeTrue
        $cached.RetrievedAtUtc | Should -Be $original.RetrievedAtUtc
        ($state.Entries.NaturalEvents.Cache.Data | Where-Object Source -eq 'Fixture B').Title |
            Should -Be 'Updated Fixture B'
        $state.Entries.NaturalEvents.Cache.Error | Should -Match 'Fixture A'
    }

    It 'keeps dispatcher countdown updates under 250ms while feeds and imagery wait for their sources' {
        $releasePath = Join-Path $TestDrive 'map-release.signal'
        $state.Definitions += @'

function Wait-MapFixture {
    $deadline = [datetime]::UtcNow.AddSeconds(10)
    while (-not [System.IO.File]::Exists('__RELEASE__')) {
        if ([datetime]::UtcNow -ge $deadline) { throw 'Fixture interaction did not arrive' }
        Start-Sleep -Milliseconds 10
    }
    Start-Sleep -Milliseconds 100
}
function Invoke-RestMethod {
    Wait-MapFixture
    [pscustomobject]@{ features = @() }
}
function Invoke-WebRequest {
    param($Uri, $OutFile, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction)
    Wait-MapFixture
    [System.IO.File]::WriteAllBytes($OutFile, [convert]::FromBase64String('__JPEG__'))
}
'@.Replace('__RELEASE__', $releasePath.Replace("'", "''")).Replace('__JPEG__', $fixtureJpeg)
        $elapsed = [System.Diagnostics.Stopwatch]::StartNew()
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes', 'BlueMarble')
        $elapsed.Stop()
        $elapsed.Elapsed.TotalMilliseconds | Should -BeLessThan 250
        $requests = @($state.Entries.Earthquakes.Request, $state.Entries.BlueMarble.Request)
        $interaction = @{ Count = 0; MaxMilliseconds = 0.0; Last = [datetime]::UtcNow }
        $clock = [System.Windows.Controls.TextBox]::new()
        $window = [System.Windows.Window]::new()
        $window.Width = 250; $window.Height = 150; $window.ShowInTaskbar = $false
        $window.Content = $clock
        $timer = [System.Windows.Threading.DispatcherTimer]::new()
        $timer.Interval = [timespan]::FromMilliseconds(20)
        $deadline = [datetime]::UtcNow.AddSeconds(5)
        $action = {
            $now = [datetime]::UtcNow
            if (@($requests | Where-Object { -not $_.AsyncResult.IsCompleted }).Count) {
                $interaction.Count++
                $clock.AppendText('countdown;')
                $interaction.MaxMilliseconds = [math]::Max(
                    $interaction.MaxMilliseconds, ($now - $interaction.Last).TotalMilliseconds)
                [System.IO.File]::WriteAllText($releasePath, 'release')
            }
            $interaction.Last = $now
            if (-not @($requests | Where-Object { -not $_.AsyncResult.IsCompleted }).Count -or $now -ge $deadline) {
                $window.Close()
            }
        }.GetNewClosure()
        try {
            $timer.Add_Tick($action)
            $window.Add_Loaded({ $interaction.Last = [datetime]::UtcNow; $timer.Start() }.GetNewClosure())
            [void]$window.ShowDialog()
        }
        finally {
            $timer.Stop()
            $timer.Remove_Tick($action)
            if ($window.IsVisible) { $window.Close() }
        }
        $interaction.Count | Should -BeGreaterThan 0
        $interaction.MaxMilliseconds | Should -BeLessThan 250
        Wait-FixtureMap
        $state.Entries.Earthquakes.Cache.Status | Should -Be 'Fetched'
        $state.Entries.BlueMarble.Cache.Status | Should -Be 'Fetched'
        [System.IO.File]::Exists((Join-Path $TestDrive 'bluemarble.jpg')) | Should -BeTrue
        @(Get-ChildItem $TestDrive -Filter '*.tmp').Count | Should -Be 0
    }

    It 'rejects a failed image download without leaving a cached image or temporary file' {
        $state.Definitions += @'

function Invoke-WebRequest {
    param($Uri, $OutFile, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction)
    [System.IO.File]::WriteAllText($OutFile, 'Fixture HTTP error page')
}
'@
        Request-LiveMapRefresh -State $state -EnabledLayers @('NightSatellite')
        Wait-FixtureMap
        $state.Entries.NightSatellite.Cache.Status | Should -Be 'Unavailable'
        $state.Entries.NightSatellite.Cache.Error | Should -Match 'JPEG'
        [System.IO.File]::Exists((Join-Path $TestDrive 'worldmap.jpg')) | Should -BeFalse
        @(Get-ChildItem $TestDrive -Filter '*.tmp').Count | Should -Be 0
    }

    It 'rejects a truncated JPEG before publishing it as a cached background' {
        $state.Definitions += @'

function Invoke-WebRequest {
    param($Uri, $OutFile, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction)
    [System.IO.File]::WriteAllBytes($OutFile, [byte[]]@(255,216,255,217))
}
'@
        Request-LiveMapRefresh -State $state -EnabledLayers @('NightSatellite')
        Wait-FixtureMap
        $state.Entries.NightSatellite.Cache.Status | Should -Be 'Unavailable'
        $state.Entries.NightSatellite.Cache.Error | Should -Not -BeNullOrEmpty
        [System.IO.File]::Exists((Join-Path $TestDrive 'worldmap.jpg')) | Should -BeFalse
        @(Get-ChildItem $TestDrive -Filter '*.tmp').Count | Should -Be 0
    }

    It 'renders pending and cached failure status with the original acquisition time' {
        $script:mapRefreshState = $state
        $canvasMap = [System.Windows.Controls.Canvas]::new()
        $entry = $state.Entries.Earthquakes
        $entry.Enabled = $true
        $entry.Cache.LastFetch = [datetime]::UtcNow.AddMinutes(-10)
        $entry.Cache.IsRefreshing = $true
        Draw-MapFeedStatus -Width 500
        $canvasMap.Children[0].Text | Should -Match 'USGS: Refreshing'
        $canvasMap.Children[0].Text | Should -Match 'Last fetch'
        $canvasMap.Children[0].Text | Should -Match 'age 60\d+s'
        $canvasMap.Children.Clear()
        $entry.Cache.IsRefreshing = $false
        $entry.Cache.Status = 'Cached'
        $entry.Cache.Error = 'Fixture source unavailable'
        Draw-MapFeedStatus -Width 500
        $canvasMap.Children[0].Text | Should -Match 'USGS: Cached'
        $canvasMap.Children[0].Text | Should -Match 'Fixture source unavailable'
    }

    It 'renders cached natural markers with an explicitly unknown event time' {
        $canvasMap = [System.Windows.Controls.Canvas]::new()
        function Convert-LatLonToCanvas { @{ X = 50; Y = 50; Visible = $true } }
        $script:naturalEventData = @([pscustomobject]@{
            Title = 'Fixture event'; Source = 'Fixture source'; Category = 'Fixture'
            Severity = 'Unknown'; Lat = 20.0; Lon = 10.0; Updated = $null
            SourceCached = $true; RetrievedAtUtc = [datetime]::UtcNow.AddMinutes(-10)
        })
        Draw-NaturalEvents -Width 500 -Height 300
        $canvasMap.Children.Count | Should -Be 1
        $canvasMap.Children[0].ToolTip | Should -Match 'Event time unknown'
        $canvasMap.Children[0].ToolTip | Should -Match 'Cached; cache age 60\d+s'
        $script:naturalEventData = $null
    }

    It 'disposes pending map workers through the production dashboard cleanup' {
        $state.Definitions += "function Invoke-RestMethod { Start-Sleep -Seconds 3; [pscustomobject]@{ features = @() } }"
        Request-LiveMapRefresh -State $state -EnabledLayers @('Earthquakes')
        $coordinator = $state.Coordinator
        $request = $state.Entries.Earthquakes.Request
        $cleanup = $dashboardAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.TryStatementAst] -and
                    $node.Body.Extent.Text -match '\$window\.ShowDialog\(\)' -and $null -ne $node.Finally
            }, $true)
        $dashboardLifetime = @{ Active = $true }
        $timers = @(
            foreach ($i in 1..6) {
                $fixture = [pscustomobject]@{}
                $fixture | Add-Member -MemberType ScriptMethod -Name Stop -Value {}
                $fixture | Add-Member -MemberType ScriptMethod -Name Remove_Tick -Value { param($action) }
                $fixture
            }
        )
        $timer, $marketDataTimer, $stockQuoteTimer, $marketOverviewTimer, $mapOverlayTimer, $globeSpinTimer = $timers
        $countdownAction = {}; $stockQuoteAction = {}; $newsRefreshAction = {}; $marketRefreshAction = {}; $mapRefreshAction = {}
        $script:stockQuoteCoordinator = $null
        $script:newsRefreshCoordinator = $null
        $script:marketRefreshState = $null
        $script:mapRefreshState = $state
        $script:notifyIcon = $null
        $window = [pscustomobject]@{}
        $window | Add-Member -MemberType ScriptMethod -Name ShowDialog -Value { throw 'Fixture exit' }
        { . ([scriptblock]::Create($cleanup.Extent.Text)) } | Should -Throw
        $dashboardLifetime.Active | Should -BeFalse
        $coordinator.IsDisposed | Should -BeTrue
        $request.IsDisposed | Should -BeTrue
        $script:mapRefreshState = $null
    }
}
