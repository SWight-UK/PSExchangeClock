function Get-HolidayCoverageStatus {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$HolidayMetadata,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Sources
    )

    if ($HolidayMetadata -is [System.Collections.IDictionary]) {
        $coverageStatus = $HolidayMetadata['coverageStatus']
        $holidaySourceId = $HolidayMetadata['sourceId']
    }
    elseif ($null -ne $HolidayMetadata) {
        $coverageStatus = $HolidayMetadata.coverageStatus
        $holidaySourceId = $HolidayMetadata.sourceId
    }
    if ($coverageStatus -ne 'verified' -or [string]::IsNullOrWhiteSpace([string]$holidaySourceId)) {
        return 'unverified'
    }

    $displayDecision = Get-SourcePolicyDecision -Sources $Sources -SourceId ([string]$holidaySourceId) -Use display
    $redistributionDecision = Get-SourcePolicyDecision -Sources $Sources `
        -SourceId ([string]$holidaySourceId) -Use redistribution
    if ($displayDecision.allowed -and $redistributionDecision.allowed) { 'verified' } else { 'unverified' }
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
    $holidayCoverageStatus = Get-HolidayCoverageStatus -HolidayMetadata $holidayCatalog['_metadata'] `
        -Sources $register.sources

    $sessions = @(Get-ExchangeSessionCatalog -ExchangeDataPath $ExchangeDataPath `
            -HolidayDataPath $HolidayDataPath -AtUtc $AtUtc `
            -HolidayCoverageStatus $holidayCoverageStatus)
    foreach ($session in $sessions) {
        $session | Add-Member -NotePropertyName sourceAttribution -NotePropertyValue $decision.attribution
    }

    [pscustomobject][ordered]@{
        displayAllowed = $true
        sourceId = $sourceId
        attribution = $decision.attribution
        statusMessage = "Exchange schedule loaded. Source: $($decision.attribution). Holiday coverage: $holidayCoverageStatus."
        sessions = @($sessions)
    }
}
