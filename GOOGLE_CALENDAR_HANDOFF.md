# Google Calendar integration — November 8, 2026

Applied the prepared integration to Desktop/Ignite after this chat gained writable project access. Original files matched the prepared manifest before replacement. Existing unrelated local edits were retained. No Git commit, push, TestFlight upload, or deployment was performed.

New sources: GoogleCalendarPolicy.swift, GoogleCalendarMerge.swift, GoogleCalendarSync.swift.
Integration points: ContentView models/store/foreground refresh, IgniteApp background refresh, Calendar and Settings connection sheets, onboarding and in-app privacy text. Public privacy policy source updated in Cloudflare/site-pages.js but NOT deployed.

Native Xcode build succeeded at 6:27 PM. The build log includes all three new Calendar sources and contains no compiler error marker. Calendar policy/merge and actual session-flow checks passed. Scheduling and plan-integrity regression checks also passed, including busy-time collisions, readiness, interrupted sessions, and conservation of remaining study minutes.

Pending: Google Cloud Calendar API and consent-scope configuration, real Google authorization/import/update/cancellation test, public policy deployment, Google public-use verification if required. See GOOGLE_CALENDAR_SETUP.md.

This version polls while active and uses best-effort iOS background refresh. It does not provide instant closed-app webhook/APNs automation. Full snapshots with stable identities are used; incremental tokens are not implemented.

Known test maintenance: Checks/check_ui_redesign.py compares model/store bytes to an old pre-integration UI-only backup. Its invariant is intentionally no longer applicable to this feature; do not claim that check passes. Dedicated Calendar and scheduler regression tests cover the intended changes.

## Google Cloud configuration completed

November 8: signed-in Google Cloud project Ignite (`studyplan-6332a`) shows Google Calendar API Status Enabled. Data Access saved `https://www.googleapis.com/auth/calendar.readonly` and displayed Data access changes saved. Scope is not yet verified; no verification submission or fabricated demo video was provided. Real in-app user authorization and event fetch remain untested.

## Physical iPhone test in progress

Karthik's iPhone (iOS 27.2) connected and selected in Xcode. The device build includes all Calendar sources without compiler error markers. Xcode copied and is extracting OS library symbols before launch. In-app OAuth consent/import has not been verified.

Device setup completed. Xcode reports Running Ignite on Karthik's iPhone. Mirrored screen currently shows another app, so actual Ignite screen and Calendar connection are awaiting user interaction. No live Calendar import is claimed.

## Connection freeze diagnosis and fix

Xcode caught NSInvalidArgumentException: No active configuration during GoogleCalendarSync.connect → addScopes after cold launch. Firebase had restored its account, but the Google SDK singleton configuration was absent. GoogleCalendarSync now initializes GIDConfiguration from Firebase options before restore/current-user reuse, with a missing-client-ID error guard. Added bounded async SDK/network waits, late-result suppression, cancellation handling, progress stages, interactive sign-in fallback and a reconnect action. Checks/check_google_calendar_timeout.py passes success/timeout/late-callback/cancellation cases. New device build is underway; live connection still unconfirmed.

## Public website and Google branding preparation

Published Firebase homepage, privacy and support pages; checked each in Chrome. Saved current logo/contact and live firebaseapp.com homepage/privacy URLs in Google Branding. Automated check flagged homepage ownership; Search Console then successfully verified that exact homepage via retained HTML meta tag. Wait the 24 hours Google requested before retrying Branding. Search Console ownership is not OAuth branding/data-access approval. Domain purchase is not yet established as necessary. See GOOGLE_VERIFICATION.md.
