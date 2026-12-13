import SwiftUI
import UserNotifications
import UIKit

/// Pure preview building, shared by Settings and the scheduled notification.
enum StudyReminderPreview {
    static func summary(data: AppData, blocks: [StudyBlock], on day: Date) -> String {
        let sessions = blocks.filter { sameDay($0.date, day) && data.blockRemaining($0) > 0 }
        let minutes = sessions.reduce(0) { $0 + data.blockRemaining($1) }
        let deadlines = data.events.filter { sameDay($0.date, day) && !($0.kind == .assignment && $0.assignmentDone) }.count
        let tasks = (data.checklistTasks ?? []).filter { $0.isAvailable(on: day) }.count
        let count = sessions.count + deadlines + tasks
        guard count > 0 else { return "Your day is clear. Open Ignite to plan ahead." }
        return "\(minutes) min study · \(count) \(count == 1 ? "item" : "items") today"
    }

    static func body(data: AppData, blocks: [StudyBlock], on day: Date) -> String {
        var lines: [String] = []
        let sessions = blocks.filter { sameDay($0.date, day) }.sorted { $0.date < $1.date }
        for block in sessions {
            guard let event = data.events.first(where: { $0.id == block.eventID }),
                  event.date > dayStart(day), data.blockRemaining(block) > 0 else { continue }
            lines.append("Study: \(event.title) · \(data.blockRemaining(block)) min")
        }
        let deadlines = data.events.filter {
            sameDay($0.date, day) && !($0.kind == .assignment && $0.assignmentDone)
        }.sorted { $0.date < $1.date }
        for event in deadlines {
            lines.append("\(event.kind == .assignment ? "Due" : event.kind.rawValue): \(event.title)")
        }
        for task in (data.checklistTasks ?? []).filter({ $0.isAvailable(on: day) }) {
            lines.append("To-do: \(task.title)")
        }
        guard !lines.isEmpty else { return "Your plan is clear today. Open Ignite to review the week or add a task." }
        let visible = lines.prefix(6).map { "• " + String($0.replacingOccurrences(of: "\n", with: " ").prefix(150)) }
        let extra = lines.count > visible.count ? ["+\(lines.count - visible.count) more in Ignite"] : []
        return (visible + extra).joined(separator: "\n")
    }
}

/// Serial updates prevent an older plan from overwriting a newer reminder queue.
@MainActor enum StudyDailyReminder {
    private static let prefix = "studyplan.daily-reminder."
    private static var revision = 0
    private static var work: Task<Void, Never>?
    private(set) static var lastError: String?
    static func requestRefresh(data: AppData) {
        revision += 1
        let requested = revision
        let previous = work
        previous?.cancel()
        work = Task {
            await previous?.value
            guard requested == revision, !Task.isCancelled else { return }
            do {
                // Coalesce rapid edits instead of rendering thirty cards on every keystroke.
                try await Task.sleep(for: .milliseconds(250))
                try await rebuild(data: data)
                lastError = nil
            } catch is CancellationError { }
            catch { lastError = error.localizedDescription }
        }
    }
    static func refresh(data: AppData) async -> String? {
        requestRefresh(data: data)
        await work?.value
        return lastError
    }
    private static func rebuild(data: AppData) async throws {
        let center = UNUserNotificationCenter.current()
        let existing = await center.pendingNotificationRequests()
        let owned = existing.map(\.identifier).filter {
            ($0 == "studyplan.daily-reminder" || $0.hasPrefix(prefix)) && $0 != prefix + "snooze"
        }
        center.removePendingNotificationRequests(withIdentifiers: owned)
        guard UserDefaults.standard.bool(forKey: "dailyReminderEnabled") else { return }
        let settings = await center.notificationSettings()
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
        let defaults = UserDefaults.standard
        let minute = min(1439, max(0, defaults.object(forKey: "dailyReminderMinute") as? Int ?? 1020))
        let showTasks = defaults.object(forKey: "dailyReminderTaskPreview") as? Bool ?? true
        let now = Date()
        let calendar = Calendar.current
        let plan = Planner.compute(data: data, preserveToday: true, now: now)
        // Date-specific content, refreshed on saves and each app activation.
        // Thirty requests leave room for timer and Reserve alerts.
        for offset in 0..<30 {
            try Task.checkCancellation()
            // Let touches and scrolling run between notification-card renders.
            await Task.yield()
            let day = dayAdding(offset, to: dayStart(now))
            guard let delivery = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day), delivery > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Your study plan"
            content.body = showTasks ? StudyReminderPreview.summary(data: data, blocks: plan.blocks, on: day) : "Open Ignite to review your tasks and study sessions."
            content.sound = .default
            content.threadIdentifier = "studyplan.daily"
            content.categoryIdentifier = StudyNotificationDelegate.dailyCategory
            if showTasks, let attachment = StudyNotificationCard.attachment(data: data, blocks: plan.blocks, date: day, key: String(offset)) {
                content.attachments = [attachment]
                // Keep alert text: an attachment alone is not a visible banner.
            }
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: delivery)
            try await center.add(UNNotificationRequest(identifier: prefix + String(offset), content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
        }
    }
}

