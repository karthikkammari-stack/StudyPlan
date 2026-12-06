import SwiftUI
import FirebaseAuth
import AudioToolbox
import Combine
import UIKit
import UserNotifications
import WidgetKit
import AVFoundation
import Speech
import Security
import PhotosUI
import Vision
import ImageIO
 
// Replace ContentView.swift with this entire file. Requires iOS 17+.
// Keep the app entry point and widget extension in their own targets.

// MARK: - Appearance and formatting

enum Brand {
    static let accent = ReferenceStyle.orange
    static let background = ReferenceStyle.canvas
    static let surface = ReferenceStyle.raised
    static let coral = ReferenceStyle.orange
    static let lavender = Color(red: 0.78, green: 0.72, blue: 0.97)
    static let ink = Color(red: 0.06, green: 0.06, blue: 0.08)
    static let gradient = LinearGradient(
        colors: [ReferenceStyle.raised, ReferenceStyle.canvas], startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

enum ClassColor: String, Codable, CaseIterable {
    case blue, sky, indigo, purple, lavender, pink, rose, red
    case orange, amber, yellow, lime, green, teal, cyan, slate

    var color: Color {
        let rgb: (Double, Double, Double)
        switch self {
        case .blue: rgb = (0.15, 0.40, 0.90)
        case .sky: rgb = (0.20, 0.60, 0.95)
        case .indigo: rgb = (0.32, 0.30, 0.78)
        case .purple: rgb = (0.60, 0.28, 0.82)
        case .lavender: rgb = (0.65, 0.48, 0.85)
        case .pink: rgb = (0.87, 0.25, 0.58)
        case .rose: rgb = (0.80, 0.30, 0.40)
        case .red: rgb = (0.85, 0.20, 0.20)
        case .orange: rgb = (0.90, 0.40, 0.12)
        case .amber: rgb = (0.78, 0.49, 0.06)
        case .yellow: rgb = (0.70, 0.59, 0.05)
        case .lime: rgb = (0.45, 0.62, 0.12)
        case .green: rgb = (0.15, 0.60, 0.30)
        case .teal: rgb = (0.08, 0.55, 0.52)
        case .cyan: rgb = (0.05, 0.56, 0.68)
        case .slate: rgb = (0.37, 0.43, 0.52)
        }
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }
    var ink: Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a) else { return .white }
        func linear(_ value: CGFloat) -> Double {
            let v = Double(value); return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        return luminance > 0.179 ? .black : .white
    }
    var name: String { rawValue.capitalized }
}

func minutesLabel(_ value: Int) -> String {
    if value == -1 { return "Flexible · up to 24 hours" }
    if value < 60 { return "\(value) min" }
    if value % 60 == 0 { return "\(value / 60) hr" }
    return "\(value / 60) hr \(value % 60) min"
}

func dayStart(_ date: Date) -> Date {
    Calendar.current.startOfDay(for: date)
}

func sameDay(_ first: Date, _ second: Date) -> Bool {
    Calendar.current.isDate(first, inSameDayAs: second)
}

func dayAdding(_ amount: Int, to date: Date) -> Date {
    Calendar.current.date(byAdding: .day, value: amount, to: date) ?? date
}

func clockDate(_ minute: Int, on day: Date) -> Date {
    if minute >= 1440 { return dayAdding(1, to: dayStart(day)) }
    return Calendar.current.date(
        bySettingHour: minute / 60, minute: minute % 60,
        second: 0, of: dayStart(day)
    ) ?? day
}

struct BrandBanner: View {
    let title: String
    let subtitle: String
    var body: some View {
        StudyScreenIntro(icon: "book.closed", title: title, detail: subtitle).padding(16)
            .frame(maxWidth: .infinity, alignment: .leading).background(Brand.surface, in: RoundedRectangle(cornerRadius: 22))
    }
}

struct ClassColorChooser: View {
    @Binding var selection: ClassColor
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 10) {
            ForEach(ClassColor.allCases, id: \.self) { option in
                Button { selection = option } label: {
                    HStack(spacing: 8) {
                        Circle().fill(option.color).frame(width: 14, height: 14)
                        Text(option.name).foregroundStyle(.primary).font(.subheadline)
                        Spacer(minLength: 0)
                        if selection == option {
                            Image(systemName: "checkmark").foregroundStyle(option.color).font(.caption.bold())
                        }
                    }
                    .padding(10).frame(minHeight: 44)
                    .background(option.color.opacity(selection == option ? 0.16 : 0.05), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityValue(selection == option ? "Selected" : "")
            }
        }.padding(.vertical, 6)
    }
}

// MARK: - Reusable typed / wheel duration input

struct StudyDurationInput: View {
    let title: String
    @Binding var minutes: Int
    var maximumMinutes = 1440
    var body: some View { ReferenceEventDuration(minutes: $minutes, maximum: maximumMinutes, title: title) }
}

// MARK: - Models (compatible with the existing v3 save)

struct SchoolClass: Identifiable, Codable {
    var id = UUID()
    var name: String
    var color: ClassColor
}

/// Normalized read-only Calendar data. No credentials or attendee lists are persisted.
struct GoogleCalendarEvent: Codable, Equatable, Identifiable {
    var id: String
    var calendarID: String
    var calendarName: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var busy: Bool
    var webURL: String?
}

enum DeadlineKind: String, Codable, CaseIterable {
    case test = "Test"
    case assignment = "Assignment"
    case quiz = "Quiz"
    case event = "Event"
    var needsStudy: Bool { self == .test || self == .quiz }
    var icon: String {
        switch self {
        case .test: return "graduationcap"
        case .quiz: return "questionmark.square"
        case .assignment: return "doc.text"
        case .event: return "calendar"
        }
    }
}

struct TestTopic: Identifiable, Codable {
    var id = UUID()
    var name = ""
    var confidence = 3
}

struct Deadline: Identifiable, Codable {
    var id = UUID()
    var classID: UUID
    var kind: DeadlineKind
    var title: String
    var date: Date
    var studyMinutes: Int
    var assignmentDone = false
    var preparationReadyAt: Date? = nil
    var topics: [TestTopic]? = nil
    var endDate: Date? = nil
    var canvasSourceKey: String? = nil
    var classroomSourceKey: String? = nil
    var googleCalendarSourceKey: String? = nil
    var googleCalendarBusy: Bool? = nil
    var googleCalendarAllDay: Bool? = nil
    var googleCalendarURL: String? = nil
    var assignmentCompletedAt: Date? = nil
    // Optional fields keep older local and cloud plans readable.
    var studyReadiness: String? = nil
    var studyNotBefore: Date? = nil
    var prerequisiteID: UUID? = nil
    var canvasDetails: String? = nil
    var repeatRule: EventRepeatRule? = nil
    var seriesOccurrenceDate: Date? = nil

    func availableToStudy(in events: [Deadline]) -> Date? {
        switch studyReadiness ?? "ready" {
        case "waiting": return nil
        case "date": return studyNotBefore
        case "assessment":
            guard let earlier = events.first(where: { $0.id == prerequisiteID }),
                  earlier.id != id, earlier.classID == classID,
                  earlier.kind != .event, earlier.date < date else { return nil }
            if earlier.kind == .assignment {
                guard earlier.assignmentDone else { return nil }
                return max(earlier.assignmentCompletedAt ?? earlier.date, studyNotBefore ?? .distantPast)
            }
            return max(earlier.endDate ?? earlier.date, studyNotBefore ?? .distantPast)
        default: return .distantPast
        }
    }
}

enum EventRepeatFrequency: String, Codable, CaseIterable {
    case none = "Never", daily = "Every day", weekdays = "Every weekday"
    case weekly = "Every week", biweekly = "Every 2 weeks", monthly = "Every month", yearly = "Every year"
}

struct EventRepeatRule: Codable, Equatable {
    var seriesID: UUID
    var frequency: EventRepeatFrequency
    var until: Date
}

enum EventRepeater {
    static let maximumOccurrences = 366
    enum Failure: LocalizedError {
        case invalidEnd, tooMany, weekdayStart
        var errorDescription: String? {
            switch self {
            case .invalidEnd: return "Choose a repeat end date on or after the first event."
            case .tooMany: return "Choose an earlier end date. A series can contain up to 366 events."
            case .weekdayStart: return "Choose a weekday for the first event when repeating every weekday."
            }
        }
    }
    static func dates(start: Date, frequency: EventRepeatFrequency, until: Date, calendar: Calendar = .current) throws -> [Date] {
        guard frequency != .none else { return [start] }
        guard calendar.startOfDay(for: until) >= calendar.startOfDay(for: start),
              let boundary = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: until)) else { throw Failure.invalidEnd }
        if frequency == .weekdays && calendar.isDateInWeekend(start) { throw Failure.weekdayStart }
        var dates: [Date] = [], index = 0
        while true {
            let component: Calendar.Component, step: Int
            switch frequency {
            case .none: return [start]
            case .daily, .weekdays: component = .day; step = index
            case .weekly: component = .day; step = index * 7
            case .biweekly: component = .day; step = index * 14
            case .monthly: component = .month; step = index
            case .yearly: component = .year; step = index
            }
            // Always calculate from the original date, avoiding month-end drift.
            guard let date = calendar.date(byAdding: component, value: step, to: start), date < boundary else { break }
            if frequency != .weekdays || !calendar.isDateInWeekend(date) {
                guard dates.count < maximumOccurrences else { throw Failure.tooMany }
                dates.append(date)
            }
            index += 1
        }
        return dates
    }
    static func events(from template: Deadline, frequency: EventRepeatFrequency, until: Date, seriesID: UUID? = nil, calendar: Calendar = .current) throws -> [Deadline] {
        let dates = try dates(start: template.date, frequency: frequency, until: until, calendar: calendar)
        let rule = frequency == .none ? nil : EventRepeatRule(seriesID: seriesID ?? UUID(), frequency: frequency, until: until)
        let duration = template.endDate.map { max(60, $0.timeIntervalSince(template.date)) }
        return dates.enumerated().map { index, date in
            var copy = template
            copy.id = index == 0 ? template.id : UUID()
            copy.date = date
            copy.endDate = duration.map { date.addingTimeInterval($0) }
            copy.repeatRule = rule
            copy.seriesOccurrenceDate = rule == nil ? nil : date
            if index > 0 { copy.canvasSourceKey = nil }
            return copy
        }
    }
}

struct StudyRecord: Identifiable, Codable {
    var id = UUID()
    var eventID: UUID?
    var date: Date
    var minutes: Int
    var blockID: UUID? = nil
    var topicID: UUID? = nil
    var classID: UUID? = nil
    var label: String? = nil
}

enum StudyWindowLevel: String, Codable, CaseIterable {
    case focus = "Focus", light = "Light", reserve = "Reserve", unavailable = "Unavailable"
    var displayTitle: String {
        switch self {
        case .focus: return "Study time"
        case .light: return "Short study"
        case .reserve: return "Backup time"
        case .unavailable: return "Busy"
        }
    }
    var detail: String {
        switch self {
        case .focus: return "Preferred study time"
        case .light: return "Short sessions · up to 20 minutes per day"
        case .reserve: return "Use when goals cannot fit in preferred time"
        case .unavailable: return "Never schedule study in this interval"
        }
    }
    var priority: Int {
        switch self { case .focus: return 0; case .light: return 1; case .reserve: return 2; case .unavailable: return 3 }
    }
}

struct StudyWindow: Identifiable, Codable {
    var id = UUID()
    var startMinute = 16 * 60
    var endMinute = 18 * 60
    var level: StudyWindowLevel? = nil
}

struct DayOverride: Codable {
    var date: Date
    var minutes: Int
    var windows: [StudyWindow]? = nil
}

struct StudyBlock: Identifiable, Codable {
    var id = UUID()
    var eventID: UUID
    var date: Date
    var minutes: Int
    var topicID: UUID? = nil
    var end: Date { date.addingTimeInterval(Double(minutes * 60)) }
}

struct FrozenDay: Codable {
    var date: Date
    var blocks: [StudyBlock]
}

struct FocusSession: Codable {
    var creditEventIDs: [UUID]? = nil
    var eventID: UUID?
    var blockID: UUID
    var topicID: UUID?
    var accumulatedSeconds: Double = 0
    var runningSince: Date? = Date()
    var targetMinutes: Int? = nil
    var startedAt: Date? = nil
    var classID: UUID? = nil
    var label: String? = nil
    func estimatedEnd(at now: Date) -> Date {
        now.addingTimeInterval(max(0, Double((targetMinutes ?? 0) * 60) - seconds(at: now)))
    }

    func seconds(at now: Date) -> Double {
        accumulatedSeconds + max(0, runningSince.map {
            now.timeIntervalSince($0)
        } ?? 0)
    }
}

struct ChecklistTask: Identifiable, Codable {
    var id = UUID()
    var classID: UUID?
    var title: String
    var done = false
    var repeatFrequency: EventRepeatFrequency? = nil
    var scheduledDate: Date? = nil
    var repeatAnchor: Date? = nil
    var repeatIndex: Int? = nil
    var repeatSeriesID: UUID? = nil
    var isAvailable: Bool { isAvailable(on: Date()) }
    func isAvailable(on day: Date) -> Bool { !done && (scheduledDate.map { dayStart($0) <= dayStart(day) } ?? true) }
    func nextOccurrence(after now: Date) -> ChecklistTask? {
        guard let frequency = repeatFrequency, frequency != .none else { return nil }
        let anchor = repeatAnchor ?? scheduledDate ?? now
        let calendar = Calendar.current
        var index = (repeatIndex ?? 0) + 1
        while index < 100_000 {
            let component: Calendar.Component = frequency == .monthly ? .month : frequency == .yearly ? .year : .day
            let step = frequency == .weekly ? 7 : frequency == .biweekly ? 14 : 1
            guard let date = calendar.date(byAdding: component, value: index * step, to: anchor) else { return nil }
            if dayStart(date) > dayStart(now), frequency != .weekdays || !calendar.isDateInWeekend(date) {
                return ChecklistTask(classID: classID, title: title, repeatFrequency: frequency, scheduledDate: date, repeatAnchor: anchor, repeatIndex: index, repeatSeriesID: repeatSeriesID ?? id)
            }
            index += 1
        }
        return nil
    }
}

struct CompletedStudyDay: Codable {
    var classID: UUID
    var date: Date
    var recordID: UUID?
}

struct AppData: Codable {
    var classes: [SchoolClass] = []
    var events: [Deadline] = []
    var records: [StudyRecord] = []
    var weeklyMinutes = [90, 60, 60, 60, 60, 60, 90]
    var overrides: [DayOverride] = []
    var weeklyWindows: [[StudyWindow]]? = nil
    var frozenDay: FrozenDay? = nil
    var replanNeeded: Bool? = nil
    var focus: FocusSession? = nil
    var dailySnapshots: [StudyDaySnapshot]? = nil
    var checklistTasks: [ChecklistTask]? = nil
    var completedStudyDays: [CompletedStudyDay]? = nil
    var reserveNoticeDay: Date? = nil
    var canvasIgnoredSourceKeys: [String]? = nil
    var googleCalendarSnapshot: [GoogleCalendarEvent]? = nil
    var googleCalendarMappings: [String: UUID]? = nil
    var googleCalendarIgnoredSourceKeys: [String]? = nil

    static var defaultWindows: [[StudyWindow]] {
        (0..<7).map { index in
            [StudyWindow(startMinute: index == 0 || index == 6 ? 540 : 960, endMinute: 1260)]
        }
    }

    func windows(on date: Date) -> [StudyWindow] {
        if let override = overrides.first(where: { sameDay($0.date, date) }),
           let windows = override.windows { return windows }
        let index = Calendar.current.component(.weekday, from: date) - 1
        if let windows = weeklyWindows, windows.count == 7 { return windows[index] }
        return Self.defaultWindows[index]
    }

    func setting(on date: Date) -> Int {
        if let override = overrides.first(where: { sameDay($0.date, date) }) {
            return override.minutes
        }
        return weeklyMinutes[Calendar.current.component(.weekday, from: date) - 1]
    }

    func budget(on date: Date) -> Int {
        let value = setting(on: date)
        return value == -1 ? 1440 : max(0, value)
    }

    func studied(_ eventID: UUID) -> Int {
        records.filter { $0.eventID == eventID }.reduce(0) { $0 + $1.minutes }
    }

    func remaining(_ event: Deadline) -> Int {
        event.preparationReadyAt != nil ? 0 : max(0, event.studyMinutes - studied(event.id))
    }

    func blockRemaining(_ block: StudyBlock) -> Int {
        let used = records.filter { $0.blockID == block.id }.reduce(0) { $0 + $1.minutes }
        return max(0, block.minutes - used)
    }
}

struct StudyDaySnapshot: Codable {
    var date: Date
    var plannedMinutes: Int
}

struct StudyPlan {
    var blocks: [StudyBlock] = []
    var warnings: [String] = []
    var reserveMinutes = 0
    var unscheduledMinutes: [UUID: Int] = [:]
}

// MARK: - Scheduling engine

enum Planner {
    struct Slot {
        var start: Date
        var end: Date
        var priority: Int = 0
        var minutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
    }

    static func mergedWindows(_ windows: [StudyWindow]) -> [StudyWindow] {
        let sorted = windows.filter {
            $0.startMinute >= 0 && $0.endMinute <= 1440 && $0.endMinute > $0.startMinute
        }.sorted { $0.startMinute < $1.startMinute }
        var result: [StudyWindow] = []
        for window in sorted {
            if let last = result.last, window.startMinute <= last.endMinute {
                result[result.count - 1].endMinute = max(last.endMinute, window.endMinute)
            } else { result.append(window) }
        }
        return result
    }

    static func fullCapacity(data: AppData, on date: Date) -> Int {
        let duration = freeSlots(data: data, on: date).reduce(0) { $0 + $1.minutes }
        return min(data.budget(on: date), duration)
    }

    // Timed activities are subtracted before applying the study budget.
    static func freeSlots(data: AppData, on day: Date, includeReserve: Bool = true, after: Date? = nil, limitLight: Bool = true) -> [Slot] {
        var levels = Array<Int?>(repeating: nil, count: 1440)
        for window in data.windows(on: day) {
            guard window.startMinute >= 0, window.endMinute <= 1440, window.endMinute > window.startMinute else { continue }
            let level = (window.level ?? .focus).priority
            for minute in window.startMinute..<window.endMinute {
                if level == 3 || levels[minute] == 3 { levels[minute] = 3 }
                else { levels[minute] = min(levels[minute] ?? level, level) }
            }
        }
        var slots: [Slot] = []
        var index = 0
        while index < 1440 {
            let start = index, level = levels[index]
            while index < 1440 && levels[index] == level { index += 1 }
            if let level, level != 3, includeReserve || level != 2 {
                slots.append(Slot(start: clockDate(start, on: day), end: clockDate(index, on: day), priority: level))
            }
        }
        let busyEvents = data.events.filter {
            $0.kind == .event && ($0.googleCalendarSourceKey == nil || $0.googleCalendarBusy == true)
            && $0.date < dayAdding(1, to: dayStart(day))
            && ($0.endDate ?? $0.date.addingTimeInterval(3600)) > dayStart(day)
        }
        for event in busyEvents {
            let busyEnd = event.endDate ?? event.date.addingTimeInterval(3600)
            var next: [Slot] = []
            for slot in slots {
                if busyEnd <= slot.start || event.date >= slot.end {
                    next.append(slot)
                } else {
                    if event.date > slot.start {
                        next.append(Slot(start: slot.start, end: min(event.date, slot.end), priority: slot.priority))
                    }
                    if busyEnd < slot.end {
                        next.append(Slot(start: max(busyEnd, slot.start), end: slot.end, priority: slot.priority))
                    }
                }
            }
            slots = next
        }
        var lightLeft = 20
        return slots.sorted { $0.start < $1.start }.compactMap { original in
            var slot = original
            if let after { slot.start = max(slot.start, after) }
            guard slot.minutes > 0 else { return nil }
            guard limitLight && slot.priority == 1 else { return slot }
            let minutes = min(lightLeft, slot.minutes)
            lightLeft -= minutes
            return minutes > 0 ? Slot(start: slot.start, end: slot.start.addingTimeInterval(Double(minutes * 60)), priority: slot.priority) : nil
        }
    }

    static func frozenBlocks(data: AppData, now: Date) -> [StudyBlock] {
        guard let frozen = data.frozenDay, sameDay(frozen.date, now) else { return [] }
        var availableByTest: [UUID: Int] = [:]
        var result: [StudyBlock] = []
        for original in frozen.blocks.sorted(by: { $0.date < $1.date }) {
            guard let event = data.events.first(where: { $0.id == original.eventID }),
                  event.kind.needsStudy, event.date > now,
                  let readyAt = event.availableToStudy(in: data.events),
                  readyAt <= max(now, original.date) else { continue }
            let remaining = availableByTest[event.id] ?? data.remaining(event)
            let amount = min(remaining, data.blockRemaining(original))
            if amount > 0 {
                var block = original
                block.minutes = amount
                // Readiness/deadline edits invalidate the old clock interval.
                // Let the allocator place those minutes in a valid slot instead.
                guard block.date >= readyAt, block.end <= event.date else { continue }
                result.append(block)
            }
            availableByTest[event.id] = max(0, remaining - amount)
        }
        return result
    }

    static func compute(data: AppData, preserveToday: Bool, now: Date = Date()) -> StudyPlan {
        let preferred = build(data: data, preserveToday: preserveToday, now: now, includeReserve: false)
        var result = preferred
        if !preferred.warnings.isEmpty {
            let fallback = build(data: data, preserveToday: preserveToday, now: now, includeReserve: true)
            if fallback.blocks.reduce(0, { $0 + $1.minutes }) > preferred.blocks.reduce(0, { $0 + $1.minutes }) { result = fallback }
        }
        var reserveByDay: [Date: [Slot]] = [:]
        for block in result.blocks {
            let day = dayStart(block.date)
            if reserveByDay[day] == nil { reserveByDay[day] = freeSlots(data: data, on: day).filter { $0.priority == 2 } }
            for slot in reserveByDay[day, default: []] {
                result.reserveMinutes += max(0, Int(min(slot.end, block.end).timeIntervalSince(max(slot.start, block.date)) / 60))
            }
        }
        if result.reserveMinutes > 0 {
            result.warnings.insert("Your goals need extra time. Scheduled \(minutesLabel(result.reserveMinutes)) in Reserve windows because preferred time was insufficient.", at: 0)
        }
        return result
    }

    // Integer-capacity flow keeps every goal accounted for while sharing both clock
    // time and daily budgets. Residual edges let an urgent deadline reclaim a slot
    // without losing the later assessment's minutes.
    private struct AllocationNetwork {
        struct Edge { var to: Int; var reverse: Int; var remaining: Int; var original: Int }
        var edges: [[Edge]] = []
        mutating func node() -> Int { edges.append([]); return edges.count - 1 }
        @discardableResult mutating func connect(_ from: Int, _ to: Int, _ capacity: Int) -> Int {
            let index = edges[from].count
            let reverse = edges[to].count
            edges[from].append(Edge(to: to, reverse: reverse, remaining: max(0, capacity), original: max(0, capacity)))
            edges[to].append(Edge(to: from, reverse: index, remaining: 0, original: 0))
            return index
        }
        mutating func fill(from source: Int, to sink: Int) {
            while true {
                var levels = Array(repeating: -1, count: edges.count)
                levels[source] = 0
                var queue = [source], head = 0
                while head < queue.count {
                    let node = queue[head]; head += 1
                    for edge in edges[node] where edge.remaining > 0 && levels[edge.to] < 0 {
                        levels[edge.to] = levels[node] + 1; queue.append(edge.to)
                    }
                }
                guard levels[sink] >= 0 else { return }
                var next = Array(repeating: 0, count: edges.count)
                while send(source, sink, Int.max, levels, &next) > 0 { }
            }
        }
        private mutating func send(_ node: Int, _ sink: Int, _ amount: Int, _ levels: [Int], _ next: inout [Int]) -> Int {
            if node == sink { return amount }
            while next[node] < edges[node].count {
                let index = next[node], edge = edges[node][index]
                if edge.remaining > 0 && levels[edge.to] == levels[node] + 1 {
                    let used = send(edge.to, sink, min(amount, edge.remaining), levels, &next)
                    if used > 0 {
                        edges[node][index].remaining -= used
                        edges[edge.to][edge.reverse].remaining += used
                        return used
                    }
                }
                next[node] += 1
            }
            return 0
        }
        func used(_ node: Int, _ index: Int) -> Int { edges[node][index].original - edges[node][index].remaining }
    }

