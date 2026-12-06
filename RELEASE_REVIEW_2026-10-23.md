# StudyPlan release review — October 23, 2026

Current candidate: version 1.0, build 4. Local branch: studyplan-current-app.

## October 24 follow-up

- Reproduced the Delete reveal returning after cancelling the event editor in the simulator. The prior shared-coordinator change alone did not resolve that sequence.
- Added editor-lifetime suspension (including nested editors) and a short dismissal-transition guard to reject late reveal callbacks. The expanded regression suite passes, including suspension, nested dismissal, and resuming normal swiping after dismissal. Xcode compiled the new changes and reached simulator launch.
- Simulator launch stalled during debugger attachment. After stopping Xcode and closing the stalled app through the simulator app switcher, the Mac locked during the clean relaunch. The latest interactive swipe/editor/cancel test therefore remains unverified. Do not treat this source/build result as a completed gesture test.

## Swipe sensitivity follow-up

The owner reported that revealing Delete was still difficult on the phone. Replaced the iOS 18+ simultaneous SwiftUI row drag with a directional UIKit pan through UIGestureRecognizerRepresentable. Its delegate rejects vertical movement and gives the row's directional decision precedence over enclosing page/scroll pans. Rightward drags on closed rows remain available to page navigation. Shortened the reveal threshold from 44 to 28 points, relaxed diagonal tolerance, and retained explicit confirmation and editor interruption protection. iOS 17 retains the SwiftUI fallback with the lower threshold. Added cases for short/diagonal drags and accidental tiny movement; the regression suite passes. Native compilation passed; final device gesture verification is still required. These checks do not measure touch responsiveness on a real phone.

## Tab header surface follow-up

The owner confirmed row swiping now works and reported a darker rectangular band at the top of Calendar and other tabs. Calendar and Plan retain their existing sheet color, but now explicitly extend it through the top safe area and hide unused navigation-bar backgrounds. The workspace surface matches the selected tab. Custom tab screens suppress the extra iOS 26+ top scroll-edge scrim. Native iPhone compilation passed; visual confirmation of the reported band on the updated screen remains pending.

## Rounded panels follow-up

At the owner's request, retained an explicit top panel instead of flattening it away. Calendar and Plan now place inset, continuously rounded header cards over the shared canvas; the Calendar footer uses the same panel style. Small month event chips have softer corners. Kept top safe-area/scroll-edge protections, navigation, gestures, and scheduling behavior. Native iPhone compilation passed; appearance should be reviewed on the installed device.

## Main-screen polish follow-up

Unified Tasks and Plan with Calendar's full-height rounded panel over the dark canvas. Task titles use a smaller semibold hierarchy with balanced card padding; shared cards and swipe masks use matching 18pt corners. Moved the Tasks settings control into its header while retaining workspace-owned presentation and notification dismissal. Added a consistent 44pt settings control, disabled-state styling for primary buttons, larger navigation labels, rounded Today progress, and card surfaces for upcoming sessions. Native iPhone compilation/install and swipe/notification navigation regression checks passed. No scheduler/account/backend behavior was changed. The updated Tasks screen was inspected on the mirrored iPhone: its header, buttons, rounded container, assignment card, and navigation were visible without overlap/clipping. Full review of other screens and accessibility sizes remains pending; this does not verify every layout.

## Completion, scrolling, and Calendar footer follow-up

Checklist/assignment completion now emits a UIKit success haptic and animates row removal; restoring uses selection feedback, and Reduce Motion is respected. Row buttons cancel their pressed state after an 8pt drag without taking scrolling ownership. Added that protection to Calendar agenda/month/hourly event buttons. The native swipe recognizer now gives failure precedence only to horizontal paging scroll views, so vertical scrolling no longer waits on it. Calendar's review summary moved below the date/Add item row, with vertical text sizing and a ViewThatFits stacked fallback. Native iPhone compilation and the swipe/coordinator regression suite passed. Inspected the updated Calendar footer in the mirrored iPhone: the date/Add item row and full-width summary below are visible without overlap. Actual haptic feel and accidental-tap behavior still need owner verification.

