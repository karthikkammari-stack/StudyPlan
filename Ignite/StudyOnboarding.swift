import SwiftUI
import GoogleSignInSwift

/// Kept independent of SwiftUI so first-launch and returning-user behavior can be checked.
enum StudyLaunchStage: Equatable { case restoring, signIn, planSetup, schoolSetup, walkthrough, app }
enum StudyLaunchPolicy {
    static func stage(authResolved: Bool, signedIn: Bool, preparingPlan: Bool, needsPlanChoice: Bool, hasConflict: Bool, completedTour: Bool, runningTimer: Bool, localOnly: Bool = false, needsSchoolSetup: Bool = false) -> StudyLaunchStage {
        // An existing timer remains reachable while an upgraded app restores authentication.
        if runningTimer { return .app }
        guard authResolved else { return .restoring }
        guard signedIn || localOnly else { return .signIn }
        if preparingPlan { return .restoring }
        if needsPlanChoice || hasConflict { return .planSetup }
        if signedIn && needsSchoolSetup { return .schoolSetup }
        return completedTour ? .app : .walkthrough
    }
    static func needsAutomaticTour(presentedBefore: Bool, accountCompleted: Bool) -> Bool {
        !presentedBefore && !accountCompleted
    }
    static func completionKey(accountID: String) -> String { "studyplan.walkthrough.v1." + accountID }
}

enum StudySchoolSource: String, Identifiable {
    case canvas, classroom, later
    var id: String { rawValue }
    static func key(accountID: String?) -> String { "ignite.schoolPlatform.v1." + (accountID ?? "local") }
    static func saved(accountID: String?) -> Self? {
        UserDefaults.standard.string(forKey: key(accountID: accountID)).flatMap(Self.init(rawValue:))
    }
    static func save(_ source: Self, accountID: String?) {
        UserDefaults.standard.set(source.rawValue, forKey: key(accountID: accountID))
    }
}

struct StudyLaunchView: View {
    @ObservedObject private var account = StudyAccount.shared
    @AppStorage("studyplan.localOnly") private var localOnly = false
    @ObservedObject private var store = StudyStore.shared
    @AppStorage("studyplan.walkthrough.change") private var completionChange = 0
    @State private var schoolSetupFinishedFor: String?
    @State private var needsTourThisLaunch: Bool = {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "studyplan.walkthrough.presented") { return false }
        if let id = defaults.string(forKey: "studyplanLocalAccount"),
           defaults.bool(forKey: StudyLaunchPolicy.completionKey(accountID: id)) {
            defaults.set(true, forKey: "studyplan.walkthrough.presented")
            return false
        }
        return true
    }()
    private var stage: StudyLaunchStage {
        _ = completionChange
        let accountCompleted = UserDefaults.standard.bool(forKey: StudyLaunchPolicy.completionKey(accountID: account.accountIdentifier ?? "local"))
        let finished = !StudyLaunchPolicy.needsAutomaticTour(presentedBefore: !needsTourThisLaunch, accountCompleted: accountCompleted)
        let id = account.accountIdentifier
        let needsSchoolSetup = account.hasGoogleProvider && id != nil && schoolSetupFinishedFor != id
            && StudySchoolSource.saved(accountID: id) == nil
        return StudyLaunchPolicy.stage(authResolved: account.authResolved, signedIn: account.signedIn, preparingPlan: account.preparingPlan,
            needsPlanChoice: account.needsPlanChoice || account.deletionRequested, hasConflict: account.hasConflict, completedTour: finished, runningTimer: store.data.focus != nil && !account.deletionRequested, localOnly: localOnly, needsSchoolSetup: needsSchoolSetup)
    }
    var body: some View {
        Group {
            switch stage {
            case .restoring:
                VStack(spacing: 20) {
                    StudyWelcomeMark().frame(width: 72, height: 72)
                    ProgressView().tint(ReferenceStyle.orange)
                    Text(account.signedIn ? "Opening your study plan…" : "Getting your space ready…")
                        .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            case .signIn: StudyWelcomeView()
            case .planSetup:
                VStack(spacing: 0) {
                    Text("Your workspace").font(.title.weight(.bold)).padding(.top, 24)
                    StudyAccountView()
                }
            case .schoolSetup:
                NavigationStack {
                    StudySchoolSourceView(store: store, accountID: account.accountIdentifier) {
                        schoolSetupFinishedFor = account.accountIdentifier
                    }
                }.id(account.accountIdentifier)
            case .walkthrough:
                StudyWalkthroughView {
                    let id = account.accountIdentifier ?? "local"
                    UserDefaults.standard.set(true, forKey: StudyLaunchPolicy.completionKey(accountID: id))
                    UserDefaults.standard.removeObject(forKey: "studyplan.walkthrough.step." + id)
                    needsTourThisLaunch = false
                    completionChange += 1
                }.id(account.accountIdentifier)
                    .onAppear {
                        // Persist on presentation, so closing the app mid-tour
                        // doesn't force a walkthrough on the next launch.
                        UserDefaults.standard.set(true, forKey: "studyplan.walkthrough.presented")
                    }
            case .app: ContentView()
            }
        }
        .background(ReferenceStyle.canvas).foregroundStyle(ReferenceStyle.text.opacity(0.92))
        .preferredColorScheme(IgniteAppearance.shared.scheme).buttonStyle(.plain).tint(ReferenceStyle.orange)
        .task { account.start() }
        .onChange(of: account.accountIdentifier) { _, id in
            if let id, UserDefaults.standard.bool(forKey: StudyLaunchPolicy.completionKey(accountID: id)) {
                UserDefaults.standard.set(true, forKey: "studyplan.walkthrough.presented")
                needsTourThisLaunch = false
            }
        }
    }
}

