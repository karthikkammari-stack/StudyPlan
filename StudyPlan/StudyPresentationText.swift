import Foundation

enum StudyTimeText {
    static func starts(in minutes: Int) -> String {
        guard minutes > 0 else { return "Ready now" }
        let hours = minutes / 60, remainder = minutes % 60
        var parts: [String] = []
        if hours > 0 { parts.append("\(hours) " + (hours == 1 ? "hour" : "hours")) }
        if remainder > 0 { parts.append("\(remainder) " + (remainder == 1 ? "minute" : "minutes")) }
        return "Starts in " + parts.joined(separator: " ")
    }
    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "h:mm a"
        return formatter
    }()
    static func clock(_ date: Date) -> String { clockFormatter.string(from: date) }
}

nonisolated enum StudyNotificationTapPolicy {
    enum Effect: Equatable, Sendable { case openApp, snooze, ignore }
    static func effect(action: String, category: String, isDefault: Bool, isDismiss: Bool) -> Effect {
        if isDismiss { return .ignore }
        if action == "SNOOZE_15", category == "STUDYPLAN_DAILY_PLAN" { return .snooze }
        if isDefault || action == "VIEW_TODAY" { return .openApp }
        return .ignore
    }
}

extension Notification.Name {
    static let studyPlanOpenFromNotification = Notification.Name("StudyPlan.openFromNotification")
}
