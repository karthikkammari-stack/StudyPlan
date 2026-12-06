import Foundation

/// A bounded, fully validated set of changes. Nothing is written while decoding.
struct AssistantProposal {
    enum Change {
        case event(Deadline)
        case task(ChecklistTask)
        case budget(Date, Int)
        case replan
    }
    var changes: [Change]
    var summary: String

    @MainActor static func decode(_ results: [AssistantRemoteResult], summary: String?, store: StudyStore) throws -> Self {
        guard !results.isEmpty, results.count <= 20 else { throw CanvasFeedError.message("Ask for up to 20 changes at a time.") }
        var changes: [Change] = []
        var budgetDays: Set<Date> = []
        for item in results {
            switch item.action {
            case "plan":
                guard !changes.contains(where: { if case .replan = $0 { return true }; return false }) else { throw CanvasFeedError.message("The plan contains duplicate changes.") }
                changes.append(.replan)
            case "availability":
                guard let date = StudyPlanOnlineAI.localDate(item.date, time: "12:00"), date >= dayStart(Date()), date < dayAdding(366, to: Date()), let minutes = item.studyMinutes, (0...1440).contains(minutes), budgetDays.insert(dayStart(date)).inserted else { throw CanvasFeedError.message("Each day needs one valid study budget.") }
                changes.append(.budget(date, minutes))
            case "checklist_add":
                let id = item.calendarID.flatMap(UUID.init(uuidString:))
                guard item.calendarID == nil || store.data.classes.contains(where: { $0.id == id }), let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty, title.count <= 160 else { throw CanvasFeedError.message("A task needs a name and an existing calendar, or Personal.") }
                changes.append(.task(ChecklistTask(classID: id, title: title)))
            case "add":
                guard let id = item.calendarID.flatMap(UUID.init(uuidString:)), store.data.classes.contains(where: { $0.id == id }), let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty, title.count <= 160, let rawKind = item.kind, let kind = DeadlineKind(rawValue: rawKind), let start = StudyPlanOnlineAI.localDate(item.date, time: item.time), start > Date(), start < dayAdding(366, to: Date()) else { throw CanvasFeedError.message("Every calendar item needs a calendar, title, and future date and time. Please include missing details.") }
                let finish = StudyPlanOnlineAI.localDate(item.endDate, time: item.endTime)
                guard kind != .event || (finish != nil && finish! > start && finish!.timeIntervalSince(start) <= 86400), !kind.needsStudy || item.studyMinutes != nil, (0...12000).contains(item.studyMinutes ?? 0) else { throw CanvasFeedError.message("Include an end time for blocks and a total study goal for tests or quizzes.") }
                let event = Deadline(classID: id, kind: kind, title: title, date: start, studyMinutes: kind == .event ? 0 : item.studyMinutes ?? 0, endDate: kind == .event ? finish : nil)
                guard !store.data.events.contains(where: { $0.classID == id && $0.title == title && $0.date == start }), !changes.contains(where: { if case .event(let other) = $0 { return other.classID == id && other.title == title && other.date == start }; return false }) else { throw CanvasFeedError.message("That event is already on your calendar or appears twice in this proposal.") }
                // Explicit activity blocks reserve time, rather than masquerading as recorded study.
                if kind == .event, let finish {
                    let existing = store.data.events + changes.compactMap { if case .event(let value) = $0 { return value }; return nil }
                    guard !existing.contains(where: { $0.kind == .event && $0.googleCalendarBusy != false && $0.date < finish && ($0.endDate ?? $0.date) > start }) else { throw CanvasFeedError.message("A proposed block overlaps another event. Ask for a different time.") }
                }
                changes.append(.event(event))
            default: throw CanvasFeedError.message("This proposal contains an unsupported change. Ask to add blocks, tasks, availability, or replan.")
            }
        }
        return Self(changes: changes, summary: String((summary ?? "Review your plan").prefix(1500)))
    }

    @MainActor func lines(store: StudyStore) -> [String] {
        changes.map { change in
            switch change {
            case .event(let event): return "\(event.title) · \(store.className(event.classID))\n\(event.date.formatted(date: .abbreviated, time: .shortened))" + (event.endDate.map { " – " + $0.formatted(date: .omitted, time: .shortened) } ?? "")
            case .task(let task): return "\(task.title) · \(store.className(task.classID))"
            case .budget(let date, let minutes): return "\(date.formatted(date: .abbreviated, time: .omitted)) · \(minutesLabel(minutes)) available"
            case .replan: return "Redistribute remaining study goals around your availability"
            }
        }
    }

    @MainActor func apply(store: StudyStore) throws {
        guard store.data.focus == nil else { throw CanvasFeedError.message("Finish your current session before applying a new plan.") }
        var updated = store.data
        for change in changes {
            switch change {
            case .event(let event):
                guard event.date > Date(), updated.classes.contains(where: { $0.id == event.classID }), !updated.events.contains(where: { $0.classID == event.classID && $0.title == event.title && $0.date == event.date }) else { throw CanvasFeedError.message("Your calendar changed. Ask for a fresh preview.") }
                updated.events.append(event)
            case .task(let task):
                guard task.classID == nil || updated.classes.contains(where: { $0.id == task.classID }) else { throw CanvasFeedError.message("That calendar was removed. Ask for a fresh preview.") }
                if updated.checklistTasks == nil { updated.checklistTasks = [] }
                updated.checklistTasks?.append(task)
            case .budget(let date, let minutes):
                let windows = updated.overrides.first { sameDay($0.date, date) }?.windows
                updated.overrides.removeAll { sameDay($0.date, date) }
                updated.overrides.append(DayOverride(date: dayStart(date), minutes: minutes, windows: windows))
            case .replan: break
            }
        }
        // Commit once after all checks; records and unrelated data are preserved.
        updated.replanNeeded = true
        store.data = updated
        store.replan()
    }
}
