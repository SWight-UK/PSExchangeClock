function Set-MarketOverviewData {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Windows.Controls.UserControl]$View,

        [Parameter()]
        [AllowEmptyCollection()]
        [object[]]$Sessions = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [object[]]$Activities = @(),

        [Parameter()]
        [string]$ActivityAvailabilityMessage = 'Activity data is unavailable.',

        [Parameter()]
        [string]$FailureMessage
    )

    foreach ($controlName in @(
            'cmbMarketOverviewRegion',
            'gridMarketOverview',
            'txtMarketOverviewStatus',
            'txtMarketOverviewDetails'
        )) {
        if ($null -eq $View.FindName($controlName)) {
            throw "Market overview view is missing required control '$controlName'."
        }
    }

    $regionFilter = $View.FindName('cmbMarketOverviewRegion')
    $grid = $View.FindName('gridMarketOverview')
    $status = $View.FindName('txtMarketOverviewStatus')
    $details = $View.FindName('txtMarketOverviewDetails')
    $selectedExchangeId = if ($null -ne $grid.SelectedItem) {
        [string]$grid.SelectedItem.exchangeId
    }
    else {
        $null
    }
    $selectedColumn = $grid.CurrentCell.Column
    $hadKeyboardFocus = $grid.IsKeyboardFocusWithin
    $regions = @('All regions') + @($Sessions | ForEach-Object { [string]$_.region } | Sort-Object -Unique)
    $selectedRegion = [string]$regionFilter.SelectedItem
    $regionsChanged = $regionFilter.Items.Count -ne $regions.Count
    if (-not $regionsChanged) {
        for ($index = 0; $index -lt $regions.Count; $index++) {
            if ([string]$regionFilter.Items[$index] -ne $regions[$index]) {
                $regionsChanged = $true
                break
            }
        }
    }
    if ($regionsChanged) {
        $regionFilter.Items.Clear()
        foreach ($region in $regions) {
            $regionFilter.Items.Add($region) | Out-Null
        }
    }
    $regionFilter.SelectedItem = if ($selectedRegion -in $regions) { $selectedRegion } else { 'All regions' }

    if ($regionFilter.Tag -ne 'MarketOverviewHandlersAttached') {
        $regionFilterHandler = {
                $currentRows = @($grid.Tag.Rows)
                $selectedExchangeId = if ($null -ne $grid.SelectedItem) {
                    [string]$grid.SelectedItem.exchangeId
                }
                else {
                    $null
                }
                $selected = [string]$regionFilter.SelectedItem
                $visibleRows = [System.Collections.Generic.List[object]]::new()
                foreach ($row in $currentRows) {
                    if ($selected -eq 'All regions' -or $row.region -eq $selected) {
                        $visibleRows.Add($row)
                    }
                }
                $grid.ItemsSource = $visibleRows
                $grid.SelectedItem = $visibleRows | Where-Object exchangeId -eq $selectedExchangeId | Select-Object -First 1
                if ($null -eq $grid.SelectedItem) {
                    $details.Text = 'Select an exchange for its time zone and source details.'
                }
            }.GetNewClosure()
        $regionFilter.Add_SelectionChanged($regionFilterHandler)
        $regionFilter.Tag = 'MarketOverviewHandlersAttached'
    }

    if ($null -eq $grid.Tag -or -not $grid.Tag.HandlersAttached) {
        $selectionHandler = {
                $selected = $grid.SelectedItem
                if ($null -eq $selected) {
                    $details.Text = 'Select an exchange for its time zone and source details.'
                    return
                }
                $details.Text = '{0} ({1}) | State: {2} | Local time: {3} ({4}) | Schedule source: {5} | Activity: {6} | Activity source: {7}' -f `
                    $selected.name, $selected.exchangeId, $selected.state, $selected.localTime.ToString('HH:mm:ss'), `
                    $selected.timeZoneId, $selected.sourceDisplay, $selected.activityDisplay, $selected.activitySource
                if (-not [string]::IsNullOrWhiteSpace([string]$selected.nextBoundaryDisplay)) {
                    $details.Text += " | $($selected.nextBoundaryDisplay)"
                }
            }.GetNewClosure()
        $grid.Add_SelectionChanged($selectionHandler)
    }

    $activityByExchange = @{}
    foreach ($activity in $Activities) {
        $activityByExchange[[string]$activity.exchangeId] = $activity
    }

    $rows = @(foreach ($session in $Sessions) {
        $activity = $activityByExchange[[string]$session.exchangeId]
        $nextBoundaryDisplay = 'Unavailable'
        if ($null -ne $session.PSObject.Properties['nextBoundaryAtUtc'] -and
            $null -ne $session.nextBoundaryAtUtc -and
            $null -ne $session.PSObject.Properties['timeZoneId']) {
            $boundaryLabel = if ($session.isEarlyClose -and $session.nextBoundaryType -eq 'close') {
                'Early close'
            }
            else {
                switch ([string]$session.nextBoundaryType) {
                    'open' { 'Next open' }
                    'close' { 'Next close' }
                    'reopen' { 'Reopens' }
                    default { 'Next boundary' }
                }
            }
            $boundaryTimeZone = [System.TimeZoneInfo]::FindSystemTimeZoneById([string]$session.timeZoneId)
            $boundaryLocalTime = [System.TimeZoneInfo]::ConvertTime(
                [DateTimeOffset]$session.nextBoundaryAtUtc,
                $boundaryTimeZone
            )
            $nextBoundaryDisplay = '{0}: {1} local' -f `
                $boundaryLabel, $boundaryLocalTime.ToString('yyyy-MM-dd HH:mm')
            if ($session.isEarlyClose -and $session.nextBoundaryType -ne 'close' -and
                $null -ne $session.PSObject.Properties['closeAtUtc'] -and $null -ne $session.closeAtUtc) {
                $earlyCloseLocalTime = [System.TimeZoneInfo]::ConvertTime(
                    [DateTimeOffset]$session.closeAtUtc,
                    $boundaryTimeZone
                )
                $nextBoundaryDisplay += (' - Early close at {0} local' -f $earlyCloseLocalTime.ToString('yyyy-MM-dd HH:mm'))
            }
            if ($session.isEarlyClose -and
                $null -ne $session.PSObject.Properties['earlyCloseCoverageStatus'] -and
                $session.earlyCloseCoverageStatus -eq 'unverified') {
                $nextBoundaryDisplay += ' (early-close time estimated)'
            }
            if ($session.state -eq 'unknown' -or
                ($null -ne $session.PSObject.Properties['holidayCoverageStatus'] -and
                    $session.holidayCoverageStatus -eq 'unverified')) {
                $nextBoundaryDisplay += ' - Schedule uncertain (holiday coverage unverified)'
            }
        }
        if ($null -eq $activity) {
            $activityDisplay = $ActivityAvailabilityMessage
            $activitySource = 'Unavailable'
        }
        else {
            $observedTime = $activity.observedAtUtc.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss UTC')
            $retrievedTime = $activity.retrievedAtUtc.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss UTC')
            $proxyLabel = if ($activity.isProxy) { " | Proxy: $($activity.proxyLabel)" } else { '' }
            $activityDisplay = '{0} {1} | Interval: {2} | {3}{4}' -f `
                $activity.value, $activity.unit, $activity.interval, $activity.freshness, $proxyLabel
            $activitySource = '{0} | observed {1} | retrieved {2}' -f $activity.sourceId, $observedTime, $retrievedTime
        }

        [pscustomobject][ordered]@{
            exchangeId = $session.exchangeId
            name = $session.name
            region = $session.region
            localTime = $session.localTime
            timeZoneId = $session.timeZoneId
            state = $session.state
            nextBoundaryDisplay = $nextBoundaryDisplay
            sourceDisplay = if ($null -eq $session.PSObject.Properties['sourceAttribution'] -or
                [string]::IsNullOrWhiteSpace([string]$session.sourceAttribution)) {
                [string]$session.sourceId
            }
            else {
                [string]$session.sourceAttribution
            }
            activityDisplay = $activityDisplay
            activitySource = $activitySource
            hasActivity = $null -ne $activity -and $activity.freshness -ne 'unavailable'
        }
    })

    $grid.Tag = [pscustomobject]@{
        Rows = [object[]]@($rows)
        HandlersAttached = $true
    }
    $visibleRows = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $rows) {
        if ($regionFilter.SelectedItem -eq 'All regions' -or $row.region -eq $regionFilter.SelectedItem) {
            $visibleRows.Add($row)
        }
    }
    $grid.ItemsSource = $visibleRows
    $grid.SelectedItem = $visibleRows | Where-Object exchangeId -eq $selectedExchangeId | Select-Object -First 1
    if ($null -ne $grid.SelectedItem -and $null -ne $selectedColumn) {
        $grid.CurrentCell = [System.Windows.Controls.DataGridCellInfo]::new($grid.SelectedItem, $selectedColumn)
    }
    if ($hadKeyboardFocus) {
        [void]$grid.Focus()
        if ($null -ne $grid.SelectedItem -and $null -ne $selectedColumn) {
            $grid.ScrollIntoView($grid.SelectedItem, $selectedColumn)
            $grid.UpdateLayout()
            $cell = $selectedColumn.GetCellContent($grid.SelectedItem)
            while ($null -ne $cell -and $cell -isnot [System.Windows.Controls.DataGridCell]) {
                $cell = [System.Windows.Media.VisualTreeHelper]::GetParent($cell)
            }
            if ($null -ne $cell) { [void]$cell.Focus() }
            else { Write-Verbose 'Selected exchange cell is not realized; keyboard focus remains on the grid.' }
        }
    }
    if ($null -eq $grid.SelectedItem) {
        $details.Text = 'Select an exchange for its time zone and source details.'
    }
    $activityCount = @($rows | Where-Object hasActivity).Count
    $status.Text = if (-not [string]::IsNullOrWhiteSpace($FailureMessage)) {
        $FailureMessage
    }
    elseif ($rows.Count -eq 0) {
        'Exchange schedule unavailable.'
    }
    else {
        $activityStatus = if ($activityCount) {
            "Activity available for $activityCount of $($rows.Count) exchanges. See each record's freshness and source."
        }
        else {
            $ActivityAvailabilityMessage
        }
        "Schedule loaded for $($rows.Count) exchanges. $activityStatus"
    }
}