    private static func build(data: AppData, preserveToday: Bool, now: Date, includeReserve: Bool) -> StudyPlan {
        var result = StudyPlan()
        let today = dayStart(now)
        let tests = data.events.filter { $0.kind.needsStudy && $0.date > now && data.remaining($0) > 0 }
            .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date }
        guard let latest = tests.map(\.date).max() else { return result }
        let keepToday = preserveToday && data.replanNeeded != true
        var frozen = keepToday ? frozenBlocks(data: data, now: now) : []
        if !keepToday, let focus = data.focus,
           let event = tests.first(where: { $0.id == focus.eventID }) {
            // A running/paused timer remains reserved even if a prior replan removed
            // its original block. Only its unrecorded goal counts as scheduled.
            let original = data.frozenDay?.blocks.first { $0.id == focus.blockID }
            var pinned = original ?? StudyBlock(id: focus.blockID, eventID: event.id,
                date: focus.startedAt ?? now, minutes: focus.targetMinutes ?? data.remaining(event), topicID: focus.topicID)
            pinned.date = max(focus.startedAt ?? pinned.date, today)
            pinned.minutes = min(focus.targetMinutes ?? data.blockRemaining(pinned), data.remaining(event))
            if pinned.minutes > 0 { frozen = [pinned] }
        }
        result.blocks = frozen
        let dayCount = min(366, max(1, (Calendar.current.dateComponents([.day], from: today, to: dayStart(latest)).day ?? 0) + 1))
        let roundedNow = Date(timeIntervalSince1970: ceil(now.timeIntervalSince1970 / 60) * 60)
        let readyDates = Dictionary(uniqueKeysWithValues: tests.compactMap { event in
            event.availableToStudy(in: data.events).map { (event.id, $0) }
        })
        var slots: [Slot] = []
        var budgets: [Date: Int] = [:]
        for offset in 0..<dayCount {
            let day = dayAdding(offset, to: today)
            let recorded = data.records.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
            let generalMinutes = offset == 0 && data.focus?.eventID == nil ? (data.focus?.targetMinutes ?? 0) : 0
            let reserved = frozen.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes } + generalMinutes
            budgets[day] = max(0, data.budget(on: day) - recorded - reserved)
            guard budgets[day, default: 0] > 0 else { continue }
            let anchor = max(offset == 0 ? roundedNow : day, data.focus?.estimatedEnd(at: now) ?? day)
            // A saved plan reserves its actual sessions, not the entire day.
            // Material becoming ready can fill unused time without moving or
            // duplicating those session IDs.
            var freeWindows = freeSlots(data: data, on: day, includeReserve: includeReserve, after: anchor, limitLight: false)
            for block in frozen where sameDay(block.date, day) {
                freeWindows = freeWindows.flatMap { free -> [Slot] in
                    guard block.end > free.start, block.date < free.end else { return [free] }
                    var pieces: [Slot] = []
                    if block.date > free.start { pieces.append(Slot(start: free.start, end: min(free.end, block.date), priority: free.priority)) }
                    if block.end < free.end { pieces.append(Slot(start: max(free.start, block.end), end: free.end, priority: free.priority)) }
                    return pieces
                }
            }
            for free in freeWindows {
                // Keep the whole window. Applying the budget to its first minutes
                // prematurely used to hide time after a readiness boundary.
                let boundaries = Set(([free.start, free.end] + tests.flatMap { event -> [Date] in
                    [event.date, readyDates[event.id]].compactMap { $0 }.filter { $0 > free.start && $0 < free.end }
                }).map { Date(timeIntervalSince1970: ceil($0.timeIntervalSince1970 / 60) * 60) }).sorted()
                for index in 0..<(boundaries.count - 1) {
                    let slot = Slot(start: boundaries[index], end: min(free.end, boundaries[index + 1]), priority: free.priority)
                    if slot.minutes > 0 { slots.append(slot) }
                }
            }
        }
        slots.sort { $0.priority == $1.priority ? $0.start < $1.start : $0.priority < $1.priority }
        var network = AllocationNetwork()
        let source = network.node(), sink = network.node()
        var dayNodes: [Date: Int] = [:]
        for day in budgets.keys.sorted() {
            let node = network.node(); dayNodes[day] = node
            network.connect(node, sink, budgets[day, default: 0])
        }
        var lightNodes: [Date: Int] = [:]
        var lightCapacityByDay: [Date: Int] = [:]
        for day in budgets.keys.sorted() {
            let node = network.node(); lightNodes[day] = node
            let lightWindows = freeSlots(data: data, on: day, limitLight: false).filter { $0.priority == 1 }
            let pinnedLight = frozen.filter { sameDay($0.date, day) }.reduce(0) { total, block in
                total + lightWindows.reduce(0) { $0 + max(0, Int(min($1.end, block.end).timeIntervalSince(max($1.start, block.date)) / 60)) }
            }
            lightCapacityByDay[day] = max(0, 20 - pinnedLight)
            network.connect(node, dayNodes[day]!, lightCapacityByDay[day]!)
        }
        let slotNodes = slots.map { slot -> Int in
            let node = network.node()
            network.connect(node, slot.priority == 1 ? lightNodes[dayStart(slot.start)]! : dayNodes[dayStart(slot.start)]!, slot.minutes)
            return node
        }
        struct Connection { var eventID: UUID; var slot: Int; var node: Int; var edge: Int }
        struct Overflow { var event: Int; var day: Int; var minutes: Int }
        var connections: [Connection] = [], overflow: [Overflow] = []
        for event in tests {
            let pinned = frozen.filter { $0.eventID == event.id }.reduce(0) { $0 + $1.minutes }
            let left = max(0, data.remaining(event) - pinned)
            guard left > 0, let ready = readyDates[event.id] else { continue }
            let eligible = slots.indices.filter { slots[$0].start >= ready && slots[$0].end <= event.date }
            let eligibleByDay = Dictionary(grouping: eligible, by: { dayStart(slots[$0].start) })
            let days = eligibleByDay.keys.sorted()
            var capacities: [Date: Int] = [:]
            for day in days {
                let daySlots = eligibleByDay[day, default: []]
                let regular = daySlots.filter { slots[$0].priority != 1 }.reduce(0) { $0 + slots[$1].minutes }
                let light = daySlots.filter { slots[$0].priority == 1 }.reduce(0) { $0 + slots[$1].minutes }
                capacities[day] = min(budgets[day, default: 0], regular + min(light, lightCapacityByDay[day, default: 0]))
            }
            let eventNode = network.node()
            network.connect(source, eventNode, left)
            let previous = data.frozenDay.flatMap { sameDay($0.date, today) ? $0.blocks.filter { $0.eventID == event.id } : nil } ?? []
            let studiedToday = data.records.filter { $0.eventID == event.id && sameDay($0.date, today) }.reduce(0) { $0 + $1.minutes }
            let knownToday = data.replanNeeded != true && (!previous.isEmpty || studiedToday > 0)
            let todayRemaining = max(0, previous.reduce(0) { $0 + data.blockRemaining($1) } - pinned)
            let preferredToday = min(left, min(capacities[today, default: 0], todayRemaining))
            let futureCapacity = days.filter { $0 != today }.reduce(0) { $0 + capacities[$1, default: 0] }
            let allCapacity = capacities.values.reduce(0, +)
            for day in days {
                let capacity = capacities[day, default: 0]
                let ideal: Int
                if knownToday {
                    ideal = day == today ? preferredToday : Int(ceil(Double(max(0, left - preferredToday)) * Double(capacity) / Double(max(1, futureCapacity))))
                } else {
                    ideal = Int(ceil(Double(left) * Double(capacity) / Double(max(1, allCapacity))))
                }
                let dayNode = network.node()
                network.connect(eventNode, dayNode, min(capacity, ideal))
                overflow.append(Overflow(event: eventNode, day: dayNode, minutes: capacity))
                for index in eligibleByDay[day, default: []] {
                    let edge = network.connect(dayNode, slotNodes[index], slots[index].minutes)
                    connections.append(Connection(eventID: event.id, slot: index, node: dayNode, edge: edge))
                }
            }
        }
        // First prefer balanced daily amounts and preserve today's unfinished goal.
        network.fill(from: source, to: sink)
        // Then let remaining work use any feasible free time. Reverse edges repair
        // competing allocations instead of silently dropping or double-counting work.
        for item in overflow { network.connect(item.event, item.day, item.minutes) }
        network.fill(from: source, to: sink)
        var topicNeeds = Dictionary(uniqueKeysWithValues: tests.map { ($0.id, topicAllocations(test: $0, data: data, frozen: frozen)) })
        let connectionsBySlot = Dictionary(grouping: connections, by: \.slot)
        for slotIndex in slots.indices {
            var cursor = slots[slotIndex].start
            for connection in connectionsBySlot[slotIndex, default: []] {
                var amount = network.used(connection.node, connection.edge)
                while amount > 0 {
                    var needs = topicNeeds[connection.eventID] ?? []
                    let topicIndex = needs.firstIndex { $0.minutes > 0 }
                    let chunk = topicIndex.map { min(amount, needs[$0].minutes) } ?? amount
                    let topicID = topicIndex.map { needs[$0].id }
                    if let topicIndex { needs[topicIndex].minutes -= chunk }
                    topicNeeds[connection.eventID] = needs
                    result.blocks.append(StudyBlock(eventID: connection.eventID, date: cursor, minutes: chunk, topicID: topicID))
                    cursor = cursor.addingTimeInterval(Double(chunk * 60)); amount -= chunk
                }
            }
        }
        for event in tests {
            let scheduled = result.blocks.filter { $0.eventID == event.id }.reduce(0) { $0 + $1.minutes }
            let missing = max(0, data.remaining(event) - scheduled)
            result.unscheduledMinutes[event.id] = missing
            guard missing > 0 else { continue }
            if readyDates[event.id] == nil {
                result.warnings.append("\(event.title): \(missing) study minutes are waiting until you confirm the material is ready in Edit event → Start studying.")
            } else {
                result.warnings.append("\(event.title): \(missing) study minutes cannot fit before the assessment. They remain in your goal. Add free time, reduce the goal, or adjust the deadline. Planning covers up to one year.")
            }
        }
        result.blocks.sort { $0.date == $1.date ? $0.eventID.uuidString < $1.eventID.uuidString : $0.date < $1.date }
        return result
    }

    private struct TopicNeed {
        var id: UUID
        var minutes: Int
    }

    private static func topicAllocations(test: Deadline, data: AppData, frozen: [StudyBlock]) -> [TopicNeed] {
        let topics = (test.topics ?? []).filter {
            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.sorted { $0.confidence < $1.confidence }
        guard !topics.isEmpty else { return [] }
        let weights = topics.map { max(1, 6 - min(5, max(1, $0.confidence))) }
        let totalWeight = max(1, weights.reduce(0, +))
        var assigned = 0
        var result: [TopicNeed] = []
        for index in topics.indices {
            let goal = index == topics.count - 1
                ? test.studyMinutes - assigned
                : test.studyMinutes * weights[index] / totalWeight
            assigned += goal
            let studied = data.records.filter {
                $0.eventID == test.id && $0.topicID == topics[index].id
            }.reduce(0) { $0 + $1.minutes }
            let reserved = frozen.filter {
                $0.eventID == test.id && $0.topicID == topics[index].id
            }.reduce(0) { $0 + $1.minutes }
            result.append(TopicNeed(id: topics[index].id, minutes: max(0, goal - studied - reserved)))
        }
        return result
    }
}

// MARK: - Widget export (same schema as the existing widget)

struct WidgetDayPayload: Codable {
    var date: Date
    var nextTask: String
    var studyMinutes: Int
    var assignments: Int
}

let studyPlanAppGroup = "group.com.karthikkammari.StudyPlan.shared"

// MARK: - Store

@MainActor
final class StudyStore: ObservableObject {
    static let shared = StudyStore()
    @Published var data = AppData() {
        didSet {
            cachedDisplayPlan = nil
        }
    }
    private var cachedDisplayPlan: (at: Date, expires: Date, value: StudyPlan)?
    @Published var errorMessage: String?
    @Published var sessionFinished = false
    @Published var presentFocusTimer = false
    @Published var selectedTab = 0
    private var lastPlanMinute: Int? = nil
    private var writesEnabled = true

    private(set) var accountID: String? = UserDefaults.standard.string(forKey: "studyplanLocalAccount")
    private var fileURL: URL {
        if let accountID {
            let safe = accountID.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            return URL.documentsDirectory.appending(path: "studyplan-account-" + safe + ".json")
        }
        return URL.documentsDirectory.appending(path: "studyplan-v3.json")
    }

    static func validate(_ value: AppData) throws {
        guard value.weeklyMinutes.count == 7,
              value.weeklyMinutes.allSatisfy({ (-1...1440).contains($0) }),
              value.overrides.allSatisfy({ (-1...1440).contains($0.minutes) }),
              value.events.allSatisfy({ (0...12000).contains($0.studyMinutes) }),
              value.records.allSatisfy({ $0.minutes > 0 }),
              value.weeklyWindows == nil || value.weeklyWindows?.count == 7 else { throw CocoaError(.fileReadCorruptFile) }
    }

    func switchAccount(to id: String?) throws {
        guard accountID != id else { return }
        guard data.focus == nil else { throw NSError(domain: "StudyPlan.Account", code: 3, userInfo: [NSLocalizedDescriptionKey: "Finish your running session before switching accounts."]) }
        let previousID = accountID
        accountID = id
        let next: AppData
        do {
            next = FileManager.default.fileExists(atPath: fileURL.path) ? try JSONDecoder().decode(AppData.self, from: Data(contentsOf: fileURL)) : AppData()
            try Self.validate(next)
        } catch { accountID = previousID; throw error }
        UserDefaults.standard.set(id, forKey: "studyplanLocalAccount")
        writesEnabled = true
        data = next; lastPlanMinute = nil
        // Private service connections stay on the device and must be explicitly reconnected
        // after an account switch, so one person's Canvas feed cannot enter another plan.
        CanvasAutoSync.shared.pauseForAccountChange()
        replan()
    }

    func eraseLocalOnlyPlan() {
        guard accountID == nil else { return }
        data = AppData(); presentFocusTimer = false
        CanvasFeedSecret.remove(); CanvasAutoSync.shared.disconnect()
        StudyPlanAISecret.remove()
        UserDefaults.standard.set(false, forKey: "useOnlineStudyPlanAI")
        UserDefaults.standard.set(false, forKey: "assistantShareSchedule")
        UserDefaults.standard.set(0, forKey: "studyplan.aiConsentVersion")
        UserDefaults.standard.removeObject(forKey: "profileName")
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        writesEnabled = true
        replan()
    }

    func eraseLocalAccountData(for id: String) throws {
        try StudyAccountStorage.eraseFiles(for: id, directory: URL.documentsDirectory)
        for key in ["cloudBaseline.", "cloudRevision.", "studyplan.walkthrough.v1.", "studyplan.walkthrough.step."] {
            UserDefaults.standard.removeObject(forKey: key + id)
        }
        guard accountID == id else { return }
        data = AppData(); presentFocusTimer = false
        CanvasFeedSecret.remove(); CanvasAutoSync.shared.disconnect()
        StudyPlanAISecret.remove()
        UserDefaults.standard.set(false, forKey: "useOnlineStudyPlanAI")
        UserDefaults.standard.set(false, forKey: "assistantShareSchedule")
        UserDefaults.standard.set(0, forKey: "studyplan.aiConsentVersion")
        UserDefaults.standard.removeObject(forKey: "profileName")
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        if let defaults = UserDefaults(suiteName: studyPlanAppGroup) {
            defaults.removeObject(forKey: "studyTimer")
            defaults.removeObject(forKey: "widgetDays")
        }
        WidgetCenter.shared.reloadAllTimelines()
        Task { await StudyTimerActivities.sync() }
    }

    func replaceAccountPlan(_ next: AppData) throws {
        try Self.validate(next)
        guard data.focus == nil else { throw NSError(domain: "StudyPlan.Account", code: 3, userInfo: [NSLocalizedDescriptionKey: "Finish your running study session first."]) }
        // Keep a recovery copy before replacing the active account's local snapshot.
        let backup = fileURL.deletingPathExtension().appendingPathExtension("recovery.json")
        try JSONEncoder().encode(data).write(to: backup, options: .atomic)
        data = next
        replan()
    }