struct ReferenceNotificationSettings: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("dailyReminderEnabled") private var enabled = false
    @AppStorage("dailyReminderMinute") private var minute = 1020
    @AppStorage("dailyReminderTaskPreview") private var showTasks = true
    @State private var permission = "Checking…"
    @State private var soundPermission = "Checking…"
    @State private var bannerPermission = "Checking…"
    @State private var lockScreenPermission = "Checking…"
    @State private var busy = false
    @State private var message: String?
    private var time: Binding<Date> {
        Binding(get: { clockDate(minute, on: Date()) }, set: {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
            minute = (parts.hour ?? 17) * 60 + (parts.minute ?? 0)
        })
    }
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Notifications", actionTitle: "Done", dismissTitle: "Close", action: { dismiss() }) {
                ReferenceFormSection("Daily reminder") {
                    Toggle("Remind me daily", isOn: Binding(get: { enabled }, set: { value in Task { await setEnabled(value) } })).disabled(busy)
                    DatePicker("Reminder time", selection: time, displayedComponents: .hourAndMinute)
                    Toggle("Include task preview", isOn: $showTasks)
                    StudyFeatureExplanation("Touch and hold the notification to see its plan card and actions: View today’s plan or Remind me in 15 minutes.", detail: "Touch and hold the notification to see its plan card and actions: View today’s plan or Remind me in 15 minutes. Your iPhone’s Show Previews setting controls what appears while locked.")
                        .font(.caption).foregroundStyle(ReferenceStyle.muted)
                }
                ReferenceFormSection {
                    Button {
                        Task {
                            do { try await StudyNotificationDelegate.sendPreview(data: store.data); message = "Preview scheduled in five seconds. Touch and hold it to see the plan card and buttons." }
                            catch { message = error.localizedDescription }
                        }
                    } label: { Label("Send a preview notification", systemImage: "paperplane") }
                } header: { Text("Try it") } footer: { Text("Uses your current task-preview preference. This does not enable daily reminders.") }
                ReferenceFormSection("Notification preview") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(IgniteAppearance.shared.theme.brandImage).resizable().scaledToFit().frame(width: 24, height: 24).clipShape(RoundedRectangle(cornerRadius: 6))
                            Text("Ignite · " + clockDate(minute, on: Date()).formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(ReferenceStyle.orange)
                        }
                        Text("Your study plan").font(.headline)
                        Text(showTasks ? StudyReminderPreview.body(data: store.data, blocks: store.plan().blocks, on: Date()) : "Open Ignite to review your tasks and study sessions.")
                            .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                ReferenceFormSection {
                    LabeledContent("System permission", value: permission)
                    LabeledContent("Notification sounds", value: soundPermission)
                    LabeledContent("Banners", value: bannerPermission)
                    LabeledContent("Lock Screen", value: lockScreenPermission)
                    if soundPermission == "Off" {
                        Label("Sounds are turned off for Ignite. Enable Sounds in iPhone notification settings.", systemImage: "speaker.slash.fill")
                            .font(.subheadline).foregroundStyle(ReferenceStyle.orange)
                    }
                    StudyFeatureExplanation("For an audible alert, turn Silent mode off, raise Ringtone and Alerts volume in Sounds & Haptics, and check Focus.", detail: "For an audible alert, turn Silent mode off, raise Ringtone and Alerts volume in Sounds & Haptics, and check Focus. Notifications respect these iPhone controls, even when sounds are allowed below.")
                        .font(.caption).foregroundStyle(ReferenceStyle.muted)
                    Button { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } label: {
                        Label("Open iPhone Settings", systemImage: "arrow.up.right").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                } header: { Text("Delivery") } footer: {
                    StudyFeatureExplanation("Uses your device’s local time.", detail: "Uses your device’s local time. Task previews are prepared for the next 30 days and refreshed when you open Ignite or change your plan. Open the app periodically to keep them current. Focus and notification settings may affect delivery.")
                }
            }
            .task { await refreshPermission(); await reschedule() }
            .onChange(of: minute) { _, _ in Task { await reschedule() } }
            .onChange(of: showTasks) { _, _ in Task { await reschedule() } }
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refreshPermission(); await reschedule() } } }
            .alert("Notifications", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: { Text(message ?? "") }
        }
    }
    @MainActor private func refreshPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        soundPermission = settingLabel(settings.soundSetting)
        bannerPermission = settingLabel(settings.alertSetting)
        lockScreenPermission = settingLabel(settings.lockScreenSetting)
        switch settings.authorizationStatus {
        case .authorized: permission = "Allowed"
        case .provisional: permission = "Quiet delivery"
        case .ephemeral: permission = "Temporary"
        case .denied: permission = "Blocked"
        case .notDetermined: permission = "Not requested"
        @unknown default: permission = "Unknown"
        }
    }
    private func settingLabel(_ setting: UNNotificationSetting) -> String {
        switch setting {
        case .enabled: return "On"
        case .disabled: return "Off"
        case .notSupported: return "Unavailable"
        @unknown default: return "Unknown"
        }
    }
    @MainActor private func reschedule() async {
        if let error = await StudyDailyReminder.refresh(data: store.data) { message = "Could not update reminders. " + error }
    }
    @MainActor private func setEnabled(_ value: Bool) async {
        busy = true
        defer { busy = false }
        do {
            if value {
                guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) else {
                    enabled = false; message = "Allow notifications in iPhone Settings."; await refreshPermission(); return
                }
            }
            enabled = value
            if !value { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["studyplan.daily-reminder.snooze"]) }
            await reschedule()
            await refreshPermission()
        } catch { message = error.localizedDescription }
    }
}

