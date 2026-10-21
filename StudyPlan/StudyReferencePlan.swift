import SwiftUI

/// Plan is an overview of the jobs that shape the schedule. Each row says where things stand
/// and opens the one place to change it.
struct ReferencePlanView: View {
    @ObservedObject var store: StudyStore
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @State private var utility: PlanUtility?
    @State private var pendingTimer = false
    @State private var confirmingReplan = false
    @State private var replanned = false
    @State private var oneDate = false
    @State private var settingsOpen = false
    @State private var editingClass: SchoolClass?
    @State private var newClass = false
    @State private var startingClass: SchoolClass?
    @State private var classDeadline: SchoolClass?
    @State private var deletingClass: SchoolClass?
    fileprivate enum PlanUtility: String, Identifiable { case review, insights, readiness, sessions, recovery, busy; var id: String { rawValue } }
    init(store: StudyStore, embedded: Bool = false) {
        self.store = store; self.embedded = embedded
    }
    var body: some View {
        // Embedded, the workspace tab supplies the navigation stack, title, Ask, and Settings.
        if embedded { overview } else {
            NavigationStack {
                overview.navigationTitle("Plan").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() }.buttonStyle(.automatic) }
                        ToolbarItem(placement: .topBarTrailing) { Button { settingsOpen = true } label: { Label("Settings", systemImage: "gearshape") }.buttonStyle(.automatic) }
                    }
                    .sheet(isPresented: $settingsOpen) { ReferenceSettingsView(store: store) }
            }
        }
    }
    private var surface: Color { embedded ? ReferenceStyle.canvas : ReferenceStyle.sheet }
    private var overview: some View {
        let issues = PlanIssues(store: store)
        return List {
            if !issues.isEmpty {
                Section {
                    NavigationLink { PlanReviewView(store: store, surface: surface) } label: {
                        ReferenceSummaryRow(title: issues.headline, detail: issues.detail, icon: "exclamationmark.circle", iconColor: ReferenceStyle.orangeText)
                    }
                }.referenceListRow()
            }
            Section("Availability") {
                NavigationLink { ReferenceAvailabilityView(store: store, surface: surface) } label: {
                    ReferenceSummaryRow(title: "Weekly schedule", detail: weeklySummary, icon: "calendar.day.timeline.left")
                }
                sheetRow("Change one date", detail: "Different hours for a single day", icon: "calendar.badge.clock") { oneDate = true }
                sheetRow("Study readiness", detail: readinessSummary, icon: "checkmark.circle") { utility = .readiness }
            }.referenceListRow()
            Section {
                Button { if store.data.focus != nil { confirmingReplan = true } else { store.replan(); replanned = true } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Replan from now").font(.body).foregroundStyle(ReferenceStyle.orangeText)
                        Text(replanned ? "Plan updated" : "Move unfinished study into free time")
                            .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
                sheetRow("Study less today", detail: "Set a smaller budget for today", icon: "minus.circle") { utility = .busy }
                sheetRow("Preview a fresh plan", detail: store.data.focus == nil ? "See a rebuilt schedule before applying it" : "Finish your session first", icon: "sparkles.rectangle.stack") { utility = .recovery }
                    .disabled(store.data.focus != nil)
            } header: { Text("Adjust") } footer: { Text("Recorded time always stays saved.") }
                .referenceListRow()
            Section {
                ForEach(store.data.classes) { item in calendarRow(item) }
                if store.data.classes.isEmpty {
                    Text("Add a class, club, sport, or personal calendar to get started.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                }
                Button { newClass = true } label: {
                    Label("Add calendar", systemImage: "plus").font(.body).foregroundStyle(ReferenceStyle.orangeText).frame(minHeight: 44)
                }.buttonStyle(.plain)
            } header: { Text("Calendars") }
                .referenceListRow()
            Section("Progress") {
                sheetRow("Sessions & recorded time", detail: weekRecordedSummary, icon: "clock.arrow.circlepath") { utility = .sessions }
                sheetRow("Weekly review", detail: "Planned against recorded, by week", icon: "chart.bar") { utility = .review }
                sheetRow("Study-time insights", detail: "Suggested budgets from your history", icon: "chart.line.uptrend.xyaxis") { utility = .insights }
            }.referenceListRow()
        }
        .referenceGroupedList(surface: surface)
        .foregroundStyle(.white.opacity(0.94))
        .sheet(item: $utility, onDismiss: openPendingTimer) { utilityView($0) }
        .sheet(isPresented: $oneDate) { ReferenceOneDateSheet(store: store) }
        .sheet(item: $editingClass) { item in NavigationStack { ClassEditor(store: store, schoolClass: item) } }
        .sheet(isPresented: $newClass) { ReferenceNewCalendar(store: store) }
        .sheet(item: $classDeadline) { EventEditor(store: store, initialDate: Date(), preferredClass: $0.id) }
        .sheet(item: $startingClass, onDismiss: openPendingTimer) { item in
            GeneralStudyEditor(store: store, preferredClass: item.id) { pendingTimer = true; startingClass = nil }
        }
        .confirmationDialog("Save the running session and replan?", isPresented: $confirmingReplan, titleVisibility: .visible) {
            Button("Save timer & replan") { store.finishTimer(); store.replan(); replanned = true }
            Button("Cancel", role: .cancel) { }
        }
        .confirmationDialog("Delete \(deletingClass?.name ?? "calendar")?", isPresented: Binding(get: { deletingClass != nil }, set: { if !$0 { deletingClass = nil } }), titleVisibility: .visible, presenting: deletingClass) { item in
            Button("Delete", role: .destructive) { store.deleteCalendar(item.id) }
            Button("Cancel", role: .cancel) { }
        } message: { _ in
            Text("Removes this calendar, its events, and related study records. Checklist tasks become personal. Deleted Canvas items stay hidden from automatic imports.")
        }
        .onChange(of: store.data.weeklyMinutes) { _, _ in replanned = false }
    }
    private func openPendingTimer() { if pendingTimer { pendingTimer = false; store.presentFocusTimer = store.data.focus != nil } }
    /// A row that opens a sheet, drawn like a navigation row.
    private func sheetRow(_ title: String, detail: String? = nil, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) { ReferenceSummaryRow(title: title, detail: detail, icon: icon); ReferenceDisclosure() }
        }.buttonStyle(.plain)
    }
    private func calendarRow(_ item: SchoolClass) -> some View {
        let upcoming = store.data.events.filter { $0.classID == item.id && $0.date >= Date() && !($0.kind == .assignment && $0.assignmentDone) }.count
        return HStack(spacing: 12) {
            Button { editingClass = item } label: {
                HStack(spacing: 14) {
                    Circle().fill(item.color.color).frame(width: 12, height: 12).frame(width: 24)
                    Text(item.name).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if upcoming > 0 { Text("\(upcoming) upcoming").font(.subheadline).monospacedDigit().foregroundStyle(ReferenceStyle.muted) }
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Edit name and color")
            Menu {
                Button("Study this class", systemImage: "timer") { startingClass = item }.disabled(store.data.focus != nil)
                Button("Add a deadline", systemImage: "calendar.badge.plus") { classDeadline = item }
                Button("Edit name & color", systemImage: "pencil") { editingClass = item }
                Divider()
                Button("Delete calendar", systemImage: "trash", role: .destructive) { deletingClass = item }.disabled(store.data.focus != nil)
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(ReferenceStyle.secondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("Options for " + item.name).padding(.trailing, -8)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if store.data.focus == nil {
                Button { deletingClass = item } label: { Label("Delete", systemImage: "trash") }.tint(.red)
            }
        }
    }
    private var weeklySummary: String {
        let index = Calendar.current.component(.weekday, from: Date()) - 1
        let minutes = store.data.weeklyMinutes[index]
        let windows = (store.data.weeklyWindows ?? AppData.defaultWindows)[index].filter { ($0.level ?? .focus) != .unavailable }.count
        let budget = minutes == -1 ? "flexible" : minutesLabel(minutes)
        return Calendar.current.weekdaySymbols[index] + "s: " + budget + ", \(windows) " + (windows == 1 ? "window" : "windows")
    }
    private var readinessSummary: String {
        let waiting = store.data.events.filter { $0.kind.needsStudy && $0.date > Date() && $0.availableToStudy(in: store.data.events) == nil }.count
        if waiting > 0 { return "\(waiting) waiting for material" }
        return "When each test’s material is ready"
    }
    private var weekRecordedSummary: String {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? dayStart(Date())
        let minutes = store.data.records.filter { $0.date >= start }.reduce(0) { $0 + $1.minutes }
        return minutes > 0 ? "\(minutesLabel(minutes)) this week" : "Nothing recorded this week"
    }
    @ViewBuilder private func utilityView(_ value: PlanUtility) -> some View {
        switch value {
        case .sessions: ReferenceSessionsView(store: store) { pendingTimer = true; utility = nil }
        case .recovery: VoicePlanReview(store: store)
        case .busy: BusyTodayView(store: store)
        case .review: WeeklyReviewView(store: store)
        case .insights: StudyInsightsView(store: store)
        case .readiness: StudyReadinessView(store: store)
        }
    }
}

/// What the planner could not do, read from its structured result rather than its sentences.
/// Waiting and not-fitting use the planner's own readiness rule, so each goal lands in one group.
struct PlanIssues {
    struct Goal: Identifiable { let event: Deadline; let minutes: Int; var id: UUID { event.id } }
    var unfit: [Goal] = []
    var waiting: [Goal] = []
    var reserveMinutes = 0
    /// Planner notes this summary does not account for, shown verbatim so nothing is hidden.
    var otherNotes: [String] = []
    init(store: StudyStore) {
        let plan = store.plan()
        let goals = plan.unscheduledMinutes.compactMap { id, minutes in
            minutes > 0 ? store.event(id).map { Goal(event: $0, minutes: minutes) } : nil
        }.sorted { $0.event.date < $1.event.date }
        waiting = goals.filter { $0.event.availableToStudy(in: store.data.events) == nil }
        unfit = goals.filter { $0.event.availableToStudy(in: store.data.events) != nil }
        reserveMinutes = plan.reserveMinutes
        let accounted = goals.count + (reserveMinutes > 0 ? 1 : 0)
        if plan.warnings.count != accounted { otherNotes = plan.warnings }
    }
    var isEmpty: Bool { unfit.isEmpty && waiting.isEmpty && reserveMinutes == 0 && otherNotes.isEmpty }
    private func goals(_ count: Int) -> String { count == 1 ? "1 goal" : "\(count) goals" }
    var headline: String {
        if !unfit.isEmpty { return goals(unfit.count) + (unfit.count == 1 ? " doesn’t fully fit" : " don’t fully fit") }
        if !waiting.isEmpty { return goals(waiting.count) + " waiting for material" }
        if reserveMinutes > 0 { return "Using \(minutesLabel(reserveMinutes)) of Reserve time" }
        return "Review plan notes"
    }
    var detail: String {
        var parts: [String] = []
        if !unfit.isEmpty && !waiting.isEmpty { parts.append("\(waiting.count) waiting for material") }
        if (!unfit.isEmpty || !waiting.isEmpty) && reserveMinutes > 0 { parts.append("uses Reserve time") }
        let text = parts.joined(separator: ", ")
        return text.isEmpty ? "See what needs attention" : text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// The full account of what didn't fit, grouped by cause, with the ways to fix each.
struct PlanReviewView: View {
    @ObservedObject var store: StudyStore
    var surface: Color = ReferenceStyle.canvas
    @State private var editing: Deadline?
    @State private var oneDate = false
    @State private var busy = false
    @State private var preview = false
    @State private var confirmingReplan = false
    var body: some View {
        let issues = PlanIssues(store: store)
        List {
            if issues.isEmpty {
                Section { Label("Everything fits in your available time.", systemImage: "checkmark.circle").font(.body) }.referenceListRow()
            }
            if !issues.unfit.isEmpty {
                Section {
                    ForEach(issues.unfit) { goal in goalRow(goal, note: "\(minutesLabel(goal.minutes)) can’t fit before it") }
                } header: { Text("Doesn’t fit before the deadline") } footer: {
                    Text("These minutes stay in your goal. Add free time, reduce the goal, or adjust the deadline. Planning covers up to one year.")
                }.referenceListRow()
            }
            if !issues.waiting.isEmpty {
                Section {
                    ForEach(issues.waiting) { goal in goalRow(goal, note: "\(minutesLabel(goal.minutes)) waiting to start") }
                } header: { Text("Waiting for material") } footer: {
                    Text("Open a goal and choose when the material is ready under Start studying.")
                }.referenceListRow()
            }
            if issues.reserveMinutes > 0 {
                Section {
                    Text("Scheduled \(minutesLabel(issues.reserveMinutes)) in Reserve windows because preferred time wasn’t enough.").font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                } header: { Text("Reserve time") }.referenceListRow()
            }
            if !issues.otherNotes.isEmpty {
                Section("Planner notes") {
                    ForEach(Array(issues.otherNotes.enumerated()), id: \.offset) { _, note in
                        Text(note).font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                }.referenceListRow()
            }
            Section("Make room") {
                NavigationLink { ReferenceAvailabilityView(store: store, surface: surface) } label: {
                    ReferenceSummaryRow(title: "Edit weekly schedule", icon: "calendar.day.timeline.left")
                }
                action("Change one date", icon: "calendar.badge.clock") { oneDate = true }
                action("Replan from now", icon: "arrow.triangle.2.circlepath") {
                    if store.data.focus != nil { confirmingReplan = true } else { store.replan() }
                }
                action("Preview a fresh plan", icon: "sparkles.rectangle.stack") { preview = true }.disabled(store.data.focus != nil)
                action("Study less today", icon: "minus.circle") { busy = true }
            }.referenceListRow()
        }
        .referenceGroupedList(surface: surface)
        .foregroundStyle(.white.opacity(0.94))
        .navigationTitle("Plan review").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
        .sheet(isPresented: $oneDate) { ReferenceOneDateSheet(store: store) }
        .sheet(isPresented: $busy) { BusyTodayView(store: store) }
        .sheet(isPresented: $preview) { VoicePlanReview(store: store) }
        .confirmationDialog("Save the running session and replan?", isPresented: $confirmingReplan, titleVisibility: .visible) {
            Button("Save timer & replan") { store.finishTimer(); store.replan() }
            Button("Cancel", role: .cancel) { }
        }
    }
    private func goalRow(_ goal: PlanIssues.Goal, note: String) -> some View {
        Button { editing = goal.event } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Circle().fill(store.color(goal.event.classID)).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.event.title).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(store.className(goal.event.classID) + " · " + goal.event.kind.rawValue + " · " + goal.event.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.subheadline).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
                    Text(note).font(.subheadline.weight(.medium)).foregroundStyle(ReferenceStyle.orangeText).monospacedDigit()
                }
                Spacer(minLength: 8)
                ReferenceDisclosure()
            }.padding(.vertical, 4).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Edit goal, deadline, or readiness")
    }
    private func action(_ title: String, icon: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { HStack(spacing: 8) { ReferenceSummaryRow(title: title, icon: icon); ReferenceDisclosure() } }.buttonStyle(.plain)
    }
}

/// The usual week: pick a day, set its budget, and shape its study windows.
struct ReferenceAvailabilityView: View {
    @ObservedObject var store: StudyStore
    var surface: Color = ReferenceStyle.canvas
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var wheelHeight: CGFloat = 150
    @State private var weekday = Calendar.current.component(.weekday, from: Date()) - 1
    @State private var budget = 60
    @State private var showingWheels = false
    @State private var typingBudget = false
    @State private var editWindow: StudyWindow?
    @State private var newWindow = false
    @State private var oneDate = false
    @State private var deletingWindow: StudyWindow?
    private var windows: [StudyWindow] { (store.data.weeklyWindows ?? AppData.defaultWindows)[weekday] }
    private var dayName: String { Calendar.current.weekdaySymbols[weekday] }
    private var orderedDays: [Int] { (0..<7).map { ($0 + Calendar.current.firstWeekday - 1) % 7 } }
    var body: some View {
        List {
            Section {
                dayPicker
            }.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            Section {
                Toggle(isOn: Binding(get: { budget == -1 }, set: { budget = $0 ? -1 : 60 })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Flexible").font(.body)
                        Text("Up to 24 hours, within your windows").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                    }
                }.frame(minHeight: 44)
                if budget != -1 {
                    Button { showingWheels.toggle() } label: {
                        HStack {
                            Text("Daily budget").font(.body)
                            Spacer(minLength: 8)
                            Text(minutesLabel(budget)).font(.body).monospacedDigit().foregroundStyle(showingWheels ? ReferenceStyle.orangeText : ReferenceStyle.secondary)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint(showingWheels ? "Hides the time wheels" : "Shows hour and minute wheels")
                    if showingWheels {
                        ReferenceBudgetWheels(minutes: $budget).frame(maxWidth: .infinity).frame(height: min(wheelHeight, 216))
                    }
                    Button("Type exact minutes") { typingBudget = true }.foregroundStyle(ReferenceStyle.orangeText).frame(minHeight: 44)
                }
            } header: { Text("\(dayName) budget") }
                .referenceListRow()
            Section {
                ForEach(windows.sorted { $0.startMinute < $1.startMinute }) { window in
                    Button { editWindow = window } label: { HStack(spacing: 8) { ReferenceWindowRow(window: window); ReferenceDisclosure() } }
                        .buttonStyle(.plain).accessibilityHint("Edit window")
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if store.data.focus == nil {
                                Button { deletingWindow = window } label: { Label("Delete", systemImage: "trash") }.tint(.red)
                            }
                        }
                }
                if windows.isEmpty {
                    Text("No study time on \(dayName)s yet.").font(.body).foregroundStyle(ReferenceStyle.muted)
                }
                Button { newWindow = true } label: {
                    Label("Add window", systemImage: "plus").font(.body).foregroundStyle(ReferenceStyle.orangeText).frame(minHeight: 44)
                }.buttonStyle(.plain)
            } header: { Text("Study windows") } footer: {
                Text("Focus is preferred. Light allows short sessions. Reserve is used only when goals can’t fit. Unavailable and timed events always block study.")
            }.referenceListRow()
            Section {
                Button { oneDate = true } label: { HStack(spacing: 8) { ReferenceSummaryRow(title: "Change one date", detail: "Keep this schedule, adjust a single day", icon: "calendar.badge.clock"); ReferenceDisclosure() } }
                    .buttonStyle(.plain)
            } footer: { Text("Changes apply automatically.") }
                .referenceListRow()
        }
        .referenceGroupedList(surface: surface)
        .foregroundStyle(.white.opacity(0.94))
        .navigationTitle("Weekly schedule").navigationBarTitleDisplayMode(.inline)
        .onAppear { budget = store.data.weeklyMinutes[weekday] }
        .onChange(of: weekday) { _, index in budget = store.data.weeklyMinutes[index] }
        .onChange(of: budget) { _, value in
            guard store.data.weeklyMinutes[weekday] != value else { return }
            store.setWeekly(weekday, minutes: value); store.replan()
        }
        .sheet(item: $editWindow) { window in
            ReferenceWindowEditor(window: window, isNew: false, save: { updated in
                var list = windows
                if let index = list.firstIndex(where: { $0.id == updated.id }) { list[index] = updated }
                saveWindows(list)
            }, delete: { saveWindows(windows.filter { $0.id != window.id }) })
        }
        .sheet(isPresented: $newWindow) { ReferenceWindowEditor(window: StudyWindow(), isNew: true, save: { saveWindows(windows + [$0]) }, delete: {}) }
        .sheet(isPresented: $oneDate) { ReferenceOneDateSheet(store: store) }
        .sheet(isPresented: $typingBudget) {
            NavigationStack {
                ReferenceEditorScreen(title: "\(dayName) budget", actionTitle: "Done", dismissTitle: "Close", action: { typingBudget = false }) { AvailabilityControl(title: "Study budget", value: $budget) }
            }.presentationDetents([.medium, .large])
        }
        .confirmationDialog("Delete study window?", isPresented: Binding(get: { deletingWindow != nil }, set: { if !$0 { deletingWindow = nil } }), titleVisibility: .visible, presenting: deletingWindow) { window in
            Button("Delete", role: .destructive) { saveWindows(windows.filter { $0.id != window.id }) }
            Button("Cancel", role: .cancel) { }
        } message: { _ in Text("Removes this availability window and updates the remaining study plan.") }
    }
    /// A standard segmented control for the week; at accessibility sizes, a menu with full day names.
    @ViewBuilder private var dayPicker: some View {
        if typeSize.isAccessibilitySize {
            Picker("Day", selection: $weekday) {
                ForEach(orderedDays, id: \.self) { Text(Calendar.current.weekdaySymbols[$0]).tag($0) }
            }.pickerStyle(.menu).labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Picker("Day", selection: $weekday) {
                ForEach(orderedDays, id: \.self) { Text(Calendar.current.shortStandaloneWeekdaySymbols[$0]).tag($0) }
            }.pickerStyle(.segmented)
        }
    }
    private func saveWindows(_ value: [StudyWindow]) { store.setWeeklyWindows(weekday, windows: value); store.replan() }
}

/// Pick a date, then edit just that day's budget and windows.
struct ReferenceOneDateSheet: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    var body: some View {
        NavigationStack {
            ReferenceForm {
                Text("Choose a day to give it different hours. Your weekly schedule stays the same.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                NavigationLink("Edit \(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))") { DateScheduleEditor(store: store, date: date) }
            }
            .navigationTitle("Change one date").navigationBarTitleDisplayMode(.inline).referenceReadHeader("Change one date") { dismiss() }
        }
    }
}

/// Settings: profile, connections, and help, as one grouped list.
struct ReferenceSettingsView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("profileName") private var profileName = ""
    @State private var utility: SettingsUtility?
    private enum SettingsUtility: String, Identifiable { case notifications, ai, canvas, accounts, privacy, walkthrough; var id: String { rawValue } }
    var body: some View {
        NavigationStack {
            List {
                Section("Profile") {
                    TextField("Your name", text: $profileName).textContentType(.givenName).font(.body).frame(minHeight: 44)
                }.referenceListRow()
                Section("Connections") {
                    row("Notifications", icon: "bell", .notifications)
                    row("AI connection", icon: "sparkles", .ai)
                    row("Canvas calendar", icon: "calendar", .canvas)
                    row("Accounts & connections", icon: "person.crop.circle", .accounts)
                }.referenceListRow()
                Section {
                    row("App walkthrough", icon: "play.rectangle", .walkthrough)
                    row("Privacy policy", icon: "hand.raised", .privacy)
                    Link(destination: URL(string: "mailto:karthikkammari5@gmail.com?subject=StudyPlan%20Support")!) {
                        HStack(spacing: 8) {
                            ReferenceSummaryRow(title: "Contact support", detail: "karthikkammari5@gmail.com", icon: "envelope")
                            Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(ReferenceStyle.muted).accessibilityHidden(true)
                        }
                    }
                } header: { Text("Help") } footer: {
                    Text("Saved on this iPhone and privately synced to your account. Widgets and Live Activities show your study progress.")
                }.referenceListRow()
            }
            .referenceGroupedList(surface: ReferenceStyle.sheet)
            .foregroundStyle(.white.opacity(0.94))
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.fontWeight(.semibold).buttonStyle(.automatic) } }
            .sheet(item: $utility) { utilityView($0) }
        }.preferredColorScheme(.dark)
    }
    private func row(_ title: String, icon: String, _ value: SettingsUtility) -> some View {
        Button { utility = value } label: { HStack(spacing: 8) { ReferenceSummaryRow(title: title, icon: icon); ReferenceDisclosure() } }.buttonStyle(.plain)
    }
    @ViewBuilder private func utilityView(_ value: SettingsUtility) -> some View {
        switch value {
        case .walkthrough: StudyWalkthroughView { utility = nil }
        case .notifications: ReferenceNotificationSettings(store: store)
        case .accounts: NavigationStack { StudyAccountView().referenceReadHeader("Accounts") { utility = nil } }
        case .ai: NavigationStack { AIConnectionView() }
        case .canvas: NavigationStack { CanvasConnectionView(store: store) }
        case .privacy: NavigationStack { PrivacyInfoView().referenceReadHeader("Privacy policy") { utility = nil } }
        }
    }
}

