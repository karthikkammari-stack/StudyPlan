# Ignite UI redesign — November 7, 2026

Direction: graphite surfaces, mint actions, readable neutral text, retained calendar colors. Main screens use a consistent full-width canvas instead of rounded page containers inside more rounded cards.

Research: Notion Calendar (schedule context and clear hierarchy), Notion task databases (separate item properties), Todoist calendar views (one task source, multiple layouts), Structured (today-first timeline).
- https://www.notion.com/product/calendar
- https://www.notion.com/help/guides/give-your-to-dos-a-home-with-task-databases
- https://www.todoist.com/help/todoist/features/use-the-calendar-layout-in-todoist-lPHRQTu0o
- https://help.structured.app/en/articles/380546

Changes:
- Today: compact next-session card, persistent session actions, deadline/task shortcuts, three progress metrics and later timeline. Removed class-colored full-screen wash.
- Tasks: consistent header hierarchy, spacious shared task cards, retained checkbox/haptic/undo/edit/delete/recurrence paths.
- Calendar: full-width layout, consistent Week/Month/Agenda selector, class chips and always-visible options menu. All imports, search, review, hour view and per-day add actions remain.
- Plan: same header/view selector, grouped settings, all calendar/availability/progress/replanning controls retained.
- Editors and forms: unified spacing/surfaces/buttons. Study goal before start conditions. Preparation completion appears only on existing assessments in a collapsed Finish preparation section after topics. Mark ready / Resume preparation still applies with Save changes.
- Widgets/Live Activities and generated notification preview use the same updated palette.

Safety/verification: No models, scheduler, store operations or persistence changes. check_ui_redesign verifies the core source segment exactly matches the pre-redesign backup. Session, age eligibility, widget assets, onboarding and Classroom/active-settings checks passed. Native iPhone-target build succeeded; no new phone installation per user request. Final simulator-target build succeeded at 11:38 AM. Simulator iOS startup stalled at the Apple logo before the app UI appeared; normal Shut Down requested without erasing data. Visual verification remains pending. User explicitly requested no phone installation yet. Normal Debug executable setting restored ON. Reminder and swipe-delete checks also passed (eight focused checks total). No Git push or TestFlight upload.

Reversible backup of edited UI source files: /Users/karthik/Documents/Codex/Ignite-UI-Backup-2026-11-07 . Restore selectively; do not replace unrelated future business-logic changes wholesale.
