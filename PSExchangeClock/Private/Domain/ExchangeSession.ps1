function New-Exchange {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ExchangeId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Region,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$TimeZoneId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SourceId,

        [Parameter(Mandatory)]
        [ValidatePattern('^(?:[01]\d|2[0-3]):[0-5]\d$')]
        [string]$OpenTimeLocal,

        [Parameter(Mandatory)]
        [ValidatePattern('^(?:[01]\d|2[0-3]):[0-5]\d$')]
        [string]$CloseTimeLocal,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$BreakStartLocal,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$BreakEndLocal,

        [Parameter()]
        [string[]]$SupportedInstrumentIds = @()
    )

    if (($null -eq $BreakStartLocal) -ne ($null -eq $BreakEndLocal)) {
        throw 'A session break requires both a start and end time.'
    }

    foreach ($breakTime in @($BreakStartLocal, $BreakEndLocal) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) {
        if ($breakTime -notmatch '^(?:[01]\d|2[0-3]):[0-5]\d$') {
            throw "Exchange break time '$breakTime' must use the 24-hour HH:mm format."
        }
    }

    if ($OpenTimeLocal -eq $CloseTimeLocal) {
        throw 'Exchange open and close times must not be identical.'
    }

    $timeZone = [System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
    [pscustomobject][ordered]@{
        exchangeId = $ExchangeId
        name = $Name
        region = $Region
        timeZoneId = $timeZone.Id
        sourceId = $SourceId
        openTimeLocal = $OpenTimeLocal
        closeTimeLocal = $CloseTimeLocal
        breakStartLocal = if ([string]::IsNullOrWhiteSpace($BreakStartLocal)) { $null } else { $BreakStartLocal }
        breakEndLocal = if ([string]::IsNullOrWhiteSpace($BreakEndLocal)) { $null } else { $BreakEndLocal }
        supportedInstrumentIds = @($SupportedInstrumentIds | Select-Object -Unique)
    }
}

function New-ExchangeSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Exchange,

        [Parameter(Mandatory)]
        [datetimeoffset]$AtUtc,

        [Parameter()]
        [string[]]$HolidayDates = @(),

        [Parameter()]
        [System.Collections.IDictionary]$EarlyCloseOverrides = @{},

        [Parameter()]
        [ValidateSet('verified', 'unverified')]
        [string]$HolidayCoverageStatus = 'verified',

        [Parameter()]
        [ValidateSet('verified', 'unverified')]
        [string]$EarlyCloseCoverageStatus = 'verified'
    )

    Get-ExchangeSessionState -Exchange $Exchange -AtUtc $AtUtc `
        -HolidayDates $HolidayDates -EarlyCloseOverrides $EarlyCloseOverrides `
        -HolidayCoverageStatus $HolidayCoverageStatus -EarlyCloseCoverageStatus $EarlyCloseCoverageStatus
}