struct ReferenceBudgetWheels: View {
    @Binding var minutes: Int
    var body: some View {
        HStack(spacing: 0) {
            Picker("Hours", selection: Binding(get: { max(0, minutes) / 60 }, set: { minutes = min(1440, $0 * 60 + max(0, minutes) % 60) })) {
                ForEach(0...24, id: \.self) { Text("\($0) h").font(.subheadline).tag($0) }
            }
            Picker("Minutes", selection: Binding(get: { max(0, minutes) % 60 }, set: { minutes = min(1440, max(0, minutes) / 60 * 60 + $0) })) {
                ForEach(0..<(minutes >= 1440 ? 1 : 60), id: \.self) { Text(String(format: "%02d", $0) + " min").font(.subheadline).tag($0) }
            }
        }.pickerStyle(.wheel).clipped().accessibilityElement(children: .contain)
    }
}

struct ReferenceWindowEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var window: StudyWindow
    var isNew: Bool
    var save: (StudyWindow) -> Void
    var delete: () -> Void
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: isNew ? "Add window" : "Study window", actionTitle: "Save window", canSave: window.endMinute > window.startMinute && window.startMinute >= 0 && window.endMinute <= 1440, action: { save(window); dismiss() }) {
                Text("Give your time a purpose.").font(.title.weight(.semibold))
                StudyWindowRow(window: $window)
                if !isNew { Button("Delete window", role: .destructive) { delete(); dismiss() }.foregroundStyle(.red).frame(minHeight: 44) }
            }
        }
    }
}

