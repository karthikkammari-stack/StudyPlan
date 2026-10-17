# StudyPlan makeover

The actual Xcode project was updated directly. No copy/paste or new target membership steps are needed: the app folder automatically includes StudyDesign.swift and StudyAssistant.swift.

## Open and try it

Select the StudyPlan scheme and your iPhone in Xcode, then Run.

Today is the first tab. Its summary card shows recorded time, remaining study, and open tasks. Quick actions open deadline creation, screenshot import, the assistant, and weekly review. Replan from now, calendar checklists, undo for recorded minutes, availability controls, and all existing features remain available.

Calendar retains class filters, month/week layouts, titled event blocks, editing, study-session visibility, and the accessible date/agenda fallback. Lighter class colors now use dark text inside event blocks for readability.

The timer bar remains visible after dismissing the timer. Live Activity and widget controls are unchanged. The timer screen now scrolls and scales its time text for larger text settings.

## Assistant examples

- What should I study next?
- What's due tomorrow?
- Show my Math deadlines.
- Start my Math study timer.
- Pause my timer. / Resume my timer. / Submit my timer.
- Add bring calculator to my Math checklist.
- Check off Bring calculator.
- I have 45 minutes available today.
- Plan my week.
- Review my progress.

Schedule/progress questions and recognizable timer/checklist actions run locally. Online mode interprets varied wording and supports short follow-up requests. A request proposes at most one change; review and confirm it before applying. Events use the existing editable review screen. Planning uses the existing workload preview. Mutations are not silently applied.

Assistant → Options lets you choose on-device or online understanding, enable Read replies aloud, and optionally share schedule context. Voice is tap-to-talk using the existing on-device English recognition. Typed requests remain available. This is a study-planning assistant rather than system-wide Siri: it cannot operate other apps or inspect all Canvas course materials.

## Privacy

Schedule context is OFF by default. Enabling it permits upcoming saved event titles/dates, unfinished checklist items, today's study sessions, active timer ID, and today's study budget to be sent to the existing Cloudflare Worker. Online requests also include calendar names/IDs, your request, local date/time zone, and up to four recent user requests. Locally generated schedule/progress answers are excluded from conversation history sent online. Credentials, private Canvas feed links, and raw study records are not sent to the model.

Read replies aloud is optional and uses the device's speech voice. Conversation display history is held in memory; Clear removes it. Provider processing follows Cloudflare's policy.

## Backend

Cloudflare/worker.js is the exact tested version deployed to the existing studyplan-assistant Worker. The dashboard confirmed active deployment e368dbb0. Existing AI binding, connection key, model, and endpoint are retained. Request/output limits and validation now support checklist, timer, availability, and answer actions. Schedule item IDs must come from supplied context and are checked again in the app.

The private shared-key setup and shared free allowance remain. Public App Store authentication is a separate remaining requirement.

## Verification

- Full Xcode app-and-widget Simulator build: successful, code signing disabled for local build validation. The native build inside your open Xcode window also succeeded for your selected iPhone.
- Assistant checks: queries, timer routing, negation, checklist matching, completion, budget including zero, progress, and partial-session minute preservation passed.
- Backend checks: authentication, valid/unknown task IDs, optional context, date and minute bounds, zero-minute tests, conversation/context size limits passed.
- Cloudflare dashboard: deployed version confirmed active. Authenticated live AI inference was not exercised with a private connection key.
- Visual/device interaction is not verified: the command-line environment could not access CoreSimulator. The native Xcode build for your selected iPhone succeeded, but its preview was still preparing the simulator when the computer-use service became unavailable. Check layout, VoiceOver, microphone input, and locked-screen controls on your iPhone.

Checks/check_assistant.py extracts the current planner/router code and runs focused regression checks. Checks/check_worker.mjs tests the Worker with mocked model replies, without accessing an account or transmitting student data.

A source backup is kept in the Codex workspace at outputs/project-backup-2026-10-12. No saved on-device study data was edited.
