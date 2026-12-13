import SwiftUI

struct ReferencePlanView: View {
    @ObservedObject var store: StudyStore
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage("profileName") private var profileName = ""
    @State private var section = 0
    @State private var weekday = Calendar.current.component(.weekday, from: Date()) - 1
    @State private var budget = 60
    @State private var editWindow: StudyWindow?
    @State private var newWindow = false
    @State private var editingClass: SchoolClass?
    @State private var newClass = false
    @State private var oneDate = false
    @State private var date = Date()
    @State private var utility: PlanUtility?
    @State private var settingsOpen = false
    @State private var startingClass: SchoolClass?
    @State private var pendingTimer = false
    @State private var confirmingReplan = false
    private enum PlanUtility: String, Identifiable { case notifications, ai, canvas, classroom, schoolPlatform, googleCalendar, accounts, privacy, review, insights, walkthrough, readiness, sessions, recovery, busy; var id: String { rawValue } }
    init(store: StudyStore, embedded: Bool = false, initialSection: Int = 0) {
        self.store = store; self.embedded = embedded
        _section = State(initialValue: initialSection)
    }
    private var windows: [StudyWindow] { (store.data.weeklyWindows ?? AppData.defaultWindows)[weekday] }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                HStack {
                    IgnitePageHeading(title: section == 3 ? "Settings" : "Plan", subtitle: section == 3 ? "Make Ignite yours" : "Time for what matters", symbol: section == 3 ? "gearshape" : "slider.horizontal.3")
                    Spacer()
                    if section != 3 {
                        Button { settingsOpen = true } label: { Image(systemName: "gearshape").font(.system(size: 18)).frame(width: 44, height: 44).background(ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 12)) }.accessibilityLabel("Settings")
                    }
                    if !embedded { ReferenceCloseButton { dismiss() } }
                }.padding(.leading, 20).padding(.trailing, 12).padding(.top, 18)
                if section != 3 {
                IgniteViewPicker(title: "Plan section", options: [("Availability", 0), ("Calendars", 1), ("Progress", 2)], selection: $section)
                    .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 14)
                }
                }.padding(.bottom, section == 3 ? 12 : 0)
                    .padding(.top, 0).padding(.bottom, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        switch section {
                        case 0: availability
                        case 1: calendars
                        case 2: progress
                        default: settings
                        }
                    }.padding(.horizontal, 20).padding(.bottom, 30)
                }
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ReferenceStyle.canvas)
                .referencePageSurface(ReferenceStyle.canvas)
                .preferredColorScheme(IgniteAppearance.shared.scheme)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar(.hidden, for: .navigationBar).buttonStyle(.plain)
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
                .sheet(item: $editingClass) { item in NavigationStack { ClassEditor(store: store, schoolClass: item) } }
                .sheet(isPresented: $newClass) { ReferenceNewCalendar(store: store) }
                .sheet(isPresented: $oneDate) { NavigationStack {
                    ReferenceForm { DatePicker("Date", selection: $date, displayedComponents: .date); NavigationLink("Edit this date") { DateScheduleEditor(store: store, date: date) } }
                        .navigationTitle("Change one date").navigationBarTitleDisplayMode(.inline).referenceReadHeader("Change one date") { oneDate = false }
                } }
                .sheet(item: $utility, onDismiss: { if pendingTimer { pendingTimer = false; store.presentFocusTimer = store.data.focus != nil } }) { utilityView($0) }
                .sheet(isPresented: $settingsOpen) { ReferencePlanView(store: store, initialSection: 3) }
                .sheet(item: $startingClass, onDismiss: { if pendingTimer { pendingTimer = false; store.presentFocusTimer = store.data.focus != nil } }) { item in
                    GeneralStudyEditor(store: store, preferredClass: item.id) { pendingTimer = true; startingClass = nil }
                }
                .confirmationDialog("Save the running session and replan?", isPresented: $confirmingReplan, titleVisibility: .visible) {
                    Button("Save timer & replan") { store.finishTimer(); store.replan() }
                    Button("Cancel", role: .cancel) { }
                }
        }
    }
    private var availability: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !store.plan().warnings.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Plan notes").font(.headline)
                    ForEach(store.plan().warnings, id: \.self) { warning in
                        Label { Text(warning).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle") }
                            .font(.subheadline).foregroundStyle(ReferenceStyle.orange).padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            VStack(spacing: 10) {
                Button { if store.data.focus != nil { confirmingReplan = true } else { store.replan() } } label: {
                    Label("Replan from now", systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity)
                }.buttonStyle(ReferencePrimaryButton())
                HStack(spacing: 10) {
                    Button("Study less today") { utility = .busy }.buttonStyle(ReferenceSecondaryButtonStyle())
                    Button("Preview plan") { utility = .recovery }.buttonStyle(ReferenceSecondaryButtonStyle()).disabled(store.data.focus != nil)
                }
            }
            Button { utility = .readiness } label: {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle").foregroundStyle(ReferenceStyle.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Study readiness").font(.subheadline.weight(.semibold))
                        Text("Choose when preparation can begin").font(.caption).foregroundStyle(ReferenceStyle.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(ReferenceStyle.muted)
                }.studyListCard().contentShape(Rectangle())
            }.buttonStyle(StudyQuietButtonStyle())
            HStack(spacing: 0) {
                let first = Calendar.current.firstWeekday - 1
                ForEach(0..<7, id: \.self) { offset in
                    let index = (offset + first) % 7
                    Button { weekday = index } label: {
                        Text(Calendar.current.veryShortStandaloneWeekdaySymbols[index]).font(.caption.weight(.semibold))
                            .foregroundStyle(weekday == index ? .black : ReferenceStyle.muted)
                            .frame(width: 36, height: 36).background(weekday == index ? Color.white.opacity(0.94) : .clear, in: Circle())
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.plain).accessibilityLabel(Calendar.current.weekdaySymbols[index]).accessibilityAddTraits(weekday == index ? .isSelected : [])
                }
            }
            HStack { Text(Calendar.current.weekdaySymbols[weekday] + "s").font(.headline); Spacer(); Button("Change one date") { oneDate = true }.font(.caption).foregroundStyle(ReferenceStyle.muted).frame(minHeight: 44) }
            HStack(spacing: 10) {
                Menu {
                    Button(budget == -1 ? "Set a specific budget" : "Flexible · up to 24 hours") { budget = budget == -1 ? 60 : -1 }
                    Button("Type exact minutes") { typingBudget = true }
                } label: {
                    VStack(alignment: .leading, spacing: 5) { Text("Daily study budget").font(.subheadline); Text("Up to 24 h").font(.caption).foregroundStyle(ReferenceStyle.muted) }
                }.buttonStyle(.plain).accessibilityHint("Budget options: flexible or typed minutes")
                Spacer(minLength: 0)
                if budget == -1 {
                    Button("Flexible") { budget = 60 }.font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.orange).frame(minHeight: 96)
                } else { ReferenceBudgetWheels(minutes: $budget).frame(width: 145, height: 96) }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach([StudyWindowLevel.focus, .light, .reserve, .unavailable], id: \.rawValue) { level in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(level.displayTitle, systemImage: level == .unavailable ? "moon.fill" : "circle.fill").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.windowColor(level))
                        Text(level == .focus ? "Preferred study time" : level == .light ? "Short, lighter sessions" : level == .reserve ? "When goals need extra time" : "No study scheduled").font(.caption2).foregroundStyle(ReferenceStyle.muted)
                    }.frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).padding(12)
                        .background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ReferenceStyle.windowColor(level).opacity(0.3)))
                }
            }
            HStack { Text("Study windows").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted); Spacer(); Button { newWindow = true } label: { Label("Add window", systemImage: "plus").font(.caption.weight(.semibold)) }.foregroundStyle(ReferenceStyle.orange).frame(minHeight: 36) }
            if windows.isEmpty { Text("No availability. Add a window to schedule study.").font(.subheadline).foregroundStyle(ReferenceStyle.muted) }
            else { windowTimeline }
            Text("Changes save automatically. Calendar events block study time.").font(.caption).foregroundStyle(ReferenceStyle.muted)
        }
        .sheet(isPresented: $typingBudget) {
            NavigationStack {
                ReferenceEditorScreen(title: "Daily budget", actionTitle: "Done", dismissTitle: "Close", action: { typingBudget = false }) { AvailabilityControl(title: "Study budget", value: $budget) }
            }.presentationDetents([.medium, .large])
        }
    }
    @State private var typingBudget = false
    private var windowTimeline: some View {
        let sorted = windows.sorted { $0.startMinute < $1.startMinute }
        return VStack(spacing: 0) {
            ForEach(Array(sorted.enumerated()), id: \.element.id) { index, window in
                HStack(alignment: .top, spacing: 10) {
                    Text(ReferenceStyle.time(clockDate(window.startMinute, on: Date()))).font(.caption2).foregroundStyle(ReferenceStyle.muted).frame(width: 44, alignment: .trailing).padding(.top, 3)
                    Button { editWindow = window } label: { ReferenceWindowCard(window: window, height: max(60, min(220, CGFloat(window.endMinute - window.startMinute) * 0.6))) }.buttonStyle(.plain)
                        .referenceSwipeDelete("study window", message: "Removes this availability window and updates the remaining study plan.", enabled: store.data.focus == nil) { saveWindows(windows.filter { $0.id != window.id }) }
                }
                if index == sorted.count - 1 {
                    Text(ReferenceStyle.time(clockDate(window.endMinute, on: Date()))).font(.caption2).foregroundStyle(ReferenceStyle.muted).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                } else {
                    Color.clear.frame(height: max(6, min(30, CGFloat(sorted[index + 1].startMinute - window.endMinute) * 0.6)))
                }
            }
        }
    }
    private var calendars: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text("Calendars").font(.headline); Spacer(); Button { newClass = true } label: { Label("Add", systemImage: "plus").font(.subheadline) }.foregroundStyle(ReferenceStyle.orange).frame(minHeight: 44) }
            Text("Classes, clubs, and personal plans.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            ForEach(store.data.classes) { item in
                HStack(spacing: 12) {
                    Circle().fill(item.color.color).frame(width: 10, height: 10)
                    Button { editingClass = item } label: { Text(item.name).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading) }.buttonStyle(.plain)
                    Menu {
                        Button("Study this class", systemImage: "timer") { startingClass = item }.disabled(store.data.focus != nil)
                        Button("Edit name & color") { editingClass = item }
                        Button("Add a deadline") { classDeadline = item }
                    } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }.accessibilityLabel("Options for " + item.name)
                }
                .referenceSwipeDelete(item.name, message: "Removes this calendar, its events, and related study records. Checklist tasks become personal. Deleted Canvas items stay hidden from automatic imports.", enabled: store.data.focus == nil) { store.deleteCalendar(item.id) }
                Rectangle().fill(ReferenceStyle.line).frame(height: 1)
            }
            if store.data.classes.isEmpty { Text("Add your first calendar to get started.").foregroundStyle(ReferenceStyle.muted) }
        }.sheet(item: $classDeadline) { EventEditor(store: store, initialDate: Date(), preferredClass: $0.id) }
    }
    @State private var classDeadline: SchoolClass?
    private var progress: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Overview").font(.headline)
            let start = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? dayStart(Date())
            let records = store.data.records.filter { $0.date >= start && $0.date < dayAdding(7, to: start) }
            HStack(alignment: .top, spacing: 12) {
                IgniteMetricCard(title: "This week", value: minutesLabel(records.reduce(0) { $0 + $1.minutes }), detail: "Actual recorded study")
                IgniteMetricCard(title: "Sessions", value: String(records.count), detail: "Saved study records")
            }
            ReferenceFormSection("Your study") {
                settingsRow("Sessions & recorded time", icon: "clock.arrow.circlepath", utility: .sessions)
                settingsRow("Weekly review", icon: "chart.bar", utility: .review)
                settingsRow("Study-time insights", icon: "chart.line.uptrend.xyaxis", utility: .insights)
            }
        }
    }
    private var settings: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Profile").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted)
                TextField("Your name", text: $profileName).textContentType(.givenName).padding(14).background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 10))
            }
            IgniteAppearanceSettings()
            ReferenceFormSection("Account & connections") {
                settingsRow("Accounts & connections", icon: "person.crop.circle", utility: .accounts)
                settingsRow("School platform", icon: "graduationcap.fill", utility: .schoolPlatform)
                settingsRow("Canvas calendar", icon: "calendar", utility: .canvas)
                settingsRow("Google Classroom", icon: "graduationcap", utility: .classroom)
                settingsRow("Google Calendar", icon: "calendar.badge.clock", utility: .googleCalendar)
            }
            ReferenceFormSection("Assistant & reminders") {
                settingsRow("AI connection", icon: "sparkles", utility: .ai)
                settingsRow("Notifications", icon: "bell", utility: .notifications)
            }
            ReferenceFormSection("Help & privacy") {
                settingsRow("App walkthrough", icon: "play.rectangle", utility: .walkthrough)
                settingsRow("Privacy policy", icon: "hand.raised", utility: .privacy)
                Link(destination: URL(string: "mailto:karthikkammari5@gmail.com?subject=Ignite%20Support")!) {
                    HStack { Image(systemName: "envelope").frame(width: 30); Text("Contact support"); Spacer(); Image(systemName: "arrow.up.right").font(.caption) }.font(.subheadline).frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
                }.foregroundStyle(ReferenceStyle.text.opacity(0.85))
                Text("karthikkammari5@gmail.com").font(.caption).foregroundStyle(ReferenceStyle.muted).textSelection(.enabled)
            }
            Text("Ignite").font(.caption).foregroundStyle(ReferenceStyle.muted)
        }
    }
    private func settingsRow(_ title: String, icon: String, utility value: PlanUtility) -> some View {
        Button { utility = value } label: { HStack { Image(systemName: icon).font(.system(size: 16)).frame(width: 34, height: 34).foregroundStyle(ReferenceStyle.muted).background(ReferenceStyle.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 9)); Text(title).font(.subheadline.weight(.medium)); Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(ReferenceStyle.muted) }.font(.subheadline).frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
    private func saveWindows(_ value: [StudyWindow]) { store.setWeeklyWindows(weekday, windows: value); store.replan() }
    @ViewBuilder private func utilityView(_ value: PlanUtility) -> some View {
        switch value {
        case .sessions: ReferenceSessionsView(store: store) { pendingTimer = true; utility = nil }
        case .recovery: VoicePlanReview(store: store)
        case .busy: BusyTodayView(store: store)
        case .walkthrough: StudyWalkthroughView { utility = nil }
        case .review: WeeklyReviewView(store: store)
        case .insights: StudyInsightsView(store: store)
        case .notifications: ReferenceNotificationSettings(store: store)
        case .readiness: StudyReadinessView(store: store)
        case .accounts: NavigationStack {
            StudyAccountView().referenceReadHeader("Accounts") { utility = nil }
        }
        case .ai: NavigationStack { AIConnectionView() }
        case .canvas: NavigationStack { CanvasConnectionView(store: store) }
        case .classroom: NavigationStack { GoogleClassroomImportView(store: store) }
        case .schoolPlatform: NavigationStack { StudySchoolSourceView(store: store, accountID: StudyAccount.shared.accountIdentifier) }
        case .googleCalendar: NavigationStack { GoogleCalendarConnectionView() }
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
                Text("Classes, clubs, or personal calendars.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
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
                                Text(event.title).font(.body.weight(.medium)).studyItemTitle()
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