    init() {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                let bytes = try Data(contentsOf: fileURL)
                let loaded = try JSONDecoder().decode(AppData.self, from: bytes)
                guard loaded.weeklyMinutes.count == 7,
                      loaded.weeklyMinutes.allSatisfy({ (-1...1440).contains($0) }),
                      loaded.overrides.allSatisfy({ (-1...1440).contains($0.minutes) }),
                      loaded.events.allSatisfy({ (0...12000).contains($0.studyMinutes) }),
                      loaded.records.allSatisfy({ $0.minutes > 0 }),
                      loaded.weeklyWindows == nil || loaded.weeklyWindows?.count == 7 else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                data = loaded
                if var focus = data.focus {
                    if focus.targetMinutes == nil, let block = data.frozenDay?.blocks.first(where: { $0.id == focus.blockID }) { focus.targetMinutes = data.blockRemaining(block) }
                    if focus.startedAt == nil { focus.startedAt = focus.runningSince ?? Date() }
                    data.focus = focus
                }
            } catch {
                writesEnabled = false
                errorMessage = "Saved data could not be loaded. Your original file is preserved. " + error.localizedDescription
                return
            }
        }
        if CanvasImportFormatting.cleanSavedTitles(in: &data) { save() }
        checkTimerLimit()
        refreshDay()
    }

    func save() {
        guard writesEnabled else { return }
        do {
            let bytes = try JSONEncoder().encode(data)
            try bytes.write(to: fileURL, options: .atomic)
            exportWidget()
            StudyDailyReminder.requestRefresh(data: data)
            StudyAccountSaveHook.didSave?(data)
            Task { await StudyTimerActivities.sync() }
        } catch {
            errorMessage = "Changes could not be saved. " + error.localizedDescription
        }
    }

    func refreshDay() {
        guard writesEnabled else { return }
        if data.frozenDay.map({ sameDay($0.date, Date()) }) != true { replan() }
        else { exportWidget(); StudyDailyReminder.requestRefresh(data: data); Task { await StudyTimerActivities.sync() } }
    }

    func replan() {
        if let frozen = data.frozenDay { captureDay(frozen.date, blocks: frozen.blocks) }
        let fresh = Planner.compute(data: data, preserveToday: false)
        data.frozenDay = FrozenDay(date: dayStart(Date()), blocks: fresh.blocks.filter { sameDay($0.date, Date()) })
        captureDay(Date(), blocks: fresh.blocks.filter { sameDay($0.date, Date()) })
        data.replanNeeded = false
        lastPlanMinute = Int(Date().timeIntervalSince1970 / 60)
        notifyReserveIfNeeded(fresh)
        save()
    }

    func refreshScheduleIfNeeded() {
        guard writesEnabled else { return }
        if lastPlanMinute != Int(Date().timeIntervalSince1970 / 60) || data.replanNeeded == true { replan() }
    }

    private func markClassFinished(_ classID: UUID, date: Date, recordID: UUID) {
        var days = data.completedStudyDays ?? []
        if !days.contains(where: { $0.classID == classID && sameDay($0.date, date) }) {
            days.append(CompletedStudyDay(classID: classID, date: dayStart(date), recordID: recordID))
        }
        data.completedStudyDays = days.filter { $0.date >= dayAdding(-120, to: Date()) }
    }

    private func notifyReserveIfNeeded(_ plan: StudyPlan) {
        guard plan.reserveMinutes > 0, data.reserveNoticeDay.map({ sameDay($0, Date()) }) != true else { return }
        data.reserveNoticeDay = Date()
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = "Your plan is using Reserve time"
            content.body = "Your study goals need more time than your Focus and Light windows provide. Check Today for the updated plan."
            content.sound = .default
            try? await center.add(UNNotificationRequest(identifier: "studyplan-reserve-time", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
        }
    }

    private func captureDay(_ day: Date, blocks: [StudyBlock]) {
        var history = data.dailySnapshots ?? []
        let total = blocks.reduce(0) { $0 + $1.minutes }
        if let index = history.firstIndex(where: { sameDay($0.date, day) }) {
            // If the first plan was empty, capture the first positive plan added that day.
            if history[index].plannedMinutes == 0 && total > 0 { history[index].plannedMinutes = total }
        } else { history.append(StudyDaySnapshot(date: dayStart(day), plannedMinutes: total)) }
        data.dailySnapshots = history.filter { $0.date >= dayAdding(-120, to: Date()) }
    }

    func plan(now: Date = Date()) -> StudyPlan {
        if let cachedDisplayPlan, now >= cachedDisplayPlan.at, now < cachedDisplayPlan.expires { return cachedDisplayPlan.value }
        // Study slots use whole minutes. Reuse the calculation between minute ticks,
        // but expire exactly at an assessment/readiness boundary and on every edit.
        let nextMinute = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 60) + 1) * 60)
        let boundary = data.events.flatMap { [$0.date, $0.endDate, $0.studyNotBefore].compactMap { $0 } }
            .filter { $0 > now }.min() ?? nextMinute
        let value = Planner.compute(data: data, preserveToday: true, now: now)
        cachedDisplayPlan = (now, min(nextMinute, boundary), value)
        return value
    }

    func preview(_ candidate: Deadline) -> StudyPlan {
        var copy = data
        copy.events.removeAll { $0.id == candidate.id }
        copy.events.append(candidate)
        return Planner.compute(data: copy, preserveToday: false)
    }

    func schoolClass(_ id: UUID) -> SchoolClass? { data.classes.first { $0.id == id } }
    func className(_ id: UUID?) -> String { id.flatMap(schoolClass)?.name ?? "Personal" }
    func color(_ id: UUID?) -> Color { id.flatMap(schoolClass)?.color.color ?? Brand.accent }
    func colorInk(_ id: UUID) -> Color { schoolClass(id)?.color.ink ?? .white }
    func event(_ id: UUID?) -> Deadline? { data.events.first { $0.id == id } }

    func topicName(_ block: StudyBlock) -> String? {
        guard let id = block.topicID else { return nil }
        return event(block.eventID)?.topics?.first { $0.id == id }?.name
    }

    func recordTitle(_ record: StudyRecord) -> String {
        event(record.eventID)?.title ?? record.label ?? "General study"
    }
    func recordClassID(_ record: StudyRecord) -> UUID? { event(record.eventID)?.classID ?? record.classID }
    var focusCreditEvents: [Deadline] {
        guard let focus = data.focus else { return [] }
        return data.events.filter { (focus.creditEventIDs ?? []).contains($0.id) && $0.classID == focus.classID }
    }
    var focusTitle: String {
        if let title = data.focus.flatMap({ event($0.eventID)?.title }) { return title }
        if !focusCreditEvents.isEmpty {
            let names = focusCreditEvents.prefix(2).map(\.title).joined(separator: " + ")
            return names + (focusCreditEvents.count > 2 ? " + \(focusCreditEvents.count - 2) more" : "")
        }
        return data.focus?.label ?? "Study session"
    }
    var focusSubtitle: String {
        focusCreditEvents.isEmpty ? "Class practice · no event attached" : focusCreditEvents.count == 1 ? "Minutes count toward this goal" : "Minutes split between \(focusCreditEvents.count) selected goals"
    }
    var focusClassID: UUID? { data.focus.flatMap { event($0.eventID)?.classID ?? $0.classID } }

    func records(on day: Date) -> [StudyRecord] { data.records.filter { sameDay($0.date, day) } }

    func addClass(name: String, color: ClassColor) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        data.classes.append(SchoolClass(name: clean, color: color))
        save()
    }

    func updateClass(_ id: UUID, name: String, color: ClassColor) {
        guard let index = data.classes.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        data.classes[index].name = clean
        data.classes[index].color = color
        save()
    }

    func upsert(_ candidate: Deadline) {
        if let key = candidate.canvasSourceKey { data.canvasIgnoredSourceKeys?.removeAll { $0 == key } }
        if let index = data.events.firstIndex(where: { $0.id == candidate.id }) {
            if data.events[index].kind.needsStudy != candidate.kind.needsStudy {
                data.records.removeAll { $0.eventID == candidate.id }
                data.frozenDay?.blocks.removeAll { $0.eventID == candidate.id }
            }
            data.events[index] = candidate
        } else {
            var newEvent = candidate
            if newEvent.kind.needsStudy && newEvent.studyReadiness == nil { newEvent.studyReadiness = "waiting" }
            data.events.append(newEvent)
        }
        data.replanNeeded = true
        save()
    }

    @discardableResult
    func saveRepeatingEvent(_ candidate: Deadline, frequency: EventRepeatFrequency, until: Date, replacingFutureOf existing: Deadline? = nil) -> Bool {
        guard candidate.kind == .event else { return false }
        // Generate and validate before changing the saved plan.
        guard let copies = try? EventRepeater.events(from: candidate, frequency: frequency, until: until, seriesID: existing?.repeatRule?.seriesID) else { return false }
        var removed = Set<UUID>([candidate.id])
        if let existing, let rule = existing.repeatRule {
            let cutoff = existing.seriesOccurrenceDate ?? existing.date
            removed.formUnion(data.events.filter { $0.repeatRule?.seriesID == rule.seriesID && ($0.seriesOccurrenceDate ?? $0.date) >= cutoff }.map(\.id))
        }
        guard data.focus?.eventID.map({ removed.contains($0) }) != true else { return false }
        data.events.removeAll { removed.contains($0.id) }
        data.records.removeAll { $0.eventID.map { removed.contains($0) } == true }
        data.frozenDay?.blocks.removeAll { removed.contains($0.eventID) }
        data.events.append(contentsOf: copies)
        data.replanNeeded = true
        replan()
        return true
    }

    func deleteFollowingEvents(_ existing: Deadline) {
        guard data.focus == nil, let rule = existing.repeatRule else { return }
        let cutoff = existing.seriesOccurrenceDate ?? existing.date
        let removedEvents = data.events.filter { $0.repeatRule?.seriesID == rule.seriesID && ($0.seriesOccurrenceDate ?? $0.date) >= cutoff }
        let removed = Set(removedEvents.map(\.id))
        var ignored = Set(data.canvasIgnoredSourceKeys ?? [])
        ignored.formUnion(removedEvents.compactMap(\.canvasSourceKey))
        data.canvasIgnoredSourceKeys = ignored.sorted()
        data.events.removeAll { removed.contains($0.id) }
        data.records.removeAll { $0.eventID.map { removed.contains($0) } == true }
        data.frozenDay?.blocks.removeAll { removed.contains($0.eventID) }
        data.replanNeeded = true
        replan()
    }

    func deleteCalendar(_ id: UUID) {
        let googleKeys = data.events.filter { $0.classID == id }.compactMap(\.googleCalendarSourceKey)
        data.googleCalendarIgnoredSourceKeys = Array(Set((data.googleCalendarIgnoredSourceKeys ?? []) + googleKeys)).sorted()

        guard data.focus == nil else { return }
        let removedEvents = data.events.filter { $0.classID == id }
        let removedIDs = Set(removedEvents.map(\.id))
        var ignored = Set(data.canvasIgnoredSourceKeys ?? [])
        ignored.formUnion(removedEvents.compactMap(\.canvasSourceKey))
        data.canvasIgnoredSourceKeys = ignored.sorted()
        data.classes.removeAll { $0.id == id }
        data.events.removeAll { removedIDs.contains($0.id) }
        data.records.removeAll { $0.classID == id || $0.eventID.map { removedIDs.contains($0) } == true }
        data.frozenDay?.blocks.removeAll { removedIDs.contains($0.eventID) }
        if data.checklistTasks != nil {
            for index in data.checklistTasks!.indices where data.checklistTasks![index].classID == id {
                data.checklistTasks![index].classID = nil
            }
        }
        replan()
    }

    func deleteEvent(_ id: UUID) {
        if let key = data.events.first(where: { $0.id == id })?.googleCalendarSourceKey {
            data.googleCalendarIgnoredSourceKeys = Array(Set((data.googleCalendarIgnoredSourceKeys ?? []) + [key])).sorted()
        }
        if let key = data.events.first(where: { $0.id == id })?.canvasSourceKey {
            var ignored = Set(data.canvasIgnoredSourceKeys ?? [])
            ignored.insert(key); data.canvasIgnoredSourceKeys = ignored.sorted()
        }
        data.events.removeAll { $0.id == id }
        data.records.removeAll { $0.eventID == id }
        data.frozenDay?.blocks.removeAll { $0.eventID == id }
        if data.focus?.eventID == id { data.focus = nil }
        data.replanNeeded = true
        save()
    }

    func toggleAssignment(_ id: UUID) {
        guard let index = data.events.firstIndex(where: { $0.id == id }) else { return }
        data.events[index].assignmentDone.toggle()
        data.events[index].assignmentCompletedAt = data.events[index].assignmentDone ? Date() : nil
        data.replanNeeded = true
        save()
    }

    func sessionRemaining(_ block: StudyBlock) -> Int {
        guard let event = event(block.eventID) else { return 0 }
        let original = data.frozenDay?.blocks.first { $0.id == block.id } ?? block
        return min(block.minutes, min(data.remaining(event), data.blockRemaining(original)))
    }

    func log(_ minutes: Int, block: StudyBlock) {
        guard sameDay(block.date, Date()), let test = event(block.eventID) else { return }
        let amount = min(max(0, minutes), sessionRemaining(block))
        guard amount > 0 else { return }
        data.records.append(StudyRecord(eventID: test.id, date: Date(), minutes: amount, blockID: block.id, topicID: block.topicID))
        if data.blockRemaining(data.frozenDay?.blocks.first { $0.id == block.id } ?? block) == 0 {
            if let record = data.records.last { markClassFinished(test.classID, date: record.date, recordID: record.id) }
            sessionFinished = true
            AudioServicesPlayAlertSound(1005)
        }
        replan()
    }

    func undoRecord(_ id: UUID) {
        data.records.removeAll { $0.id == id }
        data.completedStudyDays?.removeAll { $0.recordID == id }
        replan()
    }

    func setWeekly(_ index: Int, minutes: Int) {
        guard data.weeklyMinutes.indices.contains(index) else { return }
        data.weeklyMinutes[index] = minutes
        data.replanNeeded = true
        save()
    }

    func setWeeklyWindows(_ index: Int, windows: [StudyWindow]) {
        var all = data.weeklyWindows ?? AppData.defaultWindows
        guard all.indices.contains(index) else { return }
        all[index] = windows
        data.weeklyWindows = all
        data.replanNeeded = true
        save()
    }

    func setOverride(date: Date, minutes: Int, windows: [StudyWindow]? = nil) {
        let oldWindows = data.overrides.first { sameDay($0.date, date) }?.windows
        data.overrides.removeAll { sameDay($0.date, date) }
        data.overrides.append(DayOverride(date: dayStart(date), minutes: minutes, windows: windows ?? oldWindows))
        data.replanNeeded = true
        save()
    }

    func removeOverride(_ date: Date) {
        data.overrides.removeAll { sameDay($0.date, date) }
        data.replanNeeded = true
        save()
    }

    func busyToday(minutes: Int) {
        setOverride(date: Date(), minutes: minutes)
        replan()
    }

    func completeChecklist(_ id: UUID) {
        guard let index = data.checklistTasks?.firstIndex(where: { $0.id == id }),
              let task = data.checklistTasks?[index], !task.done else { return }
        data.checklistTasks?[index].done = true
        if let next = task.nextOccurrence(after: Date()), !(data.checklistTasks ?? []).contains(where: { $0.repeatSeriesID == next.repeatSeriesID && $0.scheduledDate == next.scheduledDate }) { data.checklistTasks?.append(next) }
        save()
    }

    func startGeneralTimer(classID: UUID, minutes: Int, creditEventIDs: [UUID] = []) {
        guard data.focus == nil, schoolClass(classID) != nil, (1...1440).contains(minutes) else { return }
        data.focus = FocusSession(creditEventIDs: creditEventIDs.filter { id in data.events.contains { $0.id == id && $0.classID == classID && $0.kind != .event } }, eventID: nil, blockID: UUID(), topicID: nil, targetMinutes: minutes,
            startedAt: Date(), classID: classID, label: "General study · " + className(classID))
        sessionFinished = false
        scheduleTimerAlert()
        replan()
    }

    func startTimer(_ block: StudyBlock) {
        guard data.focus == nil, sameDay(block.date, Date()) else { return }
        let target = sessionRemaining(block)
        guard target > 0 else { return }
        var active = block
        active.id = UUID()
        active.date = Date()
        active.minutes = target
        var today = data.frozenDay?.blocks.filter { sameDay($0.date, Date()) && $0.id != block.id } ?? []
        today.append(active)
        data.frozenDay = FrozenDay(date: dayStart(Date()), blocks: today)
        data.focus = FocusSession(eventID: block.eventID, blockID: active.id, topicID: block.topicID, targetMinutes: target, startedAt: active.date)
        sessionFinished = false
        scheduleTimerAlert()
        replan()
    }

    func toggleTimer() {
        checkTimerLimit()
        guard var focus = data.focus else { return }
        if focus.runningSince != nil {
            focus.accumulatedSeconds = focus.seconds(at: Date())
            focus.runningSince = nil
        } else { focus.runningSince = Date() }
        data.focus = focus
        scheduleTimerAlert()
        replan()
    }

    private let timerNotificationID = "studyplan-focus-finished"

    func scheduleTimerAlert() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [timerNotificationID])
        guard let focus = data.focus, focus.runningSince != nil, let target = focus.targetMinutes else { return }
        let remaining = Double(target * 60) - focus.seconds(at: Date())
        guard remaining > 0 else { return }
        let blockID = focus.blockID
        let runningSince = focus.runningSince
        Task { @MainActor [weak self] in
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted, let self, let current = self.data.focus,
                  current.blockID == blockID, current.runningSince == runningSince,
                  current.runningSince != nil else { return }
            let secondsLeft = Double(target * 60) - current.seconds(at: Date())
            guard secondsLeft > 0 else { self.checkTimerLimit(); return }
            let content = UNMutableNotificationContent()
            content.title = "Study session complete"
            content.body = "Your planned minutes are finished. This session will be checked off."
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: self.timerNotificationID, content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, secondsLeft), repeats: false)))
        }
    }

    func checkTimerLimit() {
        guard let focus = data.focus, let target = focus.targetMinutes,
              focus.seconds(at: Date()) >= Double(target * 60) else { return }
        finishTimer()
        sessionFinished = true
        if UIApplication.shared.applicationState == .active {
            AudioServicesPlayAlertSound(1005)
        }
    }

    func discardTimer() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [timerNotificationID])
        data.focus = nil; presentFocusTimer = false; replan()
    }

    func finishTimer() {
        presentFocusTimer = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [timerNotificationID])
        guard let focus = data.focus else { return }
        if focus.eventID == nil, let classID = focus.classID {
            let limit = max(0, focus.targetMinutes ?? 0)
            let minutes = min(limit, max(0, Int(focus.seconds(at: Date()) / 60)))
            if minutes > 0 {
                let completedAt: Date
                if let running = focus.runningSince, focus.seconds(at: Date()) >= Double(limit * 60) {
                    completedAt = running.addingTimeInterval(max(0, Double(limit * 60) - focus.accumulatedSeconds))
                } else { completedAt = Date() }
                let goals = data.events.filter { (focus.creditEventIDs ?? []).contains($0.id) && $0.classID == classID && $0.kind != .event && $0.preparationReadyAt == nil && (($0.kind != .assignment || !$0.assignmentDone) && ($0.studyMinutes == 0 || data.remaining($0) > 0)) }.sorted { $0.date < $1.date }
                var credits = Array(repeating: 0, count: goals.count)
                var remaining = minutes
                // Round-robin credit counts each actual minute exactly once.
                while remaining > 0 {
                    var advanced = false
                    for index in goals.indices where credits[index] < (goals[index].studyMinutes == 0 ? minutes : data.remaining(goals[index])) && remaining > 0 {
                        credits[index] += 1; remaining -= 1; advanced = true
                    }
                    if !advanced { break }
                }
                for index in goals.indices where credits[index] > 0 {
                    data.records.append(StudyRecord(eventID: goals[index].id, date: completedAt, minutes: credits[index], blockID: focus.blockID, classID: classID, label: goals[index].title))
                }
                if remaining > 0 {
                    data.records.append(StudyRecord(eventID: nil, date: completedAt, minutes: remaining,
                        blockID: focus.blockID, classID: classID, label: focus.label))
                }
            }
            data.focus = nil
            replan()
            return
        }
        guard let test = event(focus.eventID) else {
            data.focus = nil
            save()
            return
        }
        let block = data.frozenDay?.blocks.first { $0.id == focus.blockID }
        let limit = focus.targetMinutes ?? block.map { data.blockRemaining($0) } ?? data.remaining(test)
        let minutes = min(Int(focus.seconds(at: Date()) / 60), min(limit, data.remaining(test)))
        if minutes > 0 {
            let completedAt: Date
            if let started = focus.runningSince, focus.seconds(at: Date()) >= Double(limit * 60) {
                completedAt = started.addingTimeInterval(max(0, Double(limit * 60) - focus.accumulatedSeconds))
            } else { completedAt = Date() }
            let record = StudyRecord(eventID: test.id, date: completedAt, minutes: minutes, blockID: focus.blockID, topicID: focus.topicID)
            data.records.append(record)
            if minutes >= limit {
                markClassFinished(test.classID, date: record.date, recordID: record.id)
            }
        }
        data.focus = nil
        replan()
    }

    private func exportWidget() {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: studyPlanAppGroup) != nil,
              let defaults = UserDefaults(suiteName: studyPlanAppGroup) else { return }
        if let focus = data.focus {
            let snapshot = StudyTimerSnapshot(sessionID: focus.blockID, title: focusTitle,
                targetMinutes: focus.targetMinutes ?? 12000, accumulatedSeconds: focus.accumulatedSeconds, runningSince: focus.runningSince,
                calendarName: className(focusClassID), isGeneralStudy: focus.eventID == nil && focusCreditEvents.isEmpty)
            if let bytes = try? JSONEncoder().encode(snapshot) { defaults.set(bytes, forKey: "studyTimer") }
        } else { defaults.removeObject(forKey: "studyTimer") }
        let schedule = plan()
        let payload = (0..<7).map { offset -> WidgetDayPayload in
            let day = dayAdding(offset, to: dayStart(Date()))
            let blocks = schedule.blocks.filter { sameDay($0.date, day) }
            let assignments = data.events.filter {
                $0.kind == .assignment && !$0.assignmentDone && $0.date < dayAdding(1, to: day)
            }
            let nextTask: String
            if let first = blocks.first {
                nextTask = "Study: \(event(first.eventID)?.title ?? "Test")"
            } else if let first = assignments.sorted(by: { $0.date < $1.date }).first {
                nextTask = "Finish: \(first.title)"
            } else { nextTask = "No tasks planned" }
            return WidgetDayPayload(date: day, nextTask: nextTask, studyMinutes: blocks.reduce(0) { $0 + $1.minutes }, assignments: assignments.count)
        }
        if let bytes = try? JSONEncoder().encode(payload) {
            defaults.set(bytes, forKey: "widgetDays")
            WidgetCenter.shared.reloadTimelines(ofKind: "StudyPlanWidget")
        }
    }
}

// MARK: - Main tabs

struct ContentView: View {
    @StateObject private var store = StudyStore.shared
    @State private var showGoogleCalendarConnection = false
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        StudyWorkspaceView(store: store)
            .background(ReferenceStyle.canvas)
            .preferredColorScheme(.dark).buttonStyle(.plain)
            .tint(ReferenceStyle.orange)
            .buttonStyle(.plain)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in store.checkTimerLimit(); store.refreshScheduleIfNeeded() }
        .alert("Study session complete", isPresented: $store.sessionFinished) {
            Button("Done", role: .cancel) { }
        } message: { Text("Your planned minutes have been saved and the session is checked off.") }
        .task(id: scenePhase) {
            if scenePhase == .active {
                var firstPass = true
                while !Task.isCancelled {
                    StudyAccount.shared.retrySync()
                    await CanvasAutoSync.shared.refresh(force: firstPass)
                    await GoogleCalendarSync.shared.refresh(force: firstPass)
                    firstPass = false
                    do { try await Task.sleep(for: .seconds(60)) } catch { break }
                }
            } else if scenePhase == .background { CanvasAutoSync.shared.schedule(); GoogleCalendarSync.shared.scheduleBackgroundRefresh() }
        }
        .task { showGoogleCalendarConnection = GoogleCalendarSync.shared.shouldOfferConnection() }
        .sheet(isPresented: $showGoogleCalendarConnection) { NavigationStack { GoogleCalendarConnectionView() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.checkTimerLimit(); store.refreshDay(); store.refreshScheduleIfNeeded() }
        }
        .alert("Storage problem", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
    }
}

// MARK: - Calendar

struct CalendarEntry: Identifiable {
    var id: String
    var eventID: UUID
    var classID: UUID
    var date: Date
    var title: String
    var studyMinutes: Int?
}

