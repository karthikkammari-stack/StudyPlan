# StudyPlan

An iPhone study planner built with SwiftUI. Includes class calendars, deadlines, personal checklist tasks, availability-aware study scheduling, a focus timer, widgets, and a study assistant.

## Open and run

1. Clone this repository to a Mac with Xcode installed.
2. Open `StudyPlan.xcodeproj` and choose the **StudyPlan** scheme.
3. Select an available iPhone simulator and run the app. The app targets iOS 17 or later; use an Xcode release compatible with the project.
4. To run on a physical iPhone, select your own Apple development team in Signing & Capabilities. The app and widget share an App Group; configure a group your development team can use and update its identifiers consistently in the entitlements and shared source. Do not commit temporary signing changes without coordinating with the project owner.

Manual planning works without an AI service or Canvas connection. Configure optional connections in the app. Private connection values are stored in the iOS Keychain and are not included in the repository.

## Optional backend

The staged release backend is `Cloudflare/worker.js`, bundled with `site-pages.js` using `wrangler.jsonc`. It uses Cloudflare Workers AI (Meta Llama), Firebase ID-token verification, and account/network rate-limit bindings. The app requires explicit online-sharing consent. No shared connection key is used by the release candidate. This backend is prepared locally and is not yet verified deployed; see [release handoff](APP_STORE_HANDOFF.md) before activation. GPT is not currently connected.

Canvas import uses an official private calendar feed, with review before importing. It does not provide unrestricted access to a Canvas account.

## Working together

- Pull the latest changes before starting work.
- Create a separate branch for each change.
- Build the app and widget after changes; open a pull request for review before merging.
- Keep shared Xcode schemes and project files in Git. Personal `xcuserdata` files and build output are ignored.
- Never commit API keys, private calendar feed links, connection keys, passwords, signing certificates, or real student data.

## Checks

The `Checks` folder contains focused assistant, backend, scheduling, and timer regression scripts. The Python checks require Swift command-line tools; the backend check requires Node.js. A build or script passing does not verify on-device microphone, lock-screen, or visual behavior.
