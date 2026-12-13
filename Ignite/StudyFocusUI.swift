import SwiftUI
import Combine

private enum ReferenceRoute: Identifiable {
    case week, plan, add, checklist, completed, recovery, busy, review, insights, screenshot, sessions, generalStudy
    var id: String { String(describing: self) }
}

struct FocusTodayView: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @ObservedObject var store: StudyStore
    @State private var route: ReferenceRoute?
    @State private var settings = false
    @State private var assistant = false
    @State private var pendingTimer = false
    @State private var logging: StudyBlock?
    private var blocks: [StudyBlock] { store.plan().blocks.filter { sameDay($0.date, Date()) }.sorted { $0.date < $1.date } }
    private var next: StudyBlock? { blocks.first { $0.id == store.data.focus?.blockID } ?? blocks.first }
    private var recorded: Int { store.records(on: Date()).reduce(0) { $0 + $1.minutes } }
    private var remaining: Int { blocks.reduce(0) { $0 + $1.minutes } }
    private var heroColor: Color { store.todayAccent }
    var body: some View {
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label(store.data.focus == nil ? "Next session" : "In progress", systemImage: "circle.lefthalf.filled")
                                .font(.caption.weight(.medium)).foregroundStyle(ReferenceStyle.muted)
                            Spacer()
                            Button { route = .sessions } label: {
                                Image(systemName: "arrow.up.right").frame(width: 44, height: 44)
                            }.accessibilityLabel("All study sessions")
                        }
                        hero
                    }.padding(20).background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(ReferenceStyle.line.opacity(0.65)))
                    progress.padding(.vertical, 20)
                    HStack(spacing: 10) {
                        quickAdd("Deadline", icon: "calendar.badge.plus", route: .add)
                        quickAdd("Task", icon: "plus", route: .checklist)
                        quickAdd("Study", icon: "book.closed", route: .generalStudy)
                    }
                    later.padding(.top, 18)
                }.padding(.horizontal, 20).padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(ReferenceStyle.text.opacity(0.92))
        .onReceive(NotificationCenter.default.publisher(for: .studyPlanOpenFromNotification).receive(on: RunLoop.main)) { _ in
            pendingTimer = false; assistant = false; settings = false; route = nil; logging = nil
        }
        .sheet(item: $route, onDismiss: openPendingTimer) { destination($0).presentationDragIndicator(.visible).presentationCornerRadius(26).presentationBackground(ReferenceStyle.sheet) }
        .sheet(item: $logging) { LogMinutesView(store: store, block: $0) }
        .sheet(isPresented: $settings) { ReferencePlanView(store: store, initialSection: 3) }
        .fullScreenCover(isPresented: $assistant, onDismiss: openPendingTimer) {
            StudyAssistantView(store: store, embedded: false, openTimer: { assistant = false; pendingTimer = true })
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            IgnitePageHeading(title: "Today", subtitle: Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()), symbol: "sun.max")
            Spacer(minLength: 4)
            Button { assistant = true } label: {
                Image(systemName: "bubble.left.and.text.bubble.right").font(.system(size: 19))
                    .frame(width: 44, height: 44).background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 12))
            }.accessibilityLabel("Ask Ignite")
            ReferenceSettingsButton { settings = true }
        }.buttonStyle(StudyQuietButtonStyle()).padding(.top, 18).padding(.bottom, 24)
    }

    @ViewBuilder private var hero: some View {
        if let focus = store.data.focus, focus.eventID == nil {
            VStack(alignment: .leading, spacing: 18) {
                Text(store.className(focus.classID)).font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                Text(store.focusCreditEvents.isEmpty ? "Class study" : store.focusTitle).font(.title3.weight(.semibold))
                Text((store.focusCreditEvents.isEmpty ? "General study" : "Selected goals") + " · \(focus.targetMinutes ?? 0) min").foregroundStyle(ReferenceStyle.muted)
                Button { store.presentFocusTimer = true } label: {
                    Label(focus.runningSince == nil ? "Open session" : "Open session", systemImage: "timer").frame(maxWidth: .infinity)
                }.buttonStyle(ReferencePrimaryButton())
            }
        } else if let block = next, let event = store.event(block.eventID) {
            VStack(alignment: .leading, spacing: 0) {
                IgniteCalendarBadge(name: store.className(event.classID), color: heroColor).padding(.bottom, 12)
                Text(store.topicName(block) ?? event.title)
                    .font(.system(.title, design: .default, weight: .semibold)).tracking(-0.5)
                    .studyItemTitle(lines: 4).padding(.bottom, 12)
                Text((store.topicName(block) == nil ? event.kind.rawValue : event.title) + ", " + event.date.formatted(.dateTime.weekday(.wide)) + " at " + ReferenceStyle.time(event.date))
                    .font(.subheadline).foregroundStyle(ReferenceStyle.text.opacity(0.57))
                sessionTiming(block).padding(.top, 20).padding(.bottom, 18)
                Button {
                    if store.data.focus == nil { store.startTimer(block) }
                    store.presentFocusTimer = store.data.focus != nil
                } label: {
                    Label(store.data.focus == nil ? "Start studying · \(store.sessionRemaining(block)) min" : "Open session", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(ReferencePrimaryButton())
                HStack(spacing: 10) {
                    Button { logging = block } label: { Label("Log manually", systemImage: "square.and.pencil").frame(maxWidth: .infinity, minHeight: 44) }
                    Button { route = .generalStudy } label: { Label("General study", systemImage: "book.closed").frame(maxWidth: .infinity, minHeight: 44) }
                }.buttonStyle(ReferenceSecondaryButtonStyle()).disabled(store.data.focus != nil).padding(.top, 12)

            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("A clear day.").font(.title3.weight(.semibold))
                Text("Study a class, or make room for something new.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                Button { route = .generalStudy } label: { Label("Start class study", systemImage: "play.fill").frame(maxWidth: .infinity) }.buttonStyle(ReferencePrimaryButton())
                Button { route = .add } label: { Label("Add deadline", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 44) }.foregroundStyle(ReferenceStyle.orange)
                Button("Review availability") { route = .plan }.font(.subheadline).foregroundStyle(ReferenceStyle.muted).frame(minHeight: 44)
            }
        }
    }
    private func sessionTiming(_ block: StudyBlock) -> some View {
        let end = store.data.focus?.blockID == block.id ? store.data.focus!.estimatedEnd(at: Date()) : block.end
        let interval = ReferenceStyle.time(block.date) + " to " + ReferenceStyle.time(end)
        let status = startStatus(block)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(interval).font(.title3.weight(.semibold)).fixedSize()
                Spacer(minLength: 0)
                Text(status).font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange).fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(interval).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text(status).font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func startStatus(_ block: StudyBlock) -> String {
        if let focus = store.data.focus { return focus.runningSince == nil ? "Paused" : "In progress" }
        let minutes = Int(ceil(block.date.timeIntervalSinceNow / 60))
        return StudyTimeText.starts(in: minutes)
    }
    private var progress: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 20))
        return layout {
            VStack(alignment: .leading, spacing: 5) {
                Text(minutesLabel(recorded)).font(.title3.weight(.semibold)).monospacedDigit()
                Text("Recorded").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
            if !textSize.isAccessibilitySize { Rectangle().fill(ReferenceStyle.line).frame(width: 1, height: 30) }
            VStack(alignment: .leading, spacing: 5) {
                Text(minutesLabel(remaining)).font(.title3.weight(.semibold)).monospacedDigit()
                Text("Remaining").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
            if !textSize.isAccessibilitySize { Spacer(minLength: 0) }
            ZStack {
                Circle().stroke(ReferenceStyle.line, lineWidth: 4)
                Circle().trim(from: 0, to: min(1, Double(recorded) / Double(max(1, recorded + remaining))))
                    .stroke(ReferenceStyle.orange, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted)
            }.frame(width: 34, height: 34).accessibilityLabel("Today’s recorded study progress")
                .accessibilityValue("\(recorded) minutes recorded, \(remaining) minutes remaining")
        }.padding(.horizontal, 4)
    }
    private func quickAdd(_ title: String, icon: String, route: ReferenceRoute) -> some View {
        Button { self.route = route } label: {
            HStack(spacing: 7) { Image(systemName: icon); Text(title) }
                .font(.caption.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
                .background(ReferenceStyle.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }.buttonStyle(StudyQuietButtonStyle())
    }
    private var later: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text("Your timeline").font(.headline); Spacer(); Button("All sessions") { route = .sessions }.font(.caption.weight(.medium)).foregroundStyle(ReferenceStyle.orange).frame(minHeight: 44) }
            if blocks.count < 2 { Text("You’re up to date.").font(.caption).foregroundStyle(ReferenceStyle.muted) }
            ForEach(blocks.filter { $0.id != next?.id }) { block in
                Button { route = .sessions } label: {
                    HStack(spacing: 12) {
                        Capsule().fill(store.event(block.eventID).map { store.color($0.classID) } ?? ReferenceStyle.orange).frame(width: 2, height: 26)
                        Text(ReferenceStyle.time(block.date)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.topicName(block) ?? store.event(block.eventID)?.title ?? "Study").font(.subheadline).lineLimit(2)
                            Text(store.event(block.eventID).map { store.className($0.classID) } ?? "Study").font(.caption).foregroundStyle(ReferenceStyle.muted)
                        }
                        Spacer(minLength: 0)
                        Text("\(block.minutes) min").font(.caption).foregroundStyle(ReferenceStyle.muted)
                    }.studyListCard()
                }.buttonStyle(.plain)
            }
        }
    }
    private func openPendingTimer() { if pendingTimer { pendingTimer = false; store.presentFocusTimer = store.data.focus != nil } }
    @ViewBuilder private func destination(_ route: ReferenceRoute) -> some View {
        switch route {
        case .generalStudy: GeneralStudyEditor(store: store) { pendingTimer = true; self.route = nil }
        case .week: FocusWeekView(store: store)
        case .plan: ReferencePlanView(store: store)
        case .add: EventEditor(store: store, initialDate: Date())
        case .checklist: ChecklistTaskEditor(store: store)
        case .completed: CompletedTasksView(store: store)
        case .recovery: VoicePlanReview(store: store)
        case .busy: BusyTodayView(store: store)
        case .review: WeeklyReviewView(store: store)
        case .insights: StudyInsightsView(store: store)
        case .screenshot: ScreenshotImportView(store: store)
        case .sessions: ReferenceSessionsView(store: store) { pendingTimer = true; self.route = nil }
        }
    }
}

