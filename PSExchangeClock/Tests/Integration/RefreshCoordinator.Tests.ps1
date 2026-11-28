BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Application\RefreshCoordinator.ps1')
}

Describe 'Refresh coordinator' {
    It 'deduplicates equivalent in-flight work and executes workers outside the caller thread' {
        $coordinator = New-RefreshCoordinator -MaxConcurrency 2
        $callerThread = [System.Threading.Thread]::CurrentThread.ManagedThreadId
        try {
            $worker = {
                param($value, $callerThreadId)
                Start-Sleep -Milliseconds 200
                [pscustomobject]@{
                    value = $value
                    workerThreadId = [System.Threading.Thread]::CurrentThread.ManagedThreadId
                    callerThreadId = $callerThreadId
                }
            }
            $request = Start-RefreshRequest -Coordinator $coordinator -Key 'fx|eur-usd' `
                -SourceId 'fixture-fx' -WorkerScript $worker -ArgumentList @('ok', $callerThread)
            $duplicate = Start-RefreshRequest -Coordinator $coordinator -Key 'fx|eur-usd' `
                -SourceId 'fixture-fx' -WorkerScript $worker -ArgumentList @('ignored', $callerThread)

            [object]::ReferenceEquals($duplicate, $request) | Should -BeTrue
            $result = Receive-RefreshRequest -Request $request -TimeoutSeconds 3
            $result.status | Should -Be 'completed'
            $result.result.value | Should -Be 'ok'
            $result.result.workerThreadId | Should -Not -Be $callerThread
        }
        finally {
            Close-RefreshCoordinator -Coordinator $coordinator
        }
    }

    It 'reports per-source throttling and timeouts explicitly' {
        $coordinator = New-RefreshCoordinator -MaxConcurrency 2 -MinimumSourceIntervalMilliseconds 1000
        try {
            $request = Start-RefreshRequest -Coordinator $coordinator -Key 'one' -SourceId 'fixture-fx' `
                -WorkerScript { 'done' }
            (Receive-RefreshRequest -Request $request -TimeoutSeconds 3).status | Should -Be 'completed'

            {
                Start-RefreshRequest -Coordinator $coordinator -Key 'two' -SourceId 'fixture-fx' `
                    -WorkerScript { 'done' }
            } | Should -Throw '*throttled*'

            $timeoutRequest = Start-RefreshRequest -Coordinator $coordinator -Key 'slow' `
                -SourceId 'fixture-other' -WorkerScript { Start-Sleep -Seconds 3; 'late' }
            $timeout = Receive-RefreshRequest -Request $timeoutRequest -TimeoutSeconds 1
            $timeout.status | Should -Be 'timeout'
        }
        finally {
            Close-RefreshCoordinator -Coordinator $coordinator
        }
    }

    It 'cancels obsolete work and rejects non-data input' {
        $coordinator = New-RefreshCoordinator -MaxConcurrency 1
        try {
            $request = Start-RefreshRequest -Coordinator $coordinator -Key 'cancel' -SourceId 'fixture-fx' `
                -WorkerScript { Start-Sleep -Seconds 3; 'late' }
            Stop-RefreshRequest -Request $request
            (Receive-RefreshRequest -Request $request -TimeoutSeconds 1).status | Should -Be 'cancelled'

            $controlLike = [pscustomobject]@{ Dispatcher = [object]::new() }
            {
                Start-RefreshRequest -Coordinator $coordinator -Key 'invalid' -SourceId 'fixture-fx' `
                    -WorkerScript { param($item) $item } -ArgumentList @($controlLike)
            } | Should -Throw '*plain data*'
        }
        finally {
            Close-RefreshCoordinator -Coordinator $coordinator
        }
    }

    It 'disposes every invocation and the pool even when completed workers failed' {
        $coordinator = New-RefreshCoordinator -MaxConcurrency 2
        $requests = @(
            foreach ($index in 0..1) {
                Start-RefreshRequest -Coordinator $coordinator -Key "failure-$index" -SourceId "fixture-$index" `
                    -WorkerScript { Write-Error 'Fixture coordinator failure' -ErrorAction Continue }
            }
        )
        try {
            foreach ($request in $requests) {
                $request.AsyncResult.AsyncWaitHandle.WaitOne([timespan]::FromSeconds(5)) | Should -BeTrue
            }
            { Close-RefreshCoordinator -Coordinator $coordinator } | Should -Throw '*Refresh worker reported an error*'
            $coordinator.IsDisposed | Should -BeTrue
            foreach ($request in $requests) { $request.IsDisposed | Should -BeTrue }
            $coordinator.InFlight.Count | Should -Be 0
        }
        finally {
            if (-not $coordinator.IsDisposed) {
                foreach ($request in $requests) {
                    if (-not $request.IsDisposed) { $request.PowerShell.Dispose() }
                }
                $coordinator.RunspacePool.Dispose()
            }
        }
    }
}