## Visible completion and footer containment follow-up

Completion now saves immediately but retains its row for a 450ms orange filled checkmark/outline acknowledgement, then fades it away. The temporary presentation state prevents duplicate commits and expires independently of navigation. A new regression verifies immediate commit, hold, duplicate protection, and expiry. The Calendar footer moved entirely outside the scroll view; scrolling content is clipped above it and the footer has an opaque surface and top separator. The earlier screenshot did not prove the overlap fixed across scrolling positions; this change addresses containment rather than only text wrapping.

## Readiness scheduling repair

Reproduced a Monday Chemistry quiz with a material-ready date of yesterday at 16:15 and an empty frozen daily plan: the preserve-today calculation skipped the entire current day, so ready work did not enter today's sessions. Removed that whole-day exclusion. Existing frozen sessions still reserve their own minutes and clock intervals; newly ready work can use remaining free gaps without duplicate IDs or overlapping existing sessions. Added past-readiness, exact mid-day readiness, and cross-class pinned-session regressions. Scheduling, plan integrity (including feasibility/progress cases), actual session flow, and cache checks passed. The reproduction uses controlled data; the owner's actual saved quiz settings have not yet been inspected. Direct CLI access to the device data timed out; no account data was changed manually.

## Generalized readiness and deadline audit

Expanded scheduler regressions across tests/quizzes, manual/Canvas source metadata, ready/past-date/waiting/completed-assignment readiness, both preserve modes, earlier test/quiz end times, zero-minute assessments, checklist/assignment exclusion, and extracurricular busy intervals. Found and reproduced an additional failure: moving a deadline earlier could preserve a frozen session ending after it. Frozen sessions now also have to start after material readiness and end before the current deadline; invalid intervals are released for reallocation while their goals remain intact. Added moved-deadline and edited-readiness regressions. Scheduling, integrity/feasibility/progress, session flow, actual Canvas merge, reminders, and cache checks passed. This is shared-engine behavior, not a Chemistry-only special case.

## Event input defaults follow-up

New manually entered tests/quizzes now default to “I've learned this material”; existing saved readiness choices remain unchanged. Event-title input uses explicit FocusState dismissal on Done, including multiline-field newline handling so Return does not retain a cursor/add an unwanted blank line. The field still wraps long names automatically. Native build verification is used for this small editor change; final keyboard interaction should be checked on the phone.

## Today background follow-up

Moved Today's class-color wash from the nested scroll view to one workspace-level backdrop spanning the top safe area and content. Removed the separate local fill and reduced tint strength, with intermediate fade stops into the existing dark canvas. Both the header and backdrop use the same current-class selection. The backdrop remains mounted and fades its opacity over the same 0.3s duration as tab selection, avoiding an abrupt safe-area color change; Reduce Motion disables that fade. Scheduling and controls are unchanged. Native build/phone visual confirmation are tracked separately from this source change.

## Calendar tap targets and active-session paging follow-up

CalendarSelector's opening control, Personal option, and calendar choices now give their entire full-width 44pt label a rectangular hit region. Selection rows remain scroll-cancellable. The running-session bar now stays present on Today as well as the other tabs while a timer exists, avoiding a page-height/Today GeometryReader change during swipes. Its return-to-timer action and paused state remain intact. Native build verification is separate from checking the swipe feel on the phone.

## Native timer dismissal follow-up

The study timer now presents as a native large sheet with a visible drag indicator, matching the existing theme and rounded corners. iOS owns interactive swipe-down dismissal/cancellation instead of a custom drag competing with its scroll view. Dismissal only clears presentation; timer state and Lock Screen activity continue, and the persistent session bar reopens it. Updated the existing timer walkthrough tip. Session-flow regression passed; native compilation/install passed before the help-text refresh. Physical swipe feel still requires verification.

## Verified in this review

