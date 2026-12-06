import Foundation

/// Commit a complete successful snapshot together. Manual deadlines and study records are untouched.
enum GoogleCalendarMerge {
    static func apply(_ snapshot: [GoogleCalendarEvent], to data: inout AppData) {
        let ignored = Set(data.googleCalendarIgnoredSourceKeys ?? [])
        let incoming = Dictionary(snapshot.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        // Only remove source-managed entries; recorded study and manually created deadlines are not touched.
        data.events.removeAll { event in
            guard let key = event.googleCalendarSourceKey else { return false }
            return incoming[key] == nil || ignored.contains(key)
        }
        var existing = Dictionary(data.events.enumerated().compactMap { i, e in e.googleCalendarSourceKey.map { ($0, i) } }, uniquingKeysWith: { _, last in last })
        var calendars = data.googleCalendarMappings ?? [:]
        for item in snapshot where !ignored.contains(item.id) {
            let classID: UUID
            if let mapped = calendars[item.calendarID], data.classes.contains(where: { $0.id == mapped }) { classID = mapped }
            else if let matched = data.classes.first(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(item.calendarName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame })?.id { classID = matched; calendars[item.calendarID] = matched }
            else {
                let course = SchoolClass(name: item.calendarName, color: ClassColor.allCases[data.classes.count % ClassColor.allCases.count])
                data.classes.append(course); classID = course.id; calendars[item.calendarID] = course.id
            }
            var event = existing[item.id].map { data.events[$0] } ?? Deadline(classID: classID, kind: .event, title: item.title, date: item.start, studyMinutes: 0)
            event.classID = classID; event.title = item.title; event.date = item.start; event.endDate = item.end
            event.googleCalendarSourceKey = item.id; event.googleCalendarBusy = item.busy
            event.googleCalendarAllDay = item.allDay; event.googleCalendarURL = item.webURL
            if let index = existing[item.id] { data.events[index] = event }
            else { existing[item.id] = data.events.count; data.events.append(event) }
        }
        data.googleCalendarMappings = calendars
        data.googleCalendarSnapshot = snapshot
    }
}
