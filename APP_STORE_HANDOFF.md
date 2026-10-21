# StudyPlan App Store handoff

Do not submit until every activation and acceptance item in RELEASE_READINESS.md is complete. Membership alone does not finish the setup.

## After paid enrollment

1. Use the enrolled team in Xcode for the app and widget. Register com.karthik.StudyPlan and its widget identifier and the existing group.com.karthikkammari.StudyPlan App Group under that team. If the new team cannot use these identifiers, coordinate a migration across entitlements, Firebase, shared timer/widget source and Google callback configuration before changing anything.
2. Enable Sign in with Apple on the app identifier. Release already uses StudyPlan/StudyPlanRelease.entitlements; Debug physical builds currently retain Personal Team compatibility. After paid provisioning works, use the Apple-enabled entitlements for physical Debug too. Regenerate profiles; verify app and widget signing with the paid team.
3. In Firebase Authentication, enable Apple. Follow the current Firebase Apple guide for required Apple configuration (Team ID, Key ID, private signing key, and Service ID/return URL where required). Enter private key material only in Apple's/Firebase's authorized consoles, never in this repository or chat. The project's handler URL is https://studyplan-6332a.firebaseapp.com/__/auth/handler. Configure Apple private-email relay if sending email through it.
4. Verify Google provider production settings, support email, bundle ID and URL callback. Do not request Google Calendar/Tasks scopes: current login does not sync those services.
5. Build Release, archive with the enrolled team, run Organizer validation, upload to TestFlight, and perform the live acceptance tests. Only then submit for App Review.

## Backend activation (can precede paid enrollment)

Deploy Firebase/firestore.rules to studyplan-6332a and test owner, non-owner, signed-out, normal revision updates, deletion markers and denied resurrection. No real user's account should be deleted for this test.

Cloudflare/wrangler.jsonc bundles worker.js plus site-pages.js. Required bindings are AI, NETWORK_LIMIT and ACCOUNT_LIMIT; required configuration is FIREBASE_PROJECT_ID and FIREBASE_WEB_API_KEY. The latter is Firebase client configuration, not a service-account key. Configure it privately in Cloudflare using the project's matching client value; verify key restrictions allow the required Identity Toolkit lookup without weakening unrelated protections. Never add admin credentials.

Deploy the complete Worker bundle, not worker.js alone. The app calls /v3/interpret; replacing the old Worker retires /interpret and requires updating prototype installs. Test 401 without a token, a successful disposable-user request, 429 limits and deleted-account denial. Limits are approximate per Cloudflare location, not global daily spending caps; monitor provider usage and billing settings before public release.

Published URLs (200 text/html verified in Cloudflare’s live HTTP tester on October 18; direct Chrome navigation is blocked):
- https://studyplan-assistant.karthikkammari5.workers.dev/privacy
- https://studyplan-assistant.karthikkammari5.workers.dev/support

Verify both publicly without login. Add the privacy URL in App Store Connect; the app already includes an accessible in-app policy. Confirm the policy accurately describes final deployed providers and retention. Keep support contact monitored: karthikkammari5@gmail.com.

## App Store listing draft

Name: StudyPlan (availability must be checked)
Subtitle: Plan your study time
Category suggestion: Productivity or Education, chosen by owner.

Description:
StudyPlan brings deadlines, checklist tasks and study sessions into one place. Organize classes and activities with color-coded calendars, set your daily availability, and break test preparation into manageable sessions. Track study time with a focus timer and see your next steps in a widget. Replan when your day changes and review your progress over the week.

Use the planner on your iPhone without an account, or sign in to sync your private plan. Optional voice input and online study assistance help turn requests into changes you can review before applying. Canvas calendar import currently supports Eanes Canvas feeds; automatic refresh depends on connectivity and iOS background scheduling.

Do not advertise GPT, universal Canvas support, instant Canvas push, unlimited free AI, or guaranteed grades. No ads, subscriptions or purchases are implemented in this candidate; update metadata if that changes.

## App Privacy and age rating

Complete Apple's actual questionnaire after reviewing SDK behavior and final backend configuration. Account name/email and Firebase UID are linked to users; synced study plans and optional AI text/schedule context are user content. Include collection/retention by Firebase, Google and Cloudflare where Apple's definitions require it. Do not select Data Not Collected. App code has no advertising or cross-app tracking; verify included SDK settings before answering tracking questions. Extracted screenshot text can go to optional AI; the current app does not upload the original screenshot or saved voice recordings. Confirm these statements against the final build.

Answer age-rating questions honestly, including AI/chat functionality. Do not claim Kids Category compliance. Confirm content rights, encryption/export-compliance answers, availability countries, price, seller information and legal policy with the account holder; do not guess legal declarations.

## Review information draft

Core planning is available through Continue on this iPhone only. Create a calendar, add a test or task, set availability, and view the generated plan. Settings includes the walkthrough, account controls and privacy information. Optional online AI requires explicit consent and an Apple/Google account. Any schedule-changing proposal requires confirmation. Canvas is optional and restricted to supported Eanes calendar feeds; no school password is requested.

Account deletion is available in Accounts, including during setup/conflicts. It requests provider identity confirmation and supports retry after a network failure. A minimal deletion marker prevents older clients restoring the study payload.

Before submission, supply App Review with reliable access to account-dependent features using an appropriate demo account/mode and clear instructions. Guest mode alone does not demonstrate AI/cloud functionality. Never include a real student's Canvas link or personal credentials in review notes.

Capture screenshots from the final running app at Apple's accepted device sizes. Use fictional sample data, show actual screens, and do not use reference mockups as product screenshots. Populate support/privacy URLs only after they are live. No upload or submission has been performed.

## Activation record

Cloudflare active version 1aab251d: v3 assistant, privacy/support routes, Firebase project/client configuration and both rate-limit bindings deployed. Previous prototype code remains in Cloudflare version history. Old /interpret clients require an app update. Firebase rules were published October 18 at 3:12 PM America/Chicago. Rules Playground verified signed-out and non-owner reads denied, owner reads allowed and direct document deletion denied. Complete deletion and stale-write tests with disposable accounts remain. No real accounts were deleted.