struct SchoolCalendarView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var month = Date()
    @State private var weekMode = false
    @State private var selectedDay = Date()
    @State private var selectedClass: UUID?
    @State private var showingNew = false
    @State private var editing: Deadline?
    @AppStorage("showStudyOnCalendar") private var showStudy = true
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)

    private var monthStart: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: month)) ?? month
    }

    private var dates: [Date?] {
        let calendar = Calendar.current
        let count = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let weekday = calendar.component(.weekday, from: monthStart)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        var result: [Date?] = Array(repeating: nil, count: offset)
        result += (0..<count).map { Optional(dayAdding($0, to: monthStart)) }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    private var weekdayLabels: [String] {
        let names = Calendar.current.shortWeekdaySymbols
        let offset = Calendar.current.firstWeekday - 1
        return Array(names[offset...]) + Array(names[..<offset])
    }

    private var entries: [CalendarEntry] {
        var result = store.data.events.filter { !($0.kind == .assignment && $0.assignmentDone) }.map {
            CalendarEntry(id: $0.id.uuidString, eventID: $0.id, classID: $0.classID, date: $0.date, title: $0.title, studyMinutes: nil)
        }
        if showStudy {
            result += store.plan().blocks.compactMap { block in
                guard let event = store.event(block.eventID) else { return nil }
                return CalendarEntry(id: block.id.uuidString, eventID: event.id, classID: event.classID, date: block.date, title: store.topicName(block) ?? "Study \(store.className(event.classID))", studyMinutes: block.minutes)
            }
        }
        return result.filter { selectedClass == nil || $0.classID == selectedClass }.sorted { $0.date < $1.date }
    }

    var body: some View {
        let currentEntries = entries
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    filters
                    Picker("Calendar view", selection: $weekMode) {
                        Text("Month").tag(false)
                        Text("Week").tag(true)
                    }.pickerStyle(.segmented)
                    Toggle("Show study sessions", isOn: $showStudy).font(.subheadline)
                    HStack {
                        Text(month.formatted(.dateTime.month(.wide).year())).font(.title2.bold())
                        Spacer()
                        Button { changeMonth(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous calendar period")
                        Button { changeMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next calendar period")
                    }
                    if textSize.isAccessibilitySize {
                        DatePicker("Choose calendar date", selection: $selectedDay, displayedComponents: .date)
                        Text("Events for the selected day appear below.").font(.subheadline).foregroundStyle(.secondary)
                    } else if weekMode {
                        WeekCalendarGrid(store: store, selectedDay: $selectedDay, entries: currentEntries) { editing = store.event($0.eventID) }
                    } else {
                    VStack(spacing: 8) {
                        LazyVGrid(columns: columns) {
                            ForEach(weekdayLabels.indices, id: \.self) {
                                Text(weekdayLabels[$0]).font(.caption2.bold()).foregroundStyle(.secondary)
                            }
                        }
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(dates.indices, id: \.self) { index in
                                if let date = dates[index] {
                                    dayCell(date, entries: currentEntries.filter { sameDay($0.date, date) })
                                } else { Color.clear.frame(height: 100) }
                            }
                        }
                    }
                    .padding(10)
                    .background(Brand.surface, in: RoundedRectangle(cornerRadius: 24))
                    }
                    Text("Your agenda").font(.title2.bold())
                    Text(selectedDay.formatted(.dateTime.weekday(.wide).month().day())).font(.subheadline).foregroundStyle(.secondary)
                    let agenda = currentEntries.filter { sameDay($0.date, selectedDay) }
                    if agenda.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "calendar.badge.plus").font(.largeTitle).foregroundStyle(Brand.accent)
                            Text("No events").font(.headline)
                            Text(store.data.classes.isEmpty ? "Add your first calendar in Schedule." : "Tap + to add an event, quiz, assignment, or test.").foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity).padding(28)
                    }
                    ForEach(agenda) { entry in
                        Button { editing = store.event(entry.eventID) } label: {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 3).fill(store.color(entry.classID)).frame(width: 5)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(entry.title).font(.headline).foregroundStyle(.primary)
                                    Text("\(store.className(entry.classID)) · " + entry.date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let minutes = entry.studyMinutes {
                                    Text(minutesLabel(minutes)).font(.caption.bold()).foregroundStyle(store.color(entry.classID))
                                }
                            }
                            .padding(16).frame(minHeight: 80)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 16).padding(.vertical, 20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Calendar")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Today") { month = Date(); selectedDay = Date() }.buttonStyle(ReferenceSecondaryButtonStyle())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingNew = true } label: { Label("Add", systemImage: "plus") }
                        .disabled(store.data.classes.isEmpty)
                }
            }
            .sheet(isPresented: $showingNew) {
                EventEditor(store: store, initialDate: selectedDay, preferredClass: selectedClass)
            }
            .sheet(item: $editing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All Calendars", color: Brand.accent, id: nil)
                ForEach(store.data.classes) { chip($0.name, color: $0.color.color, id: $0.id) }
            }
        }
    }

    private func chip(_ title: String, color: Color, id: UUID?) -> some View {
        Button { selectedClass = id } label: {
            HStack(spacing: 7) {
                Circle().fill(color).frame(width: 9, height: 9)
                Text(title).font(.subheadline.weight(.medium))
                if selectedClass == id { Image(systemName: "checkmark").font(.caption.bold()) }
            }
            .foregroundStyle(.primary).padding(.horizontal, 12).padding(.vertical, 10)
            .background(color.opacity(selectedClass == id ? 0.18 : 0.06), in: Capsule())
        }.buttonStyle(.plain)
    }

    private func dayCell(_ date: Date, entries: [CalendarEntry]) -> some View {
        let selected = sameDay(date, selectedDay)
        return Button { selectedDay = date } label: {
            VStack(spacing: 4) {
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(.caption.bold())
                    .foregroundStyle(selected ? Color.white : sameDay(date, Date()) ? Brand.accent : Color.primary)
                    .frame(width: 25, height: 25)
                    .background(selected ? Brand.accent : Color.clear, in: Circle())
                    .frame(maxWidth: .infinity)
                ForEach(Array(entries.prefix(2))) { entry in
                    Text(entry.title).font(.caption2.weight(.semibold)).lineLimit(1)
                        .foregroundStyle(store.colorInk(entry.classID)).padding(.horizontal, 3)
                        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 19)
                        .background(store.color(entry.classID), in: RoundedRectangle(cornerRadius: 4))
                }
                if entries.count > 2 { Text("+\(entries.count - 2) more").font(.caption2).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 2).padding(.top, 4).frame(maxWidth: .infinity).frame(height: 100)
            .background(selected ? Brand.accent.opacity(0.07) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityValue(entries.isEmpty ? "No events" : entries.map(\.title).joined(separator: ", "))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func changeMonth(_ amount: Int) {
        if weekMode {
            selectedDay = dayAdding(amount * 7, to: selectedDay)
            month = selectedDay
            return
        }
        let next = Calendar.current.date(byAdding: .month, value: amount, to: monthStart) ?? month
        month = next
        selectedDay = next
    }
}

// MARK: - Events, topics and workload preview

struct EventEditor: View {
    @FocusState private var titleFocused: Bool
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    let existing: Deadline?
    @State private var eventID: UUID
    @State private var preparationReadyAt: Date?
    @State private var classID: UUID?
    @State private var kind: DeadlineKind
    @State private var title: String
    @State private var date: Date
    @State private var minutes: Int
    @State private var topics: [TestTopic]
    @State private var readiness: String
    @State private var readyDate: Date
    @State private var prerequisiteID: UUID?
    @State private var deleting = false
    @State private var showingPreview = false
    @State private var eventDuration = 60
    @State private var repeatFrequency: EventRepeatFrequency
    @State private var repeatUntil: Date
    @State private var choosingRepeat = false
    @State private var savingSeries = false
    @State private var recurrenceSaveError: String?

    init(store: StudyStore, initialDate: Date, existing: Deadline? = nil, preferredClass: UUID? = nil) {
        self.store = store
        self.existing = existing
        _eventID = State(initialValue: existing?.id ?? UUID())
        _preparationReadyAt = State(initialValue: existing?.preparationReadyAt)
        _repeatFrequency = State(initialValue: existing?.repeatRule?.frequency ?? .none)
        let first = existing?.date ?? initialDate
        _repeatUntil = State(initialValue: existing?.repeatRule?.until ?? Calendar.current.date(byAdding: .month, value: 3, to: first) ?? first)
        _classID = State(initialValue: existing?.classID ?? preferredClass ?? store.data.classes.first?.id)
        _kind = State(initialValue: existing?.kind ?? .test)
        _title = State(initialValue: existing?.title ?? "")
        _date = State(initialValue: existing?.date ?? initialDate)
        _minutes = State(initialValue: max(0, existing?.studyMinutes ?? 120))
        _topics = State(initialValue: existing?.topics ?? [])
        _readiness = State(initialValue: existing?.studyReadiness ?? "ready")
        _readyDate = State(initialValue: existing?.studyNotBefore ?? Date())
        _prerequisiteID = State(initialValue: existing?.prerequisiteID)
        _eventDuration = State(initialValue: max(1, Int((existing?.endDate ?? initialDate.addingTimeInterval(3600)).timeIntervalSince(existing?.date ?? initialDate) / 60)))
    }

    private var editingActiveSession: Bool {
        guard let runningID = store.data.focus?.eventID, let existing else { return false }
        return existing.id == runningID
    }
    private var canSave: Bool {
        guard classID != nil else { return false }
        if kind.needsStudy {
            if readiness == "date" && readyDate >= date { return false }
            if readiness == "assessment" && !earlierAssessments.contains(where: { $0.id == prerequisiteID }) { return false }
            return minutes >= 0 && minutes <= 12000
        }
        if kind == .event && (eventDuration <= 0 || recurrenceError != nil) { return false }
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var candidate: Deadline? {
        guard let classID, canSave else { return nil }
        var result = Deadline(
            classID: classID, kind: kind,
            title: kind.needsStudy && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "\(store.className(classID)) \(kind.rawValue)" : title.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date, studyMinutes: kind.needsStudy ? minutes : 0,
            topics: kind.needsStudy ? topics.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } : nil
        )
        result.preparationReadyAt = kind.needsStudy ? preparationReadyAt : nil
        result.endDate = kind == .event ? date.addingTimeInterval(Double(max(1, eventDuration)) * 60) : nil
        result.studyReadiness = kind.needsStudy ? readiness : nil
        result.studyNotBefore = kind.needsStudy && readiness == "date" ? readyDate : nil
        result.prerequisiteID = kind.needsStudy && readiness == "assessment" ? prerequisiteID : nil
        result.canvasDetails = existing?.canvasDetails
        result.canvasSourceKey = existing?.canvasSourceKey
        result.classroomSourceKey = existing?.classroomSourceKey
        result.repeatRule = kind == .event ? existing?.repeatRule : nil
        result.seriesOccurrenceDate = kind == .event ? existing?.seriesOccurrenceDate : nil
        result.id = eventID
        result.assignmentDone = existing?.kind == kind && existing?.assignmentDone == true
        result.assignmentCompletedAt = result.assignmentDone ? existing?.assignmentCompletedAt : nil
        return result
    }

    private var recurrenceError: String? {
        guard kind == .event, repeatFrequency != .none else { return nil }
        do { _ = try EventRepeater.dates(start: date, frequency: repeatFrequency, until: repeatUntil); return nil }
        catch { return error.localizedDescription }
    }
    private var repeatSettingsChanged: Bool {
        repeatFrequency != (existing?.repeatRule?.frequency ?? .none) ||
        (repeatFrequency != .none && !sameDay(repeatUntil, existing?.repeatRule?.until ?? repeatUntil))
    }
    private func saveOccurrence() {
        guard let candidate else { return }
        store.upsert(candidate); store.replan(); dismiss()
    }
    private func saveSeries() {
        guard let candidate else { return }
        if store.saveRepeatingEvent(candidate, frequency: repeatFrequency, until: repeatUntil, replacingFutureOf: existing) {
            dismiss()
        } else { recurrenceSaveError = "The repeating events could not be saved. Check the repeat dates. Finish a running session only if it belongs to an event being changed." }
    }
    private var repeatFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReferenceSectionTitle(title: "Repeat")
            readinessSelector(title: "Repeats", value: repeatFrequency.rawValue) { choosingRepeat = true }
            if repeatFrequency != .none {
                DatePicker("Repeat until", selection: $repeatUntil, displayedComponents: .date)
                if let recurrenceError {
                    Text(recurrenceError).font(.caption).foregroundStyle(ReferenceStyle.orange)
                } else if let dates = try? EventRepeater.dates(start: date, frequency: repeatFrequency, until: repeatUntil) {
                    Text("\(dates.count) events through " + repeatUntil.formatted(date: .abbreviated, time: .omitted) + ". Each blocks study time on its date.")
                        .font(.caption).foregroundStyle(ReferenceStyle.muted)
                }
            }
            if existing?.repeatRule != nil {
                Text("Choose whether changes affect this occurrence or this and following events when saving. Earlier events stay as they are.")
                    .font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
        }.padding(16).background(ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 18))
    }
    private var repeatSelection: some View {
        NavigationStack {
            ReferenceForm {
                ForEach(EventRepeatFrequency.allCases, id: \.self) { frequency in
                    Button {
                        repeatFrequency = frequency
                        if frequency == .yearly, let nextYear = Calendar.current.date(byAdding: .year, value: 1, to: date), repeatUntil < nextYear { repeatUntil = nextYear }
                        choosingRepeat = false
                    } label: {
                        HStack {
                            Text(frequency.rawValue); Spacer()
                            if repeatFrequency == frequency { Image(systemName: "checkmark").foregroundStyle(ReferenceStyle.orange) }
                        }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(repeatFrequency == frequency ? .isSelected : [])
                }
            }.referenceReadHeader("Repeat event") { choosingRepeat = false }
        }
    }

    private var earlierAssessments: [Deadline] {
        store.data.events.filter { $0.id != eventID && $0.classID == classID && $0.kind != .event && $0.date < date }
            .sorted { $0.date < $1.date }
    }

    @State private var choosingReadiness = false
    @State private var choosingPrerequisite = false
    private let readinessOptions: [(String, String)] = [
        ("waiting", "Wait until I’m ready"), ("ready", "I’ve learned this material"),
        ("date", "On a specific date"), ("assessment", "After an assignment, test, or quiz")
    ]
    private var readinessFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReferenceSectionTitle(title: "When studying begins")
            readinessSelector(title: "Material readiness", value: readinessOptions.first { $0.0 == readiness }?.1 ?? "Choose when to begin") { choosingReadiness = true }
            if readiness == "date" {
                DatePicker("Material ready on", selection: $readyDate, displayedComponents: [.date, .hourAndMinute])
                if readyDate >= date { Text("Choose a start before the assessment.").foregroundStyle(ReferenceStyle.orange) }
            }
            if readiness == "assessment" {
                readinessSelector(title: "Earlier coursework", value: earlierAssessments.first { $0.id == prerequisiteID }?.title ?? "Choose an assignment, test, or quiz") { choosingPrerequisite = true }
                Text("Assignments unlock studying when you mark them complete. Tests and quizzes unlock after their scheduled end, or start if no end is known. Canvas cannot verify what you’ve learned.")
                    .font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
            Text(readiness == "waiting" ? "No sessions until you return here and mark the material ready or choose a start. Your deadline stays on the calendar." : "Your study goal uses only free time after this point. If it won’t fit, your plan will warn you.")
                .font(.caption).foregroundStyle(ReferenceStyle.muted)
        }.padding(16).background(ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 18))
    }

    private func readinessSelector(title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.caption).foregroundStyle(ReferenceStyle.muted)
                    Text(value).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.92))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(ReferenceStyle.orange)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(ReferenceStyle.canvas.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ReferenceStyle.line))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var readinessSelection: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "When to start", actionTitle: "Done", action: { choosingReadiness = false }) {
                ForEach(readinessOptions, id: \.0) { option in
                    Button { readiness = option.0; choosingReadiness = false } label: {
                        HStack {
                            Text(option.1).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Image(systemName: readiness == option.0 ? "checkmark.circle.fill" : "circle")
                        }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                    }
                }
            }
        }
    }
    private var prerequisiteSelection: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Earlier coursework", actionTitle: "Done", action: { choosingPrerequisite = false }) {
                Text("Choose coursework in the same calendar, dated before this assessment.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                if earlierAssessments.isEmpty { Text("No earlier assignments, tests, or quizzes in this calendar.").foregroundStyle(ReferenceStyle.muted) }
                ForEach(earlierAssessments) { event in
                    Button { prerequisiteID = event.id; choosingPrerequisite = false } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(event.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                                Text(event.kind.rawValue + " · " + event.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                            Spacer()
                            Image(systemName: prerequisiteID == event.id ? "checkmark.circle.fill" : "circle")
                        }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                    }
                }
            }
        }
    }

    @State private var topicsExpanded = false
    @Environment(\.dynamicTypeSize) private var textSize
    private var accent: Color { store.color(classID) }
    private var typeIcon: String {
        switch kind { case .test: return "doc.text"; case .quiz: return "questionmark.square"; case .assignment: return "checklist"; case .event: return "calendar" }
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    ReferenceCloseButton { dismiss() }.accessibilityLabel("Cancel event changes")
                    Spacer()
                    Text(existing == nil ? "Add event" : "Edit event").font(.subheadline.weight(.semibold))
                    Spacer()
                    Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                }.padding(.horizontal, 20).padding(.top, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        typePicker
                        VStack(alignment: .leading, spacing: 12) {
                            TextField(kind.needsStudy ? "\(kind.rawValue) name (optional)" : "\(kind.rawValue) name", text: $title, axis: .vertical)
                                .font(.title.weight(.semibold)).tracking(-0.5).lineLimit(2...8).submitLabel(.done)
                                .focused($titleFocused)
                                .onSubmit { titleFocused = false }
                                .onChange(of: title) { _, updated in
                                    // Multiline fields can insert a newline instead of
                                    // submitting, even with the Done keyboard label.
                                    guard titleFocused, updated.last?.isNewline == true else { return }
                                    title = updated.trimmingCharacters(in: .newlines)
                                    titleFocused = false
                                }
                            Text(kind.needsStudy ? "Choose the deadline and a study goal. We’ll make room in your plan." : kind == .event ? "Block time for a class, practice, or anything else on your calendar." : "A due date and a to-do. No study estimate needed.")
                                .font(.subheadline).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        VStack(spacing: 0) {
                            CalendarSelector(calendars: store.data.classes, selection: $classID).padding(.horizontal, 16).padding(.vertical, 5)
                            Rectangle().fill(ReferenceStyle.line).frame(height: 1).padding(.horizontal, 16)
                            DatePicker(kind == .assignment ? "Due date" : kind.needsStudy ? kind.rawValue + " date" : "Date", selection: $date, displayedComponents: .date)
                                .font(.subheadline).padding(16)
                            Rectangle().fill(ReferenceStyle.line).frame(height: 1).padding(.horizontal, 16)
                            DatePicker(kind == .assignment ? "Due time" : "Starts at", selection: $date, displayedComponents: .hourAndMinute)
                                .font(.subheadline).padding(16)
                        }.background(ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 18))
                        if store.data.classes.isEmpty {
                            Label("Create a calendar in Plan → Classes first.", systemImage: "info.circle").font(.caption).foregroundStyle(ReferenceStyle.orange)
                        }
                        if kind.needsStudy {
                            VStack(alignment: .leading, spacing: 14) {
                                ReferenceSectionTitle(title: "Study goal")
                                ReferenceEventDuration(minutes: $minutes, maximum: 12000, title: "Total preparation")
                                Text(minutes == 0 ? "Calendar only. No study sessions will be created." : "Split across your available time before the deadline.")
                                    .font(.caption).foregroundStyle(ReferenceStyle.muted)
                                Button { showingPreview = true } label: {
                                    HStack { Image(systemName: "chart.bar.xaxis"); Text("Preview workload"); Spacer(); Image(systemName: "arrow.up.right") }
                                        .font(.subheadline.weight(.medium)).foregroundStyle(ReferenceStyle.orange).frame(minHeight: 44)
                                }.disabled(!canSave).opacity(canSave ? 1 : 0.4)
                            }
                            readinessFields
                            topicFields
                            if existing != nil {
                                DisclosureGroup {
                                    VStack(alignment: .leading, spacing: 14) {
                                        Text(preparationReadyAt == nil ? "Feeling prepared? Remove the rest of this goal’s study sessions without changing your recorded time." : "Remaining sessions are paused because you marked yourself ready. Resume to schedule the outstanding preparation again.")
                                            .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                                        Button {
                                            if preparationReadyAt == nil {
                                                preparationReadyAt = Date()
                                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                            } else { preparationReadyAt = nil }
                                        } label: {
                                            Label(preparationReadyAt == nil ? "Mark ready" : "Resume preparation", systemImage: preparationReadyAt == nil ? "checkmark.seal" : "arrow.uturn.backward")
                                                .frame(maxWidth: .infinity, minHeight: 46)
                                        }.buttonStyle(ReferencePrimaryButton())
                                        Text("Apply with Save changes below. Your deadline stays on the calendar.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                                    }.padding(.top, 12)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "checkmark.seal").foregroundStyle(ReferenceStyle.orange)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("Finish preparation").font(.subheadline.weight(.semibold))
                                            Text(preparationReadyAt == nil ? "Mark this goal ready when you’re prepared" : "Ready · no remaining sessions")
                                                .font(.caption).foregroundStyle(ReferenceStyle.muted)
                                        }
                                        Spacer(minLength: 4)
                                    }
                                }.padding(16).background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 16))
                            }
                        } else if kind == .event {
                            VStack(alignment: .leading, spacing: 14) {
                                ReferenceSectionTitle(title: "Activity duration")
                                ReferenceEventDuration(minutes: $eventDuration, maximum: 1440, title: "Time blocked")
                                if eventDuration == 0 { Text("Enter a duration greater than zero.").font(.caption).foregroundStyle(ReferenceStyle.orange) }
                                Text("Ends " + date.addingTimeInterval(Double(eventDuration) * 60).formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(ReferenceStyle.muted)
                                Text("Study sessions automatically move around this event.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                            repeatFields
                        }
                            if let details = existing?.canvasDetails, !details.isEmpty {
                                DisclosureGroup("Details from Canvas") {
                                    Text(details).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                                        .textSelection(.enabled).padding(.top, 10)
                                }.padding(16).background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 18))
                                Text("Use these instructions to add study topics above. The calendar feed may not include the full syllabus or assignment content.")
                                    .font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                        if existing != nil {
                            Button("Delete event", role: .destructive) { deleting = true }.font(.subheadline).frame(minHeight: 44).disabled(store.data.focus != nil)
                        }
                    }.padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 24)
                }.scrollDismissesKeyboard(.interactively).buttonStyle(.plain).disclosureGroupStyle(ReferenceDisclosureStyle())
                VStack(spacing: 10) {
                    if editingActiveSession {
                        Text("Finish this event’s running session before editing it. Other events can still be edited.").font(.caption).foregroundStyle(ReferenceStyle.orange)
                    }
                    Button {
                        if existing?.repeatRule != nil && kind == .event { savingSeries = true }
                        else if kind == .event && repeatFrequency != .none { saveSeries() }
                        else { saveOccurrence() }
                    } label: { Text(existing == nil ? "Add to plan" : "Save changes").frame(maxWidth: .infinity) }
                        .buttonStyle(ReferencePrimaryButton()).disabled(!canSave || editingActiveSession).opacity(canSave && !editingActiveSession ? 1 : 0.4)
                }.padding(.horizontal, 22).padding(.vertical, 14).background(ReferenceStyle.sheet)
            }
            .background(ReferenceStyle.sheet).foregroundStyle(.white.opacity(0.9)).buttonStyle(.plain)
            .tint(ReferenceStyle.orange).toolbar(.hidden, for: .navigationBar)
            .onAppear { topicsExpanded = !topics.isEmpty }
            .sheet(isPresented: $choosingReadiness) { readinessSelection.presentationDetents([.medium, .large]) }
            .sheet(isPresented: $choosingRepeat) { repeatSelection.presentationDetents([.medium, .large]) }
            .sheet(isPresented: $choosingPrerequisite) { prerequisiteSelection.presentationDetents([.medium, .large]) }
            .sheet(isPresented: $showingPreview) { if let candidate { FeasibilityView(store: store, candidate: candidate) } }
            .confirmationDialog("Delete this event and its progress?", isPresented: $deleting, titleVisibility: .visible) {
                Button(existing?.repeatRule == nil ? "Delete" : "Delete only this event", role: .destructive) { store.deleteEvent(eventID); store.replan(); dismiss() }
                if let existing, existing.repeatRule != nil {
                    Button("Delete this and following events", role: .destructive) { store.deleteFollowingEvents(existing); dismiss() }
                }
                Button("Cancel", role: .cancel) { }
            }
            .confirmationDialog("Update repeating event", isPresented: $savingSeries, titleVisibility: .visible) {
                if !repeatSettingsChanged { Button("Only this event") { saveOccurrence() } }
                Button("This and following events") { saveSeries() }
                Button("Cancel", role: .cancel) { }
            } message: { Text("Earlier occurrences stay unchanged. Repeat-pattern changes apply to this and following events.") }
            .alert("Could not save events", isPresented: Binding(get: { recurrenceSaveError != nil }, set: { if !$0 { recurrenceSaveError = nil } })) {
                Button("OK", role: .cancel) { recurrenceSaveError = nil }
            } message: { Text(recurrenceSaveError ?? "") }
        }.preferredColorScheme(.dark).buttonStyle(.plain)
    }
    private var typePicker: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: textSize.isAccessibilitySize ? 2 : 4), spacing: 6) {
            ForEach(DeadlineKind.allCases, id: \.self) { option in
                Button { kind = option } label: {
                    Text(option.rawValue).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .foregroundStyle(kind == option ? .black : ReferenceStyle.muted)
                        .background(kind == option ? Color.white.opacity(0.94) : .clear, in: Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(kind == option ? .isSelected : [])
            }
        }.padding(4).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 24))
    }
    private var topicFields: some View {
        DisclosureGroup(isExpanded: $topicsExpanded) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach($topics) { $topic in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            TextField("Topic name", text: $topic.name, axis: .vertical).font(.subheadline).lineLimit(1...5)
                            Button { let removedID = topic.id; topics.removeAll { $0.id == removedID } } label: { Image(systemName: "xmark").font(.caption).foregroundStyle(ReferenceStyle.muted).frame(width: 36, height: 44) }.accessibilityLabel("Remove topic")
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Confidence").font(.caption).foregroundStyle(ReferenceStyle.muted)
                            HStack(spacing: 6) {
                            ForEach(1...5, id: \.self) { value in
                                Button { topic.confidence = value } label: {
                                    Text("\(value)").font(.caption.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                                        .foregroundStyle(topic.confidence == value ? .black : ReferenceStyle.muted)
                                        .background(topic.confidence == value ? ReferenceStyle.orange : .white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
                                }.accessibilityLabel("Confidence \(value) of 5").accessibilityAddTraits(topic.confidence == value ? .isSelected : [])
                            }
                            }
                        }
                    }.padding(14).background(ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                }
                Button { topics.append(TestTopic()) } label: { Label("Add topic", systemImage: "plus").font(.subheadline).frame(minHeight: 44) }.foregroundStyle(ReferenceStyle.orange)
                Text("1 = less confident · 5 = more confident. Lower-confidence topics get more study time.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }.padding(.top, 14)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text("Study topics").font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.9))
                Text(topics.isEmpty ? "Optional · focus on what needs practice" : "\(topics.count) topics").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }.padding(.vertical, 8)
        }.tint(ReferenceStyle.muted).disclosureGroupStyle(ReferenceDisclosureStyle())
    }
}

