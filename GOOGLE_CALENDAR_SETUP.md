# Google Calendar connection

Implemented locally November 8, 2026. Not uploaded to TestFlight.

## Setup before a real connection test

1. In Google Cloud project `studyplan-6332a`, enable Google Calendar API.
2. Add `https://www.googleapis.com/auth/calendar.readonly` to the OAuth consent configuration. Keep the existing iOS client and Firebase configuration.
3. While OAuth is in Testing, add consenting test users. Public distribution may require Google verification. School-managed accounts may need administrator approval.
4. Sign into Ignite with Google. Accept the Calendar connection offer, or open Settings → Google Calendar (also available from Calendar options).
5. Grant Calendar read-only permission in Google's screen. Check that a known event appears, move it in Google, and refresh Ignite. Confirm it moves without duplicating and that busy time changes remaining study sessions. Cancel the event and refresh; only that linked event should disappear. Check recorded work remains unchanged.

## Behavior and boundaries

- Read-only. Google event edits happen in Google Calendar; deleting one in Ignite hides it from future imports.
- Imports accessible calendars, from 30 days ago through the next year. Repeating events are expanded in that range.
- Busy events reserve time. Free events and working locations do not. Declined invitations are skipped.
- Automatic checks while open are roughly once a minute, subject to connection speed. Background refresh is scheduled at iOS's discretion. A notification is sent when a successful update changes the study schedule, if notifications are permitted.
- No instant closed-app updates yet. That requires secure server authorization/token storage, Google watch-channel webhooks and renewal, durable incremental synchronization, and APNs delivery.
- Tokens stay managed by Google Sign-In. Imported titles/times are saved with the user's plan and its existing private sync; no automatic sharing with online AI.
- Full snapshots currently protect against partial imports; stable identities prevent duplicate events. Sync-token optimization remains future work.

## Verification status

Calendar parsing/merge and session-flow regression checks pass. Full build and live OAuth status must be checked independently. Do not treat automated checks as proof that a real Google account connected successfully.

References: https://developers.google.com/identity/sign-in/ios/api-access and https://developers.google.com/workspace/calendar/api/auth