private struct StudyWelcomeMark: View {
    var body: some View {
        Image(IgniteAppearance.shared.theme.brandImage).resizable().scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
    }
}

private struct StudyWelcomeView: View {
    @AppStorage("studyplan.localOnly") private var localOnly = false
    @ObservedObject private var account = StudyAccount.shared
    @State private var privacy = false
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack(spacing: 12) {
                        StudyWelcomeMark().frame(width: 44, height: 44)
                        Text("Ignite").font(.headline)
                        Spacer()
                        Text("Study workspace").font(.caption).foregroundStyle(ReferenceStyle.muted)
                    }.padding(.top, 18)
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Your school day,\norganized.")
                            .font(.system(.largeTitle, design: .default, weight: .bold)).tracking(-1.2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Deadlines, study sessions, and tasks. Together.")
                            .font(.body).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    StudyTourPreview(kind: .today).frame(maxWidth: 440).frame(maxWidth: .infinity)
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "lock.shield").font(.title3).foregroundStyle(ReferenceStyle.orange)
                        Text("Your calendars, tasks, and progress stay together.")
                            .font(.subheadline).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(.horizontal, 24).padding(.bottom, 24)
            }.scrollIndicators(.hidden)
            VStack(spacing: 14) {
                StudyAppleSignInButton(account: account)
                StudyGoogleSignInButton(account: account)
                if account.working { ProgressView("Connecting securely…").font(.caption).tint(ReferenceStyle.orange) }
                Button("Continue on this iPhone only") { localOnly = true }
                    .buttonStyle(ReferenceSecondaryButtonStyle()).frame(minHeight: 44)
                Text("Sign in for private syncing, or keep your plan on this iPhone without an account.")
                    .font(.caption).foregroundStyle(ReferenceStyle.muted).multilineTextAlignment(.center)
                Button("How your data is used") { privacy = true }
                    .buttonStyle(ReferenceSecondaryButtonStyle()).frame(minHeight: 44)
            }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 12)
                .background(ReferenceStyle.canvas)
        }
        .alert("Sign-in", isPresented: Binding(get: { account.message != nil }, set: { if !$0 { account.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(account.message ?? "") }
        .sheet(isPresented: $privacy) {
            NavigationStack { PrivacyInfoView().referenceReadHeader("Your privacy") { privacy = false } }
                .presentationBackground(ReferenceStyle.sheet)
        }
    }
}

enum StudyTourKind: String, CaseIterable {
    case navigation, today, calendar, deadlines, readiness, checklist, deletion, availability, replan, timer, generalStudy, imports, assistant, review, notifications, settings
}

private struct StudyTourStep {
    let kind: StudyTourKind
    let eyebrow: String
    let title: String
    let detail: String
    let tip: String
    static let all: [StudyTourStep] = [
        .init(kind: .navigation, eyebrow: "Everything has a home", title: "Today, Tasks, Calendar, and Plan", detail: "Today shows your next session. Tasks holds assignments and checklists. Calendar shows your dates. Plan organizes availability, calendars, and progress. Swipe left or right to change tabs.", tip: "Swipe between pages or use the bottom bar. Open Ask on Today and Settings from Plan."),
        .init(kind: .today, eyebrow: "A calmer start", title: "Starting a session", detail: "Today keeps your next session, recorded progress, and later study together. The page scrolls normally; all your to-dos live in Tasks.", tip: "Start the suggested session, record time instead, or choose Study a class for practice without a deadline."),
        .init(kind: .calendar, eyebrow: "See the bigger picture", title: "Calendars and dates", detail: "Switch between Week and Month. Tap a day to select it, then Add item—or use the plus beside a week-view day. Filter one calendar or see them all together.", tip: "Open Calendar from the bottom bar. Plan → Calendars manages names and colors; the Settings gear handles connections. Google Calendar offers a one-time read-only connection after Google sign-in. Busy events adjust your study plan on the next successful check; checks run while open and when iOS allows in the background."),
        .init(kind: .deadlines, eyebrow: "Add what’s coming", title: "Tests, quizzes, assignments, and events", detail: "Add a test, quiz, assignment, or event. For tests and quizzes, choose the date and your total study goal—even zero minutes. Add topics if you want a more detailed plan.", tip: "Assignments become due-date tasks. Timed events block out study time and can repeat daily, on weekdays, weekly, every two weeks, monthly, or yearly through an end date. Edit one occurrence or this and following events."),
        .init(kind: .readiness, eyebrow: "Learn first. Review next.", title: "Study readiness", detail: "Open Plan → Study readiness to set when preparation begins. Mark material ready, choose a date, or wait for earlier coursework. Assignments unlock study when you mark them complete; earlier tests and quizzes use their scheduled date.", tip: "New tests and quizzes start with material learned. In the event editor, Expand Finish preparation in an existing event and use Mark ready, then Save changes, to stop remaining preparation; Resume preparation restores it. Recorded time is preserved. Zero-minute goals stay on the calendar without study sessions."),
        .init(kind: .checklist, eyebrow: "The small things count", title: "Checklist tasks", detail: "Open Tasks to add quick to-dos to a class or keep them personal. Tap a task’s text to edit it. Checklist tasks stay off the calendar and need no study estimate.", tip: "Tap the circle to finish a task, its text or options to edit, or swipe left to delete. Long titles use a compact preview; open the editor to see the complete name. Completed keeps your history. Choose Repeats in the task editor for daily, weekday, weekly, monthly, or yearly tasks; the next occurrence appears when due."),
        .init(kind: .deletion, eyebrow: "Keep it tidy", title: "Deleting items", detail: "Swipe left on calendars, events, tasks, study windows, or recorded time to reveal Delete. Confirm before removing an item. Completing a task keeps a history; deleting removes it.", tip: "Swipe right or tap a revealed row to close Delete. Opening an editor or changing tabs also closes it. Deleted Canvas events stay hidden from automatic imports. Select one in manual review if you want to restore it."),
        .init(kind: .availability, eyebrow: "Make the plan fit you", title: "Daily availability", detail: "Set each day’s study budget up to 24 hours, then add Focus, Light, Reserve, or Unavailable windows. Change one date when your usual routine doesn’t fit.", tip: "Focus is preferred. Light allows up to 20 minutes per day. Reserve helps when a goal won’t otherwise fit; Unavailable blocks study. Use the wheels or Type exact minutes, or choose a flexible daily budget."),
        .init(kind: .replan, eyebrow: "Life happens", title: "Replanning unfinished study", detail: "Open Plan → Availability to replan from now, study less today, or preview a new schedule. Recorded time stays saved. Unfinished goals move into free time; Plan notes explains any minutes that cannot fit before the deadline.", tip: "Each test or quiz keeps its own remaining goal: recorded minutes reduce that goal, and unfinished work is redistributed before its deadline. A running session anchors later sessions. Review Plan notes if your available time cannot fit everything."),
        .init(kind: .timer, eyebrow: "One session at a time", title: "Using the timer", detail: "Start a deadline session or choose Study a class for general practice without an event. General minutes count toward your daily budget and history; choose goals in the session editor to credit them too. The timer continues when the screen locks and stops at its planned goal.", tip: "Pause, resume, finish and save, or discard from the timer. Swipe down to close the timer without stopping your session. Use the running-session bar on any tab to return. Type minutes to record work manually. Lock Screen Live Activity controls are available on supported devices; iOS may require unlocking for some actions."),
        .init(kind: .generalStudy, eyebrow: "Practice, on your terms", title: "General class study", detail: "Choose Study a class on Today, select a calendar, and set a session length. General study uses the same pause, resume, save, widget, and Lock Screen controls as deadline sessions.", tip: "These minutes appear in your class history and use your daily budget. Optionally select assignments, quizzes, or tests for that class to split saved minutes toward their goals. Each minute is counted once; extra time stays as general study. Plan → Progress keeps recorded time and undo together."),
        .init(kind: .imports, eyebrow: "Less typing", title: "Canvas importing", detail: "Connect Canvas once. Ignite checks for new events on opening and every minute while open; iOS controls background checks. Already imported events are skipped automatically; use manual review to update them. Matching courses use your existing calendars, unmatched coursework shares Canvas, and clubs use Extracurriculars. Import reviews use quick switches and a separate detail editor. Screenshots can also be scanned and reviewed.", tip: "Import immediately, including date-only events. Reviewing dates and times is optional for coursework. Tap Review for types, times, or goals; the switch includes or excludes an item. Feed descriptions appear in Edit event when available. This is feed syncing, not instant push."),
        .init(kind: .imports, eyebrow: "Capture from a screenshot", title: "Screenshot importing", detail: "Use Calendar’s import menu for Google Classroom (Google permission required), Canvas, or screenshots. Classroom imports are reviewed manually, skip turned-in work, and exclude items without deadlines. Use Tasks’ capture menu to select a screenshot. Review the extracted text, event type, calendar, and dates before saving. Online interpretation uses the AI connection and sends the selected extracted text rather than the image.", tip: "Canvas uses your private calendar feed link from Settings → Canvas calendar. Keep it private. Review imported dates, study goals, and readiness; a calendar feed does not guarantee a full list of topics to study."),
        .init(kind: .assistant, eyebrow: "Just ask", title: "Asking the assistant", detail: "Tap Ask on Today to type or speak. Check deadlines, add tasks and calendar blocks, adjust availability, or control your timer. Online AI accepts longer requests and shows a combined preview before applying changes. Calendar additions stay in Ignite; connected Google calendars are read-only.", tip: "Online AI is available to signed-in Ignite users who enable it. No personal AI subscription, API key, or shared connection key is needed. Basic planning commands work locally. Apple’s on-device language model is also available on supported iPhones with Apple Intelligence enabled and its model downloaded. Enable it in AI connection; it needs no AI account and keeps these requests on your device. Unsupported devices retain local commands and optional online AI."),
        .init(kind: .assistant, eyebrow: "Set up online AI", title: "Online AI setup", detail: "Sign in with Apple or Google in Settings → Accounts & connections. Open Settings → AI connection, read the sharing details, and turn on Allow online AI. Return to Ask to type a request or hold the microphone to speak. Allow microphone and speech recognition when prompted.", tip: "The current assistant uses Meta Llama through Cloudflare. Internet access is required. Account and network request limits and the service allowance apply; if unavailable, use local commands or manual planning."),
        .init(kind: .assistant, eyebrow: "Choose what you share", title: "Assistant context and privacy", detail: "In Ask, tap the status menu → Assistant options to enable Share schedule context with AI for personalized answers about your saved deadlines, tasks, sessions, timer, and budget. You can also enable Read replies aloud. Without context, the assistant has less information about your plan.", tip: "Online requests send your words and calendar names to the service. It cannot browse your Canvas account or other apps. Review every proposed change. Use Clear conversation in Ask’s menu, or disable online AI in Settings anytime."),
        .init(kind: .review, eyebrow: "Progress you can see", title: "Progress and recorded time", detail: "Open Plan → Progress for Weekly review, Study-time insights, and Sessions & recorded time. Compare planned and recorded work. Use what actually happened to make the next week more realistic.", tip: "Sessions & recorded time lists planned sessions and saved work, including class-only practice. Undo incorrect records. Study-time insights suggests a daily budget from recorded history; review and apply it to selected days."),
        .init(kind: .notifications, eyebrow: "A reminder that helps", title: "Daily reminders", detail: "Choose your daily reminder time in Settings → Notifications. Include a task preview, then touch and hold a reminder to expand its plan card and actions. View today’s plan or snooze for 15 minutes.", tip: "Tap a reminder to open Today; touch and hold for the themed plan card, View today’s plan, and Snooze. Send a preview to test it. Allow Lock Screen and banners in iPhone Settings; Focus, Silent mode, and preview settings affect delivery."),
        .init(kind: .timer, eyebrow: "Outside the app", title: "Widgets and Lock Screen", detail: "Touch and hold your iPhone Home Screen, choose Edit → Add Widget, then find Ignite. The widget shows your next task, remaining daily study minutes, and assignments due or overdue. Start a session in the app to show its Live Activity on the Lock Screen when supported and enabled.", tip: "Widgets refresh on iOS’s schedule. Open Ignite after changing your plan to refresh its shared summary. The timer uses elapsed time, so locking the screen does not lose your session."),
        .init(kind: .settings, eyebrow: "You’re in control", title: "Accounts and settings", detail: "Your Apple or Google sign-in normally restores when you reopen the app. Manage your account, private sync, Canvas and AI connections, privacy, and support in Settings. Every settings row is tappable across its whole width. Your plan also saves on this iPhone. Appearance offers Light, Dark, or System mode and four color themes with matching app icons.", tip: "Use Accounts & connections to sign out or delete your account and synced plan. Privacy policy explains data use; Contact support opens email. The tour appears on the first visit and can be replayed from Settings → App walkthrough. Sign-out or revoked access may require signing in again.")
    ]
}

private struct StudyTourChapter {
    let title: String
    let detail: String
    let kinds: [StudyTourKind]
    static let all: [StudyTourChapter] = [
        .init(title: "Today", detail: "Today shows what’s next. Start a session, or study any class at your own pace.", kinds: [.today, .navigation, .timer, .generalStudy]),
        .init(title: "Tasks and calendar", detail: "Keep deadlines in Calendar and quick to-dos in Tasks. Connect your school calendar to bring dates in.", kinds: [.calendar, .imports, .deadlines, .checklist, .deletion]),
        .init(title: "Availability", detail: "Choose when you’re free and how much to study. Your remaining work adjusts when life changes.", kinds: [.availability, .readiness, .replan, .review]),
        .init(title: "Assistant", detail: "Type or speak to plan your week. Review proposed changes before applying them. Find the full guide in Settings.", kinds: [.assistant, .notifications, .settings])
    ]
    var topics: [StudyTourStep] { kinds.flatMap { kind in StudyTourStep.all.filter { $0.kind == kind } } }
    var helpTitle: String {
        switch kinds.first {
        case .today: "Sessions, timers, and recorded time"
        case .calendar: "Deadlines, imports, and checklists"
        case .availability: "Budgets, readiness, and replanning"
        default: "Commands, setup, and privacy"
        }
    }
}

private struct StudyFeatureGuide: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(StudyTourStep.all.enumerated()), id: \.offset) { _, topic in
                    if query.isEmpty || (topic.title + topic.detail + topic.tip).localizedCaseInsensitiveContains(query) {
                        ReferenceGuideDisclosure(title: topic.title) {
                            Text(topic.detail).padding(.vertical, 6)
                            Text(topic.tip).foregroundStyle(ReferenceStyle.muted).padding(.bottom, 8)
                        }.listRowBackground(ReferenceStyle.sheet)
                    }
                }
            }.searchable(text: $query, prompt: "Find a feature")
                .scrollContentBackground(.hidden).background(ReferenceStyle.canvas)
                .navigationTitle("App guide").navigationBarTitleDisplayMode(.inline)
                .referenceReadHeader("App guide", close: { dismiss() })
        }.tint(ReferenceStyle.orange).preferredColorScheme(IgniteAppearance.shared.scheme).buttonStyle(.plain)
    }
}

