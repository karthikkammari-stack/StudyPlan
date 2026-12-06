# StudyPlan final release check — October 26, 2026

## Current verified status — Ignite release follow-up

This section supersedes the earlier signing/identifier blockers below.

- Paid team 88NPT883T2 selected for app and widget, both configurations.
- Apple portal verified main App ID com.karthikkammari.StudyPlanApp and widget ID com.karthikkammari.StudyPlanApp.StudyPlanWidget. Both assigned group.com.karthikkammari.StudyPlan.shared; main app has Sign in with Apple enabled.
- Genuine downloaded Firebase app configuration installed for the main bundle in studyplan-6332a; Google callback matches REVERSED_CLIENT_ID. No project/users/cloud plans were deleted.
- Visible app branding is Ignite, including widgets, notification content, walkthrough and permission prompts. Existing technical identifiers, asset names, URLs and storage keys remain for compatibility. Latest archive has CFBundleDisplayName Ignite and matching Firebase bundle ID.
- Firebase public/project name and Google OAuth branding show Ignite. Cloudflare deployed branding version 81c43b7a; live HTTP tester verified 200 responses with Ignite privacy/support headings and no old headings. Follow-up Cloudflare version 1b4c2e67 adds the optional Apple on-device AI processing disclosure; a fresh live HTTP request verified status 200 and the new wording.
- App Store Connect record 6827022160 exists as Ignite: Study Planner, Prepare for Submission, with main bundle ID verified. The prior delayed record-creation error and missing bundle selection are resolved.
- App Store archive validation completed with no blocking validation errors, but five missing vendor dSYM warnings (FirebaseFirestoreInternal, absl, grpc, grpcpp, openssl_grpc). These affect crash symbolication; do not invent missing symbols or treat warnings as a full runtime check.
- Apple Services ID com.karthikkammari.StudyPlanApp.signin registered with the main app, domain studyplan-6332a.firebaseapp.com and return URL https://studyplan-6332a.firebaseapp.com/__/auth/handler. Owner created/downloaded the Sign in with Apple key and reported saving it directly in Firebase. Agent did not view/copy/store the private key. Firebase Apple provider remains Enabled and the configuration dialog is closed; live sign-in/token revocation remain unverified.
- Support URL and privacy-policy URL saved in App Store Connect. Age rating, privacy disclosures, content rights, export compliance, screenshots, description/reviewer details, and final release decisions still require completion/review; no legal answers were guessed.
- Eight focused branding/account/widget/notification/AI checks passed after updating expected branding; previous full suite passed 20 checks before this string-only rename.
- Upload of version 1.0 build 4 to App Store Connect completed successfully with the same five vendor dSYM warnings. TestFlight had not yet listed the build immediately after upload; processing/availability remains to be confirmed. No public App Review submission/release has occurred. Live Google/Apple sign-in, account deletion with disposable users, offline/relaunch and device interactions remain required before submission.


Candidate: version 1.0, build 4, branch `studyplan-current-app`. Local changes preserved; nothing committed, pushed, uploaded, or submitted by this review.

## Result

Not yet cleared for App Store submission. Automated regressions pass, but paid-team provisioning and a validated distribution archive remain blocked. No review can guarantee the absence of all bugs or Apple approval.

## Verified now

- All 20 automated suites passed: accounts, account removal, AI actions, assistant, Canvas import, Canvas sync, completion feedback, item deletion, notification navigation, onboarding, plan cache, plan integrity, reminders, recurrence, scheduling, session flow, swipe deletion, timer payload, widget assets, and Worker authentication/schema checks. Logs: `/tmp/studyplan-final-checks/` (temporary).
- Scheduler tests include readiness/deadline edits, preserved daily sessions, partial study progress, rollover, unavailable windows, reserve capacity, and randomized feasibility/progress cases.
- Property lists, app/widget privacy manifests, and entitlements parse successfully. Required microphone/speech descriptions are present. Voice recognition requires supported on-device recognition.
- App and widget versions match (1.0 / 4). App icon configuration uses `IgniteBrandIcon`. Widget asset checks pass, including removed Focus/app-blocking references.
- Tracked-text signature scan found no matching private signing keys, OpenAI secret keys, Google OAuth client secrets, GitHub tokens, or Firebase service-account JSON. This is a pattern scan, not proof no secret could exist anywhere/history. Firebase client configuration is not an administrative credential.
- `git diff --check` is clean. No TODO/FIXME, forced `try!`, or `fatalError` matches in app Swift / Worker JS sources.

## Concrete signing blocker

Attempted Product → Archive in native Xcode. Xcode reports:

1. Cannot create an iOS provisioning profile for `com.karthik.StudyPlan`: Personal development teams do not support Sign in with Apple.
2. Existing provisioning profile lacks Sign in with Apple capability.
3. Existing profile lacks `com.apple.developer.applesignin` entitlement.

Xcode → Settings → Apple Accounts currently shows only Karthik Kammari → Personal Team. The project still selects team `79GD4HV8DL` for both targets. A subsequent normal build still displayed the three signing issues; no fresh successful build/archive is claimed from this review. Prior installed Debug builds do not establish distribution readiness.

The enrolled Apple Developer account must be added to Xcode by its owner, then the paid team selected for both app and widget. Verify/register bundle identifiers, App Group, and Sign in with Apple under that team. Preserve the release Apple entitlement; do not remove it to bypass provisioning. If moving to a different team requires identifier/App Group/Firebase migration, resolve that explicitly before building.

Then archive Release, validate in Organizer, and test the actual TestFlight build. No successful archive, Organizer validation, or upload was obtained here.

