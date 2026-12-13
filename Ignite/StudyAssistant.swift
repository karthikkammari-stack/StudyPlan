import SwiftUI
import Foundation
import AVFoundation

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
    case proposal(AssistantProposal)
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
            let tasks = (store.data.checklistTasks ?? []).filter { $0.isAvailable && query.contains($0.title.lowercased()) }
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
            let tasks = (store.data.checklistTasks ?? []).filter { $0.isAvailable }.prefix(5).map { "• \($0.title) · \(store.className($0.classID))" }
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
    var actions: [AssistantRemoteResult]?
    var kind: String?
    var time: String?
    var endDate: String?
    var endTime: String?
    var answer: String?
    var targetID: String?
    var calendarID: String?
    var title: String?
    var date: String?
    var studyMinutes: Int?
}

@MainActor
enum StudyAssistantOnline {
    struct Item: Encodable { var id: String; var title: String; var calendar: String; var date: String?; var kind: String; var minutes: Int? = nil; var endDate: String? = nil }
    struct DayAvailability: Encodable { var date: String; var minutes: Int; var windows: [StudyWindow] }
    struct Context: Encodable {
        var events: [Item]
        var tasks: [Item]
        var sessions: [Item]
        var activeTimer: String?
        var todayBudget: Int
        var availability: [DayAvailability]? = nil
    }
    struct Turn: Encodable { var role: String; var text: String }
    struct Input: Encodable {
        var text: String
        var today: String
        var timeZone: String
        var calendars: [StudyPlanOnlineAI.CalendarInput]
        var context: Context?
        var history: [Turn]
        var capabilities: Int = 4
    }
    static func request(_ text: String, store: StudyStore, shareContext: Bool, history: [AssistantChatMessage]) async throws -> StudyAssistantAction {
        let key = try await StudyPlanAIAuthentication.token()
        guard text.count <= 8000, store.data.classes.count <= 50 else { throw CanvasFeedError.message("Keep requests under 8,000 characters and use at most 50 calendars.") }
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"; formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.calendar = Calendar(identifier: .gregorian)
        var context: Context?
        if shareContext {
            let events = store.data.events.filter { !$0.assignmentDone && $0.date >= Date() }.sorted { $0.date < $1.date }.prefix(30).map {
                Item(id: $0.id.uuidString, title: String($0.title.prefix(160)), calendar: store.className($0.classID), date: ISO8601DateFormatter().string(from: $0.date), kind: $0.kind.rawValue, minutes: store.data.remaining($0), endDate: $0.endDate.map { ISO8601DateFormatter().string(from: $0) })
            }
            let tasks = (store.data.checklistTasks ?? []).filter { $0.isAvailable }.prefix(30).map {
                Item(id: $0.id.uuidString, title: String($0.title.prefix(160)), calendar: store.className($0.classID), date: nil, kind: "Checklist")
            }
            let sessions = store.plan().blocks.filter { $0.date >= Date() && $0.date < dayAdding(7, to: Date()) }.prefix(30).map {
                Item(id: $0.id.uuidString, title: store.event($0.eventID)?.title ?? "Study", calendar: store.event($0.eventID).map { store.className($0.classID) } ?? "", date: ISO8601DateFormatter().string(from: $0.date), kind: "Session", minutes: $0.minutes)
            }
            context = Context(events: events, tasks: tasks, sessions: sessions, activeTimer: store.data.focus?.blockID.uuidString, todayBudget: store.data.budget(on: Date()))
            context?.availability = (0..<7).map { offset in
                let day = dayAdding(offset, to: dayStart(Date()))
                return DayAvailability(date: formatter.string(from: day), minutes: store.data.budget(on: day), windows: store.data.windows(on: day))
            }
        }
        let input = Input(text: text, today: formatter.string(from: Date()), timeZone: TimeZone.current.identifier,
            calendars: store.data.classes.map { .init(id: $0.id.uuidString, name: $0.name) }, context: context,
            history: history.filter { $0.user }.suffix(4).map { Turn(role: "user", text: String($0.text.prefix(600))) })
        var request = URLRequest(url: StudyPlanOnlineAI.endpoint)
        request.httpMethod = "POST"; request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization"); request.httpBody = try JSONEncoder().encode(input)
        let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForRequest = 65; config.timeoutIntervalForResource = 75
        let session = URLSession(configuration: config, delegate: FeedRedirectPolicy(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, bytes.count < 48000 else {
            throw CanvasFeedError.message("The online assistant is unavailable. Check your connection or request limit; on-device schedule and timer commands still work.")
        }
        return try decode(bytes, text: text, store: store, shareContext: shareContext)
    }
    static func decode(_ bytes: Data, text: String, store: StudyStore, shareContext: Bool) throws -> StudyAssistantAction {
        let result = try JSONDecoder().decode(AssistantRemoteResult.self, from: bytes)
        switch result.action {
        case "batch":
            guard let actions = result.actions else { throw CanvasFeedError.message("The assistant returned an empty proposal.") }
            return .proposal(try AssistantProposal.decode(actions, summary: result.answer, store: store))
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

struct StudyAssistantView: View {
    @ObservedObject var store: StudyStore
    var embedded = true
    var listenOnAppear = false
    var openTimer: (() -> Void)? = nil
    @State private var micHeld = false
    @StateObject private var speech = PlannerSpeech()
    @Environment(\.dismiss) private var dismiss
    @AppStorage("useOnlineStudyPlanAI") private var online = false
    @AppStorage("useAppleStudyPlanAI") private var appleAI = true
    @AppStorage("assistantShareSchedule") private var shareContext = false
    @AppStorage("assistantSpeakAnswers") private var speakAnswers = false
    @State private var speaker = AVSpeechSynthesizer()
    @State private var messages: [AssistantChatMessage] = []
    @State private var text = ""
    @State private var busy = false
    @State private var pending: StudyAssistantAction?
    @State private var pendingText = ""
    @State private var proposalSnapshot: Data?
    @State private var confirm = false
    @State private var draft: VoiceEventDraft?
    @State private var planReview = false
    @State private var canvas = false
    @State private var canvasReplan = true
    @State private var connection = false
    @State private var week = false
    @State private var lastAdded: UUID?
    private let examples = ["What should I study next?", "What's due soon?", "Plan my week", "Start my study timer", "Pause my timer", "Review my progress"]
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: { Label("Today", systemImage: "chevron.left").font(.subheadline).foregroundStyle(ReferenceStyle.muted).frame(minHeight: 44) }
                    Spacer()
                    Text("Ignite Assistant").font(.headline.weight(.semibold))
                    Spacer()
                    Menu {
                        Button("Assistant options") { connection = true }
                        if store.data.focus != nil, let openTimer { Button("Open running timer", action: openTimer) }
                        Link("Report an assistant issue", destination: URL(string: "mailto:karthikkammari5@gmail.com?subject=Ignite%20assistant%20support")!)
                        Button("Clear conversation") { messages = []; text = ""; pending = nil; speaker.stopSpeaking(at: .immediate) }
                    } label: {
                        HStack(spacing: 4) { Circle().fill(.white.opacity(0.35)).frame(width: 4, height: 4); Text(appleAI && StudyAppleAI.available ? "Apple · on device" : (online ? "Online AI" : "Local commands")).font(.caption2) }.foregroundStyle(ReferenceStyle.muted).frame(minHeight: 44)
                    }.accessibilityLabel("Assistant options: " + (appleAI && StudyAppleAI.available ? "Apple · on device" : (online ? "Online AI" : "Local commands")))
                }.padding(.horizontal, 20)
                    .task { if listenOnAppear { await speech.start() } }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            if messages.isEmpty {
                                Text("What do you need to plan?").font(.title2.weight(.semibold)).padding(.top, 35)
                                Text("Plan your week, add a block, or ask what’s next.").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                            }
                            ForEach(messages) { message in
                                HStack(alignment: .top) {
                                    if message.user { Spacer(minLength: 52) }
                                    Text(message.text).font(.subheadline).lineSpacing(4).textSelection(.enabled)
                                        .padding(message.user ? 14 : 0)
                                        .foregroundStyle(message.user ? Color(red: 0.020, green: 0.180, blue: 0.086) : .white.opacity(0.9))
                                        .background(message.user ? ReferenceStyle.orange : .clear, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 4, topTrailingRadius: 18))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if !message.user { Spacer(minLength: 8) }
                                }.id(message.id)
                            }
                            if pending != nil { proposalCard }
                            if busy { ProgressView("Thinking…").font(.caption) }
                            if let warning = speech.message { Text(warning).font(.caption).foregroundStyle(ReferenceStyle.muted) }
                            if let lastAdded, store.event(lastAdded) != nil {
                                Button("Undo last added event", role: .destructive) {
                                    store.deleteEvent(lastAdded); store.replan(); self.lastAdded = nil; reply("Removed the last event and updated your plan.")
                                }.font(.caption).disabled(store.data.focus != nil)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }.padding(20)
                    }
                    .onChange(of: messages.count) { _, _ in withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
                    .onChange(of: confirm) { _, _ in withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
                }
                composer
            }.background(ReferenceStyle.canvas).foregroundStyle(ReferenceStyle.text.opacity(0.88))
            .toolbar(.hidden, for: .navigationBar)
            .buttonStyle(.plain)
            .onChange(of: speech.transcript) { _, value in text = value }
            .onDisappear { speech.stop(); speaker.stopSpeaking(at: .immediate) }
            .sheet(item: $draft) { value in
                VoiceEventReview(store: store, draft: value) { id in lastAdded = id; reply("Saved your event and updated the study plan.") }
            }
            .sheet(isPresented: $planReview) { VoicePlanReview(store: store) }
            .sheet(isPresented: $canvas) { CanvasImportView(store: store, replanAfterImport: canvasReplan) }
            .sheet(isPresented: $week) { WeeklyOverview(store: store) }
            .sheet(isPresented: $connection) {
                NavigationStack {
                    ReferenceEditorScreen(title: "Assistant options", actionTitle: "Done", dismissTitle: "Close", action: { connection = false }) {
                        Text("Understanding: " + (appleAI && StudyAppleAI.available ? "Apple · on device" : (online ? "Online AI" : "Local commands"))).font(.subheadline)
                        NavigationLink("AI Connection") { AIConnectionView() }
                        Toggle("Use saved schedule context", isOn: $shareContext)
                        Text("When Apple on-device AI is available and enabled, selected schedule details stay on this iPhone. When online AI is selected, this option sends those details to the online service described below.").font(.caption).foregroundStyle(.secondary)
                        Text("Online requests send your words, up to four recent requests you typed or spoke, calendar names, date, and time zone. Optional context also sends upcoming event titles/dates, unfinished checklist tasks, today's sessions, timer status, and today's budget to Cloudflare Workers AI (Meta Llama) through Ignite’s Worker. A short-lived Firebase token authenticates your account and is not sent to the model. No Canvas credentials or private feed links are sent.").font(.caption).foregroundStyle(.secondary)
                        Toggle("Read replies aloud", isOn: $speakAnswers)
                        Text("Replies use the iPhone's speech voice. Hold the microphone to ask a follow-up; always-on listening is not used.").font(.caption).foregroundStyle(.secondary)
                        Button("Open weekly overview") { connection = false; week = true }
                    }.navigationTitle("Assistant options")
                }
            }
        }
    }
    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(examples, id: \.self) { example in
                        Button { text = example; Task { await send() } } label: {
                            Text(example).font(.caption2).foregroundStyle(ReferenceStyle.muted)
                                .padding(.horizontal, 12).frame(minHeight: 34).overlay(Capsule().strokeBorder(.white.opacity(0.15)))
                        }.disabled(busy || pending != nil)
                    }
                }
            }.scrollIndicators(.hidden)
            if speech.recording { Text(micHeld ? "Listening… release to finish" : "Listening… tap the microphone to stop").font(.caption).foregroundStyle(ReferenceStyle.orange) }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Type a question", text: $text, axis: .vertical).font(.subheadline).lineLimit(1...5)
                    .padding(.horizontal, 14).padding(.vertical, 12).background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.12))).disabled(busy || pending != nil)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || speech.recording {
                    Label(speech.recording ? "Listening" : "Hold", systemImage: "mic")
                        .font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                        .background(ReferenceStyle.raised, in: Capsule())
                        .contentShape(Capsule())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { _ in
                                guard !micHeld, !busy, pending == nil else { return }
                                if speech.recording { micHeld = true; speech.stop(); return }
                                micHeld = true; speaker.stopSpeaking(at: .immediate)
                                Task { await speech.start(); if !micHeld { speech.stop() } }
                            }
                            .onEnded { _ in micHeld = false; speech.stop() })
                        .accessibilityLabel("Voice input").accessibilityHint("Touch and hold to speak. Use the accessibility action to start or stop.")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction {
                            if speech.recording { speech.stop() } else { Task { await speech.start() } }
                        }
                        .opacity(busy || pending != nil ? 0.4 : 1)
                } else {
                    Button { Task { await send() } } label: { Image(systemName: "arrow.up").font(.headline).foregroundStyle(.black).frame(width: 44, height: 44).background(ReferenceStyle.orange, in: Circle()) }.accessibilityLabel("Send question").disabled(busy || pending != nil)
                }
            }
        }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12).background(ReferenceStyle.canvas)
    }
    private var proposalCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Review changes", systemImage: "list.bullet").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
            if case .proposal(let proposal) = pending {
                Text(proposal.summary).font(.subheadline)
                ForEach(Array(proposal.lines(store: store).enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "plus.circle").foregroundStyle(ReferenceStyle.orange)
                        Text(line).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }.padding(.vertical, 6)
                }
                Text("Changes stay in Ignite. Connected calendars are read-only.").font(.caption).foregroundStyle(ReferenceStyle.muted)
            } else if case .budget(let date, let minutes) = pending {
                Text(date.formatted(.dateTime.weekday(.wide)) + "’s budget").font(.subheadline)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(store.data.setting(on: date) == -1 ? "Flexible" : "\(store.data.budget(on: date))").strikethrough().foregroundStyle(ReferenceStyle.muted)
                    Text("→").foregroundStyle(ReferenceStyle.muted)
                    Text("\(minutes)").font(.largeTitle.weight(.semibold))
                    Text("min").foregroundStyle(ReferenceStyle.muted)
                }
                Rectangle().fill(ReferenceStyle.line).frame(height: 1)
                ForEach(budgetConsequences(date: date, minutes: minutes), id: \.self) { value in
                    HStack(alignment: .top, spacing: 10) { Image(systemName: "arrow.turn.down.right").font(.caption).foregroundStyle(ReferenceStyle.muted); Text(value).font(.caption).foregroundStyle(ReferenceStyle.text.opacity(0.7)).fixedSize(horizontal: false, vertical: true) }
                }
            } else {
                Text(pendingText).font(.subheadline).foregroundStyle(ReferenceStyle.text.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 16) {
                Button("Apply") { confirm = false; apply() }.buttonStyle(ReferencePrimaryButton())
                Button("Not now") { pending = nil; confirm = false; reply("Nothing changed.") }.font(.subheadline).foregroundStyle(ReferenceStyle.muted).frame(minHeight: 44)
            }
        }.padding(18).background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ReferenceStyle.line))
    }
    private func budgetConsequences(date: Date, minutes: Int) -> [String] {
        guard store.data.focus == nil else { return ["Submit your active timer before changing availability."] }
        var data = store.data
        let windows = data.overrides.first { sameDay($0.date, date) }?.windows
        data.overrides.removeAll { sameDay($0.date, date) }
        data.overrides.append(DayOverride(date: dayStart(date), minutes: minutes, windows: windows))
        let updated = Planner.compute(data: data, preserveToday: false)
        let original = store.plan()
        var lines: [String] = []
        for offset in 0..<7 {
            let day = dayAdding(offset, to: dayStart(Date()))
            let before = original.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
            let after = updated.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
            if before != after { lines.append(day.formatted(.dateTime.weekday(.wide)) + ": \(before) → \(after) min planned.") }
        }
        if let warning = updated.warnings.first { lines.append(warning) }
        if lines.isEmpty { lines.append("Your remaining study still fits. Already recorded minutes stay saved.") }
        return Array(lines.prefix(4))
    }
    private func reply(_ value: String) {
        messages.append(.init(text: value, user: false))
        if speakAnswers { speaker.speak(AVSpeechUtterance(string: value)) }
    }
    @MainActor private func send() async {
        guard !busy, pending == nil else { return }
        speech.stop(); speaker.stopSpeaking(at: .immediate)
        let request = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        let history = messages
        messages.append(.init(text: request, user: true)); text = ""; busy = true
        defer { busy = false }
        do {
            let action: StudyAssistantAction
            if request.count <= 160, !request.localizedCaseInsensitiveContains(" and "), let local = StudyAssistantRouter.local(request, store: store) { action = local }
            else if online && (request.count > 160 || request.localizedCaseInsensitiveContains(" and ")) {
                action = try await StudyAssistantOnline.request(request, store: store, shareContext: shareContext, history: history)
            }
            else if appleAI && StudyAppleAI.available {
                do { action = try await StudyAppleAI.request(request, store: store, shareContext: shareContext) }
                catch {
                    reply("Apple’s on-device assistant couldn’t complete this request. Try a shorter request, or turn off Apple on-device AI in AI connection to choose online AI or local commands.")
                    return
                }
            }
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
            let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
            proposalSnapshot = try? encoder.encode(store.data)
            switch action {
            case .proposal(let proposal): pendingText = proposal.summary
            case .checklist(let id, let title): pendingText = "Add ‘\(title)’ to \(store.className(id))? It will appear only in your checklist."
            case .completeTask(let id): pendingText = "Check off ‘\((store.data.checklistTasks ?? []).first { $0.id == id }?.title ?? "this task")’?"
            case .completeAssignment(let id): pendingText = "Mark ‘\(store.event(id)?.title ?? "this assignment")’ finished?"
            case .start(let id): pendingText = "Start the timer for ‘\(store.plan().blocks.first { $0.id == id }.flatMap { store.event($0.eventID)?.title } ?? "this session")’?"
            case .pause: pendingText = "Pause your active timer?"
            case .resume: pendingText = "Resume your paused timer?"
            case .submit: pendingText = "Save whole elapsed minutes and end your active session?"
            case .budget(let date, let minutes): pendingText = "Set the study budget for \(date.formatted(date: .abbreviated, time: .omitted)) to \(minutesLabel(minutes))? This total includes already recorded study minutes. Your remaining study sessions will update automatically."
            default: break
            }
            reply("Review the changes below.")
            confirm = true
        }
    }
    private func apply() {
        guard let action = pending else { return }; pending = nil
        switch action {
        case .proposal(let proposal):
            do {
                let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
                guard let proposalSnapshot, try encoder.encode(store.data) == proposalSnapshot else { throw CanvasFeedError.message("Your plan changed while reviewing. Ask again for an up-to-date preview.") }
                try proposal.apply(store: store)
                reply("Applied \(proposal.changes.count) changes and updated your study plan.")
            } catch { reply(error.localizedDescription) }
        case .checklist(let id, let title):
            guard id == nil || store.data.classes.contains(where: { $0.id == id }) else { reply("That calendar no longer exists."); return }
            if store.data.checklistTasks == nil { store.data.checklistTasks = [] }
            store.data.checklistTasks?.append(ChecklistTask(classID: id, title: title)); store.save(); reply("Added ‘\(title)’ to your checklist.")
        case .completeTask(let id):
            guard let index = store.data.checklistTasks?.firstIndex(where: { $0.id == id }) else { reply("That task no longer exists."); return }
            store.completeChecklist(store.data.checklistTasks![index].id); reply("Checked off the task. You can uncheck it in Today.")
        case .completeAssignment(let id):
            guard let event = store.event(id), event.kind == .assignment else { reply("That assignment is no longer available."); return }
            if !event.assignmentDone { store.toggleAssignment(id) }; reply("Marked the assignment finished.")
        case .start(let id):
            guard store.data.focus == nil, let block = store.plan().blocks.first(where: { $0.id == id && sameDay($0.date, Date()) }) else { reply("The session changed or another timer is active. Ask again."); return }
            store.startTimer(block); reply("Started your study timer. Open it from the options at the top, return to Today, or ask me to pause or submit.")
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
