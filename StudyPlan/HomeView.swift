import SwiftUI

// MARK: - Today, computed once per render

struct TodaySnapshot {
    let now: Date
    let plan: StudyPlan
    let blocks: [StudyBlock]
    let missed: [StudyBlock]
    let next: StudyBlock?
    let later: [StudyBlock]
    let studied: Int
    let remaining: Int
    let assignments: [Deadline]
    let overdue: Int
    let todos: [ChecklistTask]
    let warnings: [String]
    let needsAdjusting: Bool
    let upcoming: StudyBlock?

    init(store: StudyStore, now: Date = Date()) {
        self.now = now
        let plan = store.plan()
        self.plan = plan
        blocks = plan.blocks.filter { sameDay($0.date, now) }.sorted { $0.date < $1.date }
        missed = blocks.filter { $0.end < now }
        let ahead = blocks.filter { $0.end >= now }
        next = ahead.first
        later = Array(ahead.dropFirst())
        studied = store.records(on: now).reduce(0) { $0 + $1.minutes }
        remaining = blocks.reduce(0) { $0 + $1.minutes }
        assignments = store.data.events.filter { $0.kind == .assignment && !$0.assignmentDone }.sorted { $0.date < $1.date }
        overdue = assignments.filter { $0.date < now }.count
        todos = (store.data.checklistTasks ?? []).filter { !$0.done }
        warnings = plan.warnings
        needsAdjusting = !missed.isEmpty || store.data.replanNeeded == true
        upcoming = plan.blocks.filter { $0.date > now && !sameDay($0.date, now) }.min { $0.date < $1.date }
    }
}

enum HomeSheet: Identifiable {
    case plan(PlanTab), addDeadline, addTodo, completed, busy, recovery, screenshot, insights, review
    case log(StudyBlock)

    var id: String {
        switch self {
        case .log(let block): return "log-\(block.id)"
        case .plan(let tab): return "plan-\(tab)"
        default: return String(describing: self)
        }
    }
}

// MARK: - Home

enum HomePage: Int, CaseIterable, Hashable {
    case now, today, week
    var title: String {
        switch self {
        case .now: return "Now"
        case .today: return "Today"
        case .week: return "Week"
        }
    }
}

/// Continuous scroll position across the pages (0 = Now, 1 = Today, 2 = Week).
/// Observed only by the small views that move with the swipe, so the pages themselves
/// don't re-render (and recompute the plan) on every scroll frame.
@Observable final class PagerState {
    var progress: CGFloat = 0
}

/// Reads the pager position in its own body, isolating per-frame updates to its content.
struct ProgressReader<Content: View>: View {
    let pager: PagerState
    @ViewBuilder let content: (CGFloat) -> Content
    var body: some View { content(pager.progress) }
}

