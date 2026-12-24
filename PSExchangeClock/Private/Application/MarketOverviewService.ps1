function Get-CalendarCoverageStatus {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$CalendarMetadata
    )

    if ($CalendarMetadata -is [System.Collections.IDictionary]) {
        $coverageStatus = $CalendarMetadata['coverageStatus']
    }
    elseif ($null -ne $CalendarMetadata) {
        $coverageStatus = $CalendarMetadata.coverageStatus
    }
    if ($coverageStatus -eq 'verified') { 'verified' } else { 'unverified' }
}

function Get-MarketOverviewScheduleSnapshot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ExchangeDataPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$HolidayDataPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SourceRegisterPath,

        [Parameter(Mandatory)]
        [datetimeoffset]$AtUtc
    )

    $register = Import-SourceRightsRegister -Path $SourceRegisterPath
    $sourceId = 'exchange-data-catalog'
    $decision = Get-SourcePolicyDecision -Sources $register.sources -SourceId $sourceId -Use display
    if (-not $decision.allowed) {
        return [pscustomobject][ordered]@{
            displayAllowed = $false
            sourceId = $sourceId
            attribution = $decision.attribution
            statusMessage = "Exchange schedule hidden: source '$sourceId' is not approved for display ($($decision.reason))."
            sessions = @()
        }
    }

    $holidayCatalog = Get-Content -LiteralPath $HolidayDataPath -Raw -ErrorAction Stop |
        ConvertFrom-Json -AsHashtable -ErrorAction Stop
    $holidayCoverageStatus = Get-CalendarCoverageStatus -CalendarMetadata $holidayCatalog['_metadata']
    $earlyCloseDataPath = Join-Path (Split-Path $HolidayDataPath -Parent) 'early-closes.json'
    $earlyCloseCatalog = Get-Content -LiteralPath $earlyCloseDataPath -Raw -ErrorAction Stop |
        ConvertFrom-Json -AsHashtable -ErrorAction Stop
    $earlyCloseCoverageStatus = Get-CalendarCoverageStatus -CalendarMetadata $earlyCloseCatalog['_metadata']

    $sessions = @(Get-ExchangeSessionCatalog -ExchangeDataPath $ExchangeDataPath `
            -HolidayDataPath $HolidayDataPath -AtUtc $AtUtc `
            -HolidayCoverageStatus $holidayCoverageStatus `
            -EarlyCloseCoverageStatus $earlyCloseCoverageStatus)
    foreach ($session in $sessions) {
        $session | Add-Member -NotePropertyName sourceAttribution -NotePropertyValue $decision.attribution
    }

    [pscustomobject][ordered]@{
        displayAllowed = $true
        sourceId = $sourceId
        attribution = $decision.attribution
        statusMessage = "Exchange schedule loaded. Source: $($decision.attribution). Holiday coverage: $holidayCoverageStatus. Early-close coverage: $earlyCloseCoverageStatus."
        sessions = @($sessions)
    }
}