/// The expanded notification uses a themed plan card; native text remains for
/// reliable collapsed banners, notification previews, and VoiceOver.
@MainActor enum StudyNotificationCard {
    private struct Row {
        let title: String
        let detail: String
        let badge: String
        let symbol: String
        let color: UIColor
    }

    static func attachment(data: AppData, blocks: [StudyBlock], date: Date, key: String) -> UNNotificationAttachment? {
        let sessions = blocks.filter { sameDay($0.date, date) && data.blockRemaining($0) > 0 }
            .sorted { $0.date < $1.date }
        var rows: [Row] = []
        func calendar(_ id: UUID?) -> SchoolClass? { data.classes.first { $0.id == id } }
        for event in data.events.filter({ sameDay($0.date, date) && !($0.kind == .assignment && $0.assignmentDone) }).sorted(by: { $0.date < $1.date }) {
            let course = calendar(event.classID)
            rows.append(Row(title: event.title, detail: course?.name ?? "Personal", badge: event.date.formatted(date: .omitted, time: .shortened), symbol: event.kind.icon,
                color: course.map { UIColor($0.color.color) } ?? .systemOrange))
        }
        for block in sessions {
            guard let event = data.events.first(where: { $0.id == block.eventID }) else { continue }
            let course = calendar(event.classID)
            rows.append(Row(title: event.title, detail: "Study · " + (course?.name ?? "Personal"), badge: "\(data.blockRemaining(block)) min", symbol: "book.closed.fill",
                color: course.map { UIColor($0.color.color) } ?? .systemOrange))
        }
        for task in (data.checklistTasks ?? []).filter({ $0.isAvailable(on: date) }) {
            let course = calendar(task.classID)
            rows.append(Row(title: task.title, detail: course?.name ?? "Personal checklist", badge: "To-do", symbol: "checkmark", color: course.map { UIColor($0.color.color) } ?? .systemOrange))
        }
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ReminderCards-Mint-v1", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("plan-" + key + "-" + UUID().uuidString + ".png")
            let visible = Array(rows.prefix(4))
            let height = CGFloat(visible.isEmpty ? 340 : 200 + visible.count * 100)
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
            let image = UIGraphicsImageRenderer(size: CGSize(width: 720, height: height), format: format).image { context in
                UIColor(red: 0.090, green: 0.086, blue: 0.082, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 720, height: height))
                let accent = IgniteAppearance.shared.theme.rgb
                let peach = UIColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 1)
                let muted = UIColor(red: 0.66, green: 0.64, blue: 0.60, alpha: 1)
                func text(_ string: String, _ rect: CGRect, _ font: UIFont, _ color: UIColor, alignment: NSTextAlignment = .left) {
                    let paragraph = NSMutableParagraphStyle(); paragraph.lineBreakMode = .byTruncatingTail; paragraph.alignment = alignment
                    (string as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
                }
                if let logo = UIImage(named: IgniteAppearance.shared.theme.brandImage) {
                    context.cgContext.saveGState()
                    UIBezierPath(roundedRect: CGRect(x: 626, y: 30, width: 58, height: 58), cornerRadius: 15).addClip()
                    logo.draw(in: CGRect(x: 626, y: 30, width: 58, height: 58))
                    context.cgContext.restoreGState()
                }
                text("TODAY", CGRect(x: 32, y: 28, width: 570, height: 28), .systemFont(ofSize: 17, weight: .semibold), peach)
                text(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()), CGRect(x: 32, y: 62, width: 580, height: 44), .systemFont(ofSize: 32, weight: .bold), .white)
                let studyMinutes = sessions.reduce(0) { $0 + data.blockRemaining($1) }
                text("\(rows.count) items  ·  \(studyMinutes) min planned", CGRect(x: 32, y: 108, width: 650, height: 28), .systemFont(ofSize: 18, weight: .medium), muted)
                if visible.isEmpty {
                    text("A little room to breathe.", CGRect(x: 32, y: 184, width: 650, height: 40), .systemFont(ofSize: 27, weight: .semibold), .white)
                    text("Nothing scheduled today. Your week is in Ignite.", CGRect(x: 32, y: 232, width: 650, height: 34), .systemFont(ofSize: 19), muted)
                }
                for (index, row) in visible.enumerated() {
                    let y = CGFloat(154 + index * 100)
                    UIColor(red: 0.173, green: 0.165, blue: 0.153, alpha: 1).setFill()
                    UIBezierPath(roundedRect: CGRect(x: 28, y: y, width: 664, height: 86), cornerRadius: 20).fill()
                    row.color.setFill()
                    UIBezierPath(roundedRect: CGRect(x: 28, y: y + 17, width: 4, height: 52), cornerRadius: 2).fill()
                    row.color.withAlphaComponent(0.18).setFill()
                    UIBezierPath(roundedRect: CGRect(x: 44, y: y + 22, width: 42, height: 42), cornerRadius: 13).fill()
                    UIImage(systemName: row.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .semibold))?
                        .withTintColor(row.color, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 55, y: y + 33, width: 20, height: 20))
                    text(row.title, CGRect(x: 102, y: y + 15, width: 410, height: 30), .systemFont(ofSize: 23, weight: .semibold), .white)
                    text(row.detail, CGRect(x: 102, y: y + 48, width: 410, height: 27), .systemFont(ofSize: 17), muted)
                    UIColor(red: 0.08, green: 0.23, blue: 0.18, alpha: 1).setFill()
                    UIBezierPath(roundedRect: CGRect(x: 526, y: y + 26, width: 146, height: 34), cornerRadius: 17).fill()
                    text(row.badge, CGRect(x: 532, y: y + 32, width: 134, height: 25), .systemFont(ofSize: 16, weight: .semibold), peach, alignment: .center)
                }
                text(rows.count > 4 ? "+\(rows.count - 4) more in your plan" : "Your next step is ready", CGRect(x: 32, y: height - 33, width: 650, height: 25), .systemFont(ofSize: 16), muted)
            }
            guard let bytes = image.pngData() else { return nil }
            try bytes.write(to: url, options: .atomic)
            return try UNNotificationAttachment(identifier: "studyplan-card", url: url)
        } catch { return nil }
    }
}