/// Three pages you swipe through the way the day reads: Now, Today, Week.
/// Plan opens as a sheet; Ask (or the running timer) lives in one dock at the bottom.
struct HomeView: View {
    @ObservedObject var store: StudyStore
    @AppStorage("profileName") private var name = ""
    @State private var sheet: HomeSheet?
    @State private var page: HomePage? = .now
    @State private var pager = PagerState()
    @StateObject private var conversation = AssistantConversation()
    @State private var asking = false
    @State private var listenOnOpen = false
    @State private var confirmingReplan = false
    @State private var askPressed = false
    @State private var weekMode = 0
    @State private var weekDay = Date()
    @State private var weekClass: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let today = TodaySnapshot(store: store)
                let over = overloadedDay(in: today.plan)
                ZStack(alignment: .top) {
                    Palette.canvas.ignoresSafeArea()
                    // The class field belongs to Now, so it slides away with that page.
                    ProgressReader(pager: pager) { progress in
                        ambient(today).offset(x: -progress * proxy.size.width)
                    }
                    .ignoresSafeArea(edges: .top)
                    // The header is its own band; pages sit below it and clip there,
                    // so scrolled content never runs underneath the titles.
                    VStack(spacing: 0) {
                        chrome(today, width: proxy.size.width, over: over)
                        pager(today)
                            .clipped()
                            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 76) }
                    }
                    dock
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle(page?.title ?? "Now")
            .navigationDestination(isPresented: $asking) {
                StudyAssistantView(store: store, conversation: conversation, listenOnAppear: listenOnOpen)
            }
        }
        .sheet(item: $sheet) { sheetView($0) }
        .confirmationDialog("Save the active timer and replan from now?", isPresented: $confirmingReplan, titleVisibility: .visible) {
            Button("Save timer and replan") { store.finishTimer(); store.replan() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Whole elapsed minutes are saved first. Deadlines and checklist tasks are kept.")
        }
    }

    // MARK: Pager

    private func pager(_ today: TodaySnapshot) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                nowPage(today)
                    .containerRelativeFrame(.horizontal)
                    .id(HomePage.now)
                ScrollView {
                    TodayPage(store: store, today: today, onSheet: { sheet = $0 }, onReplan: replan)
                        .padding(.top, 12).padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
                .containerRelativeFrame(.horizontal)
                .id(HomePage.today)
                WeekPage(store: store, mode: $weekMode, selectedDay: $weekDay, classFilter: $weekClass)
                    .padding(.top, 8)
                    .containerRelativeFrame(.horizontal)
                    .id(HomePage.week)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.x / max(1, geometry.containerSize.width)
        } action: { _, value in
            pager.progress = min(CGFloat(HomePage.allCases.count - 1), max(0, value))
        }
    }

    private func nowPage(_ today: TodaySnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero(today)
                dayStatus(today).padding(.top, 36)
                if !today.later.isEmpty { laterToday(today).padding(.top, 24) }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func go(to target: HomePage) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.38)) { page = target }
    }

    // MARK: Header and title strip

    private func chrome(_ today: TodaySnapshot, width: CGFloat, over: String?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text2)
                Spacer()
                // Adding a deadline belongs to Week, so the button rides in with that page.
                ProgressReader(pager: pager) { progress in
                    Button { sheet = .addDeadline } label: { Label("Deadline", systemImage: "plus") }
                        .buttonStyle(PrimaryButtonStyle(height: 44, fullWidth: false))
                        .fixedSize()
                        .disabled(store.data.classes.isEmpty)
                        .opacity(Double(max(0, progress - 1)))
                        .allowsHitTesting(progress > 1.5)
                        .accessibilityHidden(progress < 1.5)
                }
                profileButton
            }
            .padding(.leading, 24).padding(.trailing, 16)
            .frame(height: 50)
            ProgressReader(pager: pager) { progress in
                titleStrip(today, width: width, progress: progress, over: over)
            }
            ProgressReader(pager: pager) { progress in pageDots(progress: progress) }
                .padding(.top, 2).padding(.bottom, 6)
        }
    }

    private var profileButton: some View {
        Button { sheet = .plan(store.data.classes.isEmpty ? .classes : .availability) } label: {
            Group {
                if let initial = name.trimmingCharacters(in: .whitespaces).first {
                    Text(String(initial).uppercased()).font(.system(.headline, design: .rounded))
                } else {
                    Image(systemName: "person.fill").font(.subheadline)
                }
            }
            .foregroundStyle(Palette.text)
            .frame(width: 44, height: 44)
            .background(.white.opacity(0.08), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Plan, classes, and settings")
    }

    /// The current page name large and centered; neighbors small at the edges with a reason
    /// to go there. Titles are laid out once at full size and only scaled, moved, and faded
    /// while swiping, so nothing re-measures or snaps mid-gesture.
    private func titleStrip(_ today: TodaySnapshot, width: CGFloat, progress: CGFloat, over: String?) -> some View {
        let spread = width / 2 - 70
        let small: CGFloat = 17.0 / 32.0
        let last = CGFloat(HomePage.allCases.count - 1)
        return ZStack {
            ForEach(HomePage.allCases, id: \.self) { item in
                let distance = CGFloat(item.rawValue) - progress
                let nearness = max(0, 1 - abs(distance))
                let scale = small + (1 - small) * nearness
                Button { if abs(distance) >= 0.5 { go(to: item) } } label: {
                    ZStack {
                        Text(item.title)
                            .font(.system(size: 32, weight: .bold))
                            .tracking(-1.1)
                            .foregroundStyle(Palette.text)
                            .fixedSize()
                            .scaleEffect(scale)
                            .opacity(Double(0.6 + 0.4 * nearness))
                            .offset(y: -9 * (1 - nearness))
                        hint(for: item, today: today, over: over)
                            .font(.caption.weight(.medium)).monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                            .offset(y: 12)
                            .opacity(Double(max(0, 1 - nearness * 1.6)))
                    }
                    .frame(width: 128, height: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: distance * spread)
                .opacity(Double(min(1, max(0, 1.6 - abs(distance)))))
                .accessibilityRemoveTraits(abs(distance) < 0.5 ? .isButton : [])
                .allowsHitTesting(abs(distance) > 0.5 && abs(distance) < 1.5)
                .accessibilityHidden(abs(distance) > 1.5)
                .accessibilityLabel(abs(distance) < 0.5 ? item.title : "Go to \(item.title)")
                .accessibilityAddTraits(abs(distance) < 0.5 ? .isHeader : [])
            }
            // Fixed edge chevrons: they never move, they only say "there is more this way".
            HStack {
                Image(systemName: "chevron.left").opacity(Double(min(1, progress)))
                Spacer()
                Image(systemName: "chevron.right").opacity(Double(min(1, last - progress)))
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(Palette.text3)
            .padding(.horizontal, 10)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .clipped()
    }

    @ViewBuilder private func hint(for item: HomePage, today: TodaySnapshot, over: String?) -> some View {
        switch item {
        case .now:
            if store.data.focus != nil { Text("In progress").foregroundStyle(Palette.accentText) }
            else if let next = today.next { Text("Starts \(next.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))").foregroundStyle(Palette.text3) }
            else { Text("Nothing next").foregroundStyle(Palette.text3) }
        case .today:
            if today.overdue > 0 { Text("\(today.overdue) overdue").foregroundStyle(Palette.overdue) }
            else if today.needsAdjusting || !today.warnings.isEmpty { Text("Plan needs a look").foregroundStyle(Palette.accentText) }
            else if !today.todos.isEmpty { Text(today.todos.count == 1 ? "1 to-do" : "\(today.todos.count) to-dos").foregroundStyle(Palette.text3) }
            else { Text("All clear").foregroundStyle(Palette.text3) }
        case .week:
            if let over { Text("\(over) is over").foregroundStyle(Palette.accentText) }
            else { Text("7 days").foregroundStyle(Palette.text3) }
        }
    }

    /// First day this week whose planned study exceeds what fits, e.g. "Thu".
    private func overloadedDay(in plan: StudyPlan) -> String? {
        for offset in 1..<7 {
            let day = dayAdding(offset, to: dayStart(Date()))
            let planned = plan.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
            if planned > Planner.fullCapacity(data: store.data, on: day) { return day.formatted(.dateTime.weekday(.abbreviated)) }
        }
        return nil
    }

    private func pageDots(progress: CGFloat) -> some View {
        HStack(spacing: 6) {
            ForEach(HomePage.allCases, id: \.self) { item in
                let nearness = max(0, 1 - abs(CGFloat(item.rawValue) - progress))
                Capsule()
                    .fill(nearness > 0.5 ? Palette.text : Palette.lineStrong)
                    .frame(width: 6 + 12 * nearness, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\((page ?? .now).title), page \((page ?? .now).rawValue + 1) of \(HomePage.allCases.count)")
    }

    // MARK: Dock: Ask, or the running timer plus Ask

    @ViewBuilder private var dock: some View {
        HStack(spacing: 8) {
            if let focus = store.data.focus, let event = store.event(focus.eventID) {
                timerPill(focus: focus, event: event)
                askControl(compact: true)
            } else {
                askControl(compact: false)
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            LinearGradient(colors: [Palette.canvas.opacity(0), Palette.canvas], startPoint: .top, endPoint: .center)
                .frame(height: 110)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private func timerPill(focus: FocusSession, event: Deadline) -> some View {
        let tint = store.color(event.classID)
        return Button { store.presentFocusTimer = true } label: {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = Int(focus.seconds(at: context.date))
                let target = max(1, (focus.targetMinutes ?? 0) * 60)
                HStack(spacing: 10) {
                    ZStack {
                        Circle().stroke(.white.opacity(0.25), lineWidth: 3)
                        Circle().trim(from: 0, to: min(1, CGFloat(seconds) / CGFloat(target)))
                            .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 22, height: 22)
                    Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                        .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                        .foregroundStyle(.white)
                    Text(store.className(event.classID)).font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                }
                .padding(.leading, 14).padding(.trailing, 20)
                .frame(height: 52)
                .background(tint.field.mixed(with: .white, by: 0.08), in: Capsule())
                .shadow(color: .black.opacity(0.45), radius: 12, y: 8)
            }
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(focus.runningSince == nil ? "Paused session, \(store.className(event.classID))" : "Running session, \(store.className(event.classID))")
        .accessibilityHint("Opens the timer")
    }

    private func askControl(compact: Bool) -> some View {
        Group {
            if compact {
                Image(systemName: "mic.fill").font(.body.weight(.semibold)).frame(width: 52, height: 52)
            } else {
                Label("Ask", systemImage: "mic.fill").font(.body.weight(.semibold))
                    .padding(.leading, 18).padding(.trailing, 22).frame(height: 52)
            }
        }
        .foregroundStyle(Palette.text)
        .background(askPressed ? Palette.raised3.mixed(with: .white, by: 0.08) : Palette.raised3, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.lineStrong))
        .shadow(color: .black.opacity(0.45), radius: 12, y: 8)
        .scaleEffect(askPressed && !reduceMotion ? 0.97 : 1)
        .animation(.easeOut(duration: 0.12), value: askPressed)
        .contentShape(Capsule())
        .onTapGesture { openAssistant(listening: false) }
        .onLongPressGesture(minimumDuration: 0.4) {
            openAssistant(listening: true)
        } onPressingChanged: { askPressed = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ask StudyPlan")
        .accessibilityHint("Touch and hold to start speaking")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openAssistant(listening: false) }
        .accessibilityAction(named: "Ask by voice") { openAssistant(listening: true) }
    }

    // MARK: Hero: the one thing

    @ViewBuilder private func ambient(_ today: TodaySnapshot) -> some View {
        let tint: Color = {
            if let focus = store.data.focus, let event = store.event(focus.eventID) { return store.color(event.classID) }
            if let next = today.next, let event = store.event(next.eventID) { return store.color(event.classID) }
            return Palette.raised3
        }()
        LinearGradient(stops: [
            .init(color: tint.wash, location: 0),
            .init(color: tint.wash.mixed(with: Palette.canvas, by: 0.35), location: 0.5),
            .init(color: Palette.canvas, location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .frame(height: 620)
        .frame(maxHeight: .infinity, alignment: .top)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func hero(_ today: TodaySnapshot) -> some View {
        if let focus = store.data.focus, let event = store.event(focus.eventID) {
            activeHero(focus: focus, event: event)
        } else if let block = today.next, let event = store.event(block.eventID) {
            nextHero(block: block, event: event, now: today.now)
        } else {
            emptyHero(today)
        }
    }

    private func nextHero(block: StudyBlock, event: Deadline, now: Date) -> some View {
        let remaining = store.sessionRemaining(block)
        let topic = store.topicName(block)
        return VStack(alignment: .leading, spacing: 0) {
            Text(store.className(event.classID)).font(.headline).foregroundStyle(store.color(event.classID).onDark)
            Text(topic ?? event.title)
                .font(.system(size: 46, weight: .semibold)).tracking(-1.4)
                .lineSpacing(-4).foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.7)
                .padding(.top, 8)
            Text(topic == nil ? "\(event.kind.rawValue) \(dueText(event.date))" : "\(event.title), \(dueText(event.date))")
                .font(.body).foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            HStack(alignment: .firstTextBaseline) {
                Text(timeRange(block.date, block.end))
                    .font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit()
                    .foregroundStyle(Palette.text)
                Spacer()
                Text(relativeStart(block, now: now)).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accentText)
            }
            .padding(.top, 28)
            Button {
                store.startTimer(block)
                store.presentFocusTimer = true
            } label: {
                Label(remaining > 0 ? "Start \(shortMinutes(remaining)) session" : "Session complete", systemImage: "play.fill")
                    .font(.title3.weight(.semibold))
            }
            .buttonStyle(PrimaryButtonStyle(height: 60))
            .disabled(remaining == 0 || !sameDay(block.date, now))
            .padding(.top, 18)
            Button("Record time instead") { sheet = .log(block) }
                .buttonStyle(QuietButtonStyle(color: Palette.text2))
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
        .accessibilityElement(children: .contain)
    }

    private func activeHero(focus: FocusSession, event: Deadline) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.className(event.classID)).font(.headline).foregroundStyle(store.color(event.classID).onDark)
            Text(focus.topicID.flatMap { id in event.topics?.first { $0.id == id }?.name } ?? event.title)
                .font(.system(size: 46, weight: .semibold)).tracking(-1.4)
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.7)
                .padding(.top, 8)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = Int(focus.seconds(at: context.date)) / 60
                Text(focus.runningSince == nil ? "Paused at \(elapsed) of \(focus.targetMinutes ?? 0) min" : "In progress, \(elapsed) of \(focus.targetMinutes ?? 0) min")
                    .font(.body).monospacedDigit().foregroundStyle(Palette.text2)
            }
            .padding(.top, 10)
            Button { store.presentFocusTimer = true } label: {
                Label("Open timer", systemImage: "timer").font(.title3.weight(.semibold))
            }
            .buttonStyle(PrimaryButtonStyle(height: 60))
            .padding(.top, 28)
            Button(focus.runningSince == nil ? "Resume" : "Pause") { store.toggleTimer() }
                .buttonStyle(QuietButtonStyle())
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
    }

    @ViewBuilder private func emptyHero(_ today: TodaySnapshot) -> some View {
        let noClasses = store.data.classes.isEmpty
        let noGoals = !store.data.events.contains { $0.kind.needsStudy && store.data.remaining($0) > 0 }
        VStack(alignment: .leading, spacing: 0) {
            Text(noClasses ? "Start with your classes" : noGoals ? "Nothing to study yet" : "No more study today")
                .font(.system(size: 40, weight: .semibold)).tracking(-1.1)
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
            Group {
                if noClasses {
                    Text("Add each class with a color. Then add tests and quizzes, and StudyPlan spreads the study into your free time.")
                } else if noGoals {
                    Text("Add a test or quiz with a study goal and StudyPlan plans the sessions for you.")
                } else if let upcoming = today.upcoming, let event = store.event(upcoming.eventID) {
                    Text("Next session: \(store.className(event.classID)), \(dueText(upcoming.date)).")
                } else {
                    Text("Your plan has room today. Check your availability if that seems wrong.")
                }
            }
            .font(.body).foregroundStyle(Palette.text2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            Button {
                if noClasses { sheet = .plan(.classes) } else if noGoals { sheet = .addDeadline } else { go(to: .week) }
            } label: {
                Text(noClasses ? "Add a class" : noGoals ? "Add a test or quiz" : "See your week").font(.title3.weight(.semibold))
            }
            .buttonStyle(PrimaryButtonStyle(height: 60))
            .padding(.top, 28)
        }
    }

    // MARK: Day status and later sessions

    private func dayStatus(_ today: TodaySnapshot) -> some View {
        let total = today.studied + today.remaining
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Text("\(today.studied) of \(total) min").foregroundStyle(Palette.text).fontWeight(.semibold))\(Text(" recorded today").foregroundStyle(Palette.text2))")
                Spacer()
                Text("\(today.remaining) planned").foregroundStyle(Palette.text2)
            }
            .font(.subheadline).monospacedDigit()
            ProgressLine(value: total == 0 ? 0 : Double(today.studied) / Double(total))
        }
        .accessibilityElement(children: .combine)
    }

    private func laterToday(_ today: TodaySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Later today").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text2)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(today.later.enumerated()), id: \.element.id) { index, block in
                if index > 0 { Hairline() }
                SessionMenuRow(store: store, block: block) { sheet = .log($0) }
            }
        }
    }

    // MARK: Actions

    private func openAssistant(listening: Bool) {
        listenOnOpen = listening
        asking = true
    }

    private func replan() {
        if store.data.focus != nil { confirmingReplan = true } else { store.replan() }
    }

    @ViewBuilder private func sheetView(_ sheet: HomeSheet) -> some View {
        switch sheet {
        case .plan(let tab): PlanSheet(store: store, initialTab: tab)
        case .addDeadline:
            // From Week, a new deadline starts on the selected calendar day and class.
            if page == .week { EventEditor(store: store, initialDate: WeekPage.addDate(mode: weekMode, selectedDay: weekDay), preferredClass: weekClass) }
            else { EventEditor(store: store, initialDate: Date()) }
        case .addTodo: ChecklistTaskEditor(store: store)
        case .completed: CompletedTasksView(store: store)
        case .busy: BusyTodayView(store: store)
        case .recovery: VoicePlanReview(store: store)
        case .screenshot: ScreenshotImportView(store: store)
        case .insights: StudyInsightsView(store: store)
        case .review: WeeklyReviewView(store: store)
        case .log(let block): LogMinutesView(store: store, block: block)
        }
    }

    // MARK: Formatting

    private func relativeStart(_ block: StudyBlock, now: Date) -> String {
        if block.date <= now { return "Planned for now" }
        let minutes = Int(ceil(block.date.timeIntervalSince(now) / 60))
        return "Starts in \(shortMinutes(minutes))"
    }
}

/// "4:00 to 4:45 PM", dropping the first period when both times share it.
func timeRange(_ start: Date, _ end: Date) -> String {
    let calendar = Calendar.current
    let samePeriod = (calendar.component(.hour, from: start) < 12) == (calendar.component(.hour, from: end) < 12)
    let first = samePeriod
        ? start.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
        : start.formatted(date: .omitted, time: .shortened)
    return "\(first) to \(end.formatted(date: .omitted, time: .shortened))"
}

/// "today at 4:00 PM", "tomorrow at 8:15 AM", "Friday at 9:00 AM", or a date beyond a week.
func dueText(_ date: Date, now: Date = Date()) -> String {
    let time = date.formatted(date: .omitted, time: .shortened)
    if sameDay(date, now) { return "today at \(time)" }
    if sameDay(date, dayAdding(1, to: now)) { return "tomorrow at \(time)" }
    if sameDay(date, dayAdding(-1, to: now)) { return "yesterday at \(time)" }
    if date > now && date < dayAdding(7, to: dayStart(now)) { return "\(date.formatted(.dateTime.weekday(.wide))) at \(time)" }
    return "\(date.formatted(.dateTime.month(.abbreviated).day())) at \(time)"
}

// MARK: - Today page

struct TodayPage: View {
    @ObservedObject var store: StudyStore
    let today: TodaySnapshot
    let onSheet: (HomeSheet) -> Void
    let onReplan: () -> Void
    /// Items mid cross-off: drawn as done for a beat before they leave the list.
    @State private var finishing: Set<UUID> = []
    @State private var replannedAt: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if today.needsAdjusting { adjust }
            assignments
            checklist
            planSection
            recorded
            more
        }
        .padding(.horizontal, 24)
    }

    private var adjust: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeading("Adjust your plan")
            Text(today.missed.isEmpty
                 ? "Your availability or deadlines changed since this plan was made."
                 : "\(today.missed.count == 1 ? "1 planned session has" : "\(today.missed.count) planned sessions have") passed. Record time you studied, or move what is left.")
                .font(.body).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(today.missed.enumerated()), id: \.element.id) { index, block in
                if index > 0 { Hairline() }
                SessionMenuRow(store: store, block: block) { onSheet(.log($0)) }
            }
            Button { onSheet(.recovery) } label: {
                Label("Redistribute unfinished study", systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(TonalButtonStyle())
            .disabled(store.data.focus != nil)
            .padding(.top, 4)
        }
    }

    private var assignments: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelHeading(title: today.overdue > 0 ? "Assignments, \(today.overdue) overdue" : "Assignments") {
                Text("\(today.assignments.count) open").font(.subheadline).foregroundStyle(Palette.text3)
            }
            if today.assignments.isEmpty {
                Text("No unfinished assignments.").font(.body).foregroundStyle(Palette.text3).frame(minHeight: 44)
            }
            ForEach(Array(today.assignments.enumerated()), id: \.element.id) { index, event in
                let late = event.date < today.now
                VStack(spacing: 0) {
                    if index > 0 { Hairline().padding(.leading, 39) }
                    CrossOffRow(
                        title: event.title,
                        detail: Text("\(Text(store.className(event.classID)).foregroundStyle(store.color(event.classID).onDark).fontWeight(.medium))\(Text(late ? ", was due \(dueText(event.date, now: today.now))" : ", due \(dueText(event.date, now: today.now))").foregroundStyle(late ? Palette.overdue : Palette.text3))"),
                        tint: late ? Palette.overdue : Palette.lineStrong,
                        done: finishing.contains(event.id),
                        label: "Mark \(event.title) done"
                    ) { crossOff(event.id) { if store.event(event.id)?.assignmentDone == false { store.toggleAssignment(event.id) } } }
                }
                .transition(rowExit)
            }
        }
    }

    private var checklist: some View {
        let finished = (store.data.checklistTasks ?? []).filter(\.done).count
            + store.data.events.filter { $0.kind == .assignment && $0.assignmentDone }.count
        return VStack(alignment: .leading, spacing: 0) {
            PanelHeading(title: "Checklist") {
                Button("\(finished) done") { onSheet(.completed) }
                    .buttonStyle(QuietButtonStyle(color: Palette.text3))
                    .font(.subheadline)
                    .accessibilityLabel("Completed tasks, \(finished)")
            }
            ForEach(Array(today.todos.enumerated()), id: \.element.id) { index, task in
                VStack(spacing: 0) {
                    if index > 0 { Hairline().padding(.leading, 39) }
                    CrossOffRow(
                        title: task.title,
                        detail: Text(store.className(task.classID)).fontWeight(.medium)
                            .foregroundStyle(task.classID == nil ? Palette.text3 : store.color(task.classID).onDark),
                        done: finishing.contains(task.id),
                        label: "Complete \(task.title)"
                    ) { crossOff(task.id) { complete(task) } }
                }
                .transition(rowExit)
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        withAnimation(.easeInOut(duration: 0.25)) { store.data.checklistTasks?.removeAll { $0.id == task.id } }
                        store.save()
                    }
                }
            }
            Button { onSheet(.addTodo) } label: { Label("Add a to-do", systemImage: "plus") }
                .buttonStyle(QuietButtonStyle())
        }
    }

    private var planSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading("Plan")
            if today.warnings.isEmpty {
                Text("Every study goal fits before its deadline.").font(.body).foregroundStyle(Palette.text2)
            }
            ForEach(today.warnings, id: \.self) { warning in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.accentText).frame(width: 24)
                        .accessibilityLabel("Warning")
                    Text(warning).font(.body).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: 0) {
                PlanActionRow(
                    icon: replannedAt == nil ? "arrow.clockwise" : "checkmark",
                    title: "Replan from now",
                    detail: replannedAt == nil ? "Moves unfinished study into the time you have left" : "Updated. Sessions start from now.",
                    highlighted: true
                ) { replan() }
                Hairline().padding(.leading, 40)
                PlanActionRow(icon: "minus.circle", title: "Study less today", detail: "Lower today's budget; the rest moves to later days") { onSheet(.busy) }
                    .disabled(store.data.focus != nil)
                Hairline().padding(.leading, 40)
                PlanActionRow(icon: "eye", title: "Preview a fresh plan", detail: "See the next 7 days before changing anything") { onSheet(.recovery) }
                    .disabled(store.data.focus != nil)
            }
            .sensoryFeedback(.success, trigger: replannedAt) { _, new in new != nil }
        }
    }

    private func replan() {
        onReplan()
        guard store.data.focus == nil else { return }
        withAnimation(.snappy(duration: 0.25)) { replannedAt = Date() }
        let stamp = replannedAt
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if replannedAt == stamp { withAnimation(.easeOut(duration: 0.25)) { replannedAt = nil } }
        }
    }

    /// Fill the check and strike the title, hold a beat so the change registers, then remove the row.
    private func crossOff(_ id: UUID, commit: @escaping () -> Void) {
        guard !finishing.contains(id) else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.35)) { _ = finishing.insert(id) }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.3 : 0.75)) {
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.32)) {
                commit()
                _ = finishing.remove(id)
            }
        }
    }

    private var rowExit: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .opacity, removal: .opacity.combined(with: .move(edge: .leading)))
    }

    @ViewBuilder private var recorded: some View {
        let records = store.records(on: today.now)
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                PanelHeading("Recorded today")
                ForEach(records) { record in
                    HStack {
                        Text("\(Text("\(store.event(record.eventID).map { store.className($0.classID) } ?? "Study"), \(record.minutes) min").foregroundStyle(Palette.text))\(Text(" at \(record.date.formatted(date: .omitted, time: .shortened))").foregroundStyle(Palette.text3))")
                            .font(.body).monospacedDigit()
                        Spacer()
                        Button("Undo") { store.undoRecord(record.id) }
                            .buttonStyle(QuietButtonStyle())
                            .accessibilityLabel("Undo \(record.minutes) recorded minutes")
                    }
                }
            }
        }
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelHeading("More")
            moreRow("Import from a screenshot", icon: "text.viewfinder", sheet: .screenshot)
            Hairline()
            moreRow("Weekly review", icon: "chart.bar", sheet: .review)
            Hairline()
            moreRow("Study insights", icon: "chart.line.uptrend.xyaxis", sheet: .insights)
        }
    }

    private func moreRow(_ title: String, icon: String, sheet: HomeSheet) -> some View {
        Button { onSheet(sheet) } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 24).foregroundStyle(Palette.text3)
                Text(title).foregroundStyle(Palette.text)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.text3)
            }
            .font(.body)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func complete(_ task: ChecklistTask) {
        guard let index = store.data.checklistTasks?.firstIndex(where: { $0.id == task.id }) else { return }
        store.data.checklistTasks?[index].done = true
        store.save()
    }
}

