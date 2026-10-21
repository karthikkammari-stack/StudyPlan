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
                Text("Practice without a deadline.").font(.title.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text("Reading, review, or catching up. Choose a class and make some time for it.")
                    .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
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
struct StudyWorkspaceView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected = 0
    @State private var settings = false
    @AppStorage("studyplan.openTodayFromReminder") private var openTodayFromReminder = false
    private let tabs = [("Today", "sun.max"), ("Tasks", "checklist"), ("Calendar", "calendar"), ("Plan", "slider.horizontal.3")]
    var body: some View {
        // Give embedded navigation stacks and scroll views only the space above
        // the bottom bar, including its optional running-session banner.
        VStack(spacing: 0) {
            TabView(selection: $selected) {
                FocusTodayView(store: store).tag(0)
                StudyTasksHome(store: store).tag(1)
                FocusWeekView(store: store, embedded: true).tag(2)
                ReferencePlanView(store: store, embedded: true).tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: selected)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomNavigation.fixedSize(horizontal: false, vertical: true)
        }
        .overlay(alignment: .topTrailing) {
            // Today and Plan retain their own headers; settings is always named in Plan.
            if selected == 1 {
                Button { settings = true } label: { Image(systemName: "gearshape").frame(width: 44, height: 44) }
                    .accessibilityLabel("Settings").padding(.trailing, 16).padding(.top, 4)
            }
        }
        .sheet(isPresented: $settings) { ReferencePlanView(store: store, initialSection: 3) }
        .fullScreenCover(isPresented: $store.presentFocusTimer) { FocusTimerView(store: store) }
        .onReceive(NotificationCenter.default.publisher(for: .studyPlanOpenFromNotification).receive(on: RunLoop.main)) { _ in openNotificationPlan() }
        .onChange(of: openTodayFromReminder) { _, value in if value { openNotificationPlan() } }
        .onAppear { if openTodayFromReminder { openNotificationPlan() } }
        .background(ReferenceStyle.canvas).foregroundStyle(.white.opacity(0.92))
    }
    private func openNotificationPlan() {
        settings = false
        store.presentFocusTimer = false
        selected = 0
        openTodayFromReminder = false
    }
    private var bottomNavigation: some View {
        VStack(spacing: 8) {
                if selected != 0, let focus = store.data.focus {
                    Button { store.presentFocusTimer = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: focus.runningSince == nil ? "pause.circle.fill" : "timer").foregroundStyle(ReferenceStyle.orange)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(store.focusTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(focus.runningSince == nil ? "Paused · tap to resume" : "In progress · tap to return").font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.up").font(.caption)
                        }.padding(14).frame(maxWidth: .infinity).contentShape(Rectangle())
                            .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 18))
                    }.buttonStyle(.plain).padding(.horizontal, 16)
                }
                HStack(spacing: 4) {
                    ForEach(tabs.indices, id: \.self) { index in
                        Button { selected = index } label: {
                            VStack(spacing: 5) {
                                Image(systemName: tabs[index].1).font(.system(size: 18, weight: .medium))
                                Text(tabs[index].0).font(.caption2.weight(.semibold))
                            }.frame(maxWidth: .infinity, minHeight: 52)
                                .foregroundStyle(selected == index ? Color.black.opacity(0.9) : Color.white.opacity(0.65))
                                .background(selected == index ? ReferenceStyle.orange : .clear, in: RoundedRectangle(cornerRadius: 19))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(tabs[index].0).accessibilityAddTraits(selected == index ? .isSelected : [])
                    }
                }.padding(6).background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 25))
                    .overlay(RoundedRectangle(cornerRadius: 25).strokeBorder(ReferenceStyle.line))
                    .padding(.horizontal, 16).padding(.bottom, 8)
            }.padding(.top, 8).background(ReferenceStyle.canvas)
    }

}
