# Big Beautiful Workout App design system

The first screen should answer two questions at a glance. How is my week going? What can I do next? Start, resume, and repeat stay close to the weekly goal. Deeper analysis opens from the training day, chart, or exercise that prompted the question.

## Shared visual language

- Use the adaptive surfaces and ink in `Theme.Colors`. Cool paper and midnight backgrounds separate the page from its panels. Use `softCard` for related content and `ledgerRow` within a list. Leave space between groups with `Theme.Spacing.section` and use `Theme.Layout.screenGutter` for page margins.
- Use Barlow for titles, labels, and controls. Reserve Big Shoulders Display for numbers that need emphasis. Align comparable values on a baseline and use monospaced digits for live timers.
- Cobalt identifies an action or selection. Put `onAccent` text on `Theme.accentGradient`. Keep category colors stable between a chart, its key, and the linked workout. Use `gold` for record text and `plateYellow` for fills.
- Use `SectionHeading` for a title and its optional help or action. Use `IconTile` to help identify destinations. Use the same `WorkoutDateBadge` on Today and History.
- The weekly goal and saved workout share a SwiftUI drawing of a weight plate. Its illuminated rim fills as sessions accumulate. Keep the numerical count and status readable without the illustration, including at accessibility text sizes. The Body goal uses matching pairs of plates to show progress.

## Interaction

| Area | Behavior |
| --- | --- |
| Today | Open Consistency from the weekly goal. A logged day opens its workout or a menu of sessions. Selecting a previous week filters the list below it. Back to today restores recent sessions. |
| Workout | Allow customization before starting and reordering before adding exercises. Keep the current set, rest time, and session progress visible. Review completed sets before saving. Offer export on the saved workout. |
| Body and Health | Let the user inspect individual dates and choose a featured Health reading. Edit a date range locally and commit on Apply. Preserve each screen's end-of-day convention. |
| History and exercises | Keep dates, places, and duration together. Connect results to their workouts and preserve the way back to the filtered list. |
| Charts | Show hand-picked values as text with units. Keep full data for calculations and inspection when reducing the number of marks drawn. Preserve vertical scrolling on chart-heavy pages. |
| More | Group settings, gym management, breaks, guides, and data tools by task. Show scope and format before generating a file. Keep progress, error, and success states explicit. |

The active workout dock belongs on tab roots. Pushed screens own their bottom actions. Keep export controls reachable above the safe area and disable dependent controls during generation. See [Workout export format](workout-export-format.md) for the data contract.

## Accessibility and review

- Provide at least 44 points of hit area. Indicate selection with a mark, label, outline, or selected trait in addition to color. Announce the result of a graphic once and hide decorative parts from VoiceOver.
- Let values stack, week strips wrap, and segmented controls become menus as space tightens. Respect Reduce Motion during transitions, chart reveals, and press feedback.
- Check light and dark appearances, narrow widths, large text, empty history, an active session, and unavailable Health data. Use synthetic fixtures for screenshots and interaction tests.
- Run the unit suite, `AnalyticsDrilldownUITests`, and `DesignCompletionUITests` on an available simulator. The screenshot tour supports visual inspection. Use the interaction assertions to verify navigation, logging, saving, and export.
