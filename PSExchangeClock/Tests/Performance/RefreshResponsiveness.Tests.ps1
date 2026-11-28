BeforeAll {
    . (Join-Path $PSScriptRoot 'RefreshProfileFixture.ps1')
}

Describe 'Fifteen-minute refresh responsiveness profile' {
    It 'meets SC-001 with real queued interactions, rendered overlays and concurrent normalized refreshes' {
        $result = Invoke-RefreshResponsivenessFixture -DurationSeconds 900 -RefreshIntervalSeconds 30 -WorkDirectory $TestDrive
        $sorted = @($result.latencySamples | Sort-Object)
        if (-not $sorted.Count) { throw 'The profile did not measure any rendered interactions.' }
        $p95 = $sorted[[math]::Ceiling($sorted.Count * 0.95) - 1]
        $maximum = $sorted[-1]
        $summary = [ordered]@{
            recordedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
            powerShellVersion = $result.powerShellVersion
            wpfVersion = $result.wpfVersion
            elapsedMilliseconds = $result.elapsedMilliseconds
            refreshCycles = $result.refreshCycles
            completedRequests = $result.completedRequests
            normalizedRecords = $result.normalizedRecords
            concurrentWorkers = $result.concurrentWorkers
            earthquakeMarkers = $result.earthquakeMarkers
            naturalEventMarkers = $result.naturalEventMarkers
            overlayRedraws = $result.overlayRedraws
            renderedFrames = $result.renderedFrames
            interactions = $result.interactions
            p95Milliseconds = $p95
            maximumMilliseconds = $maximum
            maximumHeartbeatGapMilliseconds = $result.maximumHeartbeatGapMilliseconds
        }
        Write-Host ("SC-001 evidence: " + ($summary | ConvertTo-Json -Compress))
        $result.elapsedMilliseconds | Should -BeGreaterOrEqual 900000
        $result.refreshCycles | Should -Be 30
        $result.completedRequests | Should -Be 150
        $result.normalizedRecords | Should -Be 15000
        $result.concurrentWorkers | Should -Be 5
        $result.earthquakeMarkers | Should -Be 100
        $result.naturalEventMarkers | Should -Be 100
        $result.overlayRedraws | Should -BeGreaterThan 1
        $result.renderedFrames | Should -BeGreaterThan 0
        $result.interactions | Should -BeGreaterOrEqual 3000
        foreach ($cycle in 0..29) {
            [math]::Abs($result.cycleStartMilliseconds[$cycle] - $cycle * 30000) |
                Should -BeLessThan 1000 -Because 'refreshes must follow real thirty-second cadence'
        }
        $p95 | Should -BeLessThan 250
        $maximum | Should -BeLessThan 1000
        $result.maximumHeartbeatGapMilliseconds | Should -BeLessThan 1000
        $result.windowClosed | Should -BeTrue
        $result.coordinatorDisposed | Should -BeTrue
    }
}
