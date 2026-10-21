# StudyPlan accounts

Firebase project: `studyplan-6332a`. Apple app bundle ID: `com.karthik.StudyPlan`.
The project uses the Spark plan. Google Analytics and optional Gemini integration
were left off. The app links Firebase Authentication, Firestore, and Google's
Sign-In UI using Swift Package Manager.

GoogleService-Info.plist is client configuration, not an administrative credential.
Never add service-account keys, OAuth client secrets, or user tokens to the app.
Google Calendar/Tasks OAuth scopes are not requested by this sign-in integration.

## Private storage

Each account stores one versioned plan document at
`users/<Firebase UID>/state/plan`. Deploy `firestore.rules` when changing its
schema. All other document paths are denied by default. The Firebase Rules
Playground verified: signed-out reads denied, owner reads allowed, and reads of
another account's plan denied.

Snapshots contain classes, deadlines, checklist tasks, study availability and
recorded progress. Connection credentials and live timer state are excluded.
Live timers and generated daily sessions remain local. Per-account files prevent
account switching from mixing local plans. The pre-sign-in guest plan is retained.
Canvas automatic refresh pauses after an account switch; reconnect the correct
Canvas feed before resuming.

A revision check in a Firestore transaction prevents silently replacing a newer
remote plan. Concurrent edits show an explicit plan-selection screen. The app
keeps a local recovery JSON file before applying the selected remote snapshot.
This is whole-plan sync, not field-by-field merging. First sign-in to a new cloud
account asks whether to import the existing guest plan.

## Verification

Run `Checks/check_accounts.py` plus the existing assistant, scheduling, session
flow and Canvas checks. A successful build and rules simulation do not establish
an end-to-end login: first Google sign-in must still be completed on a real device,
then sync and account deletion should be exercised with a disposable test account
before an App Store release.

## First launch

`StudyLaunchView` restores authentication, presents the themed Apple/Google welcome
screen when signed out, resolves any initial plan choice, then shows the animated
walkthrough. The automatic tour is marked as presented locally on first display, so closing
the app midway does not force it to reappear. Completion is also retained per
Firebase UID under `studyplan.walkthrough.v1.<UID>`.
Settings → App walkthrough replays the tour without changing completion flags.
Preview cards are non-interactive demonstrations and never mutate actual tasks.
Reduced Motion disables looping previews. A running session from an older app
version remains reachable until it finishes. `Checks/check_onboarding.py` verifies
these launch routes.

## Release candidate authentication and deletion

Native Apple sign-in is implemented but requires paid Apple capability and Firebase provider setup. Local-only use is available without a provider account. Manual sign-out clears the departing account's managed local cache and connections; its cloud plan remains. Delete account reauthenticates, replaces cloud payload with a minimal retired-UID/time marker, removes local primary/recovery files and connections, revokes Apple authorization when applicable, and deletes Firebase Auth. Network failures expose Finish account deletion. Deploy the matching new rules before testing. The prior Rules Playground checks above apply only to the earlier rules, not this new deletion schema. Use disposable accounts to verify it. See ../APP_STORE_HANDOFF.md.

## October 18 release rules activation

The checked-in deletion-marker rules were published at 3:12 PM America/Chicago. Non-destructive Rules Playground tests confirmed signed-out reads denied, owner reads allowed, reads of another UID denied and direct deletion denied. This validates those specific rule decisions, not successful deletion-marker writes, stale-write prevention against a real retired account, Auth removal or Apple revocation. Finish the disposable-account acceptance tests before release. No real account or study data was deleted.
