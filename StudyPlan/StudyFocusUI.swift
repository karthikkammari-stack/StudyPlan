import SwiftUI
import Combine

private enum ReferenceRoute: Identifiable {
    case week, plan, add, checklist, completed, recovery, busy, review, insights, screenshot, sessions, generalStudy
    var id: String { String(describing: self) }
}

struct FocusTodayView: View {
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
    private var heroColor: Color {
        if let classID = store.focusClassID { return store.color(classID) }
        return next.flatMap { store.event($0.eventID) }.map { store.color($0.classID) } ?? ReferenceStyle.canvas
    }
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    hero.frame(minHeight: max(280, geometry.size.height * 0.52), alignment: .topLeading)
                    progress.padding(.top, 24)
                    later.padding(.top, 28)
                }.padding(.horizontal, 22).padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background {
                LinearGradient(stops: [.init(color: heroColor.opacity(0.48), location: 0), .init(color: heroColor.opacity(0.19), location: 0.5), .init(color: ReferenceStyle.canvas, location: 0.77)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
        }
        .foregroundStyle(.white.opacity(0.92)).background(ReferenceStyle.canvas)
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
        HStack(spacing: 10) {
            Text(Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
            Button { assistant = true } label: {
                Label("Ask", systemImage: "waveform").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14).frame(minHeight: 44).background(.black.opacity(0.18), in: Capsule())
            }.accessibilityLabel("Ask StudyPlan")
            Button { settings = true } label: {
                Image(systemName: "gearshape").frame(width: 44, height: 44)
            }.accessibilityLabel("Settings")
        }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.75)).padding(.top, 6).padding(.bottom, 30)
    }

    @ViewBuilder private var hero: some View {
        if let focus = store.data.focus, focus.eventID == nil {
            VStack(alignment: .leading, spacing: 18) {
                Text(store.className(focus.classID)).font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                Text("A little deeper.\nOne class at a time.").font(.largeTitle.bold()).tracking(-1.2)
                Text("General study · \(focus.targetMinutes ?? 0) min").foregroundStyle(ReferenceStyle.muted)
                Button { store.presentFocusTimer = true } label: {
                    Label(focus.runningSince == nil ? "Resume your session" : "Return to session", systemImage: "timer").frame(maxWidth: .infinity)
                }.buttonStyle(ReferencePrimaryButton())
            }
        } else if let block = next, let event = store.event(block.eventID) {
            VStack(alignment: .leading, spacing: 0) {
                Text(store.className(event.classID)).font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.readableAccent(heroColor)).padding(.bottom, 10)
                Text(store.topicName(block) ?? event.title)
                    .font(.system(.largeTitle, design: .default, weight: .bold)).tracking(-1.2)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
                Text((store.topicName(block) == nil ? event.kind.rawValue : event.title) + ", " + event.date.formatted(.dateTime.weekday(.wide)) + " at " + ReferenceStyle.time(event.date))
                    .font(.subheadline).foregroundStyle(.white.opacity(0.57))
                sessionTiming(block).padding(.top, 28).padding(.bottom, 18)
                Button {
                    if store.data.focus == nil { store.startTimer(block) }
                    store.presentFocusTimer = store.data.focus != nil
                } label: {
                    Label(store.data.focus == nil ? "Start \(store.sessionRemaining(block)) min session" : "Return to session", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(ReferencePrimaryButton())
                Button("Record time instead") { logging = block }.font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, minHeight: 48).disabled(store.data.focus != nil)
                Button { route = .generalStudy } label: { Label("Study a class instead", systemImage: "book.closed").frame(maxWidth: .infinity, minHeight: 44) }
                    .foregroundStyle(ReferenceStyle.orange).disabled(store.data.focus != nil)
            }
        } else {
            VStack(alignment: .leading, spacing: 18) {
                Text("Today").font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                Text("A little room\nto breathe.").font(.largeTitle.bold()).tracking(-1.2)
                Text("No study sessions scheduled. Start general practice, or open Tasks for assignments and to-dos.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(recorded) of \(recorded + remaining) min").fontWeight(.semibold) + Text(" recorded today").foregroundColor(ReferenceStyle.muted)
                Spacer()
                Text("\(remaining) planned").foregroundStyle(ReferenceStyle.muted)
            }.font(.caption)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.12))
                    Rectangle().fill(.white.opacity(0.85)).frame(width: geometry.size.width * CGFloat(recorded) / CGFloat(max(1, recorded + remaining)))
                }
            }.frame(height: 2)
        }
    }
    private var later: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Later today").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted)
            if blocks.count < 2 { Text("Nothing else planned.").font(.caption).foregroundStyle(ReferenceStyle.muted) }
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
                    }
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
    let open: (ReferenceRoute) -> Void
    let edit: (Deadline) -> Void
    @State private var editingTask: ChecklistTask?
    private var assignments: [Deadline] { store.data.events.filter { $0.kind == .assignment && !$0.assignmentDone }.sorted { $0.date < $1.date } }
    private var tasks: [ChecklistTask] { (store.data.checklistTasks ?? []).filter { !$0.done } }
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
                if assignments.contains(where: { $0.date < Date() }) {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Overdue")
                        ForEach(assignments.filter { $0.date < Date() }) { assignment($0, overdue: true) }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            sectionHeading("Checklist")
                            Text("\(tasks.count) to do").font(.caption).foregroundStyle(ReferenceStyle.muted)
                        }
                        Spacer(minLength: 12)
                        Button { open(.completed) } label: {
                            Text("Completed · \(completed)").font(.caption.weight(.semibold))
                        }.buttonStyle(ReferenceSecondaryButtonStyle())
                    }.padding(.bottom, 2)
                    if tasks.isEmpty {
                        Text("You’re all caught up. Add a task whenever you need one.")
                            .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                            .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 14))
                    }
                    LazyVStack(spacing: 12) {
                        ForEach(tasks) { task in
                            StudyTaskCard(title: task.title, calendar: store.className(task.classID), color: task.classID == nil ? ReferenceStyle.muted : store.color(task.classID), toggle: {
                                if let index = store.data.checklistTasks?.firstIndex(where: { $0.id == task.id }) {
                                    store.data.checklistTasks?[index].done = true; store.save()
                                }
                            }, edit: { editingTask = task })
                            .referenceSwipeDelete(task.title, message: "Removes this checklist task.", surface: ReferenceStyle.raised) {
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
                if assignments.contains(where: { $0.date >= Date() }) {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Assignments")
                        ForEach(assignments.filter { $0.date >= Date() }) { assignment($0, overdue: false) }
                    }
                }

            }.padding(.horizontal, 20).padding(.bottom, 28)
        }
    }
    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.92))
    }

    private func assignment(_ event: Deadline, overdue: Bool) -> some View {
        StudyTaskCard(title: event.title, calendar: store.className(event.classID), color: store.color(event.classID),
            detail: (overdue ? "Overdue · " : "Due ") + event.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()),
            overdue: overdue, toggle: { store.toggleAssignment(event.id) }, edit: { edit(event) })
        .referenceSwipeDelete(event.title, message: "Removes this assignment and its study records. Deleted Canvas items stay hidden from automatic imports.", enabled: store.data.focus == nil, surface: ReferenceStyle.raised) { store.deleteEvent(event.id); store.replan() }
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
                            Text(store.topicName(block) ?? store.event(block.eventID)?.title ?? "Study").font(.headline)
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
                            .referenceSwipeDelete("study record", message: "Removes this logged time and updates the remaining study plan.", enabled: store.data.focus == nil, surface: ReferenceStyle.raised) { store.undoRecord(record.id) }
                        }
                }
            }.scrollContentBackground(.hidden).background(ReferenceStyle.sheet).navigationTitle("Sessions & history").navigationBarTitleDisplayMode(.inline)
                .referenceReadHeader("Sessions & history") { dismiss() }
                .sheet(item: $logging) { LogMinutesView(store: store, block: $0) }
        }
    }
}

private struct ReferenceDrawerActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(ReferenceStyle.raised.opacity(configuration.isPressed ? 1 : 0.65), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(ReferenceStyle.line))
            .opacity(isEnabled ? 1 : 0.45)
    }
}


struct StudyTasksHome: View {
    @ObservedObject var store: StudyStore
    @State private var route: ReferenceRoute?
    @State private var editing: Deadline?
    @State private var pendingTimer = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Tasks").font(.largeTitle.bold()).tracking(-1)
                    Text("A clear place for everything to do.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                }
                Spacer(minLength: 44)
            }.padding(.horizontal, 20).padding(.top, 12)
            HStack(spacing: 10) {
                Button { route = .checklist } label: { Label("Add task", systemImage: "plus").frame(maxWidth: .infinity) }.buttonStyle(ReferencePrimaryButton())
                Button { route = .add } label: { Label("Deadline", systemImage: "calendar.badge.plus").frame(maxWidth: .infinity) }.buttonStyle(ReferenceSecondaryButtonStyle())
            }.padding(.horizontal, 20)
            StudyTaskList(store: store, summary: "Your to-dos", open: { route = $0 }, edit: { editing = $0 })
        }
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