struct FeasibilityView: View {
    @ObservedObject var store: StudyStore
    let candidate: Deadline
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let proposed = store.preview(candidate)
        let baseline = Planner.compute(data: store.data, preserveToday: false)
        NavigationStack {
            ReferenceForm {
                ReferenceFormSection {
                    Text("Your week with this study goal").font(.title3.bold())
                    Text("This previews a full replan. Saving applies the new schedule immediately.").font(.subheadline).foregroundStyle(.secondary)
                }
                ReferenceFormSection("Next seven days") {
                    ForEach(0..<7, id: \.self) { offset in
                        let day = dayAdding(offset, to: dayStart(Date()))
                        let total = proposed.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
                        let old = baseline.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
                        HStack {
                            Text(day.formatted(.dateTime.weekday().day()))
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(minutesLabel(total))
                                Text(total >= old ? "+\(total - old) min" : "\(total - old) min").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                ReferenceFormSection("Fit check") {
                    if proposed.warnings.isEmpty {
                        Label("The study goals fit your available windows.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        ForEach(proposed.warnings.indices, id: \.self) {
                            Label(proposed.warnings[$0], systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        }
                    }
                }
            }
            .navigationTitle("Workload Preview").navigationBarTitleDisplayMode(.inline)
            .referenceReadHeader("Workload preview") { dismiss() }
        }
    }
}

// MARK: - Tasks and progress

struct TasksView: View {
    @ObservedObject var store: StudyStore
    @AppStorage("profileName") private var name = ""
    @State private var day = Date()
    @State private var logging: StudyBlock?
    @State private var showingBusy = false
    @State private var showingWeek = false
    @State private var showingAssistant = false
    @State private var showingRecovery = false
    @State private var showingImport = false
    @State private var showingInsights = false
    @State private var addingChecklist = false
    @State private var confirmingReplan = false
    @State private var addingEvent = false
    @State private var showingCompleted = false

    var body: some View {
        let plan = store.plan()
        let blocks = plan.blocks.filter { sameDay($0.date, day) }
        let studied = store.records(on: day).reduce(0) { $0 + $1.minutes }
        let assignments = store.data.events.filter { $0.kind == .assignment && !$0.assignmentDone }.sorted { $0.date < $1.date }
        let missed = blocks.filter { $0.end < Date() && sameDay($0.date, Date()) }
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("\(assignments.filter { $0.date < Date() }.count) overdue").foregroundStyle(.pink)
                        Text("· \((store.data.checklistTasks ?? []).filter { $0.isAvailable }.count) to-dos")
                    }.font(.headline)
                    Text("\(minutesLabel(studied)) recorded today").font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Button { addingEvent = true } label: { Label("Add a deadline", systemImage: "calendar.badge.plus") }
                    Button { showingImport = true } label: { Label("Import screenshot", systemImage: "text.viewfinder") }
                    Button { showingAssistant = true } label: { Label("Ask Ignite", systemImage: "sparkles") }
                }
                if store.data.focus != nil {
                    Section { Button { store.presentFocusTimer = true } label: { Label("Continue study timer", systemImage: "timer") }.frame(minHeight: 44) }
                }
                if sameDay(day, Date()) && (!missed.isEmpty || store.data.replanNeeded == true) {
                    Section("Adjust your plan") {
                        Text(missed.isEmpty ? "Your availability or deadlines changed." : "\(missed.count) suggested sessions have passed. Your recorded progress is already counted.")
                            .font(.subheadline)
                        Button { showingRecovery = true } label: { Label("Redistribute unfinished study", systemImage: "arrow.triangle.2.circlepath") }
                            .frame(minHeight: 44).disabled(store.data.focus != nil)
                    }
                }
                Section("Your study sessions") {
                    Button {
                        if store.data.focus != nil { confirmingReplan = true }
                        else { day = Date(); store.replan() }
                    } label: {
                        Label("Replan from now", systemImage: "arrow.clockwise")
                    }.frame(minHeight: 44)
                    Text("Move all remaining study sessions into available time from now onward. Recorded progress and completed tasks stay saved.")
                        .font(.caption).foregroundStyle(.secondary)
                    DatePicker("Day", selection: $day, displayedComponents: .date)
                    if blocks.isEmpty {
                        Label("No study sessions scheduled", systemImage: "checkmark.seal")
                        Text("Add a test or quiz, or check your available study windows in Schedule.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(blocks) { block in
                        if let event = store.event(block.eventID) {
                            VStack(alignment: .leading, spacing: 12) {
                                Label(store.className(event.classID), systemImage: "circle.fill")
                                    .font(.caption.weight(.semibold)).foregroundStyle(store.color(event.classID))
                                Text(store.topicName(block) ?? event.title).font(.headline)
                                Text(block.date.formatted(date: .omitted, time: .shortened) + "–" + (store.data.focus?.blockID == block.id ? store.data.focus!.estimatedEnd(at: Date()) : block.end).formatted(date: .omitted, time: .shortened) + " · " + minutesLabel(block.minutes))
                                    .font(.subheadline).foregroundStyle(.secondary)
                                if sameDay(day, Date()) {
                                    ViewThatFits(in: .horizontal) {
                                        HStack(spacing: 18) { sessionActions(block) }
                                        VStack(alignment: .leading, spacing: 8) { sessionActions(block) }
                                    }
                                }
                            }.padding(.vertical, 10)
                        }
                    }
                }
                Section("Checklist") {
                    Button { addingChecklist = true } label: { Label("Add checklist task", systemImage: "plus.circle") }.frame(minHeight: 44)
                    ForEach((store.data.checklistTasks ?? []).filter { $0.isAvailable }) { task in
                        HStack {
                            Button {
                                if let index = store.data.checklistTasks?.firstIndex(where: { $0.id == task.id }) {
                                    store.completeChecklist(task.id)
                                }
                            } label: { Image(systemName: task.done ? "checkmark.circle.fill" : "circle").font(.title2).frame(width: 44, height: 44) }
                            .buttonStyle(.borderless).accessibilityLabel(task.done ? "Mark \(task.title) unfinished" : "Complete \(task.title)")
                            VStack(alignment: .leading) {
                                Text(task.title).strikethrough(task.done).fixedSize(horizontal: false, vertical: true)
                                Text(store.className(task.classID)).font(.caption).foregroundStyle(store.color(task.classID))
                            }
                        }.swipeActions {
                            Button("Delete", role: .destructive) {
                                store.data.checklistTasks?.removeAll { $0.id == task.id }; store.save()
                            }
                        }
                    }
                }
                Section("Assignments") {
                    if assignments.isEmpty { Text("No unfinished assignments.").foregroundStyle(.secondary) }
                    ForEach(assignments) { assignmentRow($0) }
                }
                Section("Make the plan work for you") {
                    if sameDay(day, Date()) {
                        Button { showingBusy = true } label: { Label("Change today's study budget", systemImage: "clock.badge.exclamationmark") }.frame(minHeight: 44)
                        Button { showingRecovery = true } label: { Label("Preview a fresh plan", systemImage: "calendar.badge.clock") }.frame(minHeight: 44).disabled(store.data.focus != nil)
                    }
                    Button { showingInsights = true } label: { Label("Learn from my study time", systemImage: "chart.line.uptrend.xyaxis") }.frame(minHeight: 44)
                    Button { showingWeek = true } label: { Label("Weekly review", systemImage: "chart.bar.doc.horizontal") }.frame(minHeight: 44)
                }
                let records = store.records(on: day)
                if !records.isEmpty {
                    Section("Recorded study") {
                        ForEach(records) { record in
                            VStack(alignment: .leading, spacing: 8) {
                                Label(store.recordTitle(record), systemImage: "checkmark.circle.fill")
                                HStack { Text(minutesLabel(record.minutes)).foregroundStyle(.secondary); Spacer(); Button("Undo") { store.undoRecord(record.id) }.buttonStyle(.borderless).frame(minHeight: 44) }
                            }.padding(.vertical, 4)
                        }
                    }
                }
                let finished = store.data.events.filter { $0.kind == .assignment && $0.assignmentDone }
                Section {
                    Button { showingCompleted = true } label: {
                        Label("Completed tasks (\(finished.count + (store.data.checklistTasks ?? []).filter { $0.done }.count))", systemImage: "checkmark.circle")
                    }.frame(minHeight: 44)
                }
            }
            .listStyle(.insetGrouped).listSectionSpacing(.custom(20))
            .scrollContentBackground(.hidden).background(Brand.background)
            .navigationTitle("Tasks & study").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Today") { day = Date(); store.refreshDay() }.buttonStyle(ReferenceSecondaryButtonStyle()) } }
            .confirmationDialog("Save the active timer and replan from now?", isPresented: $confirmingReplan, titleVisibility: .visible) {
                Button("Save timer & replan") {
                    store.finishTimer()
                    day = Date()
                    store.replan()
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Whole elapsed minutes will be saved before remaining study sessions are moved. Your deadlines and checklist tasks are kept.")
            }
            .navigationDestination(isPresented: $store.presentFocusTimer) { FocusTimerView(store: store) }
            .sheet(isPresented: $showingCompleted) { CompletedTasksView(store: store) }
            .sheet(item: $logging) { LogMinutesView(store: store, block: $0) }
            .sheet(isPresented: $addingEvent) { EventEditor(store: store, initialDate: day) }
            .sheet(isPresented: $showingBusy) { BusyTodayView(store: store) }
            .sheet(isPresented: $showingAssistant) { SmartPlannerView(store: store) }
            .sheet(isPresented: $showingRecovery) { VoicePlanReview(store: store) }
            .sheet(isPresented: $addingChecklist) { ChecklistTaskEditor(store: store) }
            .sheet(isPresented: $showingImport) { ScreenshotImportView(store: store) }
            .sheet(isPresented: $showingInsights) { StudyInsightsView(store: store) }
            .sheet(isPresented: $showingWeek) { WeeklyReviewView(store: store) }
        }
    }

    @ViewBuilder private func sessionActions(_ block: StudyBlock) -> some View {
        Button { store.startTimer(block); store.presentFocusTimer = true } label: { Label("Start", systemImage: "play.fill").frame(maxWidth: .infinity, minHeight: 44, alignment: .center) }
            .buttonStyle(.borderedProminent).disabled(store.data.focus != nil).frame(minHeight: 44)
        Button("Record study time") { logging = block }.buttonStyle(.bordered).disabled(store.data.focus != nil).frame(minHeight: 44)
    }

    private func assignmentRow(_ event: Deadline) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button { store.toggleAssignment(event.id) } label: {
                Image(systemName: event.assignmentDone ? "checkmark.circle.fill" : "circle").font(.title2).frame(width: 44, height: 44)
            }.buttonStyle(.borderless)
                .accessibilityLabel(event.assignmentDone ? "Mark \(event.title) unfinished" : "Mark \(event.title) complete")
            VStack(alignment: .leading, spacing: 6) {
                Text(event.title).font(.headline).strikethrough(event.assignmentDone).fixedSize(horizontal: false, vertical: true)
                Text(store.className(event.classID)).font(.caption).foregroundStyle(.secondary)
                Text("Due " + event.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
                if event.date < Date() && !event.assignmentDone { Label("Overdue", systemImage: "exclamationmark.circle").font(.caption) }
            }.padding(.vertical, 6)
        }
    }
}

struct PlannerMetric: View {
    let title: String
    let value: String
    let icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).foregroundStyle(.primary)
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)
    }
}

struct LogMinutesView: View {
    @ObservedObject var store: StudyStore
    let block: StudyBlock
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 0

    private var maximum: Int {
        guard store.event(block.eventID) != nil else { return 0 }
        return store.sessionRemaining(block)
    }

    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Record study time", actionTitle: "Save study time", canSave: minutes > 0 && maximum > 0, action: { store.log(minutes, block: block); dismiss() }) {
                Text(store.event(block.eventID)?.title ?? "Study session").font(.title.weight(.semibold)).studyItemTitle()
                Text("\(minutesLabel(maximum)) remaining in this session").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                StudyDurationInput(title: "Time studied", minutes: $minutes, maximumMinutes: 12000)
                Text("Minutes are capped at the remaining session target. Reaching it checks the session off; a partial log keeps it unfinished.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }.onAppear { minutes = min(20, maximum) }
        }
    }
}

struct BusyTodayView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 30
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Today’s availability", actionTitle: "Update today’s plan", canSave: store.data.focus == nil, action: { store.busyToday(minutes: minutes); dismiss() }) {
                Text("Make room for today.").font(.title.weight(.semibold))
                Text("Set your total budget, including time you’ve already recorded. Zero means no study today.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                StudyDurationInput(title: "Available study time", minutes: $minutes, maximumMinutes: 1440)
                Text("Unfinished work moves to available windows before each deadline. Your recorded progress stays saved.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                if store.data.focus != nil { Text("Submit your active session before changing today’s budget.").font(.caption).foregroundStyle(ReferenceStyle.orange) }
            }
        }
    }
}

// MARK: - Persistent stopwatch

struct FocusTimerView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDiscard = false
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize = 54
    private var event: Deadline? { store.data.focus.flatMap { store.event($0.eventID) } }
    private var fillColor: Color { store.color(store.focusClassID) }
    var body: some View {
        TimelineView(.periodic(from: Date(), by: 1)) { context in
            let focus = store.data.focus
            let target = max(1, (focus?.targetMinutes ?? 1) * 60)
            let seconds = min(Int(focus?.seconds(at: context.date) ?? 0), target)
            let progress = min(1, max(0, Double(seconds) / Double(target)))
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 24) {
                        HStack {
                            Button { dismiss() } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }.accessibilityLabel("Back to Today")
                            Spacer()
                            Button("Discard") { confirmingDiscard = true }.foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 16)
                        if let event {
                            Text(store.className(event.classID)).font(.subheadline.bold()).foregroundStyle(ReferenceStyle.readableAccent(fillColor))
                            Text(store.plan().blocks.first(where: { $0.id == store.data.focus?.blockID }).flatMap { store.topicName($0) } ?? event.title).font(.title2.bold()).lineLimit(3).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
                            if store.data.focus?.topicID != nil { Text(event.title).font(.subheadline).foregroundStyle(ReferenceStyle.muted) }
                        } else if let focus, focus.eventID == nil {
                            Text(store.className(focus.classID)).font(.subheadline.bold()).foregroundStyle(ReferenceStyle.readableAccent(fillColor))
                            Text(store.focusCreditEvents.isEmpty ? "General study" : store.focusTitle).font(.title2.bold()).lineLimit(3).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            Text(store.focusSubtitle).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                        }
                        Spacer(minLength: 16)
                        ZStack {
                            Circle().stroke(ReferenceStyle.raised, lineWidth: 10)
                            Circle().trim(from: 0, to: progress)
                                .stroke(ReferenceStyle.orange, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            VStack(spacing: 12) {
                                Text(seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) : String(format: "%02d:%02d", seconds / 60, seconds % 60))
                                    .font(.system(size: timerSize, weight: .semibold, design: .default)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                                    .accessibilityLabel("\(seconds / 60) minutes and \(seconds % 60) seconds recorded")
                                Text("Target: " + minutesLabel(target / 60)).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                                Text(minutesLabel(max(0, (target - seconds + 59) / 60)) + " left").font(.caption.weight(.medium)).foregroundStyle(ReferenceStyle.orange)
                            }.padding(24)
                        }.frame(width: max(1, min(280, geometry.size.width - 56)), height: max(1, min(280, geometry.size.width - 56)))
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Credit toward", systemImage: "checkmark.seal").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                            Text(store.focusCreditEvents.isEmpty && event == nil ? "General study · " + store.className(store.focusClassID) : store.focusTitle)
                                .font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                        }.studyListCard()
                        HStack(spacing: 12) {
                            Button { store.toggleTimer() } label: {
                                Label(focus?.runningSince == nil ? "Resume" : "Pause", systemImage: focus?.runningSince == nil ? "play.fill" : "pause.fill").frame(maxWidth: .infinity, minHeight: 48)
                            }.buttonStyle(ReferenceSecondaryButtonStyle()).disabled(focus == nil)
                            Button { store.finishTimer(); dismiss() } label: {
                                Label("Finish & save", systemImage: "checkmark").frame(maxWidth: .infinity)
                            }.buttonStyle(ReferencePrimaryButton()).disabled(focus == nil)
                        }
                        Text("\(seconds / 60) min will be recorded").font(.caption).foregroundStyle(ReferenceStyle.muted)
                        Spacer(minLength: 16)
                    }.padding(24).frame(minHeight: geometry.size.height)
                }
            }
        }
        .background(Brand.background).foregroundStyle(.white)
        .buttonStyle(.plain)
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: store.data.focus == nil) { _, finished in if finished { dismiss() } }
        .confirmationDialog("Discard the timer without recording progress?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { store.discardTimer(); dismiss() }
        }
    }
}

// MARK: - Weekly overview

struct WeeklyOverview: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let plan = store.plan()
        NavigationStack {
            ReferenceForm {
                ReferenceFormSection {
                    BrandBanner(title: "Your week ahead", subtitle: "See the workload before it arrives.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                ReferenceFormSection("Study workload") {
                    ForEach(0..<7, id: \.self) { offset in
                        let day = dayAdding(offset, to: dayStart(Date()))
                        let minutes = plan.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
                        let capacity = Planner.fullCapacity(data: store.data, on: day)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(day.formatted(.dateTime.weekday(.wide).day()))
                                Spacer()
                                Text(minutesLabel(minutes)).font(.subheadline.bold())
                            }
                            ProgressView(value: Double(min(minutes, capacity)), total: Double(max(1, capacity)))
                            Text("\(minutesLabel(capacity)) capacity").font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 5)
                    }
                }
                ReferenceFormSection("Upcoming deadlines") {
                    let upcoming = store.data.events.filter {
                        $0.date >= Date() && $0.date < dayAdding(7, to: Date()) && !($0.kind == .assignment && $0.assignmentDone)
                    }.sorted { $0.date < $1.date }
                    if upcoming.isEmpty { Text("No deadlines in the next seven days.") }
                    ForEach(upcoming) { event in
                        HStack {
                            Circle().fill(store.color(event.classID)).frame(width: 10, height: 10)
                            VStack(alignment: .leading) {
                                Text(event.title)
                                Text(event.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !plan.warnings.isEmpty {
                    ReferenceFormSection("Conflicts") {
                        ForEach(plan.warnings.indices, id: \.self) { Text(plan.warnings[$0]).foregroundStyle(.orange) }
                    }
                }
            }
            .navigationTitle("Weekly Overview").navigationBarTitleDisplayMode(.inline)
            .referenceReadHeader("Your week") { dismiss() }
        }
    }
}

// MARK: - Classes and study schedule

struct ClassesScheduleView: View {
    @ObservedObject var store: StudyStore
    @State private var name = ""
    @State private var color = ClassColor.blue
    @State private var overrideDate = Date()
    private let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    var body: some View {
        NavigationStack {
            ReferenceForm {
                ReferenceFormSection {
                    StudyScreenIntro(icon: "slider.horizontal.3", title: "Make space for study.", detail: "Your calendars, free windows, and daily limits in one place.")
                }.listRowBackground(Color.clear)
                ReferenceFormSection("Your calendars") {
                    ForEach(store.data.classes) { schoolClass in
                        NavigationLink { ClassEditor(store: store, schoolClass: schoolClass) } label: {
                            HStack {
                                Circle().fill(schoolClass.color.color).frame(width: 14, height: 14)
                                Text(schoolClass.name)
                            }
                        }
                    }
                    if store.data.classes.isEmpty { Text("Create a calendar for a class, club, sport, or personal activity.").foregroundStyle(.secondary) }
                }
                ReferenceFormSection("New calendar") {
                    TextField("Calendar name", text: $name)
                    ClassColorChooser(selection: $color)
                    Button("Create Calendar") { store.addClass(name: name, color: color); name = "" }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ReferenceFormSection("Weekly study schedule") {
                    ForEach(0..<7, id: \.self) { index in
                        NavigationLink { WeekdayEditor(store: store, index: index, title: weekdays[index]) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(weekdays[index])
                                Text(minutesLabel(store.data.weeklyMinutes[index])).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                ReferenceFormSection("Override one date") {
                    DatePicker("Date", selection: $overrideDate, displayedComponents: .date)
                    NavigationLink("Edit This Day") { DateScheduleEditor(store: store, date: overrideDate) }
                }
                ReferenceFormSection {
                    Text("A daily budget limits total study time. Free windows determine when it can happen. Timed events block out activities, clubs, and sports. Overlaps respect availability levels; Unavailable always wins. Flexible allows at most 24 hours, only within your configured availability. Reserve windows are used when preferred time cannot meet your goals.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.scrollContentBackground(.hidden).background(Brand.background).navigationTitle("Schedule")
        }
    }
}

struct ClassEditor: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    let classID: UUID
    @State private var name: String
    @State private var color: ClassColor
    init(store: StudyStore, schoolClass: SchoolClass) {
        self.store = store
        classID = schoolClass.id
        _name = State(initialValue: schoolClass.name)
        _color = State(initialValue: schoolClass.color)
    }
    var body: some View {
        ReferenceEditorScreen(title: "Edit calendar", actionTitle: "Save calendar", canSave: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, action: { store.updateClass(classID, name: name, color: color); dismiss() }) {
            TextField("Calendar name", text: $name, axis: .vertical).font(.title.weight(.semibold)).lineLimit(2...5)
            Text("All events in this calendar use its color.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
            ReferenceFormSection("Calendar color") { ClassColorChooser(selection: $color) }
        }
    }
}

struct AvailabilityControl: View {
    let title: String
    @Binding var value: Int
    private var flexibleBinding: Binding<Bool> {
        Binding(get: { value == -1 }, set: { value = $0 ? -1 : 60 })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Flexible · up to 24 hours", isOn: flexibleBinding)
            if value != -1 {
                StudyDurationInput(title: title, minutes: $value, maximumMinutes: 1440)
            } else {
                Text("Study can use up to 24 hours, within your configured free windows.").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 5)
    }
}

// Native time wheels allow individual minutes, instead of 15-minute increments.
struct StudyWindowRow: View {
    @Binding var window: StudyWindow
    @State private var anchor = dayStart(Date())

    private var startBinding: Binding<Date> {
        Binding(
            get: { clockDate(window.startMinute, on: anchor) },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                window.startMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }

    private var endBinding: Binding<Date> {
        Binding(
            get: { clockDate(window.endMinute, on: anchor) },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                let total = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                window.endMinute = total == 0 ? 1440 : total
            }
        )
    }

    private var level: StudyWindowLevel { window.level ?? .focus }
    private func title(for level: StudyWindowLevel) -> String { level.displayTitle }
    private var explanation: String {
        switch level {
        case .focus: return "Schedule study sessions here first."
        case .light: return "Use for short sessions, up to 20 minutes a day."
        case .reserve: return "Use only when your study goals won’t fit elsewhere."
        case .unavailable: return "Don’t schedule studying during this time."
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ReferenceFormSection("When") {
                DatePicker("Start", selection: startBinding, displayedComponents: .hourAndMinute)
                Divider().overlay(ReferenceStyle.line)
                DatePicker("End", selection: endBinding, displayedComponents: .hourAndMinute)
                if window.endMinute <= window.startMinute {
                    Text("Choose an end time after the start.").font(.caption).foregroundStyle(.red)
                } else {
                    Text(minutesLabel(window.endMinute - window.startMinute) + (window.endMinute == 1440 ? " · Ends at midnight" : ""))
                        .font(.caption).foregroundStyle(ReferenceStyle.muted)
                }
            }
            ReferenceFormSection("Use this time for") {
                Menu {
                    ForEach(StudyWindowLevel.allCases, id: \.self) { option in
                        Button {
                            window.level = option
                        } label: {
                            if option == level { Label(title(for: option), systemImage: "checkmark") }
                            else { Text(title(for: option)) }
                        }
                    }
                } label: {
                    HStack {
                        Text(title(for: level)).font(.body.weight(.medium)).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(ReferenceStyle.muted)
                    }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Use this time for")
                    .accessibilityValue(title(for: level))
                Text(explanation).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.datePickerStyle(.compact)
    }
}

struct WindowsEditor: View {
    @Binding var windows: [StudyWindow]
    var body: some View {
        ReferenceFormSection {
            ForEach($windows) { $window in
                VStack(alignment: .leading, spacing: 12) {
                    StudyWindowRow(window: $window)
                    Button("Remove window", role: .destructive) { let removedID = window.id; windows.removeAll { $0.id == removedID } }.font(.caption).foregroundStyle(.red).frame(minHeight: 44)
                }
            }
            Button { windows.append(StudyWindow()) } label: { Label("Add Availability Window", systemImage: "plus") }
        } header: { Text("Availability windows") } footer: {
            Text("Tap a time to choose hours and individual minutes. Swipe a window left to delete it. Midnight as an end time means the end of this day. Split overnight availability across two days. An empty list means no study time. Focus is preferred; Light allows up to 20 minutes a day; Reserve is fallback time. Unavailable always blocks study, even if windows overlap.")
        }
    }
}

struct WeekdayEditor: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    let index: Int
    let title: String
    @State private var minutes: Int
    @State private var windows: [StudyWindow]
    init(store: StudyStore, index: Int, title: String) {
        self.store = store
        self.index = index
        self.title = title
        _minutes = State(initialValue: store.data.weeklyMinutes[index])
        _windows = State(initialValue: (store.data.weeklyWindows ?? AppData.defaultWindows)[index])
    }
    var body: some View {
        ReferenceEditorScreen(title: title, actionTitle: "Save availability", canSave: !windows.contains { $0.endMinute <= $0.startMinute }, action: {
            store.setWeekly(index, minutes: minutes); store.setWeeklyWindows(index, windows: windows); store.replan(); dismiss()
        }) {
            Text("Your usual \(title.lowercased()).").font(.title.weight(.semibold))
            AvailabilityControl(title: "Study budget", value: $minutes)
            WindowsEditor(windows: $windows)
        }
    }
}

struct DateScheduleEditor: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    let date: Date
    @State private var minutes: Int
    @State private var windows: [StudyWindow]
    init(store: StudyStore, date: Date) {
        self.store = store
        self.date = date
        _minutes = State(initialValue: store.data.setting(on: date))
        _windows = State(initialValue: store.data.windows(on: date))
    }
    var body: some View {
        ReferenceEditorScreen(title: date.formatted(.dateTime.month().day()), actionTitle: "Save this day", canSave: !windows.contains { $0.endMinute <= $0.startMinute }, action: {
            store.setOverride(date: date, minutes: minutes, windows: windows); store.replan(); dismiss()
        }) {
            Text("Just for this day.").font(.title.weight(.semibold))
            Text("Your regular weekly schedule stays the same.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
            AvailabilityControl(title: "Study budget", value: $minutes)
            WindowsEditor(windows: $windows)
            Button("Use regular weekly schedule", role: .destructive) { store.removeOverride(date); store.replan(); dismiss() }.foregroundStyle(.red).frame(minHeight: 44)
        }
    }
}

// MARK: - Settings, notifications, support and privacy

struct AppSettingsView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("profileName") private var name = ""
    @AppStorage("dailyReminderEnabled") private var reminderEnabled = false
    @State private var permission = "Checking…"
    @State private var busy = false
    @State private var showingAssistant = false
    @State private var message: String?
    private let reminderID = "studyplan.daily-reminder"

    var body: some View {
        NavigationStack {
            ReferenceForm {
                ReferenceFormSection {
                    BrandBanner(title: "Make Ignite yours.", subtitle: "Connections, reminders, and privacy.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                ReferenceFormSection("Local profile") { TextField("Your name", text: $name).textContentType(.givenName) }
                ReferenceFormSection("Notifications") {
                    NavigationLink { ReferenceNotificationSettings(store: store) } label: {
                        Label("Daily reminder & task preview", systemImage: "bell")
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                    }
                }
                ReferenceFormSection("School connections & planning") {
                    NavigationLink("AI Connection") { AIConnectionView() }
                    NavigationLink("Connect Canvas calendar") { CanvasConnectionView(store: store) }
                    NavigationLink("Import Google Classroom") { GoogleClassroomImportView(store: store) }
                    Button("Open assistant") { showingAssistant = true }
                }
                ReferenceFormSection("Accounts") {
                    NavigationLink("Accounts & Connections") {
                        StudyAccountView().navigationTitle("Accounts")
                    }
                }
                ReferenceFormSection("Home-screen widget") {
                    Text("The widget shows the next task and remaining study time. It uses the separate widget extension and shared App Group.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ReferenceFormSection("Help & privacy") {
                    NavigationLink("Privacy Policy") { PrivacyInfoView() }
                    Button("Contact Support") {
                        if let url = URL(string: "mailto:karthikkammari5@gmail.com?subject=Ignite%20Support") {
                            openURL(url) { accepted in
                                if !accepted { message = "Email karthikkammari5@gmail.com. No email app is configured." }
                            }
                        }
                    }
                    Text("karthikkammari5@gmail.com").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            .sheet(isPresented: $showingAssistant) { SmartPlannerView(store: store) }
            .navigationTitle("Settings")
            .task { await refreshPermission() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refreshPermission() } }
            }
            .alert("Ignite", isPresented: Binding(
                get: { message != nil }, set: { if !$0 { message = nil } }
            )) { Button("OK", role: .cancel) { message = nil } } message: { Text(message ?? "") }
        }
    }

    @MainActor
    private func refreshPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized: permission = "Allowed"
        case .provisional: permission = "Quiet delivery"
        case .ephemeral: permission = "Temporary"
        case .denied: permission = "Blocked"
        case .notDetermined: permission = "Not requested"
        @unknown default: permission = "Unknown"
        }
    }


}

struct PrivacyInfoView: View {
    var body: some View {
        ReferenceForm {
            ReferenceFormSection("Your study data") {
                Text("Ignite stores your name, classes, colors, deadlines, topics, confidence ratings, availability, study records, daily plan snapshots, assignment completion dates, timer state, and reminder preferences locally.")
            }
            ReferenceFormSection("Sharing") {
                Text("Canvas imports contact your school’s Canvas server using a private calendar feed stored in the iOS Keychain. Imported deadlines and events are stored on your device and included in your private cloud plan when signed in. When you sign in with Apple or Google, the provider supplies your chosen profile information and account ID, and your study plan is synced to your private Firebase account. No advertising or analytics is included.")
                Text("If configured, the widget receives a local summary through a shared App Group. Device or iCloud backups may include app data.")
            }
            ReferenceFormSection("Voice and scheduling") {
                Text("This release is intended for ages 13 and older. Your birthday is used before sign-in to calculate when you turn 13. Only that eligibility date is kept on this iPhone, not your birthday, and it is not sent to Firebase or AI. Return when eligible to continue. Under-13 access and verified parental consent are not available yet. A parent or guardian can contact privacy support about access or deletion of a child’s existing data. Saved plans are not erased by the eligibility check.")
                Text("Optional Google Calendar connection requests read-only access to calendars and events in the Google account used for Ignite. Selected event fields are fetched directly from Google, including titles, times, busy/free status, and your own invitation response. Ignite does not change Google events. Linked calendar details become part of the locally saved and privately synced plan. Checks run while the app is open and during system-granted background refresh; instant closed-app updates are not enabled. Disconnect in Settings to stop automatic updates; revoke access through Google Account connections to remove the OAuth grant. Saved linked events remain visible until removed. Optional assistant schedule sharing can include imported titles when you enable that setting.")
                Text("Optional Google Classroom import requests read-only access to your classes and your own coursework using your Google account. The permission includes grades, but Ignite requests no grade fields, rosters, or classmates’ work. Classroom data is downloaded directly to your iPhone for review, and imported titles and deadlines become part of your synced plan. No automatic Classroom refresh is provided. Disconnect by revoking Ignite in Google Account connections; this may also require signing in again. Imported plan entries remain until deleted. Optional assistant schedule sharing may include imported titles after you enable it.")
                Text("Voice transcription uses supported on-device English speech recognition. If you enable Online AI, your request transcript, calendar names and IDs, current date, and time zone are sent to Ignite’s Cloudflare Worker and Cloudflare Workers AI (Meta Llama). A short-lived Firebase token authenticates you to the Worker, is checked with Google/Firebase, and is never sent to the AI model. The Worker reads only the cloud plan’s deletion flag, without its study payload. Raw study logs, credentials, and feed links are not sent to the model. The new Assistant can optionally send upcoming events, checklist tasks, today’s sessions, timer status, and today’s budget after you enable schedule context. Online conversations include up to four recent user requests. Conversation display history is held in memory and Clear removes it; provider processing cannot be undone by Clear. The Worker script does not log or store prompts; Cloudflare processing is governed by its service policies. Basic commands stay local. On compatible iPhones, optional Apple on-device AI also processes requests and selected schedule context locally using Apple’s installed model. It does not send these requests to Ignite’s online AI service. If the local model fails, the request is not automatically sent online. Temporary recordings are not saved by this app.")
            }
            ReferenceFormSection("Screenshot imports") {
                Text("Selected images are read with on-device text recognition. This app does not save the image. If you choose online interpretation, the selected extracted text and calendar names are sent to your configured assistant. Review and correct the proposed deadline before saving.")
            }
            ReferenceFormSection("Notifications and support") {
                Text("Reminders use the device's notification system. Contact Support opens your email app. Only information you choose to send is emailed.")
                Text("karthikkammari5@gmail.com").textSelection(.enabled)
                Link("Published privacy policy", destination: URL(string: "https://studyplan-6332a.firebaseapp.com/privacy.html")!)
                Link("Ignite support", destination: URL(string: "https://studyplan-6332a.firebaseapp.com/support.html")!)
            }
            ReferenceFormSection("Deleting data") {
                Text("Delete individual events in their editor or by swiping left and confirming. Canvas → Disconnect removes its private feed link from the Keychain, which may otherwise survive reinstalling the app. Turn off online AI in AI connection to stop sending online requests; the current assistant uses your signed-in account and does not need a shared connection key. Use Accounts → Delete account to remove your Firebase account, cloud study plan, this account’s local plan and recovery file, and saved service connections. Apple authorization is revoked for Apple accounts. Other signed-in devices remove the plan when they receive its deletion marker; an offline device may retain a local copy until it reconnects. A minimal marker containing the retired account ID and deletion time is retained only to prevent older devices from restoring deleted data. Signing out removes this account’s managed local files and service connections; your synced cloud plan remains until you delete the account. Deleting the app removes its local app data but does not delete your cloud account. Backups are managed in system settings. The widget's shared summary is stored separately while an installed member of the App Group remains.")
            }
        }.navigationTitle("Privacy Policy").navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    ContentView()
}

// MARK: - Week timeline

struct WeekCalendarGrid: View {
    @ObservedObject var store: StudyStore
    @Binding var selectedDay: Date
    let entries: [CalendarEntry]
    let onSelect: (CalendarEntry) -> Void
    private let hourHeight: CGFloat = 52
    private let dayWidth: CGFloat = 100

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: selectedDay)?.start ?? dayStart(selectedDay)
    }

    private func end(_ entry: CalendarEntry) -> Date {
        if let minutes = entry.studyMinutes { return entry.date.addingTimeInterval(Double(minutes) * 60) }
        return store.event(entry.eventID)?.endDate ?? entry.date.addingTimeInterval(1800)
    }

    private func dayEntries(_ day: Date) -> [CalendarEntry] {
        entries.filter { $0.date < dayAdding(1, to: day) && end($0) > day }
    }

    private struct Placement: Identifiable {
        var entry: CalendarEntry
        var lane: Int
        var lanes: Int
        var id: String { entry.id }
    }

    private func placements(on day: Date) -> [Placement] {
        var laneEnds: [Date] = []
        var result: [Placement] = []
        for entry in dayEntries(day) {
            let start = max(day, entry.date)
            let lane = laneEnds.firstIndex(where: { $0 <= start }) ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(end(entry)) }
            else { laneEnds[lane] = end(entry) }
            result.append(Placement(entry: entry, lane: lane, lanes: 1))
        }
        return result.map { item in
            var copy = item
            copy.lanes = max(1, laneEnds.count)
            return copy
        }
    }

    var body: some View {
        ScrollView(.horizontal) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Time").font(.caption2).frame(width: 42)
                    ForEach(0..<7, id: \.self) { offset in
                        let day = dayAdding(offset, to: weekStart)
                        Button { selectedDay = day } label: {
                            VStack(spacing: 3) {
                                Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.caption2)
                                Text(day.formatted(.dateTime.day())).font(.headline)
                            }.foregroundStyle(sameDay(day, selectedDay) ? Brand.accent : Color.primary)
                                .frame(width: dayWidth, height: 54)
                                .background(sameDay(day, selectedDay) ? Brand.accent.opacity(0.1) : Color.clear)
                        }.buttonStyle(.plain)
                    }
                }
                ScrollView(.vertical) {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(clockDate(hour * 60, on: selectedDay).formatted(.dateTime.hour()))
                                    .font(.caption2).foregroundStyle(.secondary)
                                    .frame(width: 42, height: hourHeight, alignment: .topTrailing)
                            }
                        }
                        ForEach(0..<7, id: \.self) { offset in
                            let day = dayAdding(offset, to: weekStart)
                            ZStack(alignment: .topLeading) {
                                VStack(spacing: 0) {
                                    ForEach(0..<24, id: \.self) { _ in
                                        Rectangle().fill(Color.secondary.opacity(0.18)).frame(height: 0.5)
                                        Spacer(minLength: 0).frame(height: hourHeight - 0.5)
                                    }
                                }
                                ForEach(placements(on: day)) { item in
                                    let start = max(day, item.entry.date)
                                    let finish = min(dayAdding(1, to: day), end(item.entry))
                                    let y = CGFloat(start.timeIntervalSince(day) / 3600) * hourHeight
                                    let height = max(18, CGFloat(finish.timeIntervalSince(start) / 3600) * hourHeight - 2)
                                    let width = (dayWidth - 4) / CGFloat(item.lanes)
                                    Button { onSelect(item.entry) } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.entry.title).font(.caption2.weight(.semibold)).lineLimit(2)
                                            if height > 36 {
                                                Text(start.formatted(date: .omitted, time: .shortened)).font(.caption2)
                                            }
                                        }.foregroundStyle(store.colorInk(item.entry.classID)).padding(3)
                                            .frame(width: width - 1, height: height, alignment: .topLeading)
                                            .background(store.color(item.entry.classID), in: RoundedRectangle(cornerRadius: 4))
                                    }.buttonStyle(.plain).studyScrollSafeTap()
                                        .offset(x: 2 + CGFloat(item.lane) * width, y: y)
                                }
                            }.frame(width: dayWidth, height: hourHeight * 24)
                                .overlay(alignment: .trailing) { Rectangle().fill(Color.secondary.opacity(0.15)).frame(width: 0.5) }
                        }
                    }
                }.frame(height: 440)
            }
        }.background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Private Canvas calendar feed

enum CanvasFeedSecret {
    private static let service = "com.karthikkammari.studyplan.canvas-feed"
    private static let account = "calendar-url"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func read() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data else { return nil }
        return String(data: bytes, encoding: .utf8)
    }
    static func save(_ value: String) throws {
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            attributes.forEach { item[$0.key] = $0.value }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw CanvasFeedError.message("Could not securely save the calendar connection.") }
        } else if status != errSecSuccess {
            throw CanvasFeedError.message("Could not securely update the calendar connection.")
        }
    }
    static func remove() { SecItemDelete(query as CFDictionary) }
}

