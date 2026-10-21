import SwiftUI
import Combine

private enum ReferenceRoute: Identifiable {
    case week, plan, add, checklist, completed, recovery, busy, review, insights, screenshot, sessions, generalStudy
    var id: String { String(describing: self) }
}

extension StudyStore {
    /// The class whose session leads Today; its color tints the Today page.
    var todayLeadColor: Color? {
        if let classID = focusClassID { return color(classID) }
        let now = Date()
        return plan().blocks.filter { sameDay($0.date, now) }.min { $0.date < $1.date }
            .flatMap { event($0.eventID) }.map { color($0.classID) }
    }
}

struct FocusTodayView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var route: ReferenceRoute?
    @State private var pendingTimer = false
    @State private var logging: StudyBlock?
    private var blocks: [StudyBlock] { store.plan().blocks.filter { sameDay($0.date, Date()) }.sorted { $0.date < $1.date } }
    private var next: StudyBlock? { blocks.first { $0.id == store.data.focus?.blockID } ?? blocks.first }
    private var recorded: Int { store.records(on: Date()).reduce(0) { $0 + $1.minutes } }
    private var remaining: Int { blocks.reduce(0) { $0 + $1.minutes } }
    private var heroColor: Color { store.todayLeadColor ?? ReferenceStyle.orange }
    var body: some View {
        // The workspace page draws the class-colored field behind this content.
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                hero
                summary
            }.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white.opacity(0.94))
        .onReceive(NotificationCenter.default.publisher(for: .studyPlanOpenFromNotification).receive(on: RunLoop.main)) { _ in
            pendingTimer = false; route = nil; logging = nil
        }
        .sheet(item: $route, onDismiss: openPendingTimer) { destination($0).presentationDragIndicator(.visible).presentationCornerRadius(26).presentationBackground(ReferenceStyle.sheet) }
        .sheet(item: $logging) { LogMinutesView(store: store, block: $0) }
    }

    /// Today leads with one thing: what to study, when, and the one button that starts it.
    @ViewBuilder private var hero: some View {
        if let focus = store.data.focus, focus.eventID == nil {
            VStack(alignment: .leading, spacing: 0) {
                title(store.focusTitle)
                contextLine(store.className(focus.classID), "Class study, \(focus.targetMinutes ?? 0) min goal").padding(.top, 8)
                Text(focus.runningSince == nil ? "Paused" : "In progress").font(.body.weight(.medium))
                    .foregroundStyle(ReferenceStyle.secondary).padding(.top, 16)
                primary("Return to session", systemImage: "timer") { store.presentFocusTimer = true }.padding(.top, 20)
            }
        } else if let block = next, let event = store.event(block.eventID) {
            VStack(alignment: .leading, spacing: 0) {
                title(store.topicName(block) ?? event.title)
                contextLine(store.className(event.classID), (store.topicName(block) == nil ? event.kind.rawValue : event.title) + ", " + dueText(event.date))
                    .padding(.top, 8)
                sessionTiming(block).padding(.top, 16)
                HStack(spacing: 10) {
                    primary(store.data.focus == nil ? "Start \(store.sessionRemaining(block)) min session" : "Return to session",
                            systemImage: store.data.focus == nil ? "play.fill" : "timer") {
                        if store.data.focus == nil { store.startTimer(block) }
                        store.presentFocusTimer = store.data.focus != nil
                    }
                    // Alternatives only make sense before a session starts, so they wait in a menu.
                    if store.data.focus == nil {
                        Menu {
                            Button("Record time instead", systemImage: "square.and.pencil") { logging = block }
                            Button("Study a class instead", systemImage: "book") { route = .generalStudy }
                        } label: {
                            Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                                .frame(width: 50, height: 50).background(.white.opacity(0.12), in: Circle())
                        }.accessibilityLabel("Other ways to study")
                    }
                }.padding(.top, 20)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(recorded > 0 ? "No more sessions today" : "No sessions planned today")
                    .font(.title.bold()).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(emptyDetail).font(.body).foregroundStyle(ReferenceStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                if store.data.focus != nil {
                    primary("Return to session", systemImage: "timer") { store.presentFocusTimer = true }.padding(.top, 20)
                } else {
                    primary("Study a class", systemImage: "play.fill") { route = .generalStudy }.padding(.top, 20)
                }
            }
        }
    }
    private var emptyDetail: String {
        if !store.plan().warnings.isEmpty { return "Some study time doesn’t fit before a deadline." }
        return recorded > 0 ? "Study a class to keep going, or add a deadline to plan ahead." : "Study a class without a deadline, or add one and StudyPlan schedules sessions in your availability."
    }
    private func title(_ text: String) -> some View {
        Text(text).font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    /// The class leads the line under the title, keeping its color without a separate label above.
    private func contextLine(_ className: String, _ detail: String) -> some View {
        (Text(className).fontWeight(.semibold).foregroundColor(ReferenceStyle.readableAccent(heroColor))
         + Text(" · " + detail).foregroundColor(ReferenceStyle.secondary))
            .font(.body).fixedSize(horizontal: false, vertical: true)
    }
    /// "Thursday 10:00 AM", "today 9:00 AM", or "tomorrow 8:00 AM".
    private func dueText(_ date: Date) -> String {
        let day = sameDay(date, Date()) ? "today" : Calendar.current.isDateInTomorrow(date) ? "tomorrow" : date.formatted(.dateTime.weekday(.wide))
        return day + " " + ReferenceStyle.time(date)
    }
    private func primary(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: systemImage).frame(maxWidth: .infinity) }
            .buttonStyle(ReferencePrimaryButton())
    }
    private func sessionTiming(_ block: StudyBlock) -> some View {
        let end = store.data.focus?.blockID == block.id ? store.data.focus!.estimatedEnd(at: Date()) : block.end
        let interval = ReferenceStyle.time(block.date) + " – " + ReferenceStyle.time(end)
        return VStack(alignment: .leading, spacing: 4) {
            Text(interval).font(.body.weight(.semibold)).foregroundStyle(.white.opacity(0.94)).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            Text(startStatus(block)).font(.subheadline).foregroundStyle(ReferenceStyle.secondary).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    private func startStatus(_ block: StudyBlock) -> String {
        if let focus = store.data.focus { return focus.runningSince == nil ? "Paused" : "In progress" }
        let minutes = Int(ceil(block.date.timeIntervalSinceNow / 60))
        return StudyTimeText.starts(in: minutes)
    }
    /// The rest of the day reads as a short agenda, then one line about recorded time.
    private var summary: some View {
        let rest = blocks.filter { $0.id != next?.id }
        return VStack(alignment: .leading, spacing: 0) {
            if !rest.isEmpty {
                ReferenceSectionHeader(title: "Later today").padding(.bottom, 4)
                ForEach(rest) { block in
                    Button { route = .sessions } label: { laterRow(block) }.buttonStyle(.plain)
                    ReferenceHairline()
                }
            } else {
                ReferenceHairline()
            }
            Button { route = .sessions } label: {
                let total = Text(minutesLabel(recorded)).font(.body).monospacedDigit().foregroundStyle(ReferenceStyle.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Recorded today").font(.body)
                        // At accessibility sizes the total moves under the label instead of squeezing it.
                        if typeSize.isAccessibilitySize { total }
                        Text(recordedDetail).font(.subheadline).foregroundStyle(ReferenceStyle.muted).monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if !typeSize.isAccessibilitySize { total }
                    ReferenceDisclosure()
                }.padding(.vertical, 12).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens sessions and history")
            if blocks.isEmpty, store.data.focus == nil {
                ReferenceHairline()
                if !store.plan().warnings.isEmpty {
                    linkRow("Review plan", systemImage: "exclamationmark.circle", tint: ReferenceStyle.orangeText) { route = .plan }
                } else {
                    linkRow("Review availability", systemImage: "slider.horizontal.3") { route = .plan }
                }
                ReferenceHairline()
                linkRow("Add a deadline", systemImage: "plus") { route = .add }
            }
        }
    }
    /// Recorded time against what remains, said once in words.
    private var recordedDetail: String {
        if remaining > 0 { return "\(minutesLabel(remaining)) still planned" }
        return recorded > 0 ? "Sessions and history" : "Nothing recorded yet"
    }
    private func linkRow(_ title: String, systemImage: String, tint: Color = ReferenceStyle.secondary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage).foregroundStyle(tint).frame(width: 22)
                Text(title).font(.body)
                Spacer(minLength: 8)
                ReferenceDisclosure()
            }.padding(.vertical, 12).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func laterRow(_ block: StudyBlock) -> some View {
        let event = store.event(block.eventID)
        let time = Text(ReferenceStyle.time(block.date)).font(.body).monospacedDigit().foregroundStyle(ReferenceStyle.secondary)
        let titles = VStack(alignment: .leading, spacing: 2) {
            Text(store.topicName(block) ?? event?.title ?? "Study").font(.body).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            (Text(event.map { store.className($0.classID) } ?? "Study").foregroundColor(ReferenceStyle.readableAccent(event.map { store.color($0.classID) } ?? ReferenceStyle.orange))
             + Text(" · \(block.minutes) min").foregroundColor(ReferenceStyle.muted))
                .font(.subheadline).monospacedDigit()
        }
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { time; titles }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    time.frame(minWidth: 76, alignment: .leading)
                    titles
                    Spacer(minLength: 0)
                }
            }
        }.padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            .accessibilityElement(children: .combine).accessibilityHint("Opens sessions and history")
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
    let open: (ReferenceRoute) -> Void
    let edit: (Deadline) -> Void
    @State private var editingTask: ChecklistTask?
    private var assignments: [Deadline] { store.data.events.filter { $0.kind == .assignment && !$0.assignmentDone }.sorted { $0.date < $1.date } }
    private var tasks: [ChecklistTask] { (store.data.checklistTasks ?? []).filter { !$0.done } }
    private var completed: Int { (store.data.checklistTasks ?? []).filter { $0.done }.count + store.data.events.filter { $0.kind == .assignment && $0.assignmentDone }.count }
    var body: some View {
        let overdue = assignments.filter { $0.date < Date() }
        let upcoming = assignments.filter { $0.date >= Date() }
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                if !overdue.isEmpty {
                    section("Overdue") { rows(overdue) { assignment($0, overdue: true) } }
                }
                section("To do") {
                    if tasks.isEmpty {
                        emptyRow("No open to-dos", action: "New task") { open(.checklist) }
                    }
                    rows(tasks) { task in
                        StudyTaskCard(title: task.title, calendar: store.className(task.classID), color: task.classID == nil ? ReferenceStyle.muted : store.color(task.classID), toggle: {
                            if let index = store.data.checklistTasks?.firstIndex(where: { $0.id == task.id }) {
                                store.data.checklistTasks?[index].done = true; store.save()
                            }
                        }, edit: { editingTask = task })
                        .referenceSwipeDelete(task.title, message: "Removes this checklist task.", surface: ReferenceStyle.canvas) {
                            store.data.checklistTasks?.removeAll { $0.id == task.id }; store.save()
                        }
                    }
                }
                section("Assignments") {
                    if upcoming.isEmpty {
                        emptyRow("Nothing due", action: "New deadline") { open(.add) }
                    }
                    rows(upcoming) { assignment($0, overdue: false) }
                }
                Button { open(.completed) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle").foregroundStyle(ReferenceStyle.secondary).frame(width: 22)
                        Text("Completed").font(.body)
                        Spacer(minLength: 8)
                        if completed > 0 { Text("\(completed)").font(.body).monospacedDigit().foregroundStyle(ReferenceStyle.secondary) }
                        ReferenceDisclosure()
                    }.frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityElement(children: .combine)
                    .accessibilityHint("Shows completed tasks and lets you restore them")
            }.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 28)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // One calm entry point for capture; the menu names each kind of item.
                Menu {
                    Button("New task", systemImage: "checklist") { open(.checklist) }
                    Button("New deadline", systemImage: "calendar.badge.plus") { open(.add) }
                    Divider()
                    Button("Import screenshot", systemImage: "text.viewfinder") { open(.screenshot) }
                } label: { Label("Add", systemImage: "plus") }
                    .buttonStyle(.automatic).tint(.primary).accessibilityLabel("Add task or deadline")
            }
        }
        .sheet(item: $editingTask) { ChecklistTaskEditor(store: store, existing: $0) }
    }
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReferenceSectionHeader(title: title).padding(.bottom, 2)
            content()
        }
    }
    private func emptyRow(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        let label = Text(text).font(.body).foregroundStyle(ReferenceStyle.muted)
        let button = Button(action: perform) { Text(action).font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.orangeText).frame(minHeight: 44) }
            .buttonStyle(.plain)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) { label; Spacer(minLength: 8); button }
            VStack(alignment: .leading, spacing: 0) { label.padding(.top, 8); button }
        }
    }
    /// Quiet rows separated by hairlines that stay put while a row is swiped.
    private func rows<Item: Identifiable, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            if index > 0 { ReferenceHairline() }
            row(item)
        }
    }

    private func assignment(_ event: Deadline, overdue: Bool) -> some View {
        let full = event.date.formatted(.dateTime.weekday(.wide).month(.wide).day().hour().minute())
        return StudyTaskCard(title: event.title, calendar: store.className(event.classID), color: store.color(event.classID),
            detail: StudyDueText.short(event.date), overdue: overdue,
            accessibilityDetail: (overdue ? "Overdue, was due " : "Due ") + full,
            toggle: { store.toggleAssignment(event.id) }, edit: { edit(event) })
        .referenceSwipeDelete(event.title, message: "Removes this assignment and its study records. Deleted Canvas items stay hidden from automatic imports.", enabled: store.data.focus == nil, surface: ReferenceStyle.canvas) { store.deleteEvent(event.id); store.replan() }
    }
}

/// Short due labels for lists; editors and accessibility labels keep the full date and time.
enum StudyDueText {
    static func short(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        if date < now {
            if days == 0 { return "Overdue since " + ReferenceStyle.time(date) }
            return days == -1 ? "1 day overdue" : "\(-days) days overdue"
        }
        let time = calendar.component(.hour, from: date) == 23 && calendar.component(.minute, from: date) == 59 ? "" : " " + ReferenceStyle.time(date)
        if days == 0 { return "Due today" + time }
        if days == 1 { return "Due tomorrow" + time }
        if days < 7 { return "Due " + date.formatted(.dateTime.weekday(.wide)) }
        return "Due " + date.formatted(.dateTime.month(.abbreviated).day())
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
        // The workspace navigation bar names this page; the list starts with its actions.
        StudyTaskList(store: store, open: { route = $0 }, edit: { editing = $0 })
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
