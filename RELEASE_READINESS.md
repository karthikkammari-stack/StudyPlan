# Latest review

Current status: see [October 26 final release check](RELEASE_REVIEW_2026-10-26.md). All 20 automated suites pass; paid-team provisioning currently blocks the Release archive. Older notes below are historical.

See [October 23 release review](RELEASE_REVIEW_2026-10-23.md) for current build 4 findings and outstanding submission gates. The October 18 notes below are historical; developer enrollment was subsequently accepted according to the owner, and the current app was committed and published to studyplan-current-app on October 20. Distribution validation is still unverified.

# StudyPlan release readiness — October 18, 2026

Status: release candidate, not approved for submission. Code preparation is separate from deployed services and live acceptance tests. No App Store upload, submission, Git commit, or push has been performed. The approved Cloudflare deployment is now active.

## Implemented locally

- Native Sign in with Apple with secure nonce hashing, Firebase credentials, revocation handling and official Apple button; Google sign-in remains available.
- Optional local-only planning and first-launch walkthrough, replayable in Settings.
- Account deletion with provider reauthentication, bounded server acknowledgement, removal of cloud study payload and account-owned local/recovery files, service connections, widget summaries, and Apple token revocation. Failed operations can be retried. Other accounts and the guest plan are isolated.
- A minimal retired-UID/deletion-time marker prevents stale devices from resurrecting deleted plans. This is disclosed; assess retention before release and never describe deletion as retaining zero information.
- Online AI requires signed-in users and explicit sharing permission. Optional schedule context has a separate control. The deployed Worker verifies Firebase credentials and the deletion flag and enforces approximate per-location burst limits. It uses Cloudflare Workers AI / Meta Llama, not GPT.
- First-party privacy manifests, iOS 17 minimum, permission purpose strings and adaptive StudyPlan icon. Existing planning, Canvas imports, widgets and Live Activities remain.
- Hosted privacy/support pages and matching backend configuration are deployed; live HTTP checks passed.

## Not yet activated or verified

- Paid developer membership, Apple capability/provider configuration, distribution signing and App Store Connect record.
- Full end-to-end deletion-marker creation, ordinary revision updates and stale-plan resurrection tests remain. The NEW Firestore rules were published October 18 at 3:12 PM America/Chicago. Rules Playground simulations passed: signed-out get denied, owner get allowed, another-account get denied, and owner direct delete denied. These simulations do not create/delete data and do not prove the full Auth/Firestore deletion sequence.
- Live signed-in AI verification remains. Cloudflare Worker v3, both rate-limit bindings and Firebase client settings are deployed (active version 1aab251d). Built-in live HTTP tests returned 200 for configured/version 3 health, 200 text/html for /privacy and /support, and 401 for an unauthenticated POST /v3/interpret. Direct Chrome navigation to workers.dev is blocked by the browser; no restriction was bypassed.
- Live Apple/Google sign-in, cross-device sync and complete deletion using disposable accounts.
- Current final distribution archive and full device acceptance tests. The latest Debug build succeeded in native Xcode and launched on Karthik’s iPhone on October 18 at about 2:59 PM; this proves compilation/install, not every feature. The earlier October 18 Personal Team archive predates the Apple/v3 changes and is not release evidence for this candidate.

## Required acceptance tests

Use disposable accounts; do not delete the owner's account. Test both providers, cancelled sign-in/reauthentication, relaunch persistence, private cross-device sync, conflicts, offline edits and reconnection. Verify deletion while a timer is active, failed network deletion and retry, local recovery removal, other devices reconnecting after deletion, and old-client writes being denied. Confirm no user can read another UID's plan.

Test fresh-install guest planning, onboarding skip/replay, Canvas new-only refresh and deleted-item suppression, import with no review time, daily reminders and denied notification access, screenshot permission denial, AI consent/context off/on and limit errors, assistant confirmation, timer pause/resume/save while locked, widgets, dark/tinted/clear icons, small screens, iOS 17, VoiceOver, Dynamic Type and Reduce Motion. Calendar background refresh is opportunistic, not instant push.

Follow APP_STORE_HANDOFF.md for configuration, metadata and review notes. A build or automated check passing cannot guarantee approval or prove these live behaviors.

## Official references

- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Account deletion](https://developer.apple.com/support/offering-account-deletion-in-your-app/)
- [Firebase Apple authentication](https://firebase.google.com/docs/auth/ios/apple)
- [Required-reason API declarations](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)

## Latest automated verification

All 12 targeted regression suites passed: account removal/nonces, accounts, assistant, Canvas import, Canvas sync, deletion, onboarding, plan cache, reminders, scheduling, session flow and mocked Worker authentication/rate limits. Results were re-read on October 18 after the Mac recovered. These do not replace the live acceptance tests above. Native Xcode Debug build passed and the app launched on the owner’s iPhone. The follow-up with published policy/support links also rebuilt successfully and Xcode confirmed Running StudyPlan on Karthik’s iPhone.
