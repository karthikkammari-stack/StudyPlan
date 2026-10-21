# StudyPlan feature organization

Reviewed October 18, 2026. This is a design recommendation based on official product documentation, not a claim of measured usability superiority.

## Research

- [Structured: Focus Timer](https://help.structured.app/en/articles/331010) puts the active timer in a dedicated full-screen view and supports returning to the timeline while a session remains active. StudyPlan keeps one global timer and makes its return control available across navigation destinations.
- [MyStudyLife: App Tour](https://mystudylife.com/tour/) emphasizes a dashboard for what is next, with academic schedules, tasks, exams, and extracurriculars. StudyPlan keeps Today focused on the next action and separates the complete task list from the calendar.
- [TickTick: Beginner's Guide](https://help.ticktick.com/articles/7054286604315131904) organizes task management, calendar, and focus as distinct modules. StudyPlan uses labeled primary destinations and groups setup separately from progress tools.

## Primary destinations

| Destination | Main job | Features |
| --- | --- | --- |
| Today | Decide what to do now | Next planned session, general class study, daily progress, later sessions, Ask assistant |
| Tasks | Capture and finish work | Checklist creation/editing, personal or calendar-linked tasks, assignments, overdue work, completed history, deadline creation, capture menu |
| Calendar | See dates and conflicts | Month/week/hour views, calendar filters, event creation/editing/deletion, study blocks, Canvas and screenshot import shortcuts |
| Plan → Availability | Make study fit | Daily budgets, Focus/Light/Reserve/Unavailable windows, date overrides, readiness, replan, reduced availability, plan preview |
| Plan → Calendars | Organize subjects and activities | Create/edit names and colors, delete calendars, add deadlines, start general study for a selected class |
| Plan → Progress | Learn from completed work | All sessions and recorded time, undo, weekly review, study-time insights |
| Settings gear | Manage the app | Notifications, AI, Canvas connection, accounts/sync, walkthrough, privacy, support |

The existing warm brown surfaces, peach actions, class colors, typography, rounded editors, and native editing sheets remain in use. The primary navigation occupies its own layout row below the content, so nested navigation stacks and scroll views cannot place their final rows behind it. The row also reserves room for the running-session banner.

## General class study

Choose a calendar and a session length, without creating an event. The same persistent timer, pause/resume, target alert, Live Activity, widget, and save/discard behavior apply. Saved records carry a class ID and no event ID. They count toward recorded study and the daily budget; they do not reduce any test or quiz goal. Deadline sessions are replanned around the active timer, and general records can be undone.

## Verification

`Checks/check_session_flow.py` exercises actual store methods, including general timers, budget reservations, independent test goals, persistence, partial saves, duplicate-start protection, and undo. Existing scheduling/integrity, assistant, deletion, reminder, and onboarding checks cover related behavior. An Xcode build validates the integrated SwiftUI views. Device appearance and lock-screen interaction still require runtime verification.

## UI refinement

Today uses normal vertical scrolling; the duplicate pull-up task drawer and summary bar were removed. Ask and Settings live in its header. Tasks is the single to-do destination, with separate padded checklist cards, 44-point completion controls, multiline titles, class metadata, and an explicit edit glyph. Plan shortfall messages live under Availability. The walkthrough demonstrates all four tabs, checklist editing, general class study, shared timer controls, and progress locations.

Task cards share `StudyTaskCard` across active checklists, assignments, overdue work, and completed items. Session history, calendar event lists, and study readiness use the same `studyListCard` surface and multiline typography. Section containers avoid nesting cards inside another padded box. Completion, editing, restoring, undo, and swipe deletion remain separate actions.

## Repeating events and selected dates

Timed events support daily, weekday, weekly, biweekly, monthly, and yearly repetition through a chosen end date (up to 366 occurrences per series). Each occurrence is saved with its own ID and shared series metadata, so it appears in the calendar, syncs in the existing private plan, and blocks study time. Editing supports only this event or this and following events; pattern changes affect following events. Editor deletion supports the same occurrence/future scope, while swiping deletes one occurrence.

Both week and month layouts use the selected date when creating an item. Week days have an accessible selected-state date button and a separate quick-add control. The footer identifies the selected day, and switching layouts retains that day.