- All 18 Python check suites and the Worker JavaScript suite passed. They cover account isolation/removal, shared AI action validation, local assistant commands, Canvas formatting and incremental import, deletion protection, notification navigation, onboarding, plan caching/integrity, reminders, recurrence, scheduling, interrupted sessions, swipe direction, timer payloads, and widget assets.
- Native Xcode Debug compilation passed after the swipe/editor and title-layout changes. Build 4 also compiled and launched on the iPhone 18 Pro Max simulator. The latest sign-in sizing, reminder, and shared swipe-state changes compiled and were installed on the simulator. The installed simulator binary was compared with the compiled app and matched. A command-line Release attempt could not access Xcode’s package/cache directories; it failed before compiling the app, so this is an environment limitation, not a passing Release build.
- Swipe previews now use a shared coordinator rather than row-local offsets. Editor presentation and tab changes clear the shared reveal and invalidate late drag completions. A dedicated close overlay and disabled row controls separate editing from an active swipe. They do not delete without confirmation.
- Long assignment previews are limited to three lines (five at accessibility sizes), with metadata and the edit affordance below the title. The Today headline uses a smaller semantic font for long titles. Full names remain available in editors and to accessibility.
- App/widget privacy manifests, microphone/speech purpose strings, iOS 17 support, the widget, and Canvas background task declarations exist in the built app. Release entitlements include Sign in with Apple and the App Group.
- Apple/Google buttons now share a capped width; the native Apple identity control is not stretched past its 375pt width constraint. Reminder refresh requests are coalesced and yield between renders to avoid doing thirty card renders in one uninterrupted UI batch.
- In-app privacy text now explains optional Apple on-device AI and removes obsolete shared-key disconnect instructions. Matching hosted-policy source is prepared locally; this review has not deployed it.

## Still required before submission

These are release gates, not completed tests:

1. Finish interactive visual tests on the simulator/phone, especially swipe → tap close, swipe → edit → cancel → return, vertical scrolling, long imported names, small screens, accessibility text sizes, sheets, timer, Lock Screen, and widget. Direct launch now shows the welcome screen correctly; the earlier blank capture occurred during debugger attachment. The welcome screen, six-step walkthrough entry, Today empty state, Plan availability/calendars, calendar creation, assignment editor, and long assignment card were inspected in the simulator. Sign-in buttons now match in width. A local-only QA Biology calendar and long-name assignment were created on the simulator, separate from real accounts. The gesture test opened the editor and led to replacing row-local swipe state with the shared coordinator; a further interactive swipe/cancel/return test is still required. The Mac locked again during that retest. A temporary keep-awake approval/unlock request is pending.
2. Create a Release archive using the enrolled paid development team, check signing/capabilities, and validate it in Xcode Organizer/App Store Connect. The latest successful Debug build does not prove distribution signing or Sign in with Apple in a distribution build.
3. Test both sign-in providers, account deletion/retry, and private cross-device syncing end to end with disposable accounts. No owner account was deleted for testing.
4. Confirm the deployed AI service and public support/privacy pages work from a normal browser, then deploy the prepared policy update. The web research tool could not access these workers.dev pages in this review; mocked Worker tests are not live service verification.
5. Complete App Store Connect screenshots, support/privacy links, App Privacy, age rating, content rights/export questions, and reviewer access/instructions using the final build. These are account-holder declarations and must match actual SDK/backend behavior.

No App Store upload or submission has been performed. Automated tests and compilation cannot guarantee there are no visual defects or that App Review will approve the app.

## Google Classroom follow-up

A read-only import is feasible after this release: authorize Classroom courses and the student's own published coursework, import titles/descriptions/due dates with stable course/work IDs, reuse existing course matching and duplicate protection, and show a review before creating study goals. Google sign-in alone does not grant Classroom access. Request only the necessary read-only OAuth scopes, handle school administrator restrictions and revoked consent, and complete Google's verification if required. Do not promise unpublished work, instant push, or complete test-topic coverage.

Sources:
- https://developers.google.com/workspace/classroom/guides/auth
- https://developers.google.com/workspace/classroom/reference/rest/v1/courses.courseWork/list
- https://developer.apple.com/app-store/review/guidelines/
