import SwiftUI
import Foundation
import AVFoundation
import Combine

struct AssistantChatMessage: Identifiable {
    let id = UUID()
    var text: String
    var user: Bool
}

enum StudyAssistantAction {
    case answer(String)
    case command(VoiceCommand)
    case checklist(UUID?, String)
    case completeTask(UUID)
    case completeAssignment(UUID)
    case start(UUID)
    case pause, resume, submit
    case budget(Date, Int)
}

// Local queries never transmit the student's saved schedule.
@MainActor
enum StudyAssistantRouter {
    static func local(_ text: String, store: StudyStore) -> StudyAssistantAction? {
        let query = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if query.range(of: #"\b(don't|do not|never|cancel)\b"#, options: .regularExpression) != nil { return .answer("No changes made. Tell me the action you want, or use the controls in Today.") }
        if query.contains("pause") && (query.contains("timer") || query.contains("study") || query == "pause") { return .pause }
        if (query.contains("resume") || query.contains("unpause")) && (query.contains("timer") || query.contains("study") || query == "resume") { return .resume }
        if (query.contains("submit") || query.contains("save my minutes") || query.contains("finish my session")) { return .submit }
        if query.contains("studied") || query.contains("recorded") || query.contains("progress") || query.contains("how am i doing") {
            let weekly = query.contains("week") || query.contains("progress") || query.contains("how am i doing")
            let start = weekly ? dayAdding(-7, to: Date()) : dayStart(Date())
            let minutes = store.data.records.filter { $0.date >= start && $0.date <= Date() }.reduce(0) { $0 + $1.minutes }
            return .answer("You recorded \(minutesLabel(minutes)) \(weekly ? "over the last seven days" : "today"). Recorded time tracks completed study minutes, not grades or learning speed.")
        }
        if query.contains("review") && (query.contains("week") || query.contains("progress")) {
            let start = dayAdding(-7, to: Date())
            let minutes = store.data.records.filter { $0.date >= start && $0.date <= Date() }.reduce(0) { $0 + $1.minutes }
            return .answer("You recorded \(minutesLabel(minutes)) over the last seven days. Open Today → Weekly review for your daily breakdown and completed assignments.")
        }
        if query.contains("start") && (query.contains("timer") || query.contains("study") || query.contains("session")) {
            guard store.data.focus == nil else { return .answer("A session is already active. You can pause, resume, or submit it before starting another.") }
            let classes = store.data.classes.filter { query.contains($0.name.lowercased()) }
            let blocks = store.plan().blocks.filter { block in sameDay(block.date, Date()) && (classes.isEmpty || classes.contains { $0.id == store.event(block.eventID)?.classID }) }
            guard let first = blocks.first else { return .answer("There isn't a matching unfinished session for today. Add a study goal or use Replan from now in Today.") }
            return .start(first.id)
        }
        if (query.contains("complete") || query.contains("check off") || query.contains("mark")) {
            let tasks = (store.data.checklistTasks ?? []).filter { !$0.done && query.contains($0.title.lowercased()) }
            let assignments = store.data.events.filter { $0.kind == .assignment && !$0.assignmentDone && query.contains($0.title.lowercased()) }
            if tasks.count + assignments.count == 1 {
                if let task = tasks.first { return .completeTask(task.id) }
                if let task = assignments.first { return .completeAssignment(task.id) }
            }
            if tasks.count + assignments.count > 1 { return .answer("Several tasks match. Include the exact task name, or check it off in Today.") }
        }
        if query.contains("checklist") && (query.contains("add") || query.contains("remind")) {
            let classes = store.data.classes.filter { query.contains($0.name.lowercased()) }
            guard classes.count <= 1 else { return .answer("Several calendars match. Include just one calendar name, or say ‘personal checklist’.") }
            let calendar = classes.first
            var title = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let calendarPart = calendar.map { NSRegularExpression.escapedPattern(for: $0.name) + "\\s+" } ?? "(?:personal\\s+)?"
            for pattern in [#"(?i)^\s*(add|remind me to)\s+"#, "(?i)\\s+(to|in|for)\\s+(my\\s+)?" + calendarPart + #"checklist[.!]?\s*$"#] {
                title = title.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            }
            guard !title.isEmpty, title.lowercased() != query else { return nil }
            return .checklist(calendar?.id, title)
        }
        if (query.hasPrefix("plan") || query.hasPrefix("please plan") || query.contains("reschedule") || query.contains("replan")) && !query.contains("canvas") && !query.contains("add") && !query.contains("test") && !query.contains("quiz") { return .command(.plan) }
        let asksSchedule = ["what", "show", "list", "when", "how much", "what's", "whats"].contains { query.hasPrefix($0) } || query.contains("can you show") || query.contains("can you list")
        if asksSchedule && ["due", "deadline", "assignment", "test", "quiz"].contains(where: query.contains) {
            let day = query.contains("tomorrow") ? dayAdding(1, to: Date()) : Date()
            let narrowDay = query.contains("tomorrow") || query.contains("today")
            let events = store.data.events.filter { $0.kind != .event && !$0.assignmentDone && $0.date >= Date() && (!narrowDay || sameDay($0.date, day)) }.sorted { $0.date < $1.date }
            let classes = store.data.classes.filter { query.contains($0.name.lowercased()) }
            let filtered = classes.isEmpty ? events : events.filter { event in classes.contains { $0.id == event.classID } }
            let items = filtered.prefix(10).map { "• \($0.title) · \(store.className($0.classID))\n  \($0.date.formatted(date: .abbreviated, time: .shortened))" }
            return .answer(items.isEmpty ? "No upcoming unfinished deadlines match your saved schedule." : "Your upcoming deadlines:\n\n" + items.joined(separator: "\n\n"))
        }
        if asksSchedule && ["schedule", "plan", "today", "tomorrow", "next", "study", "week", "tasks"].contains(where: query.contains) {
            let day = query.contains("tomorrow") ? dayAdding(1, to: Date()) : Date()
            let week = query.contains("week")
            let blocks = store.plan().blocks.filter { week ? ($0.date >= dayStart(Date()) && $0.date < dayAdding(7, to: dayStart(Date()))) : sameDay($0.date, day) }
            let lines = blocks.prefix(20).map { "• \(store.topicName($0) ?? store.event($0.eventID)?.title ?? "Study")\n  \($0.date.formatted(date: week ? .abbreviated : .omitted, time: .shortened)) · \(minutesLabel($0.minutes))" }
            let tasks = (store.data.checklistTasks ?? []).filter { !$0.done }.prefix(5).map { "• \($0.title) · \(store.className($0.classID))" }
            let heading = week ? "Your next seven days" : (query.contains("tomorrow") ? "Tomorrow's study plan" : "Today's study plan")
            return .answer(heading + ":\n\n" + (lines.isEmpty ? "No study sessions scheduled." : lines.joined(separator: "\n\n")) + (tasks.isEmpty ? "" : "\n\nUnfinished checklist tasks:\n" + tasks.joined(separator: "\n")))
        }
        if query.contains("available") || query.contains("availability") || query.contains("free time") {
            let zero = !VoiceCommandParser.matches(#"\b(zero|0)\s+(minutes?|mins?|hours?|hrs?)\b"#, in: query).isEmpty
            if query.contains("today"), let minutes = VoiceCommandParser.studyDuration("study " + query) ?? (zero ? 0 : nil), (0...1440).contains(minutes) { return .budget(Date(), minutes) }
        }
        return nil
    }
}

struct AssistantRemoteResult: Decodable {
    var action: String
    var answer: String?
    var targetID: String?
    var calendarID: String?
    var title: String?
    var date: String?
    var studyMinutes: Int?
}

@MainActor
enum StudyAssistantOnline {
    struct Item: Encodable { var id: String; var title: String; var calendar: String; var date: String?; var kind: String }
    struct Context: Encodable {
        var events: [Item]
        var tasks: [Item]
        var sessions: [Item]
        var activeTimer: String?
        var todayBudget: Int
    }
    struct Turn: Encodable { var role: String; var text: String }
    struct Input: Encodable {
        var text: String
        var today: String
        var timeZone: String
        var calendars: [StudyPlanOnlineAI.CalendarInput]
        var context: Context?
        var history: [Turn]
    }
    static func request(_ text: String, store: StudyStore, shareContext: Bool, history: [AssistantChatMessage]) async throws -> StudyAssistantAction {
        guard let key = StudyPlanAISecret.read() else { throw CanvasFeedError.message("Set up your connection in Settings → AI Connection, or choose On device.") }
        guard text.count <= 2000, store.data.classes.count <= 50 else { throw CanvasFeedError.message("Keep requests under 2,000 characters and use at most 50 calendars.") }
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"; formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.calendar = Calendar(identifier: .gregorian)
        var context: Context?
        if shareContext {
            let events = store.data.events.filter { !$0.assignmentDone && $0.date >= Date() }.sorted { $0.date < $1.date }.prefix(30).map {
                Item(id: $0.id.uuidString, title: String($0.title.prefix(160)), calendar: store.className($0.classID), date: ISO8601DateFormatter().string(from: $0.date), kind: $0.kind.rawValue)
            }
            let tasks = (store.data.checklistTasks ?? []).filter { !$0.done }.prefix(30).map {
                Item(id: $0.id.uuidString, title: String($0.title.prefix(160)), calendar: store.className($0.classID), date: nil, kind: "Checklist")
            }
            let sessions = store.plan().blocks.filter { sameDay($0.date, Date()) }.prefix(20).map {
                Item(id: $0.id.uuidString, title: store.event($0.eventID)?.title ?? "Study", calendar: store.event($0.eventID).map { store.className($0.classID) } ?? "", date: ISO8601DateFormatter().string(from: $0.date), kind: "Session")
            }
            context = Context(events: events, tasks: tasks, sessions: sessions, activeTimer: store.data.focus?.blockID.uuidString, todayBudget: store.data.budget(on: Date()))
        }
        let input = Input(text: text, today: formatter.string(from: Date()), timeZone: TimeZone.current.identifier,
            calendars: store.data.classes.map { .init(id: $0.id.uuidString, name: $0.name) }, context: context,
            history: history.filter { $0.user }.suffix(4).map { Turn(role: "user", text: String($0.text.prefix(600))) })
        var request = URLRequest(url: StudyPlanOnlineAI.endpoint)
        request.httpMethod = "POST"; request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization"); request.httpBody = try JSONEncoder().encode(input)
        let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForRequest = 40
        let session = URLSession(configuration: config, delegate: FeedRedirectPolicy(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, bytes.count < 20000 else {
            throw CanvasFeedError.message("The online assistant is unavailable. Check your connection or free allowance; on-device schedule and timer commands still work.")
        }
        let result = try JSONDecoder().decode(AssistantRemoteResult.self, from: bytes)
        switch result.action {
        case "answer":
            guard let answer = result.answer, !answer.isEmpty, answer.count <= 3000 else { throw CanvasFeedError.message("The assistant returned an incomplete answer.") }
            return .answer(answer)
        case "checklist_add":
            let id = result.calendarID.flatMap(UUID.init(uuidString:))
            guard (result.calendarID == nil || (id != nil && store.data.classes.contains(where: { $0.id == id }))),
                  let title = result.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 160 else { throw CanvasFeedError.message("Specify a checklist name and a valid calendar, or choose Personal.") }
            return .checklist(id, title)
        case "checklist_complete", "assignment_complete", "timer_start":
            guard shareContext, let id = result.targetID.flatMap(UUID.init(uuidString:)) else { throw CanvasFeedError.message("This request needs schedule context, or use the exact task name with On device.") }
            if result.action == "checklist_complete", (store.data.checklistTasks ?? []).contains(where: { $0.id == id && !$0.done }) { return .completeTask(id) }
            if result.action == "assignment_complete", store.data.events.contains(where: { $0.id == id && $0.kind == .assignment && !$0.assignmentDone }) { return .completeAssignment(id) }
            if result.action == "timer_start", store.plan().blocks.contains(where: { $0.id == id && sameDay($0.date, Date()) }) { return .start(id) }
            throw CanvasFeedError.message("That item is no longer available. Ask again using its current name.")
        case "timer_pause": return .pause
        case "timer_resume": return .resume
        case "timer_submit": return .submit
        case "availability":
            guard let minutes = result.studyMinutes, (0...1440).contains(minutes), let date = StudyPlanOnlineAI.localDate(result.date, time: "12:00"), date >= dayStart(Date()), date < dayAdding(366, to: Date()) else { throw CanvasFeedError.message("Choose a future date and a study budget from 0 to 1440 minutes.") }
            return .budget(date, minutes)
        default:
            let legacy = try JSONDecoder().decode(OnlineAIResult.self, from: bytes)
            return .command(try StudyPlanOnlineAI.command(legacy, text: text, calendars: store.data.classes))
        }
    }
}

/// The Ask conversation, owned by Home so leaving Ask keeps the chat, a pending proposal, and Undo.
@MainActor
final class AssistantConversation: ObservableObject {
    @Published var messages: [AssistantChatMessage] = []
    @Published var pending: StudyAssistantAction?
    @Published var pendingText = ""
    @Published var lastAdded: UUID?
}

struct StudyAssistantView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var conversation: AssistantConversation
    var listenOnAppear = false
    /// Listening on open is a one-time request; reappearing after the timer must not reopen the mic.
    @State private var listenRequestHandled = false
    @StateObject private var speech = PlannerSpeech()
    @AppStorage("useOnlineStudyPlanAI") private var online = false
    @AppStorage("assistantShareSchedule") private var shareContext = false
    @AppStorage("assistantSpeakAnswers") private var speakAnswers = false
    @State private var speaker = AVSpeechSynthesizer()
    private var messages: [AssistantChatMessage] { get { conversation.messages } nonmutating set { conversation.messages = newValue } }
    @State private var text = ""
    @State private var busy = false
    private var pending: StudyAssistantAction? { get { conversation.pending } nonmutating set { conversation.pending = newValue } }
    private var pendingText: String { get { conversation.pendingText } nonmutating set { conversation.pendingText = newValue } }
    @State private var draft: VoiceEventDraft?
    @State private var planReview = false
    @State private var canvas = false
    @State private var canvasReplan = true
    @State private var connection = false
    private var lastAdded: UUID? { get { conversation.lastAdded } nonmutating set { conversation.lastAdded = newValue } }
    @FocusState private var typing: Bool
    private let examples = ["What should I study next?", "Plan my week", "What's due soon?", "Start my study timer", "Review my progress"]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(online
                         ? "Online mode. Your words go to the StudyPlan assistant; schedule questions still answer on this iPhone."
                         : "Answers come from your plan on this iPhone. Nothing changes until you confirm.")
                        .font(.subheadline).foregroundStyle(Palette.text3)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(messages) { message in
                        bubble(message).id(message.id)
                    }
                    if busy {
                        ProgressView().tint(Palette.text2).accessibilityLabel("Working on your request")
                    }
                    if let pending { ProposalView(store: store, action: pending, detail: pendingText, onConfirm: apply, onDecline: decline) }
                    if let warning = speech.message { Text(warning).font(.footnote).foregroundStyle(Palette.text3) }
                    if let lastAdded, store.event(lastAdded) != nil {
                        Button("Undo last added event") {
                            store.deleteEvent(lastAdded); store.replan(); self.lastAdded = nil; reply("Removed the last event and updated your plan.")
                        }
                        .buttonStyle(QuietButtonStyle(color: Palette.overdue))
                        .disabled(store.data.focus != nil)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 20).padding(.top, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) } }
            .onChange(of: pending == nil) { _, _ in withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) } }
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .navigationTitle("Ask").navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.canvas, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Assistant options", systemImage: "slider.horizontal.3") { connection = true }
                    Button("Clear conversation", systemImage: "trash", role: .destructive) {
                        messages = []; text = ""; pending = nil; speaker.stopSpeaking(at: .immediate)
                    }
                    .disabled(busy)
                } label: {
                    Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Assistant options")
            }
        }
        .task {
            guard listenOnAppear, !listenRequestHandled else { return }
            listenRequestHandled = true
            if !speech.recording { await speech.start() }
        }
        .onChange(of: speech.transcript) { _, value in text = value }
        .onDisappear { speech.stop(); speaker.stopSpeaking(at: .immediate) }
        .sheet(item: $draft) { value in
            VoiceEventReview(store: store, draft: value) { id in lastAdded = id; reply("Saved your event and updated the study plan.") }
        }
        .sheet(isPresented: $planReview) { VoicePlanReview(store: store) }
        .sheet(isPresented: $canvas) { CanvasImportView(store: store, replanAfterImport: canvasReplan) }
        .sheet(isPresented: $connection) {
            NavigationStack {
                StudyForm {
                    Section {
                        Picker("Understanding", selection: $online) { Text("On this iPhone").tag(false); Text("Online").tag(true) }
                            .pickerStyle(.segmented)
                        if online {
                            Toggle("Share today's schedule", isOn: $shareContext).tint(Palette.accent)
                        }
                    } footer: {
                        Text(online
                             ? "Online sends your words, up to four recent requests, class names, date, and time zone. Sharing adds upcoming deadlines, to-dos, today's sessions, timer status, and today's budget."
                             : "Schedule questions and simple commands are handled on this iPhone.")
                            .foregroundStyle(Palette.text3)
                    }
                    Section {
                        Toggle("Read replies aloud", isOn: $speakAnswers).tint(Palette.accent)
                        NavigationLink("Assistant connection") { AIConnectionView() }
                    }
                }
                .studySheet("Assistant options")
                .toolbar { Button("Done") { connection = false } }
            }
            .studySheetPresentation()
        }
    }

    @ViewBuilder private func bubble(_ message: AssistantChatMessage) -> some View {
        if message.user {
            Text(message.text)
                .font(.body).foregroundStyle(Palette.text)
                .textSelection(.enabled)
                .padding(.horizontal, 15).padding(.vertical, 11)
                .background(Palette.raised3, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20))
                .frame(maxWidth: 290, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("You said: \(message.text)")
        } else {
            Text(message.text)
                .font(.body).foregroundStyle(Palette.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if messages.isEmpty || !busy {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(examples, id: \.self) { example in
                            Button(example) { text = example; Task { await send() } }
                                .buttonStyle(FilterButtonStyle(selected: false))
                                .disabled(busy)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
            }
            if speech.recording {
                Label("Listening. Tap Stop when you're done.", systemImage: "waveform")
                    .font(.footnote).foregroundStyle(Palette.accentText).padding(.horizontal, 20)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Type a question", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.body).foregroundStyle(Palette.text)
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit { Task { await send() } }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(minHeight: 48)
                    .background(Palette.raised2, in: RoundedRectangle(cornerRadius: 24))
                    .disabled(busy)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || speech.recording {
                    Button {
                        speaker.stopSpeaking(at: .immediate)
                        if speech.recording { speech.stop() } else { Task { await speech.start() } }
                    } label: {
                        Label(speech.recording ? "Stop" : "Speak", systemImage: speech.recording ? "stop.fill" : "mic.fill")
                    }
                    .buttonStyle(RaisedButtonStyle(tint: speech.recording ? Palette.accentWash : Palette.raised3))
                    .frame(minHeight: 48)
                    .disabled(busy)
                    .accessibilityLabel(speech.recording ? "Stop voice input" : "Speak to StudyPlan")
                } else {
                    Button { Task { await send() } } label: {
                        Image(systemName: "arrow.up").font(.body.weight(.bold))
                            .foregroundStyle(Palette.onAccent)
                            .frame(width: 48, height: 48)
                            .background(Palette.accent, in: Circle())
                    }
                    .buttonStyle(PressScaleStyle())
                    .disabled(busy)
                    .accessibilityLabel("Send")
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 10).padding(.bottom, 8)
        .background(Palette.canvas)
    }

    private func decline() {
        pending = nil
        reply("Okay, nothing changed.")
    }

    private func reply(_ value: String) {
        messages.append(.init(text: value, user: false))
        if speakAnswers { speaker.speak(AVSpeechUtterance(string: value)) }
    }
    @MainActor private func send() async {
        guard !busy else { return }
        speech.stop(); speaker.stopSpeaking(at: .immediate)
        let request = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        let history = messages
        pending = nil
        messages.append(.init(text: request, user: true)); text = ""; busy = true
        defer { busy = false }
        do {
            let action: StudyAssistantAction
            if let local = StudyAssistantRouter.local(request, store: store) { action = local }
            else if online { action = try await StudyAssistantOnline.request(request, store: store, shareContext: shareContext, history: history) }
            else { action = .command(VoiceCommandParser.parse(request, calendars: store.data.classes)) }
            route(action)
        } catch { reply(error.localizedDescription) }
    }
    private func route(_ action: StudyAssistantAction) {
        switch action {
        case .answer(let answer): reply(answer)
        case .command(let command):
            switch command {
            case .add(let value):
                guard store.data.focus == nil else { reply("Submit your active session before adding an event that changes the plan."); return }
                draft = value; reply("Review the event details before saving.")
            case .plan:
                guard store.data.focus == nil else { reply("Submit your timer first, then ask me to replan. You can also use Replan from now in Today."); return }
                planReview = true; reply("Here's a preview using your remaining study goals and available time.")
            case .canvas(let replan):
                if CanvasFeedSecret.read() == nil { reply("Connect your Canvas calendar feed in Settings first.") }
                else if store.data.focus != nil { reply("Submit your active timer before importing deadlines.") }
                else { canvasReplan = replan; canvas = true }
            case .help(let explanation): reply(explanation)
            }
        default:
            pending = action
            switch action {
            case .checklist(let id, let title): pendingText = "Add ‘\(title)’ to \(store.className(id))? It will appear only in your checklist."
            case .completeTask(let id): pendingText = "Check off ‘\((store.data.checklistTasks ?? []).first { $0.id == id }?.title ?? "this task")’?"
            case .completeAssignment(let id): pendingText = "Mark ‘\(store.event(id)?.title ?? "this assignment")’ finished?"
            case .start(let id): pendingText = "Start the timer for ‘\(store.plan().blocks.first { $0.id == id }.flatMap { store.event($0.eventID)?.title } ?? "this session")’?"
            case .pause: pendingText = "Pause your active timer?"
            case .resume: pendingText = "Resume your paused timer?"
            case .submit: pendingText = "Save whole elapsed minutes and end your active session?"
            case .budget(let date, let minutes): pendingText = "Applies to \(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) only and includes study already recorded. \(minutes == 0 ? "No study is planned that day." : "Remaining sessions move to fit.")"
            default: break
            }
        }
    }
    private func apply() {
        guard let action = pending else { return }; pending = nil
        switch action {
        case .checklist(let id, let title):
            guard id == nil || store.data.classes.contains(where: { $0.id == id }) else { reply("That calendar no longer exists."); return }
            if store.data.checklistTasks == nil { store.data.checklistTasks = [] }
            store.data.checklistTasks?.append(ChecklistTask(classID: id, title: title)); store.save(); reply("Added ‘\(title)’ to your checklist.")
        case .completeTask(let id):
            guard let index = store.data.checklistTasks?.firstIndex(where: { $0.id == id }) else { reply("That task no longer exists."); return }
            store.data.checklistTasks?[index].done = true; store.save(); reply("Checked off the task. Restore it from the done list in Today's checklist.")
        case .completeAssignment(let id):
            guard let event = store.event(id), event.kind == .assignment else { reply("That assignment is no longer available."); return }
            if !event.assignmentDone { store.toggleAssignment(id) }; reply("Marked the assignment finished.")
        case .start(let id):
            guard store.data.focus == nil, let block = store.plan().blocks.first(where: { $0.id == id && sameDay($0.date, Date()) }) else { reply("The session changed or another timer is active. Ask again."); return }
            store.startTimer(block); store.presentFocusTimer = true; reply("Started your study timer. Ask me to pause or submit it any time.")
        case .pause:
            guard store.data.focus?.runningSince != nil else { reply("No running timer to pause."); return }
            store.toggleTimer(); reply("Paused your timer.")
        case .resume:
            guard let focus = store.data.focus, focus.runningSince == nil else { reply("No paused timer to resume."); return }
            store.toggleTimer(); reply("Resumed your timer.")
        case .submit:
            guard store.data.focus != nil else { reply("No active timer to submit."); return }
            store.finishTimer(); reply("Saved whole elapsed minutes, capped at the session target.")
        case .budget(let date, let minutes):
            guard store.data.focus == nil else { reply("Submit your active timer before changing availability."); return }
            store.setOverride(date: date, minutes: minutes); reply("Updated that day's budget. Your remaining study sessions will update automatically.")
        default: break
        }
    }
}

/// One proposed change, shown in the conversation as a real object the student approves.
/// Nothing is applied until Confirm.
struct ProposalView: View {
    @ObservedObject var store: StudyStore
    let action: StudyAssistantAction
    let detail: String
    let onConfirm: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).foregroundStyle(Palette.text)
            if case .budget(let date, let minutes) = action {
                let before = store.data.setting(on: date)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(before == -1 ? "No limit" : shortMinutes(before))
                        .font(.system(.title3, design: .rounded)).strikethrough()
                        .foregroundStyle(Palette.text3)
                        .accessibilityLabel("Was \(minutesLabel(before == -1 ? 1440 : before))")
                    Image(systemName: "arrow.right").font(.subheadline).foregroundStyle(Palette.text3).accessibilityHidden(true)
                    Text(shortMinutes(minutes))
                        .font(.system(size: 36, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(Palette.text)
                        .accessibilityLabel("Becomes \(minutesLabel(minutes))")
                }
            }
            Text(detail).font(.subheadline).foregroundStyle(Palette.text2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Button(confirmLabel, action: onConfirm)
                    .buttonStyle(PrimaryButtonStyle(height: 48, fullWidth: false))
                Button("Not now", action: onDecline)
                    .buttonStyle(QuietButtonStyle())
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.raised2, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.lineStrong))
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        switch action {
        case .budget(let date, _):
            if sameDay(date, Date()) { return "Today's study budget" }
            if sameDay(date, dayAdding(1, to: Date())) { return "Tomorrow's study budget" }
            return "\(date.formatted(.dateTime.weekday(.wide)))'s study budget"
        case .checklist: return "Add to your checklist"
        case .completeTask: return "Check off a to-do"
        case .completeAssignment: return "Mark an assignment done"
        case .start: return "Start a study session"
        case .pause: return "Pause the timer"
        case .resume: return "Resume the timer"
        case .submit: return "Save and end the session"
        default: return "Proposed change"
        }
    }

    private var confirmLabel: String {
        switch action {
        case .budget: return "Confirm change"
        case .checklist: return "Add to-do"
        case .completeTask, .completeAssignment: return "Check off"
        case .start: return "Start timer"
        case .pause: return "Pause"
        case .resume: return "Resume"
        case .submit: return "Save and end"
        default: return "Confirm"
        }
    }
}
