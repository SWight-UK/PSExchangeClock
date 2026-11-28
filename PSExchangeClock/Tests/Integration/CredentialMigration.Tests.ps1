BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\Private\Application\CredentialStore.ps1')
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\CredentialSettings.ps1')
}

Describe 'Legacy API-key migration' {
    It 'removes plaintext preferences only after secure-store read-back matches' {
        $preferences = [pscustomobject]@{
            TwelveDataApiKey = 'legacy-twelve-data-fixture'
            OtherSetting = 'preserved'
        }
        $store = New-CredentialStore -Backend CliXml `
            -CliXmlPath (Join-Path $TestDrive 'migration.clixml')

        $result = Move-LegacyApiKeysToCredentialStore -Preferences $preferences `
            -CredentialStore $store -Mappings @{ TwelveDataApiKey = 'TwelveData' }

        $result.Migrated | Should -Contain 'TwelveDataApiKey'
        $preferences.PSObject.Properties['TwelveDataApiKey'] | Should -BeNullOrEmpty
        $preferences.OtherSetting | Should -Be 'preserved'
        $stored = Get-CredentialSecret -Store $store -CredentialName 'TwelveData'
        [System.Net.NetworkCredential]::new('', $stored).Password |
            Should -Be 'legacy-twelve-data-fixture'
    }

    It 'preserves all legacy values if the selected backend cannot verify migration' {
        $preferences = [ordered]@{
            TwelveDataApiKey = 'recoverable-fixture'
            AlphaVantageApiKey = 'also-recoverable-fixture'
        }
        $store = New-CredentialStore -Backend SecretManagement `
            -VaultName "PSExchangeClock-Missing-$([guid]::NewGuid().ToString('N'))"

        {
            Move-LegacyApiKeysToCredentialStore -Preferences $preferences `
                -CredentialStore $store `
                -Mappings @{ TwelveDataApiKey = 'TwelveData'; AlphaVantageApiKey = 'AlphaVantage' }
        } | Should -Throw

        $preferences.TwelveDataApiKey | Should -Be 'recoverable-fixture'
        $preferences.AlphaVantageApiKey | Should -Be 'also-recoverable-fixture'
        $pending = Get-PendingLegacyApiKeyPreferences -Preferences $preferences
        $pending.TwelveDataApiKey | Should -Be 'recoverable-fixture'
        $pending.AlphaVantageApiKey | Should -Be 'also-recoverable-fixture'
    }

    It 'does not overwrite a different existing secure credential or scrub its legacy value' {
        $preferences = [ordered]@{ TwelveDataApiKey = 'legacy-value' }
        $store = New-CredentialStore -Backend CliXml `
            -CliXmlPath (Join-Path $TestDrive 'conflict.clixml')
        $existing = ConvertTo-SecureString 'different-existing-value' -AsPlainText -Force
        Set-CredentialSecret -Store $store -CredentialName 'TwelveData' -Secret $existing |
            Should -BeTrue

        {
            Move-LegacyApiKeysToCredentialStore -Preferences $preferences `
                -CredentialStore $store -Mappings @{ TwelveDataApiKey = 'TwelveData' }
        } | Should -Throw '*does not match*'

        $preferences.TwelveDataApiKey | Should -Be 'legacy-value'
    }

    It 'retains legacy preferences when secure-store read-back differs' {
        $preferences = [ordered]@{ TwelveDataApiKey = 'legacy-value' }
        $store = [pscustomobject]@{
            Backend = 'CredentialManager'
            VaultName = $null
            CliXmlPath = $null
            SyncRoot = [object]::new()
        }
        $script:readCount = 0
        Mock Get-CredentialSecret {
            $script:readCount++
            if ($script:readCount -eq 1) {
                return $null
            }
            ConvertTo-SecureString 'different-read-back' -AsPlainText -Force
        }
        Mock Set-CredentialSecret { $true }

        {
            Move-LegacyApiKeysToCredentialStore -Preferences $preferences `
                -CredentialStore $store -Mappings @{ TwelveDataApiKey = 'TwelveData' }
        } | Should -Throw '*read-back verification failed*'

        $preferences.TwelveDataApiKey | Should -Be 'legacy-value'
    }
}
