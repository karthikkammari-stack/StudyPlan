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
    @State private var creditEventIDs: Set<UUID> = []
    private var canStart: Bool {
        store.data.focus == nil && store.data.classes.contains { $0.id == classID } && (1...1440).contains(minutes)
    }
    var body: some View {
        NavigationStack {
            ReferenceEditorScreen(title: "Study a class", actionTitle: "Start study session", canSave: canStart, action: {
                guard let classID else { return }
                store.startGeneralTimer(classID: classID, minutes: minutes, creditEventIDs: Array(creditEventIDs))
                if store.data.focus != nil { started() }
            }) {
                ReferenceFormSection {
                    CalendarSelector(calendars: store.data.classes, selection: $classID)
                }
                if store.data.classes.isEmpty {
                    Button("Add your first calendar", systemImage: "plus") { addingCalendar = true }
                        .buttonStyle(ReferenceSecondaryButtonStyle())
                }
                StudyDurationInput(title: "Session length", minutes: $minutes)
                ReferenceFormSection("How this counts") {
                    Label("Counts toward today’s budget and class history", systemImage: "clock.arrow.circlepath")
                    StudyFeatureExplanation("Choose goals below to split your recorded minutes between them.", detail: "Choose goals below to split your recorded minutes between them. Each minute counts once; any time beyond their remaining goals stays as general study.")
                        .font(.caption).foregroundStyle(ReferenceStyle.muted)
                }
                ReferenceFormSection("Count toward study goals · optional") {
                    let goals = store.data.events.filter { $0.classID == classID && $0.kind != .event && $0.preparationReadyAt == nil && (($0.kind != .assignment || !$0.assignmentDone) && ($0.studyMinutes == 0 || store.data.remaining($0) > 0)) }.sorted { $0.date < $1.date }
                    if goals.isEmpty { Text("No remaining study goals for this calendar.").foregroundStyle(ReferenceStyle.muted) }
                    ForEach(goals) { goal in
                        Button {
                            if creditEventIDs.contains(goal.id) { creditEventIDs.remove(goal.id) } else { creditEventIDs.insert(goal.id) }
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: creditEventIDs.contains(goal.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(ReferenceStyle.orange)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(goal.title).foregroundStyle(ReferenceStyle.text).fixedSize(horizontal: false, vertical: true)
                                    Text((goal.studyMinutes == 0 ? "No study estimate · " : "\(store.data.remaining(goal)) min left · ") + goal.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                                }
                                Spacer(minLength: 0)
                            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(creditEventIDs.contains(goal.id) ? .isSelected : [])
                    }
                }
                if store.data.focus != nil {
                    Text("Finish or discard your current timer before starting another session.")
                        .font(.subheadline).foregroundStyle(ReferenceStyle.orange)
                }
            }
            .onChange(of: classID) { _, _ in creditEventIDs.removeAll() }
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var selected = 0
    @State private var settings = false
    @AppStorage("studyplan.openTodayFromReminder") private var openTodayFromReminder = false
    private let tabs = [("Today", "house"), ("Tasks", "checkmark.square"), ("Calendar", "calendar"), ("Plan", "slider.horizontal.3")]
    var body: some View {
        // The inset reserves scrolling room; its transparent margins and material
        // let the dock float while the last row remains reachable.
        VStack(spacing: 0) {
            TabView(selection: $selected) {
                FocusTodayView(store: store).tag(0)
                StudyTasksHome(store: store, openSettings: { settings = true }).tag(1)
                FocusWeekView(store: store, embedded: true).tag(2)
                ReferencePlanView(store: store, embedded: true).tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: selected)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomNavigation.fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 8)
        }
        .onChange(of: selected) { _, _ in
            StudySwipeCoordinator.shared.dismiss()
        }
        .sheet(isPresented: $settings) { ReferencePlanView(store: store, initialSection: 3) }
        .sheet(isPresented: $store.presentFocusTimer) {
            FocusTimerView(store: store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
                .presentationBackground(Brand.background)
        }
        .onReceive(NotificationCenter.default.publisher(for: .studyPlanOpenFromNotification).receive(on: RunLoop.main)) { _ in openNotificationPlan() }
        .onChange(of: openTodayFromReminder) { _, value in if value { openNotificationPlan() } }
        .onAppear { if openTodayFromReminder { openNotificationPlan() } }
        .referencePageSurface(ReferenceStyle.canvas)
        .foregroundStyle(ReferenceStyle.text.opacity(0.92))
    }
    private func openNotificationPlan() {
        settings = false
        store.presentFocusTimer = false
        selected = 0
        openTodayFromReminder = false
    }
    private var dockMaterial: AnyShapeStyle {
        reduceTransparency ? AnyShapeStyle(ReferenceStyle.sheet) : AnyShapeStyle(.ultraThinMaterial)
    }
    private var bottomNavigation: some View {
        VStack(spacing: 8) {
            if let focus = store.data.focus {
                Button { store.presentFocusTimer = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: focus.runningSince == nil ? "pause.circle.fill" : "timer").foregroundStyle(ReferenceStyle.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.focusTitle).font(.caption.weight(.semibold)).lineLimit(1)
                            Text(store.className(store.focusClassID) + (focus.runningSince == nil ? " · Paused" : " · Running")).font(.caption2).foregroundStyle(ReferenceStyle.muted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        TimelineView(.periodic(from: Date(), by: 1)) { context in
                            let seconds = min(Int(focus.seconds(at: context.date)), max(1, focus.targetMinutes ?? 1) * 60)
                            Text(String(format: "%d:%02d", seconds / 60, seconds % 60)).font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                        }
                        Image(systemName: "chevron.up").font(.caption2).foregroundStyle(ReferenceStyle.muted)
                    }.padding(.horizontal, 12).frame(minHeight: 48).contentShape(Rectangle())
                        .background(dockMaterial, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(ReferenceStyle.line.opacity(0.6)))
                }.buttonStyle(StudyQuietButtonStyle())
            }
            HStack(spacing: 4) {
                ForEach(tabs.indices, id: \.self) { index in
                    Button { selected = index } label: {
                        VStack(spacing: 5) {
                            Image(systemName: tabs[index].1)
                                .symbolVariant(selected == index ? .fill : .none)
                                .font(.system(size: 20, weight: selected == index ? .semibold : .regular))
                            Text(tabs[index].0).font(.system(.caption2, weight: selected == index ? .semibold : .medium))
                        }.frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(selected == index ? ReferenceStyle.text : ReferenceStyle.muted)
                            .background(selected == index ? ReferenceStyle.text.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(Rectangle())
                    }.buttonStyle(StudyQuietButtonStyle()).accessibilityElement(children: .ignore).accessibilityLabel(tabs[index].0).accessibilityAddTraits(selected == index ? .isSelected : [])
                }
            }.padding(.horizontal, 8).padding(.vertical, 6)
                .background(dockMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(ReferenceStyle.line.opacity(0.5)))
                .shadow(color: .black.opacity(0.10), radius: 14, x: 0, y: 5)
        }
    }
}
