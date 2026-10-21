# StudyPlan feature organization

Reviewed October 18, 2026. This is a design recommendation based on official product documentation, not a claim of measured usability superiority.

## Research

- [Structured: Focus Timer](https://help.structured.app/en/articles/331010) puts the active timer in a dedicated full-screen view and supports returning to the timeline while a session remains active. StudyPlan keeps one global timer and makes its return control available across navigation destinations.
- [MyStudyLife: App Tour](https://mystudylife.com/tour/) emphasizes a dashboard for what is next, with academic schedules, tasks, exams, and extracurriculars. StudyPlan keeps Today focused on the next action and separates the complete task list from the calendar.
- [TickTick: Beginner's Guide](https://help.ticktick.com/articles/7054286604315131904) organizes task management, calendar, and focus as distinct modules. StudyPlan uses labeled primary destinations and groups setup separately from progress tools.

## Primary destinations

| Destination | Main job | Features |
| --- | --- | --- |
| Today | Decide what to do now | Next planned session with one Start/Return button; ••• menu for Record time instead and Study a class instead; later sessions; Recorded today row (opens Sessions & history); Study a class, Review plan, and Add a deadline when nothing is planned |
| Tasks | Capture and finish work | Toolbar + menu (New task, New deadline, Import screenshot); Overdue, To do, and Assignments sections with short due labels (full dates in editors and accessibility labels); separate complete and edit controls; swipe delete; Completed row for history and restore |
| Calendar | See dates and conflicts | Week/Month segmented control; View menu (all or one calendar, show study sessions, hour by hour); previous/Today/next; toolbar + menu (add on the selected date, Canvas import, screenshot import); agenda days with study time in words; event creation/editing/deletion; Last week review row |
| Plan → Availability | Make study fit | Weekly schedule (day picker, flexible/wheels/typed daily budget up to 24 hours, Focus/Light/Reserve/Unavailable windows), Change one date, Study readiness |
| Plan → Adjust | Change the schedule | Replan from now (saves a running timer after confirmation), Study less today, Preview a fresh plan (with undo) |
| Plan → review row | Fix what doesn't fit | Appears only when the planner reports issues; opens Plan review with goals that can't fit, goals waiting for material, Reserve use, any other planner notes verbatim, and ways to make room |
| Plan → Calendars | Organize subjects and activities | Create/edit names and colors, delete with confirmation, add deadlines, start general study for a calendar |
| Plan → Progress | Learn from completed work | Sessions & recorded time (with this week's total and undo), weekly review, study-time insights |
| Settings (top left) | Manage the app | Profile, notifications, AI, Canvas connection, accounts/sync, walkthrough, privacy, support |

The four destinations keep the warm dark neutrals, peach for primary actions, and meaningful class colors. Hierarchy comes from a few system text styles, spacing, and grouping rather than gauges or cards. A standard tab bar switches between the four destinations; the system draws it, and the navigation bar, in Liquid Glass on iOS 26 and later. Each page has a plain inline navigation title with Settings at the top left and Ask at the top right; Tasks and Calendar add a + menu beside Ask. Today adds the date beneath its title. When a session is running, other pages (including pushed Plan pages) show a session control above the tab bar (the tab bar accessory on iOS 26.1 and later) that opens the timer.

## General class study

Choose a calendar and a session length, without creating an event. The same persistent timer, pause/resume, target alert, Live Activity, widget, and save/discard behavior apply. Saved records carry a class ID and no event ID. They count toward recorded study and the daily budget; they do not reduce any test or quiz goal. Deadline sessions are replanned around the active timer, and general records can be undone.

## Verification

`Checks/check_session_flow.py` exercises actual store methods, including general timers, budget reservations, independent test goals, persistence, partial saves, duplicate-start protection, and undo. Existing scheduling/integrity, assistant, deletion, reminder, and onboarding checks cover related behavior. An Xcode build validates the integrated SwiftUI views. Device appearance and lock-screen interaction still require runtime verification.

## UI organization

Progress is stated in words, never as a bar: Today shows one Recorded today row with what is still planned, and Calendar days say "45 min study", "1 hr free", or "25 min done · 35 min left", with "Uses Reserve" when fallback time is scheduled. Plan problems appear as one calm review row whose count comes from the planner's structured result (`unscheduledMinutes`, the planner's own readiness rule, and `reserveMinutes`), never from parsing warning sentences. If the planner reports notes the summary doesn't account for, the review page lists them verbatim.

Plan is a grouped overview of jobs. Editors live in focused destinations: the weekly schedule page holds the day picker (segmented, or a menu of full day names at accessibility sizes), budget controls (the wheels appear on demand), and windows as rows with a level swatch. Native segmented controls, menus, and grouped lists replace the earlier custom capsule selectors and chip rows.

`StudyTaskCard` remains the shared task component across active checklists, assignments, overdue work, and completed items. Completion, editing, restoring, undo, and swipe deletion remain separate actions. At accessibility text sizes, rows reflow rather than truncate; the system tab bar and toolbar handle their own large text with the large content viewer.

## Repeating events and selected dates

Timed events support daily, weekday, weekly, biweekly, monthly, and yearly repetition through a chosen end date (up to 366 occurrences per series). Each occurrence is saved with its own ID and shared series metadata, so it appears in the calendar, syncs in the existing private plan, and blocks study time. Editing supports only this event or this and following events; pattern changes affect following events. Editor deletion supports the same occurrence/future scope, while swiping deletes one occurrence.

Both week and month layouts use the selected date when creating an item; the + menu names that date. Week days have an accessible selected-state day heading and a separate quick-add control, and switching layouts retains the selected day.
