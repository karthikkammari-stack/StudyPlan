# Ignite calendar, typography, and theme audit

Updated November 7, 2026. Reference: the user's Stitch project, Calendar (Week & Schedule), exported code.html in the workspace.

## Applied

- Compact month title, Today chip, search/options/add circles, Week/Month/Agenda selector, transparent inactive dates, outlined mint selected date.
- Import/options panel appears when requested and scrolls with content, rather than permanently obscuring the calendar. Calendar filters, Canvas, Google Classroom, screenshot import, weekly review, hour-by-hour, previous/next navigation, and session visibility remain available.
- Compact chronology with time gutter and class-color rails. Session cards distinguish planned preparation, deadline title, class, duration, availability level, and timer action. Next-day preview remains scrollable. Month and Agenda retained.
- One native SF font family; semantic sizes and weights establish hierarchy. Timer digits retain tabular alignment. Removed rounded and full-monospaced font variants. Standardized main-page titles and increased 8–10pt labels to semantic caption2.
- Shared dark surfaces and mint control accent, now including both app and widget AccentColor assets. User-selected course colors, destructive red, warning amber, and external sign-in branding remain semantic distinctions.
- Native scroll/tap behavior and shared swipe coordinator retained. Standard touch areas use 44pt; visible circular icons can be 36pt inside 44pt hit areas.
- Timer progress ring clamps transient zero-width geometry to avoid negative frames.

## Rationale and sources

Apple UI Design Dos and Don'ts: https://developer.apple.com/design/tips/
44x44pt targets, readable text, sufficient contrast, alignment, content grouping, and no overlap. Native semantic fonts retain Dynamic Type. Dense month previews link to complete selected-day information.

Apple Human Interface Guidelines: https://developer.apple.com/design/human-interface-guidelines/
Native interaction patterns and accessibility remain preferable to copying static web mockup behavior.

Nielsen Norman Group, 5 Principles of Visual Design in UX: https://www.nngroup.com/articles/principles-visual-design/
Hierarchy through size/weight/contrast; related items grouped through proximity, aligned columns, restrained card nesting. Mint marks actions while class colors categorize.

Nielsen Norman Group, Consistency and Standards: https://www.nngroup.com/articles/consistency-and-standards/
Use consistent symbols, labels, type, and interaction patterns across screens.

## Evidence and limits

Calculated contrast: primary text #F3F4F6 on #121417 16.77:1; representative secondary #A6B3B8 on #1A1D24 7.84:1; mint #38E1A0 on #121417 10.94:1; primary-button dark text #052E16 on mint 8.83:1. This checks these specified pairs, not every blended state or course color.

Swift syntax, widget palette/assets, and shared swipe checks passed. Preservation check compares actual models/planner/store up to Main tabs (the previous boundary mistakenly included a legacy calendar view); equality passed after allowing the intended presentation-only font changes by using the correct boundary.

Native iPhone-target build at 8:51PM succeeded 8:56PM with one existing unused-index warning. The final incremental iPhone-target build completed successfully at 9:04PM; the latest activity log contains Build succeeded and no error messages. No full visual inspection of the latest app screens yet. No claim of exact pixel parity on every screen size, universal accessibility, or bug-free behavior. The static Stitch preview is adapted for real content, Dynamic Type, and touch targets; mock account/privacy claims and fake events were not copied.

No TestFlight upload, no Git commit/push. No app-icon artwork change in this pass; app accent assets and in-app/widget palette were updated.
