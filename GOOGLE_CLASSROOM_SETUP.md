# Google Classroom setup — November 6, 2026

Implementation is read-only and manual. No live account has been authorized or verified yet.

## Owner configuration

Use the existing Google Cloud project behind Firebase `studyplan-6332a` and Ignite's existing iOS OAuth client. Do not create a second Firebase project or replace the app's GoogleService-Info file.

1. Enable Google Classroom API (`classroom.googleapis.com`) under APIs & Services.
2. In Google Auth Platform, configure Data Access for:
   - `https://www.googleapis.com/auth/classroom.courses.readonly`
   - `https://www.googleapis.com/auth/classroom.coursework.me.readonly`
3. Use accurate Ignite branding, published privacy policy, support contact and authorized domains. If the OAuth app remains in Testing, add consenting test users. School accounts may need administrator approval independently.
4. Follow Google's verification requirements before public distribution using sensitive scopes; do not bypass unverified-app warnings or claim verification has occurred.
5. On iPhone, sign into Ignite with the Google account used for Classroom. Open Calendar options → Import Google Classroom or Settings → Import Google Classroom. Approve read-only permissions yourself. Review items and import.

## Current behavior

- Student's active classes only. Only own submission states, no classmates' records/rosters or grade fields.
- Turned-in items excluded; returned work remains available because returned does not always mean finished.
- Due dates/times converted from Classroom UTC. Undated coursework is counted but excluded rather than assigned an invented deadline.
- Upcoming items shown first; past deadlines optional. Choose existing calendars, assignment/quiz/test and preparation minutes. Matching calendars suggested; unmatched classes become their own calendars.
- Stable source IDs include Google account/course/item to prevent duplicate imports. Editing an imported event preserves its source ID. Import again retrieves new items; it does not overwrite existing user edits or automatically update submissions/completion.
- Classroom permission is requested only when user taps Connect & review. Birthday gate still precedes authentication. OAuth tokens stay managed by Google Sign-In, not placed in synced plans or AI requests.
- Manual refresh only; no push/background Classroom syncing promised. Revoke Google access using Google Account connections. Existing imports remain until deleted.

## Remaining verification

Run against a consenting student account after API and consent setup. Verify cancellation, administrator rejection, denied scopes, pagination, no-class response, actual course matching, turned-in exclusion, duplicate reimport, and sign-out isolation. Mock/source checks and native build do not replace that live verification.

References:
- https://developers.google.com/workspace/classroom/guides/auth
- https://developers.google.com/workspace/classroom/reference/rest/v1/courses/list
- https://developers.google.com/workspace/classroom/reference/rest/v1/courses.courseWork/list
- https://developers.google.com/workspace/classroom/reference/rest/v1/courses.courseWork.studentSubmissions/list
