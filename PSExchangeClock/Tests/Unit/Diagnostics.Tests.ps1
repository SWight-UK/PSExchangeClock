BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Application\Diagnostics.ps1')
}

Describe 'Sanitized diagnostics' {
    It 'redacts credential values and secret-bearing query strings' {
        $credential = 'diagnostic-credential-fixture'
        $record = New-DiagnosticRecord -Severity Warning -Category Provider `
            -Message "Request https://provider.example/quote?symbol=ABC&apikey=$credential failed." `
            -Context @{ Source = 'fixture'; Status = 'unavailable' } `
            -SensitiveValues @($credential)

        $record.Message | Should -Not -Match ([regex]::Escape($credential))
        $record.Message | Should -Match 'apikey=\[REDACTED\]'
        $record.Context.Source | Should -Be 'fixture'
    }

    It 'redacts credentials named in ordinary error text' {
        $record = New-DiagnosticRecord -Severity Error -Category Provider `
            -Message 'Request failed: api key=fixture-api-key; token: fixture-token.'

        $record.Message | Should -Not -Match 'fixture-api-key'
        $record.Message | Should -Not -Match 'fixture-token'
        $record.Message | Should -Match 'api key=\[REDACTED\]'
        $record.Message | Should -Match 'token=\[REDACTED\]'
    }

    It 'rejects secret and transaction fields before writing a record' {
        $path = Join-Path $TestDrive 'diagnostics.jsonl'

        {
            Write-DiagnosticRecord -Path $path -Severity Information -Category Provider `
                -Message 'Refresh completed.' -Context @{ ApiKey = 'do-not-write' }
        } | Should -Throw '*forbidden field*'

        {
            Write-DiagnosticRecord -Path $path -Severity Information -Category Portfolio `
                -Message 'Refresh completed.' -Context @{ PortfolioValue = 12000 }
        } | Should -Throw '*forbidden field*'

        Test-Path -LiteralPath $path | Should -BeFalse
    }

    It 'writes structured records without credential or portfolio values in free-text messages' {
        $path = Join-Path $TestDrive 'diagnostics.jsonl'
        $credential = 'fixture-query-secret'

        $record = Write-DiagnosticRecord -Path $path -Severity Error -Category Provider `
            -Message "Provider request failed: https://provider.example/?api_key=$credential; portfolio value=`$42,000" `
            -Context @{ Source = 'fixture' } -SensitiveValues @($credential)

        $written = Get-Content -LiteralPath $path -Raw
        $written | Should -Not -Match ([regex]::Escape($credential))
        $written | Should -Not -Match ([regex]::Escape('$42,000'))
        $record.Message | Should -Match 'api_key=\[REDACTED\]'
        $record.Message | Should -Match 'portfolio value=\[REDACTED\]'
        ($written | ConvertFrom-Json).Category | Should -Be 'Provider'
    }
}
