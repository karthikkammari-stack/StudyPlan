import SwiftUI
import GoogleSignIn
import FirebaseAuth
import FirebaseCore

nonisolated enum ClassroomImportPolicy {
    static func dueDate(_ day: [String: Int]?, time: [String: Int]?) -> Date? {
        guard let day, let year = day["year"], let month = day["month"], let date = day["day"] else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = time == nil ? .current : TimeZone(secondsFromGMT: 0)!
        guard let result = utc.date(from: DateComponents(year: year, month: month, day: date,
            hour: time == nil ? 23 : (time?["hours"] ?? 0), minute: time == nil ? 59 : (time?["minutes"] ?? 0), second: time?["seconds"] ?? 0)) else { return nil }
        let parts = utc.dateComponents([.year, .month, .day], from: result)
        return parts.year == year && parts.month == month && parts.day == date ? result : nil
    }
    static func source(account: String, course: String, work: String) -> String {
        "classroom:" + account + ":" + course + ":" + work
    }
}

private struct ClassroomReviewItem: Identifiable {
    var id: String
    var course: String
    var title: String
    var date: Date
    var selected = true
    var kind = DeadlineKind.assignment
    var minutes = 0
    var calendarID: UUID?
}

@MainActor private enum ClassroomReader {
    static let scopes = ["https://www.googleapis.com/auth/classroom.courses.readonly", "https://www.googleapis.com/auth/classroom.coursework.me.readonly"]
    static func read() async throws -> ([ClassroomReviewItem], Int) {
        guard IgniteAgeAccess.allowed, let account = Auth.auth().currentUser,
              let googleID = account.providerData.first(where: { $0.providerID == "google.com" })?.uid else {
            throw failure("Sign in to Ignite with the Google account you use for Classroom first. This import does not change your Ignite account.")
        }
        guard let clientID = FirebaseApp.app()?.options.clientID, !clientID.isEmpty else {
            throw failure("Google sign-in is not configured in this build.")
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        let user: GIDGoogleUser
        if let current = GIDSignIn.sharedInstance.currentUser { user = current }
        else { user = try await GIDSignIn.sharedInstance.restorePreviousSignIn() }
        guard user.userID == googleID else { throw failure("Use the same Google account for Ignite and Classroom. No data was imported.") }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              var presenter = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { throw failure("Reopen Ignite and try again.") }
        while let next = presenter.presentedViewController { presenter = next }
        let missing = scopes.filter { !(user.grantedScopes ?? []).contains($0) }
        if !missing.isEmpty { _ = try await user.addScopes(missing, presenting: presenter) }
        guard let current = GIDSignIn.sharedInstance.currentUser, current.userID == googleID else { throw failure("The Google account changed. Reopen this import.") }
        let refreshed = try await current.refreshTokensIfNeeded()
        let token = refreshed.accessToken.tokenString
        let courses = try await pages(path: "courses", list: "courses", query: ["studentId": "me", "courseStates": "ACTIVE", "fields": "courses(id,name),nextPageToken"], token: token)
        var result: [ClassroomReviewItem] = []
        var noDate = 0
        for course in courses {
            try Task.checkCancellation()
            guard let id = course["id"] as? String, id.allSatisfy({ $0.isNumber }), let name = course["name"] as? String else { continue }
            let work = try await pages(path: "courses/\(id)/courseWork", list: "courseWork", query: ["fields": "courseWork(id,title,dueDate,dueTime),nextPageToken"], token: token)
            let submissions = try await pages(path: "courses/\(id)/courseWork/-/studentSubmissions", list: "studentSubmissions", query: ["userId": "me", "fields": "studentSubmissions(courseWorkId,state),nextPageToken"], token: token)
            let turnedIn = Set(submissions.filter { ($0["state"] as? String) == "TURNED_IN" }.compactMap { $0["courseWorkId"] as? String })
            for item in work {
                guard let workID = item["id"] as? String, !turnedIn.contains(workID), let title = item["title"] as? String else { continue }
                guard let date = ClassroomImportPolicy.dueDate(item["dueDate"] as? [String: Int], time: item["dueTime"] as? [String: Int]) else { noDate += 1; continue }
                result.append(ClassroomReviewItem(id: ClassroomImportPolicy.source(account: googleID, course: id, work: workID), course: name, title: title, date: date))
            }
        }
        guard Auth.auth().currentUser?.uid == account.uid else { throw failure("Your Ignite account changed. Load Classroom again before importing.") }
        return (result.sorted { $0.date < $1.date }, noDate)
    }
    private static func pages(path: String, list: String, query: [String: String], token: String) async throws -> [[String: Any]] {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        var all: [[String: Any]] = [], page = ""
        var seen = Set<String>()
        for _ in 0..<100 {
            try Task.checkCancellation()
            var url = URLComponents(string: "https://classroom.googleapis.com/v1/" + path)!
            var values = query
            values["pageSize"] = "100"
            if !page.isEmpty { values["pageToken"] = page }
            url.queryItems = values.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            var request = URLRequest(url: url.url!)
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw failure("Google Classroom returned an unreadable response. Try again.") }
            guard http.statusCode == 200 else {
                switch http.statusCode {
                case 401: throw failure("Your Google permission expired. Sign in again and retry.")
                case 403: throw failure("Google Classroom access was denied. The project owner must enable the Classroom API and read-only OAuth scopes. Your school may also need to approve Ignite.")
                case 429: throw failure("Google Classroom is limiting requests. Wait a little and retry.")
                default: throw failure("Google Classroom could not load (HTTP \(http.statusCode)). Your saved plan has not changed.")
                }
            }
            guard data.count <= 5_000_000, let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw failure("Google Classroom returned an invalid response.") }
            if let items = object[list] as? [[String: Any]] { all += items }
            else if object[list] != nil { throw failure("Google Classroom returned an unexpected format.") }
            guard let next = object["nextPageToken"] as? String, !next.isEmpty else { return all }
            guard seen.insert(next).inserted else { throw failure("Google Classroom repeated a page. Retry instead of importing an incomplete list.") }
            page = next
        }
        throw failure("This Classroom account has too many pages for one import. Nothing was imported.")
    }
    static func failure(_ text: String) -> NSError { NSError(domain: "Ignite.Classroom", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
}

struct GoogleClassroomImportView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject private var account = StudyAccount.shared
    @State private var items: [ClassroomReviewItem] = []
    @State private var busy = false
    @State private var verified = false
    @State private var message: String?
    @State private var undated = 0
    @State private var showPast = false
    @State private var loadedAccount: String?
    @State private var loadTask: Task<Void, Never>?
    private var eligibleIndices: [Int] { items.indices.filter { showPast || items[$0].date >= dayStart(Date()) } }
    private var selectedCount: Int { eligibleIndices.filter { items[$0].selected }.count }
    var body: some View {
        ReferenceForm {
            ReferenceFormSection("Google Classroom") {
                Text("Bring your coursework into Ignite").font(.title2.weight(.semibold))
                Text("Use the same Google account for Ignite and Classroom. You’ll approve read-only access to your classes and your own coursework. Google’s permission includes grades, but Ignite does not request grade fields, rosters, files, or classmates’ work.").font(.subheadline)
                Text("Load and review before importing. No changes are made in Google Classroom. Nothing from this importer is sent to online AI. Imported titles and deadlines become part of your plan and sync if account sync is enabled. Optional assistant schedule sharing can later include imported titles.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                Button(busy ? "Loading Classroom…" : "Connect & review coursework") { load() }
                    .buttonStyle(ReferencePrimaryButton()).disabled(busy)
                if busy { ProgressView().tint(ReferenceStyle.orange) }
                if let message { Text(message).font(.subheadline).foregroundStyle(ReferenceStyle.orange) }
                Link("Manage Google permissions", destination: URL(string: "https://myaccount.google.com/connections")!)
                Text("Revoke Classroom access from your Google Account. Revoking Ignite’s Google access may require signing in again. Importing is manual in this version; Google Classroom links cannot be pasted into the Canvas feed field.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
            if verified {
                ReferenceFormSection("Review coursework") {
                    Label("Classroom loaded successfully", systemImage: "checkmark.shield.fill").foregroundStyle(ReferenceStyle.orange)
                    Toggle("Include past deadlines", isOn: $showPast)
                    Text("\(undated) items have no due date and are excluded. Turned-in items and previously imported items are excluded. Returned work remains available for your review.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                    ForEach(eligibleIndices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle(isOn: $items[index].selected) { Text(items[index].title).font(.headline).fixedSize(horizontal: false, vertical: true) }.tint(ReferenceStyle.orange)
                            Text(items[index].course + " · " + items[index].date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                            CalendarSelector(calendars: store.data.classes, selection: $items[index].calendarID)
                            Picker("Import as", selection: $items[index].kind) {
                                Text("Assignment").tag(DeadlineKind.assignment)
                                Text("Quiz").tag(DeadlineKind.quiz)
                                Text("Test").tag(DeadlineKind.test)
                            }
                            if items[index].kind.needsStudy { ReferenceEventDuration(minutes: $items[index].minutes, maximum: 12000, title: "Total preparation") }
                        }.padding(.vertical, 8)
                    }
                    if eligibleIndices.isEmpty { Text("No new dated coursework to import.") }
                    Button("Import \(selectedCount) items") { apply() }.buttonStyle(ReferencePrimaryButton()).disabled(selectedCount == 0 || busy)
                }
            }
        }.navigationTitle("Google Classroom")
            .onDisappear { loadTask?.cancel() }
            .onChange(of: account.accountIdentifier) { _, _ in loadTask?.cancel(); items = []; verified = false }
    }
    private func load() {
        busy = true; verified = false; message = nil; items = []
        let accountID = account.accountIdentifier
        loadTask = Task { @MainActor in
            defer { busy = false }
            do {
                let (loaded, skipped) = try await ClassroomReader.read()
                try Task.checkCancellation()
                guard account.accountIdentifier == accountID else { return }
                let imported = Set(store.data.events.compactMap(\.classroomSourceKey))
                items = loaded.filter { !imported.contains($0.id) }.map { item in
                    var value = item
                    value.calendarID = CanvasImportFormatting.matchingCalendar(course: item.course, calendars: store.data.classes, title: item.title)
                    return value
                }
                undated = skipped; loadedAccount = accountID; verified = true
            } catch is CancellationError { }
            catch { message = (error as NSError).domain == "Ignite.Classroom" ? error.localizedDescription : "Could not load Classroom. Check your connection and Google permissions, then retry. No items were imported." }
        }
    }
    private func apply() {
        guard IgniteAgeAccess.allowed, loadedAccount != nil, account.accountIdentifier == loadedAccount else { message = "Your account changed. Load Classroom again."; return }
        var imported = Set(store.data.events.compactMap(\.classroomSourceKey))
        var count = 0
        for index in eligibleIndices where items[index].selected {
            let item = items[index]
            guard imported.insert(item.id).inserted else { continue }
            let calendarID: UUID
            if let id = item.calendarID, store.data.classes.contains(where: { $0.id == id }) { calendarID = id }
            else if let match = store.data.classes.first(where: { $0.name.caseInsensitiveCompare(item.course) == .orderedSame }) { calendarID = match.id }
            else {
                let calendar = SchoolClass(name: item.course, color: ClassColor.allCases[store.data.classes.count % ClassColor.allCases.count])
                store.data.classes.append(calendar); calendarID = calendar.id
            }
            var event = Deadline(classID: calendarID, kind: item.kind, title: item.title, date: item.date, studyMinutes: item.kind.needsStudy ? item.minutes : 0)
            event.classroomSourceKey = item.id
            event.studyReadiness = item.kind.needsStudy ? "ready" : nil
            store.data.events.append(event); count += 1
        }
        store.data.replanNeeded = true; store.replan()
        items = []; verified = false; message = "Imported \(count) items. Your plan is updated."
    }
}
