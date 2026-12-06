# Google OAuth verification — Ignite

Status November 8, 2026: Website published. Google Calendar API enabled; calendar.readonly saved but unverified. Branding logo/contact/home/privacy saved. First automated branding check failed only because homepage ownership was not registered. Search Console subsequently verified the Firebase homepage using an HTML tag. Google instructs waiting 24 hours after ownership verification before retrying branding. Calendar data-access verification is NOT submitted.

## Prepared website files

`Firebase/hosting/index.html`, `privacy.html`, `support.html`, `ignite.png`, and `Firebase/firebase.json` are deployed on the existing Spark/no-cost project. No browser analytics or tracking SDK is included. Preserve the existing authentication handlers and app identifiers.

Live URLs (both Firebase-provided hosts serve the same pages):
- https://studyplan-6332a.web.app/
- https://studyplan-6332a.web.app/privacy.html
- https://studyplan-6332a.web.app/support.html

Confirm authorized domain ownership in Search Console; do not assume Firebase project ownership alone satisfies Google's verification checks. The hosting domain's old technical project name is retained for compatibility and is not the app's display name.

## Data access inventory

Calendar code requests https://www.googleapis.com/auth/calendar.readonly for calendar list and event reads. No Google event write API is used. Review narrower split read-only scopes before final submission if Google requires them.

The app also implements optional Classroom import using classroom.courses.readonly and classroom.coursework.me.readonly. These are not currently declared on Google's saved Data Access page. A complete app verification must include the scopes actually requested by all distributed features, with real demonstrations and correct justifications. Do not remove OAuth clients used by existing builds solely to simplify review.

## Required real demonstration

Use a consenting test account with non-sensitive demonstration calendar entries. Record the actual app and Google consent flow in English:
1. Show Ignite, its Google sign-in, and Calendar Connect.
2. Show the Google consent screen and its actual OAuth client ID in the authorization URL where possible.
3. Show read-only permission approval (tester completes Google's warning/permission screens).
4. Show imported events in Ignite and a busy event reserving study time.
5. Move a demonstration event in Google; refresh Ignite and show the event updated without a duplicate and the study plan adjusted.
6. Show disconnect controls and privacy information.
7. Include real Classroom sign-in/import functionality if requesting Classroom scopes. Use no student's private grades, classmates' data, or credentials in the video.

Upload a reviewed recording as Unlisted on YouTube and provide the real link. A scripted or generated animation is not evidence that the connection works. Do not invent a video URL or claim a successful import before observing one.

## Submission order

Complete and live-check the website, domain verification, logo/contact details and privacy links. Save draft branding, run Verify branding, resolve failures, then publish verified branding. Prepare Data Access verification only after that, supply precise scope usage and the real video, and review any required policy declarations before submitting. Google makes the approval decision; submission is not approval.

Official references:
https://developers.google.com/identity/protocols/oauth2/production-readiness/brand-verification
https://developers.google.com/identity/protocols/oauth2/production-readiness/sensitive-scope-verification

## Browser preparation status

The current mint Ignite logo was selected and uploaded into the Google Branding form, and developer contact karthikkammari5@gmail.com entered. These draft edits are NOT saved: Save remains disabled while required app-domain fields are missing. No verification request has been submitted. Current Firebase Hosting console shows Get started; the setup wizard only provides CLI install/init/deploy instructions. Await the user's domain choice before choosing a final home/privacy URL.

## Current domain requirement discovered

Google's current OAuth remediation instructions explicitly require a Search Console Domain Property verified using a DNS TXT record, rather than a URL-prefix/site property:
https://support.google.com/cloud/answer/13804266?hl=en (read November 8, 2026).

A Firebase-provided web.app/firebaseapp.com address can host the prepared pages but does not give this account access to the provider domain's DNS. Do not promise that HTML-tag or URL-prefix verification will satisfy OAuth review. A user-controlled domain, or an applicable exception confirmed by Google, is needed to proceed with ownership verification. Do not purchase a domain without the user's explicit choice and spending authorization.

Local Firebase CLI installation was attempted with a temporary npm cache but failed because registry.npmjs.org could not resolve in this environment. Browser Cloud Shell startup reached an authorization prompt. No authorization was granted, no credential copied, and no site was deployed. A pending approval question was sent before the DNS limitation was discovered; user was told authorization is not needed yet. Draft branding logo/contact edits remain unsaved until valid website/domain fields are available.

## Website publication completed

Cloud Shell authorized by user. Uploaded only the public website bundle and ran firebase deploy --only hosting --project studyplan-6332a --non-interactive. Firebase reported four files and release complete. Homepage, privacy and support were opened successfully in native Chrome at https://studyplan-6332a.firebaseapp.com/. Both Firebase-provided hostnames serve the site. Branding logo/contact/home/privacy were saved and Google confirmed Branding changes saved. Automated Verify branding is now in progress; no final result yet. Native app privacy/support links and App Store handoff now point at this published policy (source edited; not yet uploaded to TestFlight).

## Search Console ownership confirmed

Search Console displayed Ownership verified, Verification method: HTML tag for https://studyplan-6332a.firebaseapp.com/ under karthikkammari5@gmail.com. The public meta tag is retained in Firebase/hosting/index.html and deployed. This is URL-prefix homepage verification, not a DNS Domain Property and not OAuth approval. The earlier blanket statement that a purchased domain is definitely required was too strong; the relevant actual branding issue was homepage ownership. Retry branding after Google's requested 24-hour propagation window (November 9, 2026 or later), then follow the actual result. If Google separately insists on DNS Domain Property proof, a user-controlled domain may still be needed. No need to purchase one preemptively. The real OAuth usage video and full distributed-scope inventory remain required for data-access review.
