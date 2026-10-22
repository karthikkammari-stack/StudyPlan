import SwiftUI
import Combine

/// Class-only study is deliberately separate from deadline preparation.
struct GeneralStudyEditor: View {
    @ObservedObject var store: StudyStore
    var preferredClass: UUID? = nil
    let started: () -> Void
    @State private var classID: UUID?
    @State private var minutes = 25
    @State private var addingCalendar = false
    private var canStart: Bool {
        store.data.focus == nil && store.data.classes.contains { $0.id == classID } && (1...1440).contains(minutes)
    }
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Study a class", actionTitle: "Start study session", canSave: canStart, action: {
                guard let classID else { return }
                store.startGeneralTimer(classID: classID, minutes: minutes)
                if store.data.focus != nil { started() }
            }) {
                Text("Study a class without a deadline.").font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text("Reading, review, or catching up. Choose the class and how long.")
                    .font(.subheadline).foregroundStyle(ReferenceStyle.secondary)
                ReferenceFormSection {
                    CalendarSelector(calendars: store.data.classes, selection: $classID)
                }
                if store.data.classes.isEmpty {
                    Button("Add your first calendar", systemImage: "plus") { addingCalendar = true }
                        .buttonStyle(ReferenceSecondaryButtonStyle())
                }
                StudyDurationInput(title: "Session length", minutes: $minutes)
                ReferenceFormSection("How this counts") {
                    Label("Saved to your class’s study history", systemImage: "clock.arrow.circlepath")
                    Label("Uses today’s study budget", systemImage: "calendar.badge.clock")
                    Text("General study won’t reduce a specific test or quiz goal. Your remaining sessions adjust around this timer.")
                        .font(.caption).foregroundStyle(ReferenceStyle.muted)
                }
                if store.data.focus != nil {
                    Text("Finish or discard your current timer before starting another session.")
                        .font(.subheadline).foregroundStyle(ReferenceStyle.orange)
                }
            }
            .onAppear {
                if classID == nil { classID = preferredClass ?? store.data.classes.first?.id }
            }
            .sheet(isPresented: $addingCalendar) { ReferenceNewCalendar(store: store) }
            .onChange(of: store.data.classes.count) { _, _ in
                if classID == nil { classID = store.data.classes.first?.id }
            }
        }
    }
}

/// A stable home for each job: act today, manage tasks, see dates, adjust the plan.
/// A standard tab bar switches pages, so the system draws it in Liquid Glass where supported.
struct StudyWorkspaceView: View {
    @ObservedObject var store: StudyStore
    @State private var selected = 0
    @State private var settings = false
    @State private var assistant = false
    @State private var pendingTimer = false
    @AppStorage("studyplan.openTodayFromReminder") private var openTodayFromReminder = false
    private let tabs = [("Today", "sun.max"), ("Tasks", "checklist"), ("Calendar", "calendar"), ("Plan", "slider.horizontal.3")]
    /// Today leads with the session itself, so the session control appears on the other pages.
    private var showsSession: Bool { selected != 0 && store.data.focus != nil }
    var body: some View {
        TabView(selection: $selected) {
            page(0) { FocusTodayView(store: store) }
            page(1) { StudyTasksHome(store: store) }
            page(2) { FocusWeekView(store: store, embedded: true) }
            page(3) { ReferencePlanView(store: store, embedded: true) }
        }
        .modifier(WorkspaceSoftScrollEdges())
        .modifier(WorkspaceSessionAccessory(enabled: showsSession) { sessionPill(inAccessory: true) })
        .fullScreenCover(isPresented: $assistant, onDismiss: openPendingTimer) {
            StudyAssistantView(store: store, embedded: false, openTimer: { assistant = false; pendingTimer = true })
                .foregroundStyle(.white.opacity(0.92))
        }
        .sheet(isPresented: $settings) { ReferenceSettingsView(store: store) }
        .background(ReferenceStyle.canvas)
        .fullScreenCover(isPresented: $store.presentFocusTimer) { FocusTimerView(store: store).foregroundStyle(.white.opacity(0.92)) }
        .onReceive(NotificationCenter.default.publisher(for: .studyPlanOpenFromNotification).receive(on: RunLoop.main)) { _ in openNotificationPlan() }
        .onChange(of: openTodayFromReminder) { _, value in if value { openNotificationPlan() } }
        .onAppear { if openTodayFromReminder { openNotificationPlan() } }
    }
    private func openNotificationPlan() {
        settings = false
        assistant = false
        pendingTimer = false
        store.presentFocusTimer = false
        selected = 0
        openTodayFromReminder = false
    }
    private func openPendingTimer() { if pendingTimer { pendingTimer = false; store.presentFocusTimer = store.data.focus != nil } }

