import Foundation

enum GoogleCalendarPolicy {
    static func event(_ object: [String: Any], calendarID: String, name: String) -> GoogleCalendarEvent? {
        guard object["status"] as? String != "cancelled", let eventID = object["id"] as? String,
              let startFields = object["start"] as? [String: Any], let endFields = object["end"] as? [String: Any] else { return nil }
        let attendees = object["attendees"] as? [[String: Any]] ?? []
        guard !attendees.contains(where: { $0["self"] as? Bool == true && $0["responseStatus"] as? String == "declined" }) else { return nil }
        let allDay = startFields["date"] != nil
        guard let start = date(startFields), let end = date(endFields), end >= start else { return nil }
        let rawTitle = (object["summary"] as? String ?? "Busy event").trimmingCharacters(in: .whitespacesAndNewlines)
        let busy = object["transparency"] as? String != "transparent" && object["eventType"] as? String != "workingLocation"
        let webURL = (object["htmlLink"] as? String).flatMap { value -> String? in
            guard let url = URL(string: value), url.scheme == "https", ["calendar.google.com", "www.google.com"].contains(url.host ?? "") else { return nil }
            return value
        }
        // Delimit with lengths, so unusual calendar/event identifiers cannot collide.
        let key = "gcal:\(calendarID.utf8.count):\(calendarID):\(eventID)"
        return GoogleCalendarEvent(id: key, calendarID: calendarID, calendarName: name, title: rawTitle.isEmpty ? "Busy event" : String(rawTitle.prefix(500)), start: start, end: end, allDay: allDay, busy: busy, webURL: webURL)
    }
    static func date(_ fields: [String: Any]) -> Date? {
        if let value = fields["dateTime"] as? String {
            let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let parsed = fractional.date(from: value) ?? ISO8601DateFormatter().date(from: value) { return parsed }
            guard let zoneName = fields["timeZone"] as? String, let zone = TimeZone(identifier: zoneName) else { return nil }
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = zone; formatter.isLenient = false
            for pattern in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss"] { formatter.dateFormat = pattern; if let parsed = formatter.date(from: value) { return parsed } }
            return nil
        }
        guard let value = fields["date"] as? String else { return nil }
        let parts = value.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .current
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              calendar.component(.year, from: date) == parts[0], calendar.component(.month, from: date) == parts[1], calendar.component(.day, from: date) == parts[2] else { return nil }
        return date
    }
    static func changed(_ old: [GoogleCalendarEvent], _ new: [GoogleCalendarEvent]) -> Bool {
        Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last }) != Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }
}
