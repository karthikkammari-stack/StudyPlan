# StudyPlan

An iPhone study planner built with SwiftUI. Includes class calendars, deadlines, personal checklist tasks, availability-aware study scheduling, a focus timer, widgets, and a study assistant.

## Open and run

1. Clone this repository to a Mac with Xcode installed.
2. Open `StudyPlan.xcodeproj` and choose the **StudyPlan** scheme.
3. Select an available iPhone simulator and run the app. The app targets iOS 17 or later; use an Xcode release compatible with the project.
4. To run on a physical iPhone, select your own Apple development team in Signing & Capabilities. The app and widget share an App Group; configure a group your development team can use and update its identifiers consistently in the entitlements and shared source. Do not commit temporary signing changes without coordinating with the project owner.

Manual planning works without an AI service or Canvas connection. Configure optional connections in the app. Private connection values are stored in the iOS Keychain and are not included in the repository.

## Optional backend

`Cloudflare/worker.js` contains the current assistant Worker. It uses a Workers AI binding named `AI` and a Cloudflare secret named `STUDYPLAN_ACCESS_KEY`. Configure secrets privately in Cloudflare, never in source files. The current shared-key setup is intended for private prototype testing; public release needs per-user authentication and usage controls.

GPT is not connected yet. The current backend uses Workers AI. A future GPT API key must remain on the backend and must not be embedded in the iPhone app.

Canvas import uses an official private calendar feed, with review before importing. It does not provide unrestricted access to a Canvas account.

## Working together

- Pull the latest changes before starting work.
- Create a separate branch for each change.
- Build the app and widget after changes; open a pull request for review before merging.
- Keep shared Xcode schemes and project files in Git. Personal `xcuserdata` files and build output are ignored.
- Never commit API keys, private calendar feed links, connection keys, passwords, signing certificates, or real student data.

## Checks

The `Checks` folder contains focused assistant, backend, scheduling, and timer regression scripts. The Python checks require Swift command-line tools; the backend check requires Node.js. A build or script passing does not verify on-device microphone, lock-screen, or visual behavior.