    private func page<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content()
                .foregroundStyle(.white.opacity(0.92))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { pageBackground(index) }
                .navigationTitle(tabs[index].0)
                .navigationBarTitleDisplayMode(.inline)
                .modifier(WorkspaceDateSubtitle(enabled: index == 0))
                // Settings leads; Ask trails, and pages add their own capture menu beside it.
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { settings = true } label: { Label("Settings", systemImage: "gearshape") }
                            .buttonStyle(.automatic).tint(.primary)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { assistant = true } label: { Label("Ask", systemImage: "waveform") }
                            .buttonStyle(.automatic).tint(.primary).accessibilityLabel("Ask StudyPlan")
                    }
                }
        }
        // Outside the stack, so pushed destinations keep the session control too.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Without the system tab bar accessory, the session control sits just above the tab bar.
            if showsSession && !systemAccessoryAvailable {
                sessionPill(inAccessory: false).padding(.horizontal, 20).padding(.vertical, 8)
            }
        }
        .tabItem { Label(tabs[index].0, systemImage: tabs[index].1) }
        .tag(index)
    }
    private var systemAccessoryAvailable: Bool {
        if #available(iOS 26.1, *) { return true }
        return false
    }
    /// Today is washed in the leading class's color; the other pages stay neutral.
    private func pageBackground(_ index: Int) -> some View {
        ZStack {
            ReferenceStyle.canvas
            if index == 0, let lead = store.todayLeadColor {
                LinearGradient(stops: [.init(color: lead.opacity(0.36), location: 0), .init(color: lead.opacity(0.16), location: 0.38),
                                       .init(color: lead.opacity(0), location: 0.72)], startPoint: .top, endPoint: .bottom)
            }
        }.ignoresSafeArea()
    }
    @ViewBuilder private func sessionPill(inAccessory: Bool) -> some View {
        if let focus = store.data.focus {
            WorkspaceSessionPill(store: store, focus: focus, inAccessory: inAccessory) { store.presentFocusTimer = true }
        }
    }
}

/// Let scrolling content dissolve beneath the navigation bar instead of meeting a hard edge.
private struct WorkspaceSoftScrollEdges: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

/// Today's date sits quietly under the page title rather than above it.
private struct WorkspaceDateSubtitle: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        let date = Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        if !enabled {
            content
        } else if #available(iOS 26.0, *) {
            content.navigationSubtitle(date)
        } else {
            content.toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Today").font(.headline)
                        Text(date).font(.caption).foregroundStyle(ReferenceStyle.secondary)
                    }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                }
            }
        }
    }
}

/// On iOS 26.1 and later the running session uses the tab bar's own glass accessory.
private struct WorkspaceSessionAccessory<Accessory: View>: ViewModifier {
    let enabled: Bool
    @ViewBuilder let accessory: () -> Accessory
    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: enabled, content: accessory)
        } else {
            content
        }
    }
}

/// A running or paused session stays one tap away from every page.
private struct WorkspaceSessionPill: View {
    @ObservedObject var store: StudyStore
    let focus: FocusSession
    /// Inside the system accessory the glass is supplied; elsewhere the pill draws its own capsule.
    let inAccessory: Bool
    let open: () -> Void
    var body: some View {
        let paused = focus.runningSince == nil
        let tint = ReferenceStyle.readableAccent(store.color(store.focusClassID))
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = focus.seconds(at: context.date)
            Button(action: open) {
                HStack(spacing: 10) {
                    if paused {
                        Image(systemName: "pause.fill").font(.footnote.weight(.bold)).frame(width: 24, height: 24)
                    } else {
                        ZStack {
                            Circle().stroke(.white.opacity(0.25), lineWidth: 3)
                            Circle().trim(from: 0, to: progress(seconds)).stroke(inAccessory ? tint : .white, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                        }.frame(width: 22, height: 22).padding(1)
                    }
                    Text(clock(seconds)).font(inAccessory ? .headline : .title3.weight(.semibold)).fontDesign(.rounded).monospacedDigit()
                    Text(paused ? "Paused" : store.className(store.focusClassID)).font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                    if inAccessory { Spacer(minLength: 0) }
                    Image(systemName: "chevron.up").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                }.foregroundStyle(.white)
                    .padding(.leading, inAccessory ? 16 : 14).padding(.trailing, inAccessory ? 16 : 18)
                    .frame(maxWidth: inAccessory ? .infinity : nil, minHeight: inAccessory ? 44 : 52)
                    .background {
                        if !inAccessory {
                            Capsule().fill(ReferenceStyle.canvas).overlay(Capsule().fill(store.color(store.focusClassID).opacity(0.45)))
                        }
                    }
                    .contentShape(Capsule())
            }.buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Study session, " + store.focusTitle)
                .accessibilityValue((paused ? "Paused, " : "Running, ") + "\(Int(seconds / 60)) minutes")
                .accessibilityHint("Opens the timer")
                .accessibilityAddTraits(.isButton)
                .accessibilityShowsLargeContentViewer()
        }.dynamicTypeSize(...(inAccessory ? DynamicTypeSize.xxLarge : DynamicTypeSize.accessibility2))
    }
    private func progress(_ seconds: Double) -> CGFloat {
        guard let target = focus.targetMinutes, target > 0 else { return 0 }
        return CGFloat(min(1, seconds / Double(target * 60)))
    }
    private func clock(_ seconds: Double) -> String {
        let total = Int(seconds)
        let hours = total / 3600, minutes = total / 60 % 60, rest = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}