private enum StudyTourHelp: Identifiable {
    case all, chapter(Int)
    var id: String {
        switch self {
        case .all: "all"
        case .chapter(let index): "chapter-\(index)"
        }
    }
}

/// Optional task-specific instructions, kept outside the short introduction.
private struct StudyChapterHelp: View {
    let chapter: StudyTourChapter
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(Array(chapter.topics.enumerated()), id: \.offset) { index, topic in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(topic.title).font(.headline).accessibilityAddTraits(.isHeader)
                            Text(topic.detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            Text(topic.tip).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if index < chapter.topics.count - 1 { Divider() }
                    }
                }.padding(24)
            }.background(ReferenceStyle.canvas).foregroundStyle(ReferenceStyle.text)
                .referenceReadHeader(chapter.title + " guide") { dismiss() }
        }.preferredColorScheme(IgniteAppearance.shared.scheme)
    }
}

struct StudyWalkthroughView: View {
    let onComplete: () -> Void
    private let resumeKey: String?
    @State private var index: Int
    @State private var help: StudyTourHelp?
    @AccessibilityFocusState private var titleFocused: Bool
    init(resumeKey: String? = nil, onComplete: @escaping () -> Void) {
        self.resumeKey = resumeKey
        self.onComplete = onComplete
        let saved = resumeKey.map { UserDefaults.standard.integer(forKey: $0) } ?? 0
        _index = State(initialValue: min(max(saved, 0), StudyTourChapter.all.count - 1))
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var step: StudyTourChapter { StudyTourChapter.all[index] }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("App guide") { help = .all }.buttonStyle(ReferenceSecondaryButtonStyle())
                Spacer(minLength: 8)
                Button("Skip", action: onComplete)
                    .buttonStyle(ReferenceSecondaryButtonStyle()).frame(minHeight: 44)
            }.padding(.horizontal, 24).padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    StudyTourPreview(kind: step.kinds[0]).id(index)
                        .frame(maxWidth: 440).frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(step.title).font(.system(.largeTitle, weight: .bold)).tracking(-0.8)
                            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
                        Text(step.detail).font(.body).foregroundStyle(ReferenceStyle.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Button { help = .chapter(index) } label: {
                            HStack(spacing: 10) {
                                Text(step.helpTitle).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                            }.foregroundStyle(ReferenceStyle.text).frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHint("Opens detailed instructions for this topic")
                    }

                }.padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 24)
                    .id(index)
            }.scrollIndicators(.hidden)
            VStack(spacing: 14) {
                HStack {
                    Text("\(index + 1) of \(StudyTourChapter.all.count)").font(.caption.monospacedDigit()).foregroundStyle(ReferenceStyle.muted)
                    Spacer()
                    HStack(spacing: 5) {
                        ForEach(StudyTourChapter.all.indices, id: \.self) { dot in
                            Capsule().fill(dot == index ? ReferenceStyle.orange : ReferenceStyle.line)
                                .frame(width: dot == index ? 18 : 5, height: 5)
                        }
                    }.accessibilityHidden(true)
                }
                HStack(spacing: 12) {
                    Button { move(-1) } label: {
                        Image(systemName: "arrow.left").font(.headline).frame(width: 50, height: 50)
                            .background(ReferenceStyle.raised, in: Circle())
                    }.buttonStyle(.plain).disabled(index == 0).opacity(index == 0 ? 0.3 : 1).accessibilityLabel("Previous step")
                    Button { advance() } label: {
                        HStack { Text(index == StudyTourChapter.all.count - 1 ? "Start planning" : "Next"); Image(systemName: "arrow.right") }.frame(maxWidth: .infinity)
                    }.buttonStyle(ReferencePrimaryButton())
                }
                if index < StudyTourChapter.all.count - 1 {
                    Button("Skip this step") { advance() }.buttonStyle(ReferenceSecondaryButtonStyle()).frame(minHeight: 44)
                }
            }.padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 12).background(ReferenceStyle.canvas)
        }
        .background(ReferenceStyle.canvas).foregroundStyle(ReferenceStyle.text.opacity(0.92)).preferredColorScheme(IgniteAppearance.shared.scheme).buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: index)
        .sheet(item: $help) { destination in
            switch destination {
            case .all: StudyFeatureGuide()
            case .chapter(let chapter): StudyChapterHelp(chapter: StudyTourChapter.all[chapter])
            }
        }
        .onChange(of: index) { _, value in
            if let resumeKey { UserDefaults.standard.set(value, forKey: resumeKey) }
            titleFocused = true
        }
    }
    private func move(_ amount: Int) { index = min(max(index + amount, 0), StudyTourChapter.all.count - 1) }
    private func advance() { if index == StudyTourChapter.all.count - 1 { onComplete() } else { move(1) } }
}