## Public backend verification remains incomplete

Fresh attempts to retrieve `/privacy`, `/support`, and an unauthenticated POST to `/v3/interpret` returned Cloudflare HTTP 403 / error 1010 from this checking environment. The web reader also could not access the two pages. This is not the expected Worker-level 401 response and does not prove the service is unavailable to every real device; it also cannot establish healthy public access.

Verify privacy/support anonymously from an ordinary browser/network and test AI from the signed-in release build. Confirm unauthenticated calls are denied by the deployed Worker and valid disposable-user calls succeed. Local Worker tests passed, but are not a live deployment test. The prepared `Cloudflare/site-pages.js` privacy update includes Apple on-device AI and differs from the committed version; this review did not deploy it. Confirm the live policy matches the final app before listing it.

## Acceptance tests still required before submission

Use a disposable account, not the owner's plan, for Google and Apple sign-in, persisted launch, private sync, online AI consent, account deletion, interruption/retry, and prevention of deleted-data restoration. Verify Apple/Firebase production configuration for the paid team. Account deletion code includes Apple token revocation, but this review did not complete a live deletion.

On the final TestFlight build check notification tap/deep link on a locked phone; reminder preview and current icon; timer pause/save from Live Activity; timer sheet swipe-down/cancel/reopen; row swipe/edit/cancel; long titles and large Dynamic Type; VoiceOver labels; keyboard Done; and offline/relaunch behavior. Source checks do not measure touch smoothness, haptic feel, or every visual layout. No full interactive device pass was completed in this review.

Complete App Store Connect privacy disclosures, age rating, final screenshots, support/privacy URLs, export compliance, and reviewer access instructions using the account holder's accurate answers. The app collects account and optional synced/AI content; do not claim Data Not Collected. Do not advertise instant Canvas push, universal Canvas support, unlimited AI, GPT, or guaranteed grades. Confirm build 4 has not already been uploaded; increment app and widget together if it has.

## Official references checked

- https://developer.apple.com/app-store/review/guidelines/
- https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion/
- https://developer.apple.com/news/upcoming-requirements/?id=04282026a

Apple requires review-complete functionality, appropriate login choices/privacy disclosure, and in-app account deletion when account creation is supported. These source/code checks cannot guarantee App Review acceptance.

## Paid-team / App Group follow-up

The owner selected paid team `88NPT883T2` for Debug and Release on both targets. Replaced the unavailable old App Group with `group.com.karthikkammari.StudyPlan.shared` in all three entitlement files and the app, widget, and shared timer constants. Updated the handoff reference. Consistency validation, timer payload, widget assets, session flow, and whitespace checks passed. Existing unrelated local edits were preserved.

Registration/provisioning is not yet verified: Xcode now explicitly reports the separate app bundle identifier `com.karthik.StudyPlan` cannot be registered to this team because it is unavailable. This prevents finishing signing/archive verification. The app bundle identifier and Firebase/Google configuration were not changed as part of the App Group update. Resolve that coordinated identifier migration before retrying paid-team provisioning. Do not delete the currently installed app or its data as a troubleshooting step.

## Bundle identity migration in progress

Changed both Debug and Release app identifiers to `com.karthikkammari.StudyPlanApp`, and widget identifiers to `com.karthikkammari.StudyPlanApp.StudyPlanWidget`. Debug now uses the same Apple-enabled entitlement file as Release. Paid team and new shared App Group remain consistent. The handoff identifiers were updated. Native Release archive compilation was started.

Firebase console is currently blocked because the browser default is an under-18 school Workspace account. The owner must open the existing StudyPlan project with its authorized owning account. No access restriction was bypassed. The existing GoogleService-Info.plist and callback are intentionally unchanged pending a genuine new Firebase iOS app registration and downloaded configuration. Do not release this intermediate build: Firebase BUNDLE_ID still refers to the previous app identity. Preserve the existing Firebase project/auth users/cloud data; do not delete the old app registration, project, or installed app. The new bundle identity is a separate app installation and does not automatically inherit the old app's local data or Keychain items.


## Additional branding and regression audit

- All 20 existing checks passed on October 26: accounts/removal, AI actions/assistant/worker, Canvas import/sync, completion feedback, deletion, notification navigation/reminders, onboarding, plan cache/integrity/scheduling, recurrence, session flow, swipe delete, timer payload, and widget assets. Logs: `/tmp/ignite-final-checks`.
- Removed two obsolete duplicate widget display-name settings from the Xcode project. Main app and widget built product display names both read `Ignite`. Internal executable/bundle names still use StudyPlan; these are distinct from the displayed app name.
- Swift string and plist audit found remaining StudyPlan references in compatibility identifiers, saved-data keys, asset names, error domains, project names, Firebase configuration, and the existing backend URL. These were intentionally retained to avoid disrupting saved plans, widget communication, authentication, and service access. No remaining user-facing StudyPlan copy was found in the audited app/widget Swift strings or localized resources. This is source-level coverage, not proof of every runtime screen.
- Plists and project syntax validate. `git diff --check` passed.
- Requested a fresh Xcode build. Xcode returned to its Running status, but the Mac locked before the build report could be inspected; final build-report verification remains pending.
- Phone was visible in App Library rather than Ignite. Full manual feature/visual verification remains pending, particularly live Apple/Google sign-in, cross-device cloud sync, disposable account deletion, notification navigation, and gesture/Live Activity checks. No owner account/data was deleted.
- Changes were not committed, pushed, or uploaded as a replacement TestFlight build during this audit. Previously uploaded build 4 does not automatically receive later local edits.