final class StudyNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = StudyNotificationDelegate()
    static let dailyCategory = "STUDYPLAN_DAILY_PLAN"
    static func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = shared
        let view = UNNotificationAction(identifier: "VIEW_TODAY", title: "View today’s plan", options: [.foreground])
        let snooze = UNNotificationAction(identifier: "SNOOZE_15", title: "Remind me in 15 minutes", options: [])
        let category = UNNotificationCategory(identifier: dailyCategory, actions: [view, snooze], intentIdentifiers: [])
        // This app currently has only one actionable category.
        center.setNotificationCategories([category])
    }
    // Use the completion-handler API so UIKit's completion is explicitly
    // delivered on the main actor, including a Face ID / cold-launch response.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in completionHandler([.banner, .list, .sound]) }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let category = response.notification.request.content.categoryIdentifier
        let effect = StudyNotificationTapPolicy.effect(action: action, category: category,
            isDefault: action == UNNotificationDefaultActionIdentifier, isDismiss: action == UNNotificationDismissActionIdentifier)
        Task { @MainActor in
            defer { completionHandler() }
            switch effect {
            case .snooze: await self.snooze()
            case .ignore: break
            case .openApp:
                // Persist until authentication and the workspace finish restoring.
                UserDefaults.standard.set(true, forKey: "studyplan.openTodayFromReminder")
                NotificationCenter.default.post(name: .studyPlanOpenFromNotification, object: nil)
            }
        }
    }
    @MainActor static func sendPreview(data: AppData) async throws {
        let center = UNUserNotificationCenter.current()
        guard try await center.requestAuthorization(options: [.alert, .sound]) else {
            throw NSError(domain: "StudyPlan.Notifications", code: 1, userInfo: [NSLocalizedDescriptionKey: "Allow notifications in iPhone Settings first."])
        }
        let content = UNMutableNotificationContent()
        content.title = "Your study plan"; content.categoryIdentifier = dailyCategory; content.sound = .default
        let showTasks = UserDefaults.standard.object(forKey: "dailyReminderTaskPreview") as? Bool ?? true
        content.body = showTasks ? StudyReminderPreview.summary(data: data, blocks: Planner.compute(data: data, preserveToday: true).blocks, on: Date()) : "Open Ignite to review your tasks and study sessions."
        if showTasks, let card = StudyNotificationCard.attachment(data: data, blocks: Planner.compute(data: data, preserveToday: true).blocks, date: Date(), key: "preview") { content.attachments = [card] }
        try await center.add(UNNotificationRequest(identifier: "studyplan.preview", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
    }

    @MainActor private func snooze() async {
        let data = StudyStore.shared.data
        let delivery = Date().addingTimeInterval(15 * 60)
        let plan = Planner.compute(data: data, preserveToday: true)
        let content = UNMutableNotificationContent()
        content.title = "Your study plan"
        let showTasks = UserDefaults.standard.object(forKey: "dailyReminderTaskPreview") as? Bool ?? true
        content.body = showTasks ? StudyReminderPreview.summary(data: data, blocks: plan.blocks, on: delivery) : "Open Ignite to review your tasks and study sessions."
        content.sound = .default; content.threadIdentifier = "studyplan.daily"; content.categoryIdentifier = Self.dailyCategory
        if showTasks, let card = StudyNotificationCard.attachment(data: data, blocks: plan.blocks, date: delivery, key: "snooze") { content.attachments = [card] }
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "studyplan.daily-reminder.snooze", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 15 * 60, repeats: false)))
        } catch { StudyStore.shared.errorMessage = "Could not snooze the reminder. " + error.localizedDescription }
    }
}