private struct StudyTaskList: View {
    @ObservedObject var store: StudyStore
    let summary: String
    var filter = 0
    let open: (ReferenceRoute) -> Void
    let edit: (Deadline) -> Void
    @State private var editingTask: ChecklistTask?
    @ObservedObject private var completion = StudyCompletionPresentation.shared
    private var assignments: [Deadline] { store.data.events.filter { $0.kind == .assignment && (!$0.assignmentDone || completion.pending.contains($0.id)) }.sorted { $0.date < $1.date } }
    private var tasks: [ChecklistTask] { (store.data.checklistTasks ?? []).filter { $0.isAvailable || completion.pending.contains($0.id) } }
    private var completed: Int { (store.data.checklistTasks ?? []).filter { $0.done }.count + store.data.events.filter { $0.kind == .assignment && $0.assignmentDone }.count }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top) {
                    Text(summary).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Menu {
                        Button("Add checklist task", systemImage: "checklist") { open(.checklist) }
                        Button("Add deadline", systemImage: "calendar.badge.plus") { open(.add) }
                        Button("Import screenshot", systemImage: "text.viewfinder") { open(.screenshot) }
                    } label: { Image(systemName: "ellipsis").frame(width: 36, height: 32) }.accessibilityLabel("Task tools")
                }
                .sheet(item: $editingTask) { ChecklistTaskEditor(store: store, existing: $0) }
                if filter != 2 && assignments.contains(where: { $0.date < Date() }) {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Overdue")
                        ForEach(assignments.filter { $0.date < Date() }) { assignment($0, overdue: true) }
                    }
                }
                if filter != 1 {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            sectionHeading("Checklist tasks")
                            Text("\(tasks.count) to do").font(.caption).foregroundStyle(ReferenceStyle.muted)
                        }
                        Spacer(minLength: 12)
                        Button { open(.completed) } label: {
                            Text("Completed · \(completed)").font(.caption.weight(.semibold))
                        }.buttonStyle(ReferenceSecondaryButtonStyle())
                    }.padding(.bottom, 2)
                    if tasks.isEmpty {
                        Text("All caught up.")
                            .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                            .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 14))
                    }
                    LazyVStack(spacing: 0) {
                        ForEach(tasks) { task in
                            StudyTaskCard(title: task.title, calendar: store.className(task.classID), color: task.classID == nil ? ReferenceStyle.muted : store.color(task.classID), detail: task.repeatFrequency == nil || task.repeatFrequency == EventRepeatFrequency.none ? nil : task.repeatFrequency?.rawValue, completionID: task.id, toggle: {
                                if let index = store.data.checklistTasks?.firstIndex(where: { $0.id == task.id }) {
                                    store.completeChecklist(store.data.checklistTasks![index].id)
                                }
                            }, edit: { editingTask = task })
                            .referenceSwipeDelete(task.title, message: "Removes this checklist task.", surface: ReferenceStyle.canvas) {
                                store.data.checklistTasks?.removeAll { $0.id == task.id }; store.save()
                            }
                        }
                    }
                    let upcoming = (store.data.checklistTasks ?? []).filter { !$0.done && !$0.isAvailable }.sorted { ($0.scheduledDate ?? .distantFuture) < ($1.scheduledDate ?? .distantFuture) }
                    if !upcoming.isEmpty {
                        Text("Upcoming repeats").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted).padding(.top, 8)
                        ForEach(upcoming) { task in
                            Button { editingTask = task } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: "repeat").foregroundStyle(ReferenceStyle.orange)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(task.title).font(.subheadline.weight(.medium)).foregroundStyle(ReferenceStyle.text).studyItemTitle()
                                        Text((task.scheduledDate ?? Date()).formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(ReferenceStyle.muted)
                                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain).studyListCard()
                            .referenceSwipeDelete(task.title, message: "Stops this upcoming repeating task.", surface: ReferenceStyle.raised) {
                                store.data.checklistTasks?.removeAll { $0.id == task.id }; store.save()
                            }
                        }
                    }
                    Button { open(.checklist) } label: {
                        Label("Add a task", systemImage: "plus").font(.subheadline.weight(.semibold))
                            .foregroundStyle(ReferenceStyle.orange).frame(maxWidth: .infinity, minHeight: 48)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                }
                if filter != 2 && assignments.contains(where: { $0.date >= Date() }) {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Class assignments")
                        ForEach(assignments.filter { $0.date >= Date() }) { assignment($0, overdue: false) }
                    }
                }

            }.padding(.horizontal, 20).padding(.bottom, 28)
        }
    }
    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.title3.weight(.semibold)).foregroundStyle(ReferenceStyle.text.opacity(0.92))
    }

    private func assignment(_ event: Deadline, overdue: Bool) -> some View {
        StudyTaskCard(title: event.title, calendar: store.className(event.classID), color: store.color(event.classID),
            detail: (overdue ? "Overdue · " : "Due ") + event.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()),
            completionID: event.id, overdue: overdue, toggle: { store.toggleAssignment(event.id) }, edit: { edit(event) })
        .referenceSwipeDelete(event.title, message: "Removes this assignment and its study records. Deleted Canvas items stay hidden from automatic imports.", enabled: store.data.focus == nil, surface: ReferenceStyle.canvas) { store.deleteEvent(event.id); store.replan() }
    }
}

