import Foundation
import BackgroundTasks

/// Automatic imports add unseen Canvas UIDs only; existing events stay untouched.
enum CanvasSyncMerge {
    static func apply(_ items: [CanvasFeedItem], to data: inout AppData) -> Bool {
        var added = false
        let ignored = Set(data.canvasIgnoredSourceKeys ?? [])
        var indices: [String: Int] = [:]
        for index in data.events.indices { if let key = data.events[index].canvasSourceKey { indices[key] = index } }
        var matched: [String: UUID] = [:]
        for item in items where !ignored.contains(item.id) {
            // Existing stable Canvas UIDs are never reimported automatically.
            // Explicit manual review remains available for date/title changes.
            if let index = indices[item.id] {
                // Repair only the known old date-only assignment placeholder.
                let existing = data.events[index]
                if item.dateOnly, item.kind == .assignment, existing.kind == .assignment,
                   existing.date == Calendar.current.startOfDay(for: item.date), item.importDate != existing.date {
                    data.events[index].date = item.importDate
                    data.replanNeeded = true
                    added = true
                }
                continue
            }
            let calendarID: UUID
            let courseKey = item.sourceCourse ?? item.title
            if let match = matched[courseKey] ?? CanvasImportFormatting.matchingCalendar(course: item.sourceCourse, calendars: data.classes, title: item.title) {
                calendarID = match
            } else {
                let name = CanvasImportFormatting.suggestedCalendarName(course: item.sourceCourse, title: item.title)
                if let match = data.classes.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    calendarID = match.id
                } else {
                    let calendar = SchoolClass(name: name, color: ClassColor.allCases[data.classes.count % ClassColor.allCases.count])
                    data.classes.append(calendar)
                    calendarID = calendar.id
                }
            }
            matched[courseKey] = calendarID
            var event = Deadline(classID: calendarID, kind: item.kind, title: item.title, date: item.importDate, studyMinutes: 0)
            if event.kind.needsStudy { event.studyReadiness = "waiting" }
            event.canvasDetails = item.details
            event.classID = calendarID
            event.title = item.title
            event.date = item.importDate
            if event.kind == .event { event.endDate = item.endDate.flatMap { $0 > item.date ? $0 : nil } }
            event.canvasSourceKey = item.id
            indices[item.id] = data.events.count
            data.events.append(event)
            added = true
        }
        return added
    }
}

/// Manual review commits all selected events together; no per-row disk/cloud saves.
enum CanvasReviewMerge {
    static func apply(_ items: [CanvasFeedItem], to data: inout AppData) {
        var indices: [String: Int] = [:]
        for index in data.events.indices { if let key = data.events[index].canvasSourceKey { indices[key] = index } }
        var matched: [String: UUID] = [:]
        var ignored = Set(data.canvasIgnoredSourceKeys ?? [])
        for item in items where item.selected {
            let key = item.sourceCourse ?? item.title
            let calendarID: UUID
            if let chosen = item.calendarID, data.classes.contains(where: { $0.id == chosen }) { calendarID = chosen }
            else if let match = matched[key] ?? CanvasImportFormatting.matchingCalendar(course: item.sourceCourse, calendars: data.classes, title: item.title) { calendarID = match }
            else {
                let name = CanvasImportFormatting.suggestedCalendarName(course: item.sourceCourse, title: item.title)
                if let existing = data.classes.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { calendarID = existing.id }
                else {
                    let calendar = SchoolClass(name: name, color: ClassColor.allCases[data.classes.count % ClassColor.allCases.count])
                    data.classes.append(calendar); calendarID = calendar.id
                }
            }
            matched[key] = calendarID
            let index = indices[item.id]
            let previous = index.map { data.events[$0] }
            var event = previous ?? Deadline(classID: calendarID, kind: item.kind, title: item.title, date: item.importDate, studyMinutes: 0)
            if let previous, previous.kind.needsStudy != item.kind.needsStudy {
                data.records.removeAll { $0.eventID == previous.id }
                data.frozenDay?.blocks.removeAll { $0.eventID == previous.id }
            }
            event.classID = calendarID; event.kind = item.kind; event.title = item.title; event.date = item.importDate
            event.studyMinutes = item.kind.needsStudy ? item.studyMinutes : 0
            event.endDate = item.kind == .event ? item.endDate.flatMap { $0 > item.date ? $0 : nil } : nil
            event.canvasSourceKey = item.id; event.canvasDetails = item.details
            if previous == nil && event.kind.needsStudy { event.studyReadiness = "waiting" }
            ignored.remove(item.id)
            if let index { data.events[index] = event }
            else { indices[item.id] = data.events.count; data.events.append(event) }
        }
        data.canvasIgnoredSourceKeys = ignored.sorted()
        data.replanNeeded = true
    }
}