/// A planned session with its two actions one tap away: start it now or record time for it.
struct SessionMenuRow: View {
    @ObservedObject var store: StudyStore
    let block: StudyBlock
    let onLog: (StudyBlock) -> Void

    var body: some View {
        if let event = store.event(block.eventID) {
            Menu {
                Button { store.startTimer(block); store.presentFocusTimer = true } label: { Label("Start now", systemImage: "play.fill") }
                    .disabled(store.data.focus != nil || store.sessionRemaining(block) == 0)
                Button { onLog(block) } label: { Label("Record time", systemImage: "square.and.pencil") }
                    .disabled(store.data.focus != nil || store.sessionRemaining(block) == 0)
            } label: {
                HStack(spacing: 12) {
                    Capsule().fill(store.color(event.classID)).frame(width: 3, height: 26)
                    Text(block.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                        .font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.text)
                        .frame(width: 52, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.topicName(block) ?? event.title).font(.body).foregroundStyle(Palette.text).lineLimit(1)
                        Text(store.className(event.classID)).font(.subheadline).foregroundStyle(Palette.text3)
                    }
                    Spacer(minLength: 8)
                    Text("\(block.minutes) min").font(.subheadline).monospacedDigit().foregroundStyle(Palette.text3)
                }
                .frame(minHeight: 56)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
                .accessibilityHint("Shows options to start now or record time")
            }
            .buttonStyle(.plain)
        }
    }
}

