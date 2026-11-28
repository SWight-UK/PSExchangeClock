# Dashboard Visual System

The desktop UI uses a dark-first palette with navy surfaces, blue borders, muted
secondary text, and green status/accent highlights. Keep status meaning available in
text or shape as well as colour. Use Segoe UI for controls, compact but readable
typography, consistent small margins, and tooltips/accessibility names for controls.

`Views/DashboardShell.xaml` is the shared resource dictionary for new dashboard
surfaces and responsive toolbar controls. Feature views should consume its brushes and
button style rather than introducing a competing palette. Keep scrolling within the
content region and collapse or move side panels before reducing the usable size of
primary controls. The main dashboard reflows at the compact breakpoint while
preserving access to market data and world clocks through toolbar toggles.

The current minimum supported work area remains 800×500 device-independent pixels.

Normal text on the standard navy surfaces targets a minimum 4.5:1 contrast ratio,
using sRGB relative luminance without rounding the pass threshold. Secondary labels,
source/refresh footers, card hours, and unavailable-state text use the existing
`#AAAAAA` muted foreground rather than darker greys. Session colours retain their
meanings: green open, gold closing soon, light red `#FF7777` imminent close, grey
`#AAAAAA` closed, blue `#77AAFF` pre-market, orange break, and purple `#CC88FF` holiday.
These session colours meet 4.5:1 against the background, surface, and blue-border
brushes used for standard dashboard text.

`DashboardDataGridStyle` provides reusable dark row, header, and cell styling without
replacing native DataGrid templates or keyboard behaviour. Selected cells use the
blue-border surface with the normal foreground; keyboard focus has a green border.
Market Overview applies this style and wraps cell text with automatic row heights,
inheriting text size rather than fixing a table font size. Its text legend separates
session state from activity and explicitly warns that different units, intervals,
sources, and proxies do not form a comparable liquidity scale.

The fixture audit checks actual card controls, inherited backgrounds for the exit
action and refresh timestamp, and rendered FX/crypto/index/commodity source footers.
It also measures rendered overview rows, headers, selected/unfocused cell text
at 4.5:1, and the focused cell border at 3:1. A shown 800×500 fixture enlarges the
overview text to 18 DIPs and checks wrapped table text and visible legend placement.
These checks do not certify every release view, Windows high-contrast mode,
system-wide text scaling, or text drawn over satellite imagery.