struct ReferenceNewCalendar: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = ClassColor.blue
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "New calendar", actionTitle: "Create calendar", canSave: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, action: { store.addClass(name: name, color: color); dismiss() }) {
                TextField("Calendar name", text: $name, axis: .vertical).font(.title.weight(.semibold)).lineLimit(2...5)
                Text("A class, club, sport, or something just for you.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                ReferenceFormSection("Calendar color") { ClassColorChooser(selection: $color) }
            }
        }
    }
}

struct StudyReadinessView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Deadline?
    private var assessments: [Deadline] {
        store.data.events.filter { $0.kind.needsStudy && $0.date > Date() }.sorted { $0.date < $1.date }
    }
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Study readiness", actionTitle: "Done", dismissTitle: "Close", action: { dismiss() }) {
                Text("Tell your plan when you’ll have learned the material. Tap an assessment to change its start, goal, or topics.")
                    .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                if assessments.isEmpty { Text("No upcoming tests or quizzes.").foregroundStyle(ReferenceStyle.muted) }
                ForEach(assessments) { event in
                    Button { editing = event } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Circle().fill(store.color(event.classID)).frame(width: 9, height: 9)
                                Text(event.title).font(.body.weight(.medium)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                Image(systemName: "pencil").font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                            Text(store.className(event.classID) + " · " + event.date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                            Label(status(event), systemImage: event.availableToStudy(in: store.data.events) == nil ? "pause.circle" : "checkmark.circle")
                                .font(.subheadline).foregroundStyle(ReferenceStyle.orange)
                        }.studyListCard().contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.sheet(item: $editing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
        }
    }
    private func status(_ event: Deadline) -> String {
        guard let ready = event.availableToStudy(in: store.data.events) else { return "Waiting for material · tap to set start" }
        if ready <= Date() { return "Ready to study" }
        return "Starts " + ready.formatted(date: .abbreviated, time: .shortened)
    }
}