/// A checkable row whose title is struck through from left to right when completed.
struct CrossOffRow: View {
    let title: String
    let detail: Text
    var tint: Color = Palette.lineStrong
    let done: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            CheckCircleButton(done: done, tint: tint, label: label, action: action)
                .padding(.leading, -11)
                .sensoryFeedback(.success, trigger: done) { _, new in new }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body)
                    .foregroundStyle(done ? Palette.text3 : Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .overlay(alignment: .leading) {
                        // A struck copy of the title, revealed left to right like a pen stroke.
                        Text(title).font(.body)
                            .foregroundStyle(.clear)
                            .strikethrough(true, color: Palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                            .mask(alignment: .leading) {
                                GeometryReader { proxy in
                                    Rectangle().frame(width: done ? proxy.size.width : 0)
                                }
                            }
                            .accessibilityHidden(true)
                    }
                detail.font(.subheadline).opacity(done ? 0.5 : 1)
            }
            .padding(.top, 11)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

/// One plan action: icon, what it does, and a one-line consequence.
struct PlanActionRow: View {
    let icon: String
    let title: String
    let detail: String
    var highlighted = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(highlighted ? Palette.accentText : Palette.text2)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(enabled ? Palette.text : Palette.text3)
                    Text(detail).font(.subheadline).foregroundStyle(Palette.text3)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.text3)
                    .opacity(highlighted ? 0 : 1)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
    }
}
