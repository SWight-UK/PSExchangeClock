BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Application\CredentialStore.ps1')
    Import-Module Microsoft.PowerShell.SecretManagement -ErrorAction Stop
}

Describe 'CredentialStore backends' {
    It 'round-trips a unique Windows Credential Manager entry using the legacy target format' {
        $credentialName = "Test_$([guid]::NewGuid().ToString('N'))"
        $store = New-CredentialStore -Backend CredentialManager
        $secret = ConvertTo-SecureString 'credential-manager-fixture' -AsPlainText -Force
        try {
            Get-CredentialTargetName -CredentialName $credentialName |
                Should -Be "CountdownDashboard_$credentialName"
            Set-CredentialSecret -Store $store -CredentialName $credentialName -Secret $secret |
                Should -BeTrue

            $loaded = Get-CredentialSecret -Store $store -CredentialName $credentialName
            [System.Net.NetworkCredential]::new('', $loaded).Password |
                Should -Be 'credential-manager-fixture'
        }
        finally {
            Remove-CredentialSecret -Store $store -CredentialName $credentialName
        }
    }

    It 'round-trips the CLIXML SecureString map and reports corrupt storage' {
        $path = Join-Path $TestDrive 'api-keys.clixml'
        $store = New-CredentialStore -Backend CliXml -CliXmlPath $path
        $secret = ConvertTo-SecureString 'clixml-fixture' -AsPlainText -Force
        Set-CredentialSecret -Store $store -CredentialName 'Fixture' -Secret $secret |
            Should -BeTrue
        $loaded = Get-CredentialSecret -Store $store -CredentialName 'Fixture'

        [System.Net.NetworkCredential]::new('', $loaded).Password | Should -Be 'clixml-fixture'
        (Import-Clixml -LiteralPath $path)['CountdownDashboard_Fixture'] |
            Should -BeOfType ([System.Security.SecureString])

        Set-Content -LiteralPath $path -Value 'corrupt fixture' -NoNewline
        { Get-CredentialSecret -Store $store -CredentialName 'Fixture' } | Should -Throw
    }

    It 'uses the explicitly selected SecretManagement vault without switching backends' {
        $store = New-CredentialStore -Backend SecretManagement -VaultName 'PSExchangeClock-Throwaway-Test'
        $secret = ConvertTo-SecureString 'vault-fixture' -AsPlainText -Force

        Mock Set-Secret {}
        Mock Get-SecretInfo {
            [pscustomobject]@{ Name = $Name; VaultName = $Vault }
        }
        Mock Get-Secret { $secret }
        Mock Remove-Secret {}

        Set-CredentialSecret -Store $store -CredentialName 'Fixture' -Secret $secret |
            Should -BeTrue
        $loaded = Get-CredentialSecret -Store $store -CredentialName 'Fixture'
        [System.Net.NetworkCredential]::new('', $loaded).Password | Should -Be 'vault-fixture'
        Remove-CredentialSecret -Store $store -CredentialName 'Fixture'

        Should -Invoke Set-Secret -Times 1 -ParameterFilter {
            $Name -eq 'CountdownDashboard_Fixture' -and $Vault -eq 'PSExchangeClock-Throwaway-Test'
        }
        Should -Invoke Get-Secret -Times 1 -ParameterFilter {
            $Name -eq 'CountdownDashboard_Fixture' -and $Vault -eq 'PSExchangeClock-Throwaway-Test'
        }
        Should -Invoke Remove-Secret -Times 1 -ParameterFilter {
            $Name -eq 'CountdownDashboard_Fixture' -and $Vault -eq 'PSExchangeClock-Throwaway-Test'
        }
    }

    It 'surfaces an unavailable selected vault instead of falling back' {
        $missingVault = "PSExchangeClock-Missing-$([guid]::NewGuid().ToString('N'))"
        $store = New-CredentialStore -Backend SecretManagement -VaultName $missingVault

        {
            Get-CredentialSecret -Store $store -CredentialName 'Fixture'
        } | Should -Throw
    }
}