enum CanvasFeedError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}

final class FeedRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        // Avoid forwarding the private feed URL to a login page or another host.
        completionHandler(nil)
    }
}

struct CanvasFeedItem: Identifiable {
    var id: String
    var title: String
    var date: Date
    var endDate: Date?
    var dateOnly: Bool
    var kind: DeadlineKind
    var calendarID: UUID?
    var sourceCourse: String? = nil
    var studyMinutes: Int
    var selected: Bool = true
    var timeReviewed: Bool = false
    var details: String? = nil
    // A date-only assignment is due at the end of that local day, not its start.
    // Explicit times, reviewed times, and event/test start times remain unchanged.
    var importDate: Date {
        guard dateOnly, kind == .assignment, !timeReviewed,
              date == Calendar.current.startOfDay(for: date) else { return date }
        return Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: date) ?? date
    }
    func isUpcoming(on now: Date = Date()) -> Bool {
        date >= Calendar.current.startOfDay(for: now) || (kind == .event && (endDate ?? date) > Calendar.current.startOfDay(for: now))
    }
    var suggestsTimeReview: Bool { kind != .event && !timeReviewed }
    var canImport: Bool { !kind.needsStudy || (0...12000).contains(studyMinutes) }
    static func inferredKind(title: String, assignmentSource: Bool) -> DeadlineKind {
        func has(_ pattern: String) -> Bool { title.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        if !assignmentSource && has(#"\b(meeting|practice|holiday|no school|field trip|review session|quiz bowl)\b"#) { return .event }
        if has(#"\bquiz(?:zes)?\b"#) { return .quiz }
        if has(#"\b(test|exam|midterm|final exam)\b"#) { return .test }
        if assignmentSource || has(#"\b(homework|assignment|worksheet|problem set|essay)\b|\bhw\s*\d"#) { return .assignment }
        return .event
    }
}

struct CanvasFeedResult {
    var items: [CanvasFeedItem]
    var skipped: Int
}

enum CanvasCalendarFeed {
    static func validatedURL(_ text: String) throws -> URL {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.lowercased().hasPrefix("webcal://") { clean = "https://" + clean.dropFirst(9) }
        guard let url = URL(string: clean), url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "eanes.instructure.com", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, url.path.hasPrefix("/feeds/calendars/") else {
            throw CanvasFeedError.message("Paste the private Calendar Feed link from your Eanes Canvas calendar. It should start with https://eanes.instructure.com/feeds/calendars/. Do not enter your password or an API token.")
        }
        return url
    }

    static func fetch() async throws -> CanvasFeedResult {
        guard let secret = CanvasFeedSecret.read() else { throw CanvasFeedError.message("Connect your Canvas calendar in Settings first.") }
        return try await fetch(url: validatedURL(secret))
    }

    static func failureMessage(_ error: Error) -> String {
        if let feed = error as? CanvasFeedError { return feed.localizedDescription }
        if let network = error as? URLError {
            switch network.code {
            case .timedOut: return "Canvas took too long to respond. Try again on another network."
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "Canvas could not be reached. Check your internet connection or try another network."
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate:
                return "A secure connection to Canvas could not be established. Check the device date and network."
            default: return "The Canvas download failed (network error \(network.errorCode)). Try again or contact support with this code."
            }
        }
        return "Canvas could not be loaded. Try copying a new Calendar Feed link from Canvas."
    }

    nonisolated static func responseError(status: Int) -> CanvasFeedError {
                switch status {
                case 301...308: return CanvasFeedError.message("Canvas redirected this feed instead of returning a calendar. Copy a fresh Calendar Feed link from Canvas. No login page was followed.")
                case 401, 403: return CanvasFeedError.message("Canvas denied access to this feed. Copy a fresh Calendar Feed link. If it still fails, ask your school whether calendar feeds are allowed.")
                case 404, 410: return CanvasFeedError.message("This Canvas feed was not found or is no longer available. Copy a fresh Calendar Feed link.")
                case 429: return CanvasFeedError.message("Canvas is limiting requests. Wait a few minutes before refreshing again.")
                case 500...599: return CanvasFeedError.message("Canvas is temporarily unavailable. Try again later.")
                default: return CanvasFeedError.message("Canvas returned HTTP \(status). Contact support with this code, without sharing your feed link.")
                }
    }

    static func fetch(url: URL) async throws -> CanvasFeedResult {
        let url = try validatedURL(url.absoluteString)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: config, delegate: FeedRedirectPolicy(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.setValue("text/calendar", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        // Streaming one byte at a time on MainActor used to stall every switch
        // and animation. Keep the bounded download off the UI executor.
        let download = Task.detached(priority: .utility) { [request, session] in
            let (stream, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw CanvasFeedError.message("Canvas returned an unsupported response.")
            }
            guard http.statusCode == 200 else {
                throw responseError(status: http.statusCode)
            }
            var bytes = Data()
            for try await byte in stream {
                if bytes.count % 65536 == 0 { try Task.checkCancellation() }
                guard bytes.count < 5_000_000 else {
                    throw CanvasFeedError.message("This calendar feed exceeds the supported 5 MB limit.")
                }
                bytes.append(byte)
            }
            return bytes
        }
        let data = try await withTaskCancellationHandler(operation: { try await download.value }, onCancel: { download.cancel() })
        guard let text = String(data: data, encoding: .utf8), text.replacingOccurrences(of: "\u{FEFF}", with: "").trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("BEGIN:VCALENDAR"), text.contains("END:VCALENDAR") else {
            throw CanvasFeedError.message("The link returned a webpage rather than a calendar. Use Canvas → Calendar → Calendar Feed.")
        }
        return parse(text)
    }

    static func cleanDescription(_ value: String) -> String {
        String(value.replacingOccurrences(of: "(?i)<br\\s*/?>|</p>|</li>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines).prefix(12000))
    }

    static func parse(_ text: String) -> CanvasFeedResult {
        let raw = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var lines: [String] = []
        for line in raw.components(separatedBy: "\n") {
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), !lines.isEmpty {
                lines[lines.count - 1] += line.dropFirst()
            } else { lines.append(line) }
        }
        var fields: [String: (String, String)] = [:]
        var dateFormatters: [String: DateFormatter] = [:]
        var active = false
        var nested = 0
        var items: [CanvasFeedItem] = []
        var seen = Set<String>()
        var skipped = 0
        for line in lines {
            if line == "BEGIN:VEVENT" { fields = [:]; active = true; nested = 0; continue }
            if line == "END:VEVENT", active {
                defer { active = false }
                guard fields["RRULE"] == nil, fields["RECURRENCE-ID"] == nil,
                      fields["STATUS"]?.1.uppercased() != "CANCELLED",
                      let uid = fields["UID"]?.1, !uid.isEmpty,
                      let summary = fields["SUMMARY"]?.1,
                      let startField = fields["DTSTART"], let start = parseDate(startField, formatters: &dateFormatters) else { skipped += 1; continue }
                let key = "eanes.instructure.com:" + uid
                guard seen.insert(key).inserted else { continue }
                let details = CanvasImportFormatting.details(unescape(summary))
                let title = details.title
                let dateOnly = startField.0.uppercased().contains("VALUE=DATE") || startField.1.count == 8
                let assignmentSource = uid.lowercased().contains("assignment") || (fields["URL"]?.1.contains("/assignments/") == true)
                let kind = CanvasFeedItem.inferredKind(title: title, assignmentSource: assignmentSource)
                let finish = fields["DTEND"].flatMap { parseDate($0, formatters: &dateFormatters) }
                if fields["DTEND"] != nil && finish == nil { skipped += 1; continue }
                items.append(CanvasFeedItem(id: key, title: title, date: start, endDate: finish,
                    dateOnly: dateOnly, kind: kind, sourceCourse: details.course, studyMinutes: 0, selected: true,
                    details: fields["DESCRIPTION"].map { Self.cleanDescription(unescape($0.1)) }))
                continue
            }
            guard active else { continue }
            if line.hasPrefix("BEGIN:") { nested += 1; continue }
            if line.hasPrefix("END:") { nested = max(0, nested - 1); continue }
            guard nested == 0, let colon = line.firstIndex(of: ":") else { continue }
            let header = String(line[..<colon])
            let key = String(header.split(separator: ";").first ?? "").uppercased()
            fields[key] = (header, String(line[line.index(after: colon)...]))
        }
        return CanvasFeedResult(items: items.sorted { $0.date < $1.date }, skipped: skipped)
    }

    private static func parseDate(_ field: (String, String), formatters: inout [String: DateFormatter]) -> Date? {
        let value = field.1
        let format: String
        if value.count == 8 { format = "yyyyMMdd" }
        else if value.hasSuffix("Z") && value.count == 16 { format = "yyyyMMdd'T'HHmmss'Z'" }
        else if value.count == 15 { format = "yyyyMMdd'T'HHmmss" }
        else { return nil }
        var zone = TimeZone.current
        if value.hasSuffix("Z") { zone = TimeZone(secondsFromGMT: 0)! }
        else if let parameter = field.0.split(separator: ";").first(where: { $0.uppercased().hasPrefix("TZID=") }) {
            let name = parameter.dropFirst(5).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            guard let known = TimeZone(identifier: name) else { return nil }
            zone = known
        }
        let key = format + "|" + zone.identifier
        let formatter: DateFormatter
        if let cached = formatters[key] { formatter = cached }
        else {
            formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = zone
            formatter.dateFormat = format
            formatter.isLenient = false
            formatters[key] = formatter
        }
        return formatter.date(from: value)
    }

    private static func unescape(_ value: String) -> String {
        var result = ""
        var escaped = false
        for character in value {
            if escaped { result.append(character == "n" || character == "N" ? "\n" : character); escaped = false }
            else if character == "\\" { escaped = true }
            else { result.append(character) }
        }
        return result
    }
}

struct CanvasConnectionView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var feed = ""
    @State private var connected = CanvasFeedSecret.read() != nil
    @AppStorage("canvasAutoRefresh") private var autoRefresh = true
    @AppStorage("canvasLastSync") private var lastSync = 0.0
    @AppStorage("canvasSyncStatus") private var syncStatus = ""
    @State private var showingImport = false
    @State private var verifying = false
    @State private var verifiedFeed = false
    @State private var verificationDetail = "Saved link; checking Canvas access…"
    @State private var message: String?
    var body: some View {
        ReferenceEditorScreen(title: "Canvas connection", actionTitle: connected ? "Replace connection" : "Connect calendar", dismissTitle: "Close", canSave: !feed.isEmpty && !verifying, action: saveConnection) {
            ReferenceFormSection("Eanes Canvas") {
                if verifying { ProgressView("Checking calendar access…") }
                Link("Open Canvas Calendar", destination: URL(string: "https://eanes.instructure.com/calendar")!)
                Text("On the Canvas website, open Calendar, then Calendar Feed. Copy the private feed link and paste it below. Keep it private, like a password.")
                SecureField("Private calendar feed link", text: $feed)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                if connected {
                    Label(verifiedFeed ? "Calendar verified" : "Calendar link saved", systemImage: verifiedFeed ? "checkmark.shield" : "link").foregroundStyle(verifiedFeed ? .green : ReferenceStyle.orange)
                    Text(verificationDetail).font(.caption).foregroundStyle(ReferenceStyle.muted)
                    Button("Refresh & review deadlines") { showingImport = true }
                    Toggle("Automatically add new Canvas events", isOn: $autoRefresh)
                        .onChange(of: autoRefresh) { _, enabled in
                            if enabled { Task { await CanvasAutoSync.shared.refresh(force: true); CanvasAutoSync.shared.schedule() } }
                            else { CanvasAutoSync.shared.disconnect() }
                        }
                    if lastSync > 0 { Text("Last updated " + Date(timeIntervalSince1970: lastSync).formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary) }
                    if !syncStatus.isEmpty { Text(syncStatus).font(.caption).foregroundStyle(.secondary) }
                    Text("Checks when you open Ignite, every minute while open, and periodically in the background when iOS allows. This calendar feed does not send instant push updates. Updates wait until a running study session finishes.").font(.caption).foregroundStyle(.secondary)
                    Button("Disconnect", role: .destructive) { CanvasFeedSecret.remove(); CanvasAutoSync.shared.disconnect(); connected = false; verifiedFeed = false; feed = "" }
                }
            }
            ReferenceFormSection("What is imported") {
                Text("The feed exposes posted calendar events and assignment deadlines, not every item in Canvas. Canvas To Do items are excluded. New dates import automatically with a zero-minute study goal. Already imported events are skipped automatically. Use Refresh & review deadlines to update an existing event’s date, title, type, or study goal. Completed work stays saved. Date-only entries use midnight until you choose a time; a quiz due date may differ from its actual start time.")
                Text("Full Canvas account syncing needs a school-approved OAuth application. This version uses the official calendar feed and does not accept API access tokens.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Canvas")
            .task { if connected { await verifySavedConnection() } }
            .sheet(isPresented: $showingImport) { CanvasImportView(store: store, replanAfterImport: true) }
            .alert("Canvas", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: { Text(message ?? "") }
    }
    @MainActor
    private func verifySavedConnection() async {
        guard !verifying else { return }
        verifying = true
        defer { verifying = false }
        do {
            let result = try await CanvasCalendarFeed.fetch()
            verifiedFeed = true
            verificationDetail = "Canvas returned a calendar with \(result.items.count) readable items."
        } catch {
            verifiedFeed = false
            verificationDetail = CanvasCalendarFeed.failureMessage(error)
        }
    }
    private func saveConnection() {
        guard !verifying else { return }
        let candidate = feed
        verifying = true
        Task { @MainActor in
            defer { verifying = false }
            do {
                let url = try CanvasCalendarFeed.validatedURL(candidate)
                let result = try await CanvasCalendarFeed.fetch(url: url)
                // Commit only after a real calendar download succeeds.
                try CanvasFeedSecret.save(url.absoluteString)
                CanvasAutoSync.shared.disconnect()
                connected = true; verifiedFeed = true; verificationDetail = "Canvas returned a calendar with \(result.items.count) readable items."; feed = ""; autoRefresh = true
                await CanvasAutoSync.shared.refresh(force: true)
                CanvasAutoSync.shared.schedule()
            } catch is CancellationError { }
            catch { message = CanvasCalendarFeed.failureMessage(error) }
        }
    }

}

struct CanvasImportView: View {
    @ObservedObject var store: StudyStore
    let replanAfterImport: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var items: [CanvasFeedItem] = []
    @State private var loading = false
    @State private var loaded = false
    @State private var skipped = 0
    @State private var error: String?
    @State private var imported = false
    @State private var showingWeek = false
    @State private var showPast = false

    private var valid: Bool {
        let selected = items.filter { $0.selected && (showPast || $0.isUpcoming()) }
        return error == nil && !loading && !selected.isEmpty && selected.allSatisfy(\.canImport)
    }

    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Canvas import", actionTitle: imported ? "Done" : "Import selected", dismissTitle: "Close", canSave: imported || (valid && !loading && store.data.focus == nil), lazyContent: true, action: {
                if imported { dismiss() } else { apply() }
            }) {
                ReferenceFormSection {
                    Text("Review Canvas dates").font(.headline)
                    Toggle("Include past dates", isOn: $showPast)
                    Text("Upcoming dates are shown by default. A calendar feed does not report whether work has been submitted. Mark completed assignments in Ignite; submission-aware syncing requires a school-approved Canvas API connection.").font(.caption).foregroundStyle(.secondary)
                    Text("Import selected events immediately; date and time review is optional. Types are suggested from Canvas and the title. A test or quiz date may be a submission deadline. You can adjust its calendar, type, time, or study goal in Review. Your confirmed course-to-calendar choices are remembered for future imports.").font(.caption).foregroundStyle(.secondary)
                    if loading { ProgressView("Loading calendar…") }
                    if let error { Text(error).foregroundStyle(.red) }
                    if loaded && error == nil && items.filter({ showPast || $0.isUpcoming() }).isEmpty { Text(showPast ? "No supported events found in this calendar feed." : "No upcoming dates found. Turn on Include past dates to review older items.") }
                    if skipped > 0 { Text("Skipped \(skipped) entries with missing or unsupported dates, recurrence, or cancellation. Check Canvas for these items.").font(.caption).foregroundStyle(.orange) }
                    if !loading && !imported { Button("Refresh feed") { Task { await load() } } }
                    if imported {
                        Label(replanAfterImport ? "Selected items saved and your plan updated" : "Selected items saved. Tap Replan in Tasks to update today.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Button("View this week's plan") { showingWeek = true }
                    }
                }
                if !imported {
                    ForEach($items.filter { showPast || $0.wrappedValue.isUpcoming() }) { $item in
                        CanvasReviewRow(calendars: store.data.classes, item: $item)
                    }
                }
                ReferenceFormSection {
                    Text("Importing updates matching Canvas items without duplicating them. Items absent from the feed are kept. Automatic checks add only new Canvas events. Manual review can update existing items; background timing is managed by iOS. Deleted items are unselected—select one here to import it again.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Canvas Import").navigationBarTitleDisplayMode(.inline)
            .onAppear { CanvasAutoSync.shared.beginReview() }
            .onDisappear { CanvasAutoSync.shared.endReview() }
            .task { if !loaded { await load() } }
            .sheet(isPresented: $showingWeek) { WeeklyOverview(store: store) }
        }
    }

    @MainActor
    private func load() async {
        guard !loading else { return }
        loading = true
        error = nil
        defer { loading = false; loaded = true }
        do {
            let result = try await CanvasCalendarFeed.fetch()
            skipped = result.skipped
            var existingByKey: [String: Deadline] = [:]
            for event in store.data.events { if let key = event.canvasSourceKey { existingByKey[key] = event } }
            let ignored = Set(store.data.canvasIgnoredSourceKeys ?? [])
            var matches: [String: UUID] = [:]
            var checked = Set<String>()
            items = result.items.map { source in
                var item = source
                let courseKey = source.sourceCourse ?? source.title
                if checked.insert(courseKey).inserted {
                    matches[courseKey] = CanvasImportFormatting.matchingCalendar(course: source.sourceCourse, calendars: store.data.classes, title: source.title)
                }
                item.calendarID = matches[courseKey]
                if let existing = existingByKey[item.id] {
                    item.calendarID = item.calendarID ?? existing.classID
                    item.kind = existing.kind
                    item.studyMinutes = existing.studyMinutes
                    if source.dateOnly && !(existing.kind == .assignment && existing.date == dayStart(source.date)) {
                        let clock = Calendar.current.dateComponents([.hour, .minute], from: existing.date)
                        item.date = Calendar.current.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: 0, of: source.date) ?? source.date
                        item.timeReviewed = false
                    }
                }
                if ignored.contains(item.id) || !item.isUpcoming() { item.selected = false }
                return item
            }
        } catch { self.error = CanvasCalendarFeed.failureMessage(error) }
    }

    @MainActor
    private func apply() {
        guard valid else { return }
        var next = store.data
        let reviewed = items.filter { showPast || $0.isUpcoming() }
        CanvasReviewMerge.apply(reviewed, to: &next)
        var remembered = Set<String>()
        for item in reviewed where item.selected {
            if let course = item.sourceCourse, remembered.insert(course).inserted,
               let event = next.events.first(where: { $0.canvasSourceKey == item.id }) {
                CanvasImportFormatting.remember(course: course, calendarID: event.classID)
            }
        }
        store.data = next
        if !replanAfterImport { store.save() }
        if replanAfterImport { store.replan() }
        imported = true
    }
}

struct CanvasReviewRow: View {
    let calendars: [SchoolClass]
    @Binding var item: CanvasFeedItem
    @State private var editing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $item.selected) {
                Text(item.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            }.toggleStyle(.switch).tint(ReferenceStyle.orange).buttonStyle(.plain)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    if let course = item.sourceCourse { Text(course).font(.caption).foregroundStyle(ReferenceStyle.muted) }
                    Text(item.kind.rawValue + " · " + item.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                    if item.selected && item.suggestsTimeReview { Text("Time review optional").font(.caption).foregroundStyle(ReferenceStyle.orange) }
                }
                Spacer(minLength: 8)
                Button { editing = true } label: {
                    Label("Review", systemImage: "slider.horizontal.3").font(.caption.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 44)
                        .background(ReferenceStyle.orange.opacity(0.1), in: Capsule()).contentShape(Capsule())
                }.buttonStyle(.plain).foregroundStyle(ReferenceStyle.orange)
            }
        }.padding(16).background(ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 18))
            .transaction { $0.animation = nil }
            .sheet(isPresented: $editing) { CanvasItemReviewEditor(calendars: calendars, item: $item) }
    }
}

struct CanvasItemReviewEditor: View {
    let calendars: [SchoolClass]
    @Binding var item: CanvasFeedItem
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Review Canvas event", actionTitle: "Done", dismissTitle: "Close", action: { dismiss() }) {
                Text(item.title).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                ReferenceFormSection {
                    Toggle("Include in this import", isOn: $item.selected).toggleStyle(.switch).buttonStyle(.plain)
                    Picker("Type", selection: $item.kind) {
                        ForEach(DeadlineKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    CalendarSelector(calendars: calendars, selection: $item.calendarID, noneTitle: "Auto: " + CanvasImportFormatting.suggestedCalendarName(course: item.sourceCourse, title: item.title))
                    DatePicker(item.kind == .assignment ? "Due" : "Date and time", selection: $item.date, displayedComponents: [.date, .hourAndMinute])
                    if item.kind != .event {
                        Text(item.dateOnly ? "Canvas supplied a date without a time. Import now or adjust it later; assignments without a time use 11:59 PM. Assessment start times are not verified." : "Canvas may provide a submission deadline rather than an assessment start. Reviewing this time is optional and never blocks importing.").font(.caption).foregroundStyle(ReferenceStyle.orange)
                        Toggle("I reviewed the time (optional)", isOn: $item.timeReviewed).toggleStyle(.switch).buttonStyle(.plain)
                    }
                    if item.kind.needsStudy { StudyDurationInput(title: "Total study goal", minutes: $item.studyMinutes, maximumMinutes: 12000) }
                    if item.kind == .event {
                        DatePicker("Ends", selection: Binding(get: { item.endDate ?? item.date.addingTimeInterval(3600) }, set: { item.endDate = $0 }), displayedComponents: [.date, .hourAndMinute])
                        Text("This interval blocks study availability.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                    }
                }
            }
        }
    }
}

// MARK: - On-device speech input

@MainActor
final class PlannerSpeech: ObservableObject {
    @Published var transcript = ""
    @Published var recording = false
    @Published var message: String?
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var sessionID = UUID()

    func start() async {
        guard !recording else { return }
        message = nil
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil,
              Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil else {
            message = "Add Microphone Usage Description and Speech Recognition Usage Description to the app target's Info settings. Typed commands are available now."
            return
        }
        let status: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else { message = "Allow speech recognition in iPhone Settings, or type your request."; return }
        let microphone: Bool = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard microphone else { message = "Allow microphone access in iPhone Settings, or type your request."; return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            message = "On-device English speech recognition is unavailable on this device. Type your request instead."
            return
        }
        stop()
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audio.setActive(true, options: .notifyOthersOnDeactivation)
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw CanvasFeedError.message("The microphone is unavailable. Try on your iPhone or type your request.")
            }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            transcript = ""
            let id = UUID()
            sessionID = id
            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                let failed = error != nil
                Task { @MainActor [weak self] in
                    guard let self, self.sessionID == id else { return }
                    if let text { self.transcript = text }
                    if final || failed {
                        self.stop()
                        if failed { self.message = "Voice recording ended. You can edit the transcript or type your request." }
                    }
                }
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            tapInstalled = true
            engine.prepare()
            try engine.start()
            recording = true
        } catch {
            stop()
            message = "Could not start the microphone. Try on your iPhone or use a typed command."
        }
    }

    func stop() {
        sessionID = UUID()
        engine.stop()
        if tapInstalled { engine.inputNode.removeTap(onBus: 0); tapInstalled = false }
        request?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        request = nil
        recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

// MARK: - Local voice commands (no AI account or language model)

struct VoiceEventDraft: Identifiable {
    var id = UUID()
    var original: String
    var kind: DeadlineKind
    var calendarID: UUID?
    var title: String
    var date: Date?
    var endDate: Date?
    var studyMinutes: Int?
    var notes: [String]
}

enum VoiceCommand {
    case add(VoiceEventDraft)
    case plan
    case canvas(Bool)
    case help(String)
}

enum VoiceCommandParser {
    static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { result in
            (0..<result.numberOfRanges).map { index in
                let range = result.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
        }
    }

    static func number(_ text: String) -> Int? {
        if let value = Int(text.trimmingCharacters(in: .whitespaces)) { return value }
        let words = ["zero":0,"one":1,"a":1,"an":1,"two":2,"three":3,"four":4,"five":5,"six":6,"seven":7,"eight":8,"nine":9,"ten":10,"eleven":11,"twelve":12,"thirteen":13,"fourteen":14,"fifteen":15,"sixteen":16,"seventeen":17,"eighteen":18,"nineteen":19,"twenty":20,"thirty":30,"forty":40,"fifty":50,"sixty":60,"seventy":70,"eighty":80,"ninety":90]
        var total = 0
        var recognized = false
        for word in text.lowercased().replacingOccurrences(of: "-", with: " ").split(separator: " ") {
            if word == "and" { continue }
            if word == "hundred", total > 0 { total *= 100; continue }
            guard let value = words[String(word)] ?? Int(word) else { return nil }
            total += value
            recognized = true
        }
        return recognized ? total : nil
    }

    static func studyDuration(_ text: String) -> Int? {
        guard let range = text.range(of: #"\b(study|studying|prepare|preparation)\b"#, options: .regularExpression) else { return nil }
        let rest = String(text[range.upperBound...]).replacingOccurrences(of: #"^\s*(for|time|goal)?\s*"#, with: "", options: .regularExpression)
        if !matches(#"\b(half|quarter)\b|\d+\.\d+"#, in: rest).isEmpty { return nil }
        let pieces = matches(#"(?<![\w.])((?:\d+|zero|one|a|an|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|and)(?:[ -](?:zero|one|a|an|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|and))*)\s+(hours?|hrs?|minutes?|mins?)\b"#, in: rest)
        var total = 0
        var found = false
        for piece in pieces {
            let clean = piece[1].replacingOccurrences(of: #"^and\s+"#, with: "", options: .regularExpression)
            guard let amount = number(clean) else { return nil }
            total += amount * (piece[2].lowercased().hasPrefix("h") ? 60 : 1)
            found = true
        }
        return found && (1...12000).contains(total) ? total : nil
    }

    // A clock time without AM/PM is left for the user to fill in.
    static func clockMinutes(_ hourText: String, _ minuteText: String, _ meridiem: String) -> Int? {
        guard let hour = number(hourText), (1...12).contains(hour),
              let minute = Int(minuteText.isEmpty ? "0" : minuteText), (0...59).contains(minute) else { return nil }
        let suffix = meridiem.lowercased().filter { $0.isLetter }
        guard suffix == "am" || suffix == "pm" else { return nil }
        return (hour % 12 + (suffix == "pm" ? 12 : 0)) * 60 + minute
    }

    static func day(_ text: String, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        if !matches(#"\btomorrow\b"#, in: text).isEmpty { return calendar.date(byAdding: .day, value: 1, to: today) }
        if !matches(#"\btoday\b"#, in: text).isEmpty { return today }
        let names = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]
        for (index, name) in names.enumerated() {
            if let match = matches("\\b(next\\s+)?" + name + "\\b", in: text).first {
                var delta = (index + 1 - calendar.component(.weekday, from: today) + 7) % 7
                if !match[1].isEmpty && delta == 0 { delta = 7 }
                return calendar.date(byAdding: .day, value: delta, to: today)
            }
        }
        if let match = matches(#"\b(\d{4}-\d{2}-\d{2})\b"#, in: text).first {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = "yyyy-MM-dd"
            formatter.isLenient = false
            return formatter.date(from: match[1])
        }
        return nil
    }

    static func parse(_ original: String, calendars: [SchoolClass], now: Date = Date(), calendar: Calendar = .current) -> VoiceCommand {
        let text = original.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if !matches(#"\b(don't|do not|cancel|delete|remove|change|edit)\b"#, in: text).isEmpty {
            return .help("Use the Calendar editor to change or delete items. Voice commands currently add one item or replan.")
        }
        let adding = !matches(#"\b(add|create|schedule|i have)\b"#, in: text).isEmpty
        let types = matches(#"\b(test|exam|quiz|assignment|homework|event|practice|meeting)\b"#, in: text)
        if adding && types.count > 1 { return .help("Add one item per request so each date and calendar can be reviewed separately.") }
        if adding && !types.isEmpty {
            let raw = types[0][1]
            let kind: DeadlineKind = raw == "test" || raw == "exam" ? .test : raw == "quiz" ? .quiz : raw == "assignment" || raw == "homework" ? .assignment : .event
            var notes = ["Review every field before saving. Weekdays mean the next occurrence, including today unless you said ‘next’."]
            let exact = calendars.filter { item in
                let name = item.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                return !name.isEmpty && text.range(of: "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b", options: .regularExpression) != nil
            }.sorted { $0.name.count > $1.name.count }
            let calendarID = exact.count == 1 ? exact[0].id : nil
            if calendarID == nil { notes.append("Choose the calendar; a unique calendar name was not recognized.") }
            let base = day(text, now: now, calendar: calendar)
            let clock = matches(#"\bat\s+(\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)(?::(\d{2}))?\s*(a\.?\s*m\.?|p\.?\s*m\.?)\b"#, in: text).first
            var start: Date?
            var end: Date?
            if let base, let clock, let value = clockMinutes(clock[1], clock[2], clock[3]) {
                start = calendar.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: base)
            }
            if kind == .event, let base,
               let range = matches(#"\bfrom\s+(\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)(?::(\d{2}))?\s*(a\.?\s*m\.?|p\.?\s*m\.?)?\s*(?:to|until|-)\s*(\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)(?::(\d{2}))?\s*(a\.?\s*m\.?|p\.?\s*m\.?)\b"#, in: text).first {
                let ampm = range[3].isEmpty ? range[6] : range[3]
                if range[3].isEmpty { notes.append("The start time uses the end time's AM/PM. Check both times.") }
                if let a = clockMinutes(range[1], range[2], ampm), let b = clockMinutes(range[4], range[5], range[6]) {
                    start = calendar.date(bySettingHour: a / 60, minute: a % 60, second: 0, of: base)
                    end = calendar.date(bySettingHour: b / 60, minute: b % 60, second: 0, of: base)
                    if b <= a { end = nil; notes.append("Choose an end date and time. Overnight or ambiguous ranges need confirmation.") }
                }
            }
            if base == nil { notes.append("Date not recognized. Use today, tomorrow, a full weekday name, or YYYY-MM-DD; otherwise choose it below.") }
            else if start == nil { notes.append("Choose the date and time below. Include AM or PM when speaking a time.") }
            let goal = kind.needsStudy ? studyDuration(text) : nil
            if kind.needsStudy && goal == nil { notes.append("Enter your total study goal in minutes.") }
            var title = original.trimmingCharacters(in: .whitespacesAndNewlines)
            title = title.replacingOccurrences(of: #"(?i)^\s*(?:please\s+)?(?:add|create|schedule|i have)\s+(?:an?\s+)?"#, with: "", options: .regularExpression)
            title = title.replacingOccurrences(of: #"(?i)\s+\b(?:on|due|today|tomorrow|at|from|study|studying)\b.*$"#, with: "", options: .regularExpression)
            if title.isEmpty { title = kind.rawValue }
            return .add(VoiceEventDraft(original: original, kind: kind, calendarID: calendarID,
                title: title, date: start, endDate: end, studyMinutes: goal, notes: notes))
        }
        if text.contains("canvas") && !matches(#"\b(plan|replan|refresh|import|check)\b"#, in: text).isEmpty {
            return .canvas(!matches(#"\b(plan|replan)\b"#, in: text).isEmpty)
        }
        if !matches(#"\b(plan|replan|organize)\b"#, in: text).isEmpty && types.isEmpty { return .plan }
        return .help("Try ‘Add a Math test on Friday at 10 AM. Study for two hours,’ ‘Add soccer practice Wednesday from 4 to 6 PM,’ or ‘Plan my week.’ Use one item per request and the calendar's exact name.")
    }
}

struct SmartPlannerView: View {
    @ObservedObject var store: StudyStore
    var body: some View { StudyAssistantView(store: store, embedded: false) }
}

struct VoiceEventReview: View {
    @ObservedObject var store: StudyStore
    let draft: VoiceEventDraft
    let onSave: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var calendarID: UUID?
    @State private var kind: DeadlineKind
    @State private var title: String
    @State private var date: Date
    @State private var endDate: Date
    @State private var minutes: Int
    @State private var dateConfirmed: Bool
    @State private var newCalendar = ""
    @State private var color: ClassColor = .blue

    init(store: StudyStore, draft: VoiceEventDraft, onSave: @escaping (UUID) -> Void) {
        self.store = store; self.draft = draft; self.onSave = onSave
        _calendarID = State(initialValue: draft.calendarID)
        _kind = State(initialValue: draft.kind)
        _title = State(initialValue: draft.title)
        let initial = draft.date ?? Date()
        _date = State(initialValue: initial)
        _endDate = State(initialValue: draft.endDate ?? initial)
        _minutes = State(initialValue: draft.studyMinutes ?? 0)
        _dateConfirmed = State(initialValue: false)
    }

    private var candidate: Deadline? {
        guard let calendarID, dateConfirmed, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              date > Date(), (!kind.needsStudy || (0...12000).contains(minutes)),
              kind != .event || endDate > date else { return nil }
        var event = Deadline(classID: calendarID, kind: kind, title: title.trimmingCharacters(in: .whitespacesAndNewlines), date: date, studyMinutes: kind.needsStudy ? minutes : 0)
        event.id = draft.id
        event.endDate = kind == .event ? endDate : nil
        return event
    }

    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Review event", actionTitle: "Save & plan", canSave: candidate != nil && store.data.focus == nil, action: {
                guard let event = candidate else { return }
                store.upsert(event); store.replan(); onSave(event.id); dismiss()
            }) {
                ReferenceFormSection("What you said") { Text(draft.original).font(.subheadline) }
                ReferenceFormSection("Check the details") {
                    ForEach(draft.notes, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                    TextField("Name", text: $title, axis: .vertical).lineLimit(1...8)
                    Picker("Type", selection: $kind) {
                        ForEach(DeadlineKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    CalendarSelector(calendars: store.data.classes, selection: $calendarID)
                    DatePicker(kind == .assignment ? "Due" : "Starts", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    if kind == .event {
                        DatePicker("Ends", selection: $endDate, displayedComponents: [.date, .hourAndMinute])
                        if endDate <= date { Text("Choose an end time after the start.").font(.caption).foregroundStyle(.orange) }
                    }
                    if kind.needsStudy { StudyDurationInput(title: "Total study goal", minutes: $minutes, maximumMinutes: 12000) }
                    Toggle("I checked the date and time", isOn: $dateConfirmed)
                    if date <= Date() { Text("Choose a future date and time for this new item.").font(.caption).foregroundStyle(.orange) }
                }
                if calendarID == nil {
                    ReferenceFormSection("Or create a calendar") {
                        TextField("Calendar name", text: $newCalendar)
                        ClassColorChooser(selection: $color)
                        Button("Create calendar") {
                            store.addClass(name: newCalendar, color: color)
                            calendarID = store.data.classes.last?.id
                        }.disabled(newCalendar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                if let event = candidate {
                    ReferenceFormSection("Study plan preview") {
                        let plan = store.preview(event)
                        ForEach(0..<7, id: \.self) { offset in
                            let day = dayAdding(offset, to: dayStart(Date()))
                            let total = plan.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
                            LabeledContent(day.formatted(.dateTime.weekday().month().day()), value: minutesLabel(total))
                        }
                        ForEach(plan.warnings, id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
                        if kind == .event { Text("Your plan will avoid this activity's start-to-end interval.").font(.caption) }
                    }
                }
            }.navigationTitle("Review Event").navigationBarTitleDisplayMode(.inline)
                .onChange(of: date) { _, _ in dateConfirmed = false }
                .onChange(of: endDate) { _, _ in dateConfirmed = false }

        }
    }
}

struct VoicePlanReview: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var applied = false
    @State private var previous: FrozenDay?
    @State private var previousDirty: Bool?
    var body: some View {
        let plan = applied ? store.plan() : Planner.compute(data: store.data, preserveToday: false)
        NavigationStack {
            ReferenceEditorScreen(title: "Review study plan", actionTitle: applied ? "Done" : "Apply plan", dismissTitle: "Close", canSave: applied || store.data.focus == nil, action: {
                if applied { dismiss() }
                else { previous = store.data.frozenDay; previousDirty = store.data.replanNeeded; store.replan(); applied = true }
            }) {
                ReferenceFormSection {
                    Text(applied ? "Your plan is updated" : "Review your new plan").font(.headline)
                    Text("Uses your remaining study goals, free windows, daily budgets, and timed activities. The scheduler reports goals that cannot fit.").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(0..<7, id: \.self) { offset in
                    let day = dayAdding(offset, to: dayStart(Date()))
                    ReferenceFormSection(day.formatted(.dateTime.weekday(.wide).month().day())) {
                        let blocks = plan.blocks.filter { sameDay($0.date, day) }
                        if blocks.isEmpty { Text("No study sessions").foregroundStyle(.secondary) }
                        ForEach(blocks) { block in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(store.event(block.eventID)?.title ?? "Study")
                                Text(block.date.formatted(date: .omitted, time: .shortened) + " · " + minutesLabel(block.minutes)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !plan.warnings.isEmpty { ReferenceFormSection("Fit check") { ForEach(plan.warnings, id: \.self) { Text($0).foregroundStyle(.orange) } } }
                if applied {
                    ReferenceFormSection {
                        Button("Undo this replan") {
                            store.data.frozenDay = previous
                            store.data.replanNeeded = previousDirty
                            store.save(); applied = false
                        }.disabled(store.data.focus != nil)
                    }
                }
            }.navigationTitle("Weekly Plan").navigationBarTitleDisplayMode(.inline)

        }
    }
}

// MARK: - Online request interpretation through your private Worker

enum StudyPlanAISecret {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.karthikkammari.studyplan.ai-connection",
         kSecAttrAccount as String: "worker-access"]
    }
    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data else { return nil }
        return String(data: bytes, encoding: .utf8)
    }
    static func save(_ value: String) throws {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 32 else { throw CanvasFeedError.message("Use the same connection key you saved in Cloudflare, at least 32 characters long.") }
        let attributes: [String: Any] = [kSecValueData as String: Data(clean.utf8), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            attributes.forEach { item[$0.key] = $0.value }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw CanvasFeedError.message("Could not securely save your connection key.") }
        } else if status != errSecSuccess { throw CanvasFeedError.message("Could not securely update your connection key.") }
    }
    static func remove() { SecItemDelete(query as CFDictionary) }
}

struct OnlineAIResult: Decodable {
    var action: String
    var kind: String?
    var title: String?
    var calendarID: String?
    var date: String?
    var time: String?
    var endDate: String?
    var endTime: String?
    var studyMinutes: Int?
    var questions: [String]
}

enum StudyPlanOnlineAI {
    static let endpoint = URL(string: "https://studyplan-assistant.karthikkammari5.workers.dev/v3/interpret")!
    struct CalendarInput: Encodable { var id: String; var name: String }
    struct Input: Encodable { var text: String; var today: String; var timeZone: String; var calendars: [CalendarInput] }

    static func localDate(_ date: String?, time: String?, zone: TimeZone = .current) -> Date? {
        guard let date, let time,
              date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
              time.range(of: #"^([01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        formatter.isLenient = false
        let raw = date + "T" + time
        guard let parsed = formatter.date(from: raw), formatter.string(from: parsed) == raw else { return nil }
        return parsed
    }

    static func command(_ result: OnlineAIResult, text: String, calendars: [SchoolClass]) throws -> VoiceCommand {
        guard result.questions.count <= 10, result.questions.allSatisfy({ $0.count <= 400 }) else { throw CanvasFeedError.message("The assistant returned an invalid response. Try again or use the manual editor.") }
        switch result.action {
        case "plan": return .plan
        case "canvas_plan": return .canvas(true)
        case "canvas_import": return .canvas(false)
        case "clarify": return .help(result.questions.isEmpty ? "Could you describe the event, deadline, and desired study time?" : result.questions.joined(separator: "\n"))
        case "add":
            guard let raw = result.kind, let kind = DeadlineKind(rawValue: raw),
                  (result.title?.count ?? 0) <= 160,
                  result.studyMinutes == nil || (0...12000).contains(result.studyMinutes!) else {
                throw CanvasFeedError.message("The assistant's event details were invalid. Try again or use the manual editor.")
            }
            let calendarID = result.calendarID.flatMap(UUID.init(uuidString:))
            if result.calendarID != nil && !calendars.contains(where: { $0.id == calendarID }) {
                throw CanvasFeedError.message("The assistant selected an unknown calendar. Rephrase or use the manual editor.")
            }
            let start = localDate(result.date, time: result.time)
            let finish = localDate(result.endDate, time: result.endTime)
            var notes = result.questions
            notes.append("AI interpretation can make mistakes. Check the calendar, date, time, and study goal before saving.")
            if start == nil { notes.append("Choose the date and time; the assistant did not return a complete valid start time.") }
            if kind == .event && (finish == nil || finish! <= (start ?? .distantPast)) { notes.append("Choose an activity end time after its start.") }
            if kind.needsStudy && result.studyMinutes == nil { notes.append("Enter how many minutes you want to study in total.") }
            return .add(VoiceEventDraft(original: text, kind: kind, calendarID: calendarID,
                title: result.title ?? "", date: start,
                endDate: finish, studyMinutes: result.studyMinutes, notes: notes))
        default: throw CanvasFeedError.message("The assistant returned an unsupported action. Try rephrasing.")
        }
    }

    static func request(_ text: String, calendars: [SchoolClass]) async throws -> VoiceCommand {
        let key = try await StudyPlanAIAuthentication.token()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 2000,
              calendars.count <= 50, calendars.allSatisfy({ $0.name.count <= 100 }) else {
            throw CanvasFeedError.message("Use a request under 2,000 characters, with at most 50 calendars and calendar names under 100 characters.")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        let input = Input(text: text, today: formatter.string(from: Date()), timeZone: TimeZone.current.identifier,
                          calendars: calendars.map { CalendarInput(id: $0.id.uuidString, name: $0.name) })
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(input)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 40
        let session = URLSession(configuration: config, delegate: FeedRedirectPolicy(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CanvasFeedError.message("No response from your assistant.") }
        switch http.statusCode {
        case 200: break
        case 401: throw CanvasFeedError.message("Sign in again to use online AI, or finish account deletion.")
        case 429, 503: throw CanvasFeedError.message("AI is unavailable or its free allowance is exhausted. Try later or switch to Basic commands.")
        case 422: throw CanvasFeedError.message("The assistant could not interpret that reliably. Rephrase or use the manual editor.")
        default: throw CanvasFeedError.message("The assistant connection failed. Check your Cloudflare Worker setup or use Basic commands.")
        }
        guard data.count < 20000 else { throw CanvasFeedError.message("The assistant response was too large.") }
        let result: OnlineAIResult
        do { result = try JSONDecoder().decode(OnlineAIResult.self, from: data) }
        catch { throw CanvasFeedError.message("The assistant returned unreadable details. Rephrase or use the manual editor.") }
        return try command(result, text: text, calendars: calendars)
    }
}

enum StudyPlanAIAuthentication {
    static let consentVersion = 1
    static func token() async throws -> String {
        guard UserDefaults.standard.integer(forKey: "studyplan.aiConsentVersion") == consentVersion else {
            throw CanvasFeedError.message("Open Settings → AI Connection and review the sharing details before using online AI.")
        }
        guard let user = Auth.auth().currentUser, !StudyAccount.shared.deletionRequested else {
            throw CanvasFeedError.message("Sign in with Apple or Google to use online AI. On-device planning works without an account.")
        }
        return try await user.getIDToken()
    }
}

struct AIConnectionView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var account = StudyAccount.shared
    @AppStorage("useOnlineStudyPlanAI") private var enabled = false
    @AppStorage("useAppleStudyPlanAI") private var appleAI = true
    @AppStorage("studyplan.aiConsentVersion") private var consentVersion = 0
    var body: some View {
        ReferenceEditorScreen(title: "AI connection", actionTitle: "Done", dismissTitle: "Close", action: { dismiss() }) {
            ReferenceFormSection("On this iPhone") {
                Toggle("Use Apple on-device AI", isOn: $appleAI)
                Text(StudyAppleAI.status)
                Text("Available Apple requests stay on this device. Basic schedule commands work on every supported iPhone. Apple AI does not automatically switch to an online provider if a request fails. Turn this option off to use your enabled online assistant instead.")
            }
            ReferenceFormSection("Online assistant") {
                Text(account.signedIn ? "Uses your Ignite account. No shared connection key is needed." : "Sign in from Accounts to use online AI. You can keep planning on this iPhone without an account.")
                Toggle("Allow online AI", isOn: Binding(get: { enabled && consentVersion == StudyPlanAIAuthentication.consentVersion }, set: { value in
                    enabled = value
                    consentVersion = value ? StudyPlanAIAuthentication.consentVersion : 0
                    if !value { UserDefaults.standard.set(false, forKey: "assistantShareSchedule")
        UserDefaults.standard.set(0, forKey: "studyplan.aiConsentVersion") }
                })).disabled(!account.signedIn || account.deletionRequested)
            }
            ReferenceFormSection("Before you enable it") {
                Text("Your requests, voice transcripts, calendar names, date, time zone, and up to four recent requests go to Ignite’s Cloudflare Worker and Cloudflare Workers AI (Meta Llama). Optional schedule sharing also sends selected event titles and dates, checklist tasks, today’s sessions, timer status, and budget. Screenshot interpretation sends the extracted text you select, not the image.")
                Text("A short-lived Firebase sign-in token is sent to the Worker to authenticate your account. It is checked with Google/Firebase and is never passed to the AI model. The Worker checks only the cloud plan’s deletion flag, not its study contents. Your password, Canvas feed link, and raw study logs are not sent. Cloudflare and Google process requests under their service policies.")
                Text("By turning on Allow online AI, you agree to this processing. Turn it off here at any time. Clearing conversation history removes it from this app’s memory but cannot undo processing by a provider.")
                Link("Cloudflare privacy policy", destination: URL(string: "https://www.cloudflare.com/privacypolicy/")!)
                Link("Google privacy policy", destination: URL(string: "https://policies.google.com/privacy")!)
            }
            ReferenceFormSection("Limits & accuracy") {
                Text("The server limits request bursts per account and network location. Cloudflare’s overall service allowance also applies. Limits may vary by location and do not guarantee an exact daily account quota. If online AI is unavailable, on-device commands and manual planning still work.")
                Text("AI can make mistakes. Review proposed changes before saving. Online AI does not have unrestricted access to Canvas or your other apps.")
            }
        }
    }
}

enum StudyInsights {
    static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
    static func loggedDays(_ data: AppData, now: Date = Date()) -> [(Date, Int)] {
        let since = dayAdding(-28, to: dayStart(now))
        let groups = Dictionary(grouping: data.records.filter { $0.date >= since && $0.date < dayStart(now) }, by: { dayStart($0.date) })
        return groups.map { ($0.key, $0.value.reduce(0) { $0 + $1.minutes }) }.sorted { $0.0 < $1.0 }
    }
    static func suggestion(_ data: AppData) -> Int? {
        let days = loggedDays(data)
        guard days.count >= 3 else { return nil }
        return min(1440, max(15, median(days.map { $0.1 })))
    }
}

struct StudyInsightsView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var proposed: Int = 60
    @State private var choosingDays = false
    @State private var days: Set<Int> = Set(1...5)
    @State private var applied = false
    var body: some View {
        let history = StudyInsights.loggedDays(store.data)
        NavigationStack {
            ReferenceForm {
                ReferenceFormSection {
                    Text("A plan that matches your pace.").font(.title2.bold())
                    Text("Insights use recorded minutes over the last 28 completed days. They do not change test goals or assume you studied when no time was recorded.").font(.subheadline).foregroundStyle(.secondary)
                }
                ReferenceFormSection("Your usual study day") {
                    LabeledContent("Days with recorded study", value: "\(history.count)")
                    if !history.isEmpty {
                        LabeledContent("Typical recorded time", value: minutesLabel(StudyInsights.median(history.map { $0.1 })))
                        let planned = (store.data.dailySnapshots ?? []).filter { snapshot in history.contains { sameDay($0.0, snapshot.date) } }
                        if !planned.isEmpty { LabeledContent("Typical first planned time", value: minutesLabel(StudyInsights.median(planned.map(\.plannedMinutes)))) }
                    }
                }
                if let suggested = StudyInsights.suggestion(store.data) {
                    ReferenceFormSection("Try a realistic daily budget") {
                        Text("You usually record about \(minutesLabel(suggested)) on days when you study. You can try that as a daily budget, then adjust it to your needs.")
                        StudyDurationInput(title: "Proposed daily budget", minutes: $proposed)
                        Toggle("Choose days to update", isOn: $choosingDays)
                        if choosingDays {
                            ForEach(0..<7, id: \.self) { index in
                                Toggle(Calendar.current.weekdaySymbols[index], isOn: Binding(get: { days.contains(index) }, set: { if $0 { days.insert(index) } else { days.remove(index) } }))
                            }
                            Button("Apply to selected days") {
                                for index in days { store.setWeekly(index, minutes: proposed) }
                                applied = true
                            }.disabled(days.isEmpty || store.data.focus != nil)
                        }
                        if applied { Text("Budgets updated. Your remaining study sessions update automatically in Today.").font(.caption) }
                    }.onAppear { if !applied { proposed = suggested } }
                } else {
                    ReferenceFormSection { Text("Record study on at least three different days to get a budget suggestion. Today's unfinished day is excluded.").foregroundStyle(.secondary) }
                }
                ReferenceFormSection("Recent recorded days") {
                    ForEach(history.reversed(), id: \.0) { day, minutes in
                        LabeledContent(day.formatted(date: .abbreviated, time: .omitted), value: minutesLabel(minutes))
                    }
                }
                ReferenceFormSection {
                    Text("These are suggestions from your logs, not measurements of how fast you learn. Unlogged study, busy weeks, and incomplete records can affect them. You choose every change.").font(.caption).foregroundStyle(.secondary)
                }
            }.navigationTitle("Study Insights").navigationBarTitleDisplayMode(.inline)
                .referenceReadHeader("Study insights") { dismiss() }
        }
    }
}

struct WeeklyReviewView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var weekOffset = 0
    @State private var showingUpcoming = false
    var body: some View {
        let currentWeek = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? dayStart(Date())
        let start = dayAdding(weekOffset * 7, to: currentWeek)
        let end = dayAdding(7, to: start)
        let records = store.data.records.filter { $0.date >= start && $0.date < end }
        let total = records.reduce(0) { $0 + $1.minutes }
        let snapshots = (store.data.dailySnapshots ?? []).filter { $0.date >= start && $0.date < end && $0.date <= Date() }
        let planned = snapshots.reduce(0) { $0 + $1.plannedMinutes }
        let completed = store.data.events.filter { event in
            guard event.kind == .assignment, event.assignmentDone, let date = event.assignmentCompletedAt else { return false }
            return date >= start && date < end
        }.count
        let dailyActual = (0..<7).map { offset in records.filter { sameDay($0.date, dayAdding(offset, to: start)) }.reduce(0) { $0 + $1.minutes } }
        NavigationStack {
            ReferenceForm {
                ReferenceFormSection {
                    HStack {
                        Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous week")
                        Spacer()
                        Text(start.formatted(.dateTime.month().day()) + " – " + dayAdding(6, to: start).formatted(.dateTime.month().day())).font(.headline)
                        Spacer()
                        Button { weekOffset += 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next week").disabled(weekOffset >= 0)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))], spacing: 12) {
                        PlannerMetric(title: "Recorded study", value: minutesLabel(total), icon: "clock")
                        PlannerMetric(title: "Assignments checked off", value: "\(completed)", icon: "checkmark.circle")
                    }
                }.listRowBackground(Color.clear)
                ReferenceFormSection("Planned vs. recorded") {
                    HStack(spacing: 14) {
                        Label("First plan", systemImage: "square.fill").foregroundStyle(ReferenceStyle.muted)
                        Label("Recorded", systemImage: "square.fill").foregroundStyle(ReferenceStyle.orange)
                    }.font(.caption)
                    IgniteWeeklyBars(start: start, actual: dailyActual, planned: (0..<7).map { offset in snapshots.first { sameDay($0.date, dayAdding(offset, to: start)) }?.plannedMinutes ?? 0 })
                }

                ReferenceFormSection("Day by day") {
                    ForEach(0..<7, id: \.self) { offset in
                        let day = dayAdding(offset, to: start)
                        let actual = records.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
                        let goal = snapshots.first { sameDay($0.date, day) }?.plannedMinutes
                        VStack(alignment: .leading, spacing: 8) {
                            Text(day.formatted(.dateTime.weekday(.wide))).font(.headline)
                            Text("\(minutesLabel(actual)) recorded" + (goal.map { " · \(minutesLabel($0)) first planned" } ?? " · no plan snapshot"))
                                .font(.subheadline).foregroundStyle(.secondary)
                            if let goal, goal > 0 {
                                ProgressView(value: Double(min(actual, goal)), total: Double(goal))
                                    .accessibilityLabel("Recorded study compared with first plan")
                                    .accessibilityValue("\(actual) of \(goal) minutes")
                            }
                        }.padding(.vertical, 6)
                    }
                }
                ReferenceFormSection("Reflect and adjust") {
                    if planned > 0 { Text("\(minutesLabel(total)) recorded against \(minutesLabel(planned)) in saved first plans. Replans can change the target; this is a reference, not a score.") }
                    Text("Which days felt overloaded? Could shorter sessions or different free windows make next week easier?")
                    NavigationLink("Study-time insights") { StudyInsightsView(store: store) }
                    Button("Preview upcoming workload") { showingUpcoming = true }
                }
                ReferenceFormSection {
                    Text("Plan snapshots and assignment completion dates start with this update. Older study logs are included, but older completed assignments without a timestamp are not counted. Undoing completion removes it from this review.").font(.caption).foregroundStyle(.secondary)
                }
            }.listStyle(.insetGrouped).navigationTitle("Weekly Review").navigationBarTitleDisplayMode(.inline)
                .referenceReadHeader("Weekly review") { dismiss() }
                .sheet(isPresented: $showingUpcoming) { WeeklyOverview(store: store) }
        }
    }
}

// MARK: - Screenshot import with on-device text recognition

enum ScreenshotTextReader {
    nonisolated static func extract(_ data: Data) throws -> String {
        guard data.count <= 20_000_000, let image = UIImage(data: data), let cg = image.cgImage else {
            throw CanvasFeedError.message("Choose a screenshot image smaller than 20 MB.")
        }
        let orientation: CGImagePropertyOrientation
        switch image.imageOrientation {
        case .up: orientation = .up
        case .down: orientation = .down
        case .left: orientation = .left
        case .right: orientation = .right
        case .upMirrored: orientation = .upMirrored
        case .downMirrored: orientation = .downMirrored
        case .leftMirrored: orientation = .leftMirrored
        case .rightMirrored: orientation = .rightMirrored
        @unknown default: orientation = .up
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request])
        let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        guard !lines.isEmpty else { throw CanvasFeedError.message("No readable text was found. Try a clearer screenshot or enter the assignment manually.") }
        return lines.joined(separator: "\n")
    }
}

struct ScreenshotImportView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("useOnlineStudyPlanAI") private var onlineAI = false
    @State private var photo: PhotosPickerItem?
    @State private var fullText = ""
    @State private var selectedText = ""
    @State private var kind: DeadlineKind = .assignment
    @State private var busy = false
    @State private var message: String?
    @State private var draft: VoiceEventDraft?
    @State private var showingConnection = false
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Screenshot import", actionTitle: "Done", dismissTitle: "Close", action: { dismiss() }) {
                ReferenceFormSection {
                    Label("Turn a screenshot into a deadline", systemImage: "text.viewfinder").font(.headline)
                    Text("Text recognition runs on your device. Choose one assignment or test from the extracted text, correct any mistakes, then review the details before saving.").font(.subheadline).foregroundStyle(.secondary)
                    PhotosPicker(selection: $photo, matching: .images) { Label("Choose screenshot", systemImage: "photo") }.frame(minHeight: 44).disabled(busy)
                    if busy { ProgressView("Reading…") }
                    if let message { Text(message).font(.subheadline) }
                }
                if !fullText.isEmpty {
                    ReferenceFormSection("Extracted lines · tap to select") {
                        ForEach(Array(fullText.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                            Button {
                                if selectedText.isEmpty { selectedText = line }
                                else if !selectedText.components(separatedBy: "\n").contains(line) { selectedText += "\n" + line }
                            } label: {
                                Label(line, systemImage: selectedText.components(separatedBy: "\n").contains(line) ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundStyle(.primary).frame(minHeight: 44, alignment: .leading)
                            }.disabled(busy)
                        }
                    }
                    ReferenceFormSection("Text to import") {
                        TextEditor(text: $selectedText).frame(minHeight: 150).accessibilityLabel("Selected screenshot text, editable").disabled(busy)
                        Text("\(selectedText.count)/1,800 characters for AI. Include the assignment name, class, and date if shown.").font(.caption).foregroundStyle(.secondary)
                        Button("Clear selection") { selectedText = "" }.disabled(busy)
                        Picker("Default type for manual review", selection: $kind) {
                            ForEach(DeadlineKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    }
                    ReferenceFormSection {
                        if onlineAI {
                            Text("Interpretation sends only your selected text, calendar names, local date, and time zone to your online assistant. The image stays on this device.").font(.caption).foregroundStyle(.secondary)
                            Button("Interpret selected text with AI") { Task { await interpret() } }
                                .disabled(busy || selectedText.isEmpty || selectedText.count > 1800 || store.data.focus != nil)
                        } else {
                            Button("Set up online interpretation") { showingConnection = true }
                        }
                        Button("Review manually") {
                            draft = VoiceEventDraft(original: selectedText, kind: kind, calendarID: nil,
                                title: selectedText.components(separatedBy: "\n").first ?? "", date: nil, endDate: nil, studyMinutes: nil,
                                notes: ["Text was read from your screenshot. Choose the correct calendar and deadline; no date or time has been assumed."])
                        }.disabled(busy || selectedText.isEmpty || store.data.focus != nil)
                    }
                }
            }.navigationTitle("Screenshot Import").navigationBarTitleDisplayMode(.inline)
                .onChange(of: photo) { _, item in Task { await read(item) } }
                .sheet(item: $draft) { item in VoiceEventReview(store: store, draft: item) { _ in message = "Saved. Your study plan is updated."; selectedText = "" } }
                .sheet(isPresented: $showingConnection) { NavigationStack { AIConnectionView() } }
        }
    }
    @MainActor private func read(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        busy = true; message = nil; fullText = ""; selectedText = ""
        defer { busy = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw CanvasFeedError.message("Could not read this image.") }
            fullText = try await Task.detached(priority: .userInitiated) { try ScreenshotTextReader.extract(data) }.value
        } catch { message = error.localizedDescription }
    }
    @MainActor private func interpret() async {
        busy = true; message = nil
        defer { busy = false }
        do {
            let text = "Create one assignment, test, quiz, or activity from the following screenshot text. Leave missing dates or times unknown and ask for study goals when needed:\n" + selectedText
            switch try await StudyPlanOnlineAI.request(text, calendars: store.data.classes) {
            case .add(let item): draft = item
            case .help(let question): message = question + " You can edit the selected text or review manually."
            default: message = "Choose text for one assignment, quiz, test, or activity, or use manual review."
            }
        } catch { message = error.localizedDescription }
    }
}


struct ChecklistTaskEditor: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    let existing: ChecklistTask?
    @State private var title: String
    @State private var classID: UUID?
    @State private var repeatFrequency: EventRepeatFrequency
    init(store: StudyStore, existing: ChecklistTask? = nil) {
        self.store = store
        self.existing = existing
        _title = State(initialValue: existing?.title ?? "")
        _classID = State(initialValue: existing?.classID)
        _repeatFrequency = State(initialValue: existing?.repeatFrequency ?? .none)
    }
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: existing == nil ? "New checklist task" : "Edit checklist task", actionTitle: existing == nil ? "Add to checklist" : "Save changes", canSave: !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, action: {
                if store.data.checklistTasks == nil { store.data.checklistTasks = [] }
                let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                if let existing {
                    guard let index = store.data.checklistTasks?.firstIndex(where: { $0.id == existing.id }) else { dismiss(); return }
                    store.data.checklistTasks?[index].title = cleanTitle
                    store.data.checklistTasks?[index].classID = classID
                    store.data.checklistTasks?[index].repeatFrequency = repeatFrequency
                    if existing.repeatFrequency != repeatFrequency {
                        store.data.checklistTasks?[index].repeatAnchor = Date()
                        store.data.checklistTasks?[index].repeatIndex = 0
                    }
                } else {
                    store.data.checklistTasks?.append(ChecklistTask(classID: classID, title: cleanTitle, repeatFrequency: repeatFrequency, repeatAnchor: Date()))
                }
                store.save(); dismiss()
            }) {
                TextField("What needs doing?", text: $title, axis: .vertical).font(.title.weight(.semibold)).lineLimit(2...8)
                Text("A simple to-do. No deadline or study estimate needed.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                ReferenceFormSection { CalendarSelector(calendars: store.data.classes, selection: $classID, noneTitle: "Personal · no calendar") }
                Picker("Repeats", selection: $repeatFrequency) { ForEach(EventRepeatFrequency.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Text("Repeating tasks return on their next scheduled day after you complete them. Missed days stay as one task.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                Text("This appears in your task drawer, without adding an event to your calendar.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
        }
    }
}

