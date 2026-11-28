function New-DataSource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SourceId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$CapabilityClass,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Attribution,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$QuotaPolicy,

        [Parameter(Mandatory)]
        [ValidateSet('unreviewed', 'reviewed', 'restricted')]
        [string]$TermsReviewStatus,

        [Parameter()]
        [DateTimeOffset]$TermsReviewedAtUtc,

        [Parameter()]
        [hashtable]$ApprovedUses = @{},

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$CredentialReference
    )

    $useNames = @('Display', 'Cache', 'Retention', 'CommercialUse', 'Redistribution')
    $unknownUses = @($ApprovedUses.Keys | Where-Object { $_ -notin $useNames })
    if ($unknownUses.Count -gt 0) {
        throw "Unsupported source-rights fields: $($unknownUses -join ', ')."
    }

    $normalizedUses = [ordered]@{}
    foreach ($useName in $useNames) {
        $approved = $false
        if ($ApprovedUses.ContainsKey($useName)) {
            if ($ApprovedUses[$useName] -isnot [bool]) {
                throw "Source-rights field '$useName' must be a Boolean."
            }

            $approved = $ApprovedUses[$useName]
        }

        $normalizedUses[$useName] = $approved
    }

    if ($TermsReviewStatus -eq 'reviewed' -and $null -eq $TermsReviewedAtUtc) {
        throw 'A reviewed source must include the terms-review timestamp.'
    }

    if ($TermsReviewStatus -ne 'reviewed' -and
        ($normalizedUses.Values -contains $true)) {
        throw 'Source uses cannot be approved unless its terms have been reviewed.'
    }

    [pscustomobject][ordered]@{
        sourceId            = $SourceId
        name                = $Name
        capabilityClass     = $CapabilityClass
        attribution         = $Attribution
        quotaPolicy         = $QuotaPolicy
        termsReviewStatus   = $TermsReviewStatus
        termsReviewedAtUtc  = if ($null -eq $TermsReviewedAtUtc) { $null } else { $TermsReviewedAtUtc.ToUniversalTime() }
        approvedUses        = [pscustomobject]$normalizedUses
        credentialReference = $CredentialReference
    }
}

function New-SourceStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SourceId
    )

    [pscustomobject][ordered]@{
        sourceId        = $SourceId
        status          = 'unavailable'
        lastAttemptUtc  = $null
        lastSuccessUtc  = $null
        errorCategory   = $null
        retryAtUtc      = $null
        affectedItems   = @()
    }
}

function Set-SourceStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Current,

        [Parameter(Mandatory)]
        [ValidateSet('live', 'delayed', 'cached', 'partial', 'unavailable')]
        [string]$Status,

        [Parameter(Mandatory)]
        [DateTimeOffset]$AttemptedAtUtc,

        [Parameter()]
        [switch]$RefreshSucceeded,

        [Parameter()]
        [switch]$HasEligibleCache,

        [Parameter()]
        [string]$ErrorMessage,

        [Parameter()]
        [DateTimeOffset]$RetryAtUtc,

        [Parameter()]
        [string[]]$AffectedItems = @()
    )

    $successfulStatus = $Status -in @('live', 'delayed', 'partial')
    if ($successfulStatus -ne $RefreshSucceeded.IsPresent) {
        throw "Status '$Status' does not match the refresh outcome."
    }

    if ($Status -eq 'cached' -and -not $HasEligibleCache.IsPresent) {
        throw "Status 'cached' requires eligible last-known data."
    }

    if ($Status -ne 'cached' -and $HasEligibleCache.IsPresent) {
        throw "Eligible cached data is only valid with status 'cached'."
    }

    if ($Status -eq 'cached' -and $null -eq $Current.lastSuccessUtc) {
        throw "Status 'cached' requires a previously successful refresh."
    }

    $lastSuccessUtc = $Current.lastSuccessUtc
    if ($RefreshSucceeded.IsPresent) {
        $lastSuccessUtc = $AttemptedAtUtc.ToUniversalTime()
    }

    $errorCategory = $null
    if (-not [string]::IsNullOrWhiteSpace($ErrorMessage)) {
        if ($ErrorMessage -match '(?i)\b(429|rate.?limit|quota)\b') {
            $errorCategory = 'rate-limit'
        }
        elseif ($ErrorMessage -match '(?i)\b(timeout|timed out)\b') {
            $errorCategory = 'timeout'
        }
        elseif ($ErrorMessage -match '(?i)\b(401|403|auth|credential|api.?key|token)\b') {
            $errorCategory = 'authentication'
        }
        elseif ($ErrorMessage -match '(?i)\b(unsupported|not supported)\b') {
            $errorCategory = 'unsupported'
        }
        elseif ($ErrorMessage -match '(?i)\b(invalid|schema|parse|payload)\b') {
            $errorCategory = 'invalid-payload'
        }
        elseif ($ErrorMessage -match '(?i)\b(network|connect|dns|socket)\b') {
            $errorCategory = 'network'
        }
        else {
            $errorCategory = 'unknown'
        }
    }

    [pscustomobject][ordered]@{
        sourceId        = $Current.sourceId
        status          = $Status
        lastAttemptUtc  = $AttemptedAtUtc.ToUniversalTime()
        lastSuccessUtc  = $lastSuccessUtc
        errorCategory   = $errorCategory
        retryAtUtc      = if ($null -eq $RetryAtUtc) { $null } else { $RetryAtUtc.ToUniversalTime() }
        affectedItems   = @($AffectedItems)
    }
}