/// Animated, non-interactive previews: no real events, records, or settings are changed.
private struct StudyTourPreview: View {
    let kind: StudyTourKind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var active = false
    private var animate: Bool { !reduceMotion && scenePhase == .active }
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            content.contentTransition(.opacity).frame(maxWidth: .infinity, minHeight: 165, alignment: .topLeading)
        }.padding(20).background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ReferenceStyle.line.opacity(0.65)))
            .accessibilityElement(children: .ignore).accessibilityLabel("Animated preview of " + kind.rawValue)
            .task(id: animate) {
                guard animate else { active = false; return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(3)) } catch { break }
                    withAnimation(.easeInOut(duration: 0.65)) { active.toggle() }
                }
            }
    }
    @ViewBuilder private var content: some View {
        switch kind {
        case .navigation:
            VStack(alignment: .leading, spacing: 16) {
                miniHeader("Your workspace", symbol: "square.grid.2x2")
                Text(active ? "Checklist and assignments, in Tasks." : "Your next session, in Today.").font(.title3.weight(.semibold))
                row(active ? "Checklist & assignments" : "Next study session", symbol: active ? "checklist" : "timer", trailing: active ? "3 tasks" : "25 min")
                HStack(spacing: 5) {
                    chip("Today", selected: !active)
                    chip("Tasks", selected: active)
                    chip("Calendar", selected: false)
                    chip("Plan", selected: false)
                }
                Text("Swipe between tabs · Ask on Today").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
        case .generalStudy:
            VStack(alignment: .leading, spacing: 14) {
                miniHeader("Study a class", symbol: "book.closed")
                row("Calendar", symbol: "circle.fill", trailing: "Chemistry")
                row("Session length", symbol: "timer", trailing: "25 min")
                pill(active ? "Pause session" : "Start study session", symbol: active ? "pause.fill" : "play.fill", highlighted: true)
                row("Class history", symbol: "clock.arrow.circlepath", trailing: active ? "+12 min" : "Ready")
                Text("No event required. Test goals stay separate.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
        case .today:
            VStack(alignment: .leading, spacing: 12) {
                miniHeader("Today", symbol: "sun.max")
                Text("A little focus.\nA lot of progress.").font(.title2.weight(.semibold)).tracking(-0.5)
                Text("Calculus · 4:00 PM–4:30 PM").font(.caption).foregroundStyle(ReferenceStyle.muted)
                pill("Start 30 min session", symbol: "play.fill", highlighted: true)
                HStack { Text("Daily study target"); Spacer(); Text(active ? "30 / 60 min" : "15 / 60 min") }.font(.caption2).foregroundStyle(ReferenceStyle.muted)
                progress(active ? 0.5 : 0.25)
            }
        case .calendar:
            VStack(alignment: .leading, spacing: 12) {
                miniHeader("Your week", symbol: "calendar")
                HStack(spacing: 6) { chip("All calendars", selected: !active); chip("Calculus", selected: active); chip("Clubs", selected: false) }
                ForEach(0..<3) { day in
                    HStack(spacing: 12) {
                        Text(["MON", "TUE", "WED"][day]).font(.caption2).foregroundStyle(ReferenceStyle.muted).frame(width: 32)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(["Quiz · Derivatives", "HW6A", "Club meeting"][day]).font(.caption.weight(.medium))
                            Text(["9:00 AM", "Due 11:59 PM", "4:00 PM"][day]).font(.caption2).opacity(0.6)
                        }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background([Color.orange, .mint, .purple][day].opacity(0.17), in: RoundedRectangle(cornerRadius: 10))
                            .opacity(active && day != 0 ? 0.25 : 1)
                    }
                }
            }
        case .deadlines:
            VStack(alignment: .leading, spacing: 14) {
                miniHeader("New deadline", symbol: "calendar.badge.plus")
                HStack(spacing: 7) { chip("Test", selected: !active); chip("Quiz", selected: active); chip("Task", selected: false) }
                Text("Unit 3 review").font(.title3.weight(.semibold))
                row("Due Friday", symbol: "calendar", trailing: "9:00 AM")
                row("Study goal", symbol: "clock", trailing: active ? "45 min" : "30 min")
                pill("Add to plan", symbol: "plus", highlighted: true)
            }
        case .readiness:
            VStack(alignment: .leading, spacing: 13) {
                miniHeader("Study readiness", symbol: "checkmark.circle")
                row("Chapter 4 homework", symbol: active ? "checkmark.circle.fill" : "circle", trailing: active ? "Complete" : "To do")
                row("Chapter 4 test", symbol: "doc.text", trailing: active ? "Ready" : "On hold")
                pill(active ? "Study unlocked" : "After earlier coursework", symbol: active ? "lock.open" : "lock", highlighted: active)
                Text("Learn it first. Then make room to review.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
        case .deletion:
            VStack(alignment: .leading, spacing: 16) {
                miniHeader("Swipe left to tidy up", symbol: "hand.draw")
                ZStack(alignment: .trailing) {
                    Label("Delete", systemImage: "trash").font(.caption.bold()).foregroundStyle(ReferenceStyle.text).padding(16).background(.red.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
                    row("Old assignment", symbol: "doc.text", trailing: "›").padding(16)
                        .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 12)).offset(x: active ? -90 : 0)
                }.clipped()
                pill("Confirm before removing", symbol: "checkmark.shield", highlighted: false)
                Text("Complete tasks to keep them in history.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
        case .notifications:
            VStack(alignment: .leading, spacing: 13) {
                miniHeader("Your study plan", symbol: "bell.badge")
                row("Daily reminder", symbol: "clock", trailing: active ? "6:30 PM" : "5:00 PM")
                checklistRow("Review Chemistry", subtitle: "25 min · Today", done: false)
                checklistRow("Finish the outline", subtitle: "Seminar · Due today", done: false)
                HStack { pill("View plan", symbol: "arrow.up.right", highlighted: active); pill("Snooze 15 min", symbol: "clock.arrow.circlepath", highlighted: false) }
            }
        case .checklist:
            VStack(alignment: .leading, spacing: 14) {
                miniHeader("Tasks · Checklist", symbol: "checklist")
                checklistRow(active ? "Finish the revised outline" : "Finish the outline", subtitle: active ? "Edited · Seminar" : "Tap the text or pencil to edit", done: false)
                checklistRow("Bring a calculator", subtitle: "Calculus", done: false)
                checklistRow("Return library book", subtitle: "Personal", done: false)
                HStack { chip(active ? "1 completed" : "Completed", selected: active); Spacer() }
            }
        case .availability:
            VStack(alignment: .leading, spacing: 10) {
                miniHeader("Make room for study", symbol: "slider.horizontal.3")
                HStack { Text("Tuesday’s budget").font(.caption); Spacer(); Text(active ? "1 h 30 min" : "1 h 00 min").font(.caption.bold()).foregroundStyle(ReferenceStyle.orange) }
                window("Focus", time: "3:30–5:00", tint: ReferenceStyle.orange, bright: true)
                window("Unavailable", time: "5:00–6:00", tint: .gray, bright: false)
                HStack(spacing: 8) { window("Light", time: "6:00–7:00", tint: .brown, bright: false); window("Reserve", time: "7:00–8:00", tint: .orange, bright: false) }
            }
        case .replan:
            VStack(alignment: .leading, spacing: 13) {
                miniHeader("There’s room to reset", symbol: "arrow.triangle.2.circlepath")
                row("Today · Biology", symbol: "book", trailing: "20 min")
                row(active ? "Tomorrow · Calculus" : "Today · Calculus", symbol: "book", trailing: "30 min")
                    .offset(y: active ? 7 : 0).opacity(active ? 0.6 : 1)
                pill(active ? "Plan refreshed" : "Replan from now", symbol: active ? "checkmark" : "arrow.clockwise", highlighted: true)
                Text("Your recorded work stays saved.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            }
        case .timer:
            VStack(spacing: 12) {
                miniHeader("Calculus", symbol: "timer")
                Text(active ? "18:43" : "18:42").font(.system(size: 55, weight: .light, design: .default)).monospacedDigit().frame(maxWidth: .infinity)
                Text("of 30:00").font(.caption).foregroundStyle(ReferenceStyle.muted)
                progress(active ? 0.65 : 0.59)
                HStack(spacing: 12) {
                    pill(active ? "Resume" : "Pause", symbol: active ? "play.fill" : "pause.fill", highlighted: true)
                    pill("Save time", symbol: "checkmark", highlighted: false)
                }
            }
        case .imports:
            VStack(alignment: .leading, spacing: 13) {
                miniHeader("Bring it into your plan", symbol: "tray.and.arrow.down")
                HStack(spacing: 10) { chip("Canvas", selected: !active); chip("Screenshot", selected: active) }
                VStack(alignment: .leading, spacing: 7) {
                    Text(active ? "Review a scanned deadline" : "HW6A").font(.headline)
                    Text("Chemistry · Thursday").font(.caption).foregroundStyle(ReferenceStyle.muted)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 14))
                HStack { Text("Include in import").font(.caption); Spacer(); Image(systemName: active ? "circle" : "checkmark.circle.fill").foregroundStyle(ReferenceStyle.orange) }
                pill(active ? "Review details" : "Calendar up to date", symbol: "checkmark.circle", highlighted: active)
            }
        case .assistant:
            VStack(alignment: .leading, spacing: 13) {
                miniHeader("Ask Ignite", symbol: "sparkles")
                Text("“I have 45 minutes tomorrow.”").font(.subheadline).padding(12).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14)).frame(maxWidth: .infinity, alignment: .trailing)
                Text("Make room for the work that matters.").font(.caption).foregroundStyle(ReferenceStyle.muted)
                pill(active ? "Change confirmed" : "Confirm 45 min budget", symbol: active ? "checkmark" : "sparkles", highlighted: true)
                HStack { Text("Type a question").font(.caption).foregroundStyle(ReferenceStyle.muted); Spacer(); Image(systemName: "mic.fill").foregroundStyle(ReferenceStyle.orange) }.padding(12).background(ReferenceStyle.raised, in: Capsule())
            }
        case .review:
            VStack(alignment: .leading, spacing: 14) {
                miniHeader("Your week in view", symbol: "chart.bar")
                HStack(alignment: .bottom, spacing: 9) {
                    ForEach(0..<7) { day in
                        VStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 6).fill(day == 4 ? ReferenceStyle.orange : ReferenceStyle.orange.opacity(0.3))
                                .frame(height: CGFloat([38, 70, 52, 90, 65, 35, 48][day]) + (active && day == 4 ? 22 : 0))
                            Text(["M", "T", "W", "T", "F", "S", "S"][day]).font(.caption2).foregroundStyle(ReferenceStyle.muted)
                        }
                    }
                }.frame(height: 125, alignment: .bottom)
                row("Recorded this week", symbol: "checkmark.circle", trailing: "4 h 20 min")
            }
        case .settings:
            VStack(alignment: .leading, spacing: 12) {
                miniHeader("Your space", symbol: "person.crop.circle")
                row("Account & private sync", symbol: "checkmark.shield", trailing: "✓")
                row("Notifications", symbol: "bell", trailing: active ? "On" : "Off")
                row("Connections & privacy", symbol: "hand.raised", trailing: "›")
                pill("Replay app walkthrough", symbol: "play.rectangle", highlighted: active)
            }
        }
    }
    private func miniHeader(_ title: String, symbol: String) -> some View {
        HStack { Text(title).font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: symbol).foregroundStyle(ReferenceStyle.orange) }
    }
    private func pill(_ title: String, symbol: String, highlighted: Bool) -> some View {
        Label(title, systemImage: symbol).font(.caption.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 39)
            .foregroundStyle(highlighted ? ReferenceStyle.canvas : .white.opacity(0.8))
            .background(highlighted ? ReferenceStyle.orange : ReferenceStyle.raised, in: Capsule())
    }
    private func chip(_ title: String, selected: Bool) -> some View {
        Text(title).font(.caption2.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 8)
            .foregroundStyle(selected ? ReferenceStyle.canvas : ReferenceStyle.muted)
            .background(selected ? ReferenceStyle.orange : ReferenceStyle.raised, in: Capsule())
    }
    private func row(_ title: String, symbol: String, trailing: String) -> some View {
        HStack(spacing: 9) { Image(systemName: symbol).foregroundStyle(ReferenceStyle.orange); Text(title); Spacer(minLength: 4); Text(trailing).foregroundStyle(ReferenceStyle.muted) }
            .font(.caption).padding(11).background(ReferenceStyle.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
    }
    private func progress(_ amount: CGFloat) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.09))
                Capsule().fill(ReferenceStyle.orange).frame(width: geometry.size.width * amount)
            }
        }.frame(height: 4)
    }
    private func checklistRow(_ title: String, subtitle: String, done: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? ReferenceStyle.orange : ReferenceStyle.muted)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.caption.weight(.medium)).strikethrough(done); Text(subtitle).font(.caption2).foregroundStyle(ReferenceStyle.muted) }
            Spacer()
        }.opacity(done ? 0.5 : 1)
    }
    private func window(_ title: String, time: String, tint: Color, bright: Bool) -> some View {
        HStack { Text(title).font(.caption.weight(.semibold)); Spacer(); Text(time).font(.caption2) }
            .padding(11).foregroundStyle(bright ? ReferenceStyle.canvas : .white.opacity(0.7))
            .background(tint.opacity(bright ? 1 : 0.15), in: RoundedRectangle(cornerRadius: 10))
    }
}
