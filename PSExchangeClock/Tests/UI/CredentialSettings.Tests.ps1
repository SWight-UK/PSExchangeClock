BeforeAll {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $PSScriptRoot '..\..\Private\Presentation\CredentialSettings.ps1')
}

Describe 'Credential settings controls' {
    It 'clears password input and exposes only configured status' {
        $passwordBox = [System.Windows.Controls.PasswordBox]::new()
        $statusText = [System.Windows.Controls.TextBlock]::new()
        $passwordBox.Password = 'private-fixture-key'

        Set-CredentialControlState -PasswordBox $passwordBox -StatusText $statusText -IsConfigured

        $passwordBox.Password | Should -Be ''
        $statusText.Text | Should -Match 'configured'
        $statusText.Text | Should -Not -Match 'private-fixture-key'
    }

    It 'declares API key inputs as masked PasswordBox controls' {
        $settingsPath = Join-Path $PSScriptRoot '..\..\Views\Settings.xaml'
        $settings = Get-Content -LiteralPath $settingsPath -Raw
        [xml]$settingsXml = $settings
        $settingsReader = [System.Xml.XmlNodeReader]::new($settingsXml)
        $settingsView = [System.Windows.Markup.XamlReader]::Load($settingsReader)

        $settings | Should -Match '<PasswordBox[^>]*x:Name="txtFredKey"'
        $settings | Should -Match '<PasswordBox[^>]*x:Name="txtAlphaVantageKey"'
        $settings | Should -Match '<PasswordBox[^>]*x:Name="txtCoinMarketCapKey"'
        $settings | Should -Not -Match '<TextBox[^>]*x:Name="txtFredKey"'
        $settings | Should -Not -Match '<TextBox[^>]*x:Name="txtAlphaVantageKey"'
        $settings | Should -Not -Match '<TextBox[^>]*x:Name="txtCoinMarketCapKey"'
        $settingsView.FindName('txtFredKey') | Should -BeOfType ([System.Windows.Controls.PasswordBox])
        $settingsView.FindName('txtAlphaVantageKey') | Should -BeOfType ([System.Windows.Controls.PasswordBox])
        $settingsView.FindName('txtCoinMarketCapKey') | Should -BeOfType ([System.Windows.Controls.PasswordBox])
    }

    It 'opens provider sign-up links next to each API key field through the dashboard link handler' {
        . (Join-Path $PSScriptRoot '..\..\Private\Presentation\DashboardAccessibility.ps1')
        [xml]$settingsXml = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\..\Views\Settings.xaml') -Raw
        $settingsView = [System.Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($settingsXml))
        $status = [System.Windows.Controls.TextBlock]::new()
        Mock Start-Process {}

        Register-CredentialProviderLinks -View $settingsView -StatusText $status

        foreach ($link in @(
                @{ Name = 'lnkFredKey'; Uri = 'https://fred.stlouisfed.org/docs/api/api_key.html' }
                @{ Name = 'lnkAlphaVantageKey'; Uri = 'https://www.alphavantage.co/support/#api-key' }
                @{ Name = 'lnkCoinMarketCapKey'; Uri = 'https://coinmarketcap.com/api/' }
            )) {
            $hyperlink = $settingsView.FindName($link.Name)
            $hyperlink | Should -BeOfType ([System.Windows.Documents.Hyperlink])
            $hyperlink.NavigateUri.AbsoluteUri | Should -Be $link.Uri
            $eventArgs = [System.Windows.Navigation.RequestNavigateEventArgs]::new($hyperlink.NavigateUri, $null)
            $eventArgs.RoutedEvent = [System.Windows.Documents.Hyperlink]::RequestNavigateEvent
            $hyperlink.RaiseEvent($eventArgs)
            $eventArgs.Handled | Should -BeTrue
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq $link.Uri }
        }
    }
}