@MainActor final class CanvasAutoSync {
    static let shared = CanvasAutoSync()
    static let taskID = "com.karthikkammari.studyplan.canvas-refresh"
    private var refreshing = false
    private var lastAttempt: Date?
    private var generation = 0
    private var reviewing = false
    func beginReview() { reviewing = true; generation += 1 }
    func endReview() { reviewing = false }
    var enabled: Bool { UserDefaults.standard.object(forKey: "canvasAutoRefresh") as? Bool ?? true }

    func pauseForAccountChange() {
        generation += 1
        UserDefaults.standard.set(false, forKey: "canvasAutoRefresh")
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskID)
        UserDefaults.standard.set("Automatic Canvas updates paused after changing accounts. Reconnect your own Canvas feed to resume.", forKey: "canvasSyncStatus")
    }

    func disconnect() {
        generation += 1
        UserDefaults.standard.set(false, forKey: "canvasFeedLinked")
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskID)
        UserDefaults.standard.removeObject(forKey: "canvasLastSync")
        UserDefaults.standard.removeObject(forKey: "canvasSyncStatus")
    }

    func schedule() {
        guard enabled, UserDefaults.standard.bool(forKey: "canvasFeedLinked") || CanvasFeedSecret.read() != nil else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { /* Foreground refresh remains available if iOS declines background work. */ }
    }

    func refresh(force: Bool = false) async {
        guard enabled, !refreshing, !reviewing, CanvasFeedSecret.read() != nil else { return }
        UserDefaults.standard.set(true, forKey: "canvasFeedLinked")
        let store = StudyStore.shared
        guard store.data.focus == nil, store.errorMessage == nil else { return }
        if !force, let lastAttempt, Date().timeIntervalSince(lastAttempt) < 60 { return }
        refreshing = true
        lastAttempt = Date()
        let startedGeneration = generation
        defer { refreshing = false }
        do {
            let result = try await CanvasCalendarFeed.fetch()
            try Task.checkCancellation()
            guard enabled, !reviewing, startedGeneration == generation, CanvasFeedSecret.read() != nil,
                  store.data.focus == nil, store.errorMessage == nil else { return }
            let knownIDs = Set(store.data.events.compactMap(\.canvasSourceKey)).union(store.data.canvasIgnoredSourceKeys ?? [])
            let newItems = result.items.filter { !knownIDs.contains($0.id) && $0.isUpcoming() }
            if !newItems.isEmpty && CanvasSyncMerge.apply(newItems, to: &store.data) {
                store.data.replanNeeded = true
                store.replan()
            }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "canvasLastSync")
            UserDefaults.standard.set(result.skipped > 0 ? "Updated. Some unsupported Canvas entries need manual review." : "Checked for new Canvas events", forKey: "canvasSyncStatus")
        } catch is CancellationError { }
        catch {
            UserDefaults.standard.set(CanvasCalendarFeed.failureMessage(error) + " Your saved events are safe.", forKey: "canvasSyncStatus")
        }
    }
}