function New-MarketOverviewRefreshAction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Windows.Controls.UserControl]$View,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ExchangeDataPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$HolidayDataPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SourceRegisterPath
    )

    $getScheduleSnapshot = Get-Command Get-MarketOverviewScheduleSnapshot -CommandType Function -ErrorAction Stop
    $setOverviewData = Get-Command Set-MarketOverviewData -CommandType Function -ErrorAction Stop
    $action = {
        try {
            $snapshot = & $getScheduleSnapshot -ExchangeDataPath $ExchangeDataPath `
                -HolidayDataPath $HolidayDataPath -SourceRegisterPath $SourceRegisterPath `
                -AtUtc ([DateTimeOffset]::UtcNow)
            $failureMessage = if ($snapshot.displayAllowed) { $null } else { $snapshot.statusMessage }
            & $setOverviewData -View $View -Sessions $snapshot.sessions -Activities @() `
                -ActivityAvailabilityMessage 'No market activity source is approved for display.' `
                -FailureMessage $failureMessage
        }
        catch {
            Write-Warning "Failed to prepare market overview: $($_.Exception.Message)"
            & $setOverviewData -View $View -Sessions @() -Activities @() `
                -FailureMessage "Exchange schedule unavailable: $($_.Exception.Message)"
        }
    }.GetNewClosure()

    $action
}