struct ReferenceSessionsView: View {
    @ObservedObject var store: StudyStore
    var openTimer: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var logging: StudyBlock?
    var body: some View {
        NavigationStack {
            ReferenceForm {
                DatePicker("Day", selection: $date, displayedComponents: .date)
                StudyCardSection("Study sessions") {
                    let blocks = store.plan().blocks.filter { sameDay($0.date, date) }
                    if blocks.isEmpty { Text("No sessions planned.").foregroundStyle(.secondary) }
                    ForEach(blocks) { block in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(store.topicName(block) ?? store.event(block.eventID)?.title ?? "Study").font(.headline).studyItemTitle()
                            Text(ReferenceStyle.time(block.date) + " to " + ReferenceStyle.time(block.end) + " · \(block.minutes) min").font(.caption).foregroundStyle(.secondary)
                            if sameDay(date, Date()) {
                                HStack {
                                    Button("Start session") { store.startTimer(block); if store.data.focus != nil { openTimer() } }.disabled(store.data.focus != nil)
                                    Spacer()
                                    Button("Record time") { logging = block }.disabled(store.data.focus != nil)
                                }.buttonStyle(.borderless).frame(minHeight: 44)
                            }
                        }.studyListCard()
                    }
                }
                StudyCardSection("Recorded study") {
                    let records = store.records(on: date)
                    if records.isEmpty { Text("No time recorded.").foregroundStyle(.secondary) }
                    ForEach(records) { record in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(store.recordTitle(record)).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 6) {
                                    Circle().fill(store.color(store.recordClassID(record))).frame(width: 6, height: 6)
                                    Text(store.className(store.recordClassID(record))).font(.caption).foregroundStyle(ReferenceStyle.muted)
                                }
                                Text("\(record.minutes) min recorded").font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                            Spacer()
                            Button("Undo") { store.undoRecord(record.id) }.buttonStyle(ReferenceSecondaryButtonStyle())
                        }.studyListCard()
                            .referenceSwipeDelete("study record", message: "Removes this logged time and updates the remaining study plan.", enabled: store.data.focus == nil, surface: ReferenceStyle.canvas) { store.undoRecord(record.id) }
                        }
                }
            }.scrollContentBackground(.hidden).background(ReferenceStyle.sheet).navigationTitle("Sessions & history").navigationBarTitleDisplayMode(.inline)
                .referenceReadHeader("Sessions & history") { dismiss() }
                .sheet(item: $logging) { LogMinutesView(store: store, block: $0) }
        }
    }
}


