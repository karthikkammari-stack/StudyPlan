# StudyPlan visual verification — October 19, 2026

This is a scoped verification record, not a guarantee that every device, iOS
version, accessibility setting, or app state has no visual defects.

## Changes in this pass

- Removed the optional Focus mode module, monitor target, app entry points,
  walkthrough step, privacy copy, and generated scheme reference. The existing
  study timer, availability Focus windows, and Live Activity controls remain.
- Replaced the widget extension's 1254px, scale-unspecified brand raster with
  28pt assets at 1x/2x/3x (28/56/84px). The app's original full-size brand and
  installed app icon remain unchanged.
- Shared widget/Live Activity brand view uses original rendering and explicit
  dimensions. Warm surfaces and peach match ReferenceStyle. Lock Screen uses
  the warm background; expanded Dynamic Island uses a warm content card,
  peach controls/readout, and matching keyline. The outer Island is black by
  Apple's design and cannot be given the Lock Screen background.
- Small/medium widgets have separate compact layouts so title, timer, and
  controls do not compete in a vertical stack. Text is bounded and pause/save
  controls retain 44pt minimum heights. Long event titles remain available in
  the app. Small widgets use icon controls with accessibility labels.
- Set previously empty app/widget AccentColor resources to peach, and the
  widget background resource to the app's warm sheet color.
- Added running/paused Lock Screen and expanded Island preview fixtures in
  StudyPlanWidget.swift.

## Automated checks completed

Passed: check_session_flow.py, check_scheduling.py, check_plan_integrity.py,
check_plan_cache.py, check_repeating_events.py, check_accounts.py,
check_account_removal.py, check_onboarding.py, check_deletion.py,
check_assistant.py, check_canvas_import.py, check_canvas_sync.py,
check_notification_navigation.py, check_reminders.py, check_widget_assets.py,
check_timer_payload.py, and check_worker.mjs. The asset check reads actual PNG dimensions and scale
metadata, verifies small payloads, checks palette parity, and checks removed
feature references. Project plist validation and whitespace checks also passed.

Automated functional and source checks do not prove visual correctness.

## Device verification

The iPhone device build succeeded before the final compact-widget refinement.
The owner confirmed that the icon is visible on the physical Lock Screen and that the expanded Dynamic Island looks correct. A follow-up Lock Screen layout fix reserves width for class and event labels, and the timer payload now includes the calendar and general-study identity. The follow-up build succeeded and Xcode reached Installing built products on the physical iPhone. The Mac locked before the final launch could be verified; unlocking is required to finish that check. Xcode's new Device Hub supplies a
mirrored physical-phone screen, but remote taps have not been accepted; physical
Lock Screen and Island interaction needs the owner to display those states.

Still pending: follow-up class/general-study labels on Lock Screen; compact
and minimal Island; pause/resume/save states; small/medium widgets; long titles;
Today/Tasks/Calendar/Plan scrolling; keyboard and editor buttons; large text;
notification tap following Face ID; and current reminders. No simulator-only
result should be presented as a physical-device pass. Do not mark this document
or the app release-ready just because compilation succeeds.

## Apple references

https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities
https://developer.apple.com/design/human-interface-guidelines/live-activities

## Follow-up: elapsed/goal alignment

The owner reported the Lock Screen card was nearly correct after the class-label
update, with only the elapsed/goal alignment remaining. The Lock Screen timer's
96pt column now explicitly right-aligns both its live timer text and its goal
label. The Dynamic Island layout is unchanged. Physical verification of this
last alignment change is pending installation.
