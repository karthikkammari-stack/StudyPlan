import SwiftUI
import Combine
import FirebaseCore
import FirebaseAuth
import GoogleSignIn
import UserNotifications
import BackgroundTasks

@MainActor final class GoogleCalendarSync: ObservableObject {
    static let shared = GoogleCalendarSync()
    static let scope = "https://www.googleapis.com/auth/calendar.readonly"
    @Published private(set) var busy = false
    @Published private(set) var status = "Connect Google Calendar to keep your study plan around your events."
    @Published private(set) var lastSync: Date?
    private var lastAttempt: Date?
    private var currentAccountID: String?
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 60
        return URLSession(configuration: configuration)
    }()
    private var account: FirebaseAuth.User? { FirebaseAppReady.user }
    private var preference: String? { account.map { "ignite.google-calendar.\($0.uid)" } }
    var connected: Bool { preference.map { UserDefaults.standard.bool(forKey: $0) } ?? false }

    func shouldOfferConnection() -> Bool {
        guard let account, account.providerData.contains(where: { $0.providerID == "google.com" }), !connected else { return false }
        let key = "ignite.google-calendar.prompt.\(account.uid)"
        guard !UserDefaults.standard.bool(forKey: key) else { return false }
        UserDefaults.standard.set(true, forKey: key); return true
    }
    func connect() async {
        guard IgniteAgeAccess.allowed, !busy, let account,
              let googleID = account.providerData.first(where: { $0.providerID == "google.com" })?.uid else {
            status = "Sign into Ignite with your Google account first."; return
        }
        busy = true; defer { busy = false }
        do {
            status = "Restoring your Google sign-in…"
            let user = try await googleUser(googleID, interactive: true)
            try Task.checkCancellation()
            if !(user.grantedScopes ?? []).contains(Self.scope) {
                guard let presenter = presenter() else { throw failure("Open Ignite and try connecting again.") }
                status = "Waiting for Google’s permission screen. Complete it to continue."
                _ = try await GoogleCalendarAwait.run(seconds: 180, message: "Google’s permission screen did not finish. Close it and tap Connect again.") {
                    try await user.addScopes([Self.scope], presenting: presenter)
                }
            }
            try Task.checkCancellation()
            guard FirebaseAppReady.user?.uid == account.uid, IgniteAgeAccess.allowed,
                  let current = GIDSignIn.sharedInstance.currentUser, current.userID == googleID,
                  (current.grantedScopes ?? []).contains(Self.scope) else { throw failure("Calendar access was not granted. Your plan is unchanged.") }
            UserDefaults.standard.set(true, forKey: "ignite.google-calendar.\(account.uid)")
        } catch { status = message(error); return }
        // The busy guard intentionally resets before refresh.
        busy = false
        await refresh(force: true)
    }
    func scheduleBackgroundRefresh() {
        guard IgniteAgeAccess.allowed, connected else { return }
        let request = BGAppRefreshTaskRequest(identifier: CanvasAutoSync.taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
    func refresh(force: Bool = false) async {
        guard connected, IgniteAgeAccess.allowed, !busy,
              !StudyAccount.shared.preparingPlan, !StudyAccount.shared.needsPlanChoice, !StudyAccount.shared.hasConflict,
              let account, let googleID = account.providerData.first(where: { $0.providerID == "google.com" })?.uid else { return }
        if currentAccountID != account.uid { currentAccountID = account.uid; lastSync = UserDefaults.standard.object(forKey: "ignite.google-calendar.last-sync.\(account.uid)") as? Date; lastAttempt = nil }
        if !force, let lastAttempt, Date().timeIntervalSince(lastAttempt) < 60 { return }
        busy = true; lastAttempt = Date(); defer { busy = false }
        let store = StudyStore.shared
        guard store.errorMessage == nil else { status = "Resolve the storage warning before syncing Calendar."; return }
        do {
            status = "Checking your Google account…"
            let user = try await googleUser(googleID)
            guard (user.grantedScopes ?? []).contains(Self.scope) else { throw failure("Calendar permission is missing. Tap Connect to grant it again.") }
            status = "Refreshing Google Calendar authorization…"
            let refreshed = try await GoogleCalendarAwait.run(seconds: 20, message: "Google authorization timed out. Check your connection, then reconnect Google Calendar.") { try await user.refreshTokensIfNeeded() }
            let token = refreshed.accessToken.tokenString
            try Task.checkCancellation()
            status = "Loading your calendar list…"
            let now = Date(), lower = dayAdding(-30, to: dayStart(Date())), upper = dayAdding(366, to: dayStart(Date()))
            let calendars = try await pages(path: "users/me/calendarList", query: ["fields": "items(id,summary,selected,deleted),nextPageToken"], token: token)
            var snapshot: [GoogleCalendarEvent] = []
            for (index, calendar) in calendars.enumerated() {
                status = "Loading calendar \(index + 1) of \(calendars.count)…"
                try Task.checkCancellation()
                guard calendar["deleted"] as? Bool != true, let id = calendar["id"] as? String else { continue }
                let name = calendar["summary"] as? String ?? "Google Calendar"
                let encoded = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                guard !encoded.isEmpty else { throw failure("Google returned an unsupported calendar identifier.") }
                let format = ISO8601DateFormatter()
                let objects = try await pages(path: "calendars/\(encoded)/events", query: ["singleEvents":"true", "showDeleted":"false", "timeMin":format.string(from: lower), "timeMax":format.string(from: upper), "fields":"items(id,summary,status,start,end,transparency,eventType,htmlLink,attendees(self,responseStatus)),nextPageToken"], token: token)
                snapshot += objects.compactMap { GoogleCalendarPolicy.event($0, calendarID: id, name: name) }
                guard snapshot.count <= 10000 else { throw failure("This account has too many events to sync safely. Your saved plan is unchanged.") }
            }
            guard IgniteAgeAccess.allowed, FirebaseAppReady.user?.uid == account.uid, connected,
                  GIDSignIn.sharedInstance.currentUser?.userID == googleID, store.accountID == account.uid, store.errorMessage == nil else { return }
            try Task.checkCancellation()
            status = "Updating your study plan…"
            let previous = store.data.googleCalendarSnapshot ?? []
            if store.data.googleCalendarSnapshot == nil || GoogleCalendarPolicy.changed(previous, snapshot) {
                let oldPlan = store.plan().blocks
                GoogleCalendarMerge.apply(snapshot, to: &store.data)
                store.replan()
                if store.errorMessage != nil { status = "Calendar was received but your updated plan could not be saved. Resolve the storage warning before closing Ignite."; return }
                if lastSync != nil, store.errorMessage == nil { await notifyChange(previous: previous, snapshot: snapshot, before: oldPlan, after: store.plan().blocks, store: store) }
            }
            lastSync = now; UserDefaults.standard.set(now, forKey: "ignite.google-calendar.last-sync.\(account.uid)")
            status = "Updated \(snapshot.count) events. Busy events are included in your study plan."
        } catch is CancellationError { }
        catch { status = message(error) + " Your saved calendar and study history are unchanged." }
    }
    func disconnect() {
        guard let preference else { return }
        UserDefaults.standard.set(false, forKey: preference)
        let store = StudyStore.shared
        // Keep imported events visible, but stop reserving their time. Reconnect reactivates them.
        for i in store.data.events.indices where store.data.events[i].googleCalendarSourceKey != nil { store.data.events[i].googleCalendarBusy = false }
        store.data.googleCalendarSnapshot = nil
        store.replan(); status = "Automatic Google Calendar sync is off. Saved events remain visible."
        objectWillChange.send()
    }
    private func googleUser(_ googleID: String, interactive: Bool = false) async throws -> GIDGoogleUser {
        guard let clientID = FirebaseApp.app()?.options.clientID, !clientID.isEmpty else {
            throw failure("Google Calendar sign-in is not configured in this build.")
        }
        // Firebase can restore independently of Google Sign-In after a cold launch.
        // Initialize before both restore and addScopes: Google raises an Objective-C exception otherwise.
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        var restored = GIDSignIn.sharedInstance.currentUser
        if restored == nil {
            do {
                restored = try await GoogleCalendarAwait.run(seconds: 15, message: "Google sign-in could not be restored. Tap Connect to sign in again.") {
                    try await GIDSignIn.sharedInstance.restorePreviousSignIn()
                }
            } catch {
                try Task.checkCancellation()
                guard interactive else { throw error }
            }
        }
        if restored == nil, interactive {
            guard let presenter = presenter() else { throw failure("Open Ignite and tap Connect again.") }
            status = "Sign in with the Google account you use for Ignite."
            let result = try await GoogleCalendarAwait.run(seconds: 180, message: "Google sign-in did not finish. Close its screen and try connecting again.") {
                try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            }
            restored = result.user
        }
        try Task.checkCancellation()
        guard let user = restored, user.userID == googleID else { throw failure("Use the Google account connected to Ignite. No events were imported.") }
        return user
    }
    private func pages(path: String, query: [String: String], token: String) async throws -> [[String: Any]] {
        var all: [[String: Any]] = [], page = "", seen = Set<String>()
        for _ in 0..<100 {
            try Task.checkCancellation()
            var url = URLComponents(string: "https://www.googleapis.com/calendar/v3/" + path)!
            var values = query; values["maxResults"] = path == "users/me/calendarList" ? "250" : "2500"; if !page.isEmpty { values["pageToken"] = page }
            url.queryItems = values.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            var request = URLRequest(url: url.url!); request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            let (bytes, response) = try await GoogleCalendarAwait.run(seconds: 30, message: "Google Calendar took too long to respond. Check your connection and try again.") { [session] in try await session.data(for: request) }
            guard let response = response as? HTTPURLResponse else { throw failure("Google Calendar did not respond.") }
            guard response.statusCode == 200 else {
                if response.statusCode == 403 { throw failure("Calendar access was denied. Enable Calendar API and its read-only consent scope; school accounts may also require administrator approval.") }
                if response.statusCode == 401 { throw failure("Google Calendar authorization expired. Reconnect Calendar.") }
                throw failure("Google Calendar is temporarily unavailable. Try again later.")
            }
            guard let object = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { throw failure("Google Calendar returned an unreadable response.") }
            all += object["items"] as? [[String: Any]] ?? []
            guard all.count <= 10000 else { throw failure("Too many calendar entries. Your saved plan was not changed.") }
            guard let next = object["nextPageToken"] as? String, !next.isEmpty else { return all }
            guard seen.insert(next).inserted else { throw failure("Google Calendar repeated a page. Try again later.") }
            page = next
        }
        throw failure("Google Calendar returned too many pages. Your saved plan was not changed.")
    }
    private func notifyChange(previous: [GoogleCalendarEvent], snapshot: [GoogleCalendarEvent], before: [StudyBlock], after: [StudyBlock], store: StudyStore) async {
        let signature: ([StudyBlock]) -> [String] = { $0.map { "\($0.eventID):\($0.date.timeIntervalSince1970):\($0.minutes):\($0.topicID?.uuidString ?? "")" }.sorted() }
        guard signature(before) != signature(after) else { return }
        let old = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let changed = snapshot.filter { old[$0.id] != $0 }
        let content = UNMutableNotificationContent(); content.title = "Your study plan adjusted"
        let showTitles = UserDefaults.standard.object(forKey: "dailyReminderTaskPreview") as? Bool ?? true
        content.body = (showTitles ? changed.first : nil).map { "\($0.title) changed your availability. Your remaining study sessions have been replanned." } ?? "Your calendar changed. Ignite updated your remaining study sessions."
        content.categoryIdentifier = StudyNotificationDelegate.dailyCategory; content.sound = .default
        let center = UNUserNotificationCenter.current(), settings = await center.notificationSettings()
        guard [.authorized, .provisional].contains(settings.authorizationStatus) else { return }
        try? await center.add(UNNotificationRequest(identifier: "ignite.google-calendar.plan-change", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
    }
    private func presenter() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }), var presenter = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { return nil }
        while let next = presenter.presentedViewController { presenter = next }; return presenter
    }
    private func failure(_ text: String) -> NSError { NSError(domain: "Ignite.Calendar", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
    private func message(_ error: Error) -> String { (error as NSError).domain == "Ignite.Calendar" ? error.localizedDescription : "Could not connect to Google Calendar. Check your network and reconnect if needed." }
}

// Avoid querying FirebaseAuth before the pre-auth age gate has configured Firebase.
private enum FirebaseAppReady {
    @MainActor static var user: FirebaseAuth.User? { IgniteAgeAccess.allowed && StudyAccount.shared.configured ? Auth.auth().currentUser : nil }
}

struct GoogleCalendarConnectionView: View {
    @ObservedObject var sync = GoogleCalendarSync.shared
    var body: some View {
        ReferenceEditorScreen(title: "Google Calendar", actionTitle: sync.connected ? "Refresh calendar" : "Connect Google Calendar", canSave: !sync.busy, action: { Task { if sync.connected { await sync.refresh(force: true) } else { await sync.connect() } } }) {
            Text("Your calendar. Your study plan.").font(.title2.bold())
            Text("Connect the Google account used for Ignite once. Events from your accessible calendars appear here, and busy events reserve time before Ignite schedules your remaining study.").foregroundStyle(ReferenceStyle.muted)
            ReferenceFormSection("Connection") {
                if sync.busy { ProgressView().accessibilityLabel("Connecting to Google Calendar") }
                Text(sync.status).fixedSize(horizontal: false, vertical: true)
                if let date = sync.lastSync { Text("Last checked " + date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(ReferenceStyle.muted) }
            }
            ReferenceFormSection("What happens automatically") {
                Label("New, rescheduled, and cancelled events update", systemImage: "arrow.triangle.2.circlepath")
                Label("Busy events block study time", systemImage: "calendar.badge.clock")
                Label("Recorded work and running timers stay yours", systemImage: "checkmark.shield")
                Text("Checks regularly while Ignite is open. Background checks depend on iOS. Instant updates while closed require the server connection, which is not enabled in this version. Shows the previous 30 days and next year, including repeating occurrences.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
            ReferenceFormSection("Your control") {
                Text("Read-only access: Ignite does not edit your Google events. Event titles and times become part of your Ignite plan and private account sync. They are not automatically shared with online AI. Removing a Google event in Ignite hides it from future imports; edit the original in Google Calendar.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                if sync.connected {
                    Button("Reconnect Google account") { Task { await sync.connect() } }.disabled(sync.busy)
                    Button("Disconnect automatic updates", role: .destructive) { sync.disconnect() } }
            }
        }
    }
}


struct GoogleCalendarEventView: View {
    let event: Deadline
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ReferenceEditorScreen(title: "Google Calendar event", actionTitle: "Done", action: { dismiss() }) {
            Text(event.title).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
            IgniteCalendarBadge(name: store.className(event.classID), color: store.color(event.classID))
            Text(event.googleCalendarAllDay == true ? event.date.formatted(date: .complete, time: .omitted) + " · All day" : event.date.formatted(date: .abbreviated, time: .shortened))
            Text(event.googleCalendarBusy == true ? "Busy · Ignite schedules study around this event." : "Free · This event does not block study time.").foregroundStyle(ReferenceStyle.muted)
            if let value = event.googleCalendarURL, let url = URL(string: value) { Link("Edit in Google Calendar", destination: url).buttonStyle(ReferenceSecondaryButtonStyle()) }
            Text("This event stays linked to Google Calendar. Updates there are reflected on Ignite’s next successful sync.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            Button("Hide from Ignite", role: .destructive) { store.deleteEvent(event.id); store.replan(); dismiss() }.disabled(store.data.focus != nil)
        }
    }
}