struct StudyTasksHome: View {
    @ObservedObject var store: StudyStore
    let openSettings: () -> Void
    @State private var route: ReferenceRoute?
    @State private var editing: Deadline?
    @State private var pendingTimer = false
    @State private var filter = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                IgnitePageHeading(title: "Tasks", subtitle: "Your work, in one place", symbol: "checklist")
                Spacer(minLength: 12)
                Menu {
                    Button("Add checklist task", systemImage: "checklist") { route = .checklist }
                    Button("Add deadline", systemImage: "calendar.badge.plus") { route = .add }
                    Button("Import screenshot", systemImage: "text.viewfinder") { route = .screenshot }
                    Button("Completed tasks", systemImage: "checkmark.circle") { route = .completed }
                } label: { Image(systemName: "plus").font(.headline).foregroundStyle(ReferenceStyle.onAccent).frame(width: 44, height: 44).background(ReferenceStyle.orange, in: Circle()) }.accessibilityLabel("Add task or deadline")
                ReferenceSettingsButton(action: openSettings)
            }.padding(.horizontal, 20).padding(.top, 12)
            IgniteViewPicker(title: "Task filter", options: [("All", 0), ("Assignments", 1), ("Checklist", 2)], selection: $filter).padding(.horizontal, 20)
            StudyTaskList(store: store, summary: "To do", filter: filter, open: { route = $0 }, edit: { editing = $0 })

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 4)
        .sheet(item: $route, onDismiss: { if pendingTimer { pendingTimer = false; store.presentFocusTimer = store.data.focus != nil } }) { item in
            destination(item).presentationDragIndicator(.visible).presentationBackground(ReferenceStyle.sheet)
        }
        .sheet(item: $editing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
        .background(ReferenceStyle.canvas)
    }
    @ViewBuilder private func destination(_ item: ReferenceRoute) -> some View {
        switch item {
        case .generalStudy: GeneralStudyEditor(store: store) { pendingTimer = true; route = nil }
        case .add: EventEditor(store: store, initialDate: Date())
        case .checklist: ChecklistTaskEditor(store: store)
        case .completed: CompletedTasksView(store: store)
        case .week: FocusWeekView(store: store)
        case .plan: ReferencePlanView(store: store)
        case .recovery: VoicePlanReview(store: store)
        case .busy: BusyTodayView(store: store)
        case .review: WeeklyReviewView(store: store)
        case .insights: StudyInsightsView(store: store)
        case .screenshot: ScreenshotImportView(store: store)
        case .sessions: ReferenceSessionsView(store: store) { pendingTimer = true; route = nil }
        }
    }
}

// Both the status-bar area and Today content use the same class accent.
extension StudyStore {
    var todayAccent: Color {
        if let classID = focusClassID { return color(classID) }
        let next = plan().blocks.filter { sameDay($0.date, Date()) }.sorted { $0.date < $1.date }.first
        return next.flatMap { event($0.eventID) }.map { color($0.classID) } ?? ReferenceStyle.canvas
    }
}
