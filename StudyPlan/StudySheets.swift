import SwiftUI

// Sheets opened from Today, Week, and Plan. Each has one job, one primary action at the
// bottom, and no grouped cards. Behavior matches the screens they replaced.

// MARK: - Study less today

struct BusyTodayView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 30

    var body: some View {
        let recorded = store.records(on: Date()).reduce(0) { $0 + $1.minutes }
        let current = store.data.setting(on: Date())
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("How much can you study today?")
                        .font(.title2.weight(.semibold)).tracking(-0.4).foregroundStyle(Palette.text)
                    DurationControl(minutes: $minutes, maximum: 1440, step: 15, presets: [0, 15, 30, 45, 60, 90])
                    VStack(alignment: .leading, spacing: 8) {
                        line("clock", current == -1 ? "Today has no limit right now." : "Today's budget is \(shortMinutes(current)) right now.")
                        if recorded > 0 { line("checkmark.circle", "\(shortMinutes(recorded)) already recorded counts toward this.") }
                        line("arrow.right.circle", minutes == 0 ? "No more study today. Everything moves to later days." : "Anything that no longer fits moves to later days before each deadline.")
                    }
                }
                .padding(.horizontal, 24).padding(.top, 12)
            }
            .background(Palette.raised)
            .studySheet("Study less today")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .primaryAction("Set today to \(minutes == 0 ? "0 min" : shortMinutes(minutes))", disabled: store.data.focus != nil) {
                store.busyToday(minutes: minutes); dismiss()
            }
            .onAppear {
                let start = current == -1 ? 60 : current
                minutes = max(0, min(start, max(recorded, start - 30)))
            }
        }
        .studySheetPresentation()
    }

    private func line(_ icon: String, _ text: String) -> some View {
        Label { Text(text).foregroundStyle(Palette.text2) } icon: { Image(systemName: icon).foregroundStyle(Palette.text3) }
            .font(.subheadline)
    }
}

// MARK: - Fresh plan preview

struct VoicePlanReview: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var applied = false
    @State private var previous: FrozenDay?
    @State private var previousDirty: Bool?

    var body: some View {
        let plan = applied ? store.plan() : Planner.compute(data: store.data, preserveToday: false)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(applied ? "Your plan is updated" : "Here's a fresh plan")
                            .font(.title2.weight(.semibold)).tracking(-0.4).foregroundStyle(Palette.text)
                            .contentTransition(.opacity)
                        Text(applied ? "Sessions below are now your plan." : "Nothing changes until you use it.")
                            .font(.subheadline).foregroundStyle(Palette.text3)
                    }
                    ForEach(plan.warnings, id: \.self) { warning in
                        Label { Text(warning).foregroundStyle(Palette.text) } icon: {
                            Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.accentText)
                        }
                        .font(.subheadline)
                    }
                    ForEach(0..<7, id: \.self) { offset in
                        day(dayAdding(offset, to: dayStart(Date())), blocks: plan.blocks)
                    }
                }
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 16)
            }
            .background(Palette.raised)
            .studySheet("Fresh plan")
            .toolbar {
                if !applied { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                if applied {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Undo") {
                            withAnimation(.snappy) {
                                store.data.frozenDay = previous
                                store.data.replanNeeded = previousDirty
                                store.save(); applied = false
                            }
                        }
                        .disabled(store.data.focus != nil)
                    }
                }
            }
            .primaryAction(applied ? "Done" : "Use this plan", systemImage: applied ? "checkmark" : nil, disabled: store.data.focus != nil) {
                if applied { dismiss(); return }
                previous = store.data.frozenDay; previousDirty = store.data.replanNeeded
                withAnimation(.snappy) { store.replan(); applied = true }
            }
            .sensoryFeedback(.success, trigger: applied) { _, new in new }
        }
        .studySheetPresentation()
    }

    private func day(_ day: Date, blocks: [StudyBlock]) -> some View {
        let items = blocks.filter { sameDay($0.date, day) }
        let total = items.reduce(0) { $0 + $1.minutes }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(sameDay(day, Date()) ? "Today" : day.formatted(.dateTime.weekday(.wide)))
                    .font(.headline).foregroundStyle(sameDay(day, Date()) ? Palette.accentText : Palette.text)
                Spacer()
                Text(total == 0 ? "Free" : shortMinutes(total)).font(.subheadline).monospacedDigit().foregroundStyle(Palette.text3)
            }
            .frame(minHeight: 32)
            .accessibilityElement(children: .combine)
            ForEach(items) { block in
                if let event = store.event(block.eventID) {
                    HStack(spacing: 12) {
                        Capsule().fill(store.color(event.classID)).frame(width: 3, height: 26)
                        Text(block.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                            .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.text)
                            .frame(width: 46, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(store.topicName(block) ?? event.title).font(.subheadline).foregroundStyle(Palette.text).lineLimit(1)
                            Text(store.className(event.classID)).font(.footnote).foregroundStyle(Palette.text3)
                        }
                        Spacer()
                        Text("\(block.minutes) min").font(.subheadline).monospacedDigit().foregroundStyle(Palette.text3)
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                }
            }
            Hairline().padding(.top, 8)
        }
    }
}

// MARK: - Record time

struct LogMinutesView: View {
    @ObservedObject var store: StudyStore
    let block: StudyBlock
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 0

    private var maximum: Int {
        guard store.event(block.eventID) != nil else { return 0 }
        return store.sessionRemaining(block)
    }

    var body: some View {
        let event = store.event(block.eventID)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let event {
                            Text(store.className(event.classID)).font(.headline).foregroundStyle(store.color(event.classID).onDark)
                        }
                        Text(store.topicName(block) ?? event?.title ?? "Study session")
                            .font(.title2.weight(.semibold)).tracking(-0.4).foregroundStyle(Palette.text)
                    }
                    DurationControl(minutes: $minutes, maximum: max(0, maximum), step: 5, presets: [10, 15, 20, 30, 45, 60])
                    Text(maximum == 0
                         ? "This session is already complete."
                         : "Up to \(shortMinutes(maximum)) left in this session. Reaching it checks the session off.")
                        .font(.subheadline).foregroundStyle(Palette.text3)
                }
                .padding(.horizontal, 24).padding(.top, 12)
            }
            .background(Palette.raised)
            .studySheet("Record time")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .primaryAction("Save \(minutes) min", disabled: minutes <= 0 || maximum == 0) {
                store.log(minutes, block: block); dismiss()
            }
            .onAppear { minutes = min(20, maximum) }
        }
        .studySheetPresentation()
    }
}

// MARK: - Fit preview for a new study goal

struct FeasibilityView: View {
    @ObservedObject var store: StudyStore
    let candidate: Deadline
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let proposed = store.preview(candidate)
        let baseline = Planner.compute(data: store.data, preserveToday: false)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if proposed.warnings.isEmpty {
                        Label("This goal fits your free time.", systemImage: "checkmark.circle")
                            .font(.headline).foregroundStyle(Palette.text)
                    } else {
                        ForEach(proposed.warnings, id: \.self) { warning in
                            Label { Text(warning).foregroundStyle(Palette.text) } icon: {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.accentText)
                            }
                        }
                    }
                    VStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { offset in
                            let day = dayAdding(offset, to: dayStart(Date()))
                            let total = proposed.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
                            let old = baseline.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
                            if offset > 0 { Hairline() }
                            HStack {
                                Text(sameDay(day, Date()) ? "Today" : day.formatted(.dateTime.weekday(.wide)))
                                    .foregroundStyle(Palette.text)
                                Spacer()
                                if total != old {
                                    Text(total > old ? "+\(total - old) min" : "\(total - old) min")
                                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                                        .foregroundStyle(total > old ? Palette.accentText : Palette.text3)
                                }
                                Text(total == 0 ? "Free" : shortMinutes(total)).monospacedDigit().foregroundStyle(Palette.text2)
                                    .frame(minWidth: 70, alignment: .trailing)
                            }
                            .frame(minHeight: 46)
                        }
                    }
                    Text("Saving the deadline replans right away.").font(.footnote).foregroundStyle(Palette.text3)
                }
                .padding(.horizontal, 24).padding(.top, 12)
            }
            .background(Palette.raised)
            .studySheet("Will it fit?")
            .toolbar { Button("Done") { dismiss() } }
        }
        .studySheetPresentation()
    }
}

// MARK: - Deadline editor

struct EventEditor: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    let existing: Deadline?
    @State private var eventID: UUID
    @State private var classID: UUID?
    @State private var kind: DeadlineKind
    @State private var title: String
    @State private var date: Date
    @State private var minutes: Int
    @State private var topics: [TestTopic]
    @State private var deleting = false
    @State private var showingPreview = false
    @State private var eventDuration = 60

    init(store: StudyStore, initialDate: Date, existing: Deadline? = nil, preferredClass: UUID? = nil) {
        self.store = store
        self.existing = existing
        _eventID = State(initialValue: existing?.id ?? UUID())
        _classID = State(initialValue: existing?.classID ?? preferredClass ?? store.data.classes.first?.id)
        _kind = State(initialValue: existing?.kind ?? .test)
        _title = State(initialValue: existing?.title ?? "")
        _date = State(initialValue: existing?.date ?? initialDate)
        _minutes = State(initialValue: max(1, existing?.studyMinutes ?? 120))
        _topics = State(initialValue: existing?.topics ?? [])
        _eventDuration = State(initialValue: max(1, Int((existing?.endDate ?? initialDate.addingTimeInterval(3600)).timeIntervalSince(existing?.date ?? initialDate) / 60)))
    }

    private var canSave: Bool {
        guard classID != nil else { return false }
        if kind.needsStudy { return minutes >= 0 && minutes <= 12000 }
        if kind == .event && eventDuration <= 0 { return false }
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var candidate: Deadline? {
        guard let classID, canSave else { return nil }
        var result = Deadline(
            classID: classID, kind: kind,
            title: kind.needsStudy && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "\(store.className(classID)) \(kind.rawValue)" : title.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date, studyMinutes: kind.needsStudy ? minutes : 0,
            topics: kind.needsStudy ? topics.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } : nil
        )
        result.endDate = kind == .event ? date.addingTimeInterval(Double(max(1, eventDuration)) * 60) : nil
        result.canvasSourceKey = existing?.canvasSourceKey
        result.id = eventID
        result.assignmentDone = existing?.kind == kind && existing?.assignmentDone == true
        result.assignmentCompletedAt = result.assignmentDone ? existing?.assignmentCompletedAt : nil
        return result
    }

    var body: some View {
        NavigationStack {
            StudyForm {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(DeadlineKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                    TextField(kind.needsStudy ? "Name (optional), like Unit 3 test" : "Name", text: $title, axis: .vertical)
                        .lineLimit(1...4).font(.title3.weight(.semibold))
                    CalendarSelector(calendars: store.data.classes, selection: $classID)
                    DatePicker(kind == .assignment ? "Due" : "Starts", selection: $date, displayedComponents: [.date, .hourAndMinute])
                }
                if kind.needsStudy {
                    Section {
                        DurationControl(minutes: $minutes, maximum: 12000, step: 15, presets: [30, 60, 90, 120, 180, 300])
                        Button { showingPreview = true } label: { Label("Will it fit?", systemImage: "chart.bar.xaxis") }
                            .foregroundStyle(Palette.accentText)
                            .disabled(!canSave)
                    } header: { Text("Study goal").foregroundStyle(Palette.text2) }
                    Section {
                        ForEach($topics) { $topic in
                            HStack {
                                TextField("Topic", text: $topic.name)
                                ConfidenceDots(value: $topic.confidence)
                            }
                        }
                        .onDelete { topics.remove(atOffsets: $0) }
                        Button { topics.append(TestTopic()) } label: { Label("Add topic", systemImage: "plus") }
                            .foregroundStyle(Palette.accentText)
                    } header: { Text("Topics").foregroundStyle(Palette.text2) } footer: {
                        Text("Fewer dots means less confident, so it gets more time.").foregroundStyle(Palette.text3)
                    }
                } else if kind == .event {
                    Section {
                        DurationControl(minutes: $eventDuration, maximum: 1440, step: 15, presets: [30, 60, 90, 120, 180])
                    } header: { Text("How long").foregroundStyle(Palette.text2) } footer: {
                        Text("Study won't be planned during this time.").foregroundStyle(Palette.text3)
                    }
                }
                if store.data.focus != nil {
                    Section { Text("Finish or discard the running session before saving.").foregroundStyle(Palette.accentText) }
                }
                let recorded = store.data.records.filter { $0.eventID == eventID }.sorted { $0.date > $1.date }
                if existing != nil && !recorded.isEmpty {
                    Section {
                        ForEach(recorded) { record in
                            HStack {
                                Text(record.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                                    .foregroundStyle(Palette.text)
                                Spacer()
                                Text(shortMinutes(record.minutes)).monospacedDigit().foregroundStyle(Palette.text3)
                                Button("Undo") { withAnimation(.snappy) { store.undoRecord(record.id) } }
                                    .buttonStyle(QuietButtonStyle())
                                    .accessibilityLabel("Undo \(minutesLabel(record.minutes)) recorded \(record.date.formatted(date: .abbreviated, time: .omitted))")
                            }
                        }
                    } header: { Text("Recorded time").foregroundStyle(Palette.text2) }
                }
                if existing != nil {
                    Section {
                        Button("Delete \(kind.rawValue.lowercased())", role: .destructive) { deleting = true }
                            .disabled(store.data.focus != nil)
                    }
                }
            }
            .studySheet(existing == nil ? "New deadline" : "Edit \(kind.rawValue.lowercased())")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let candidate { store.upsert(candidate); store.replan(); dismiss() }
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave || store.data.focus != nil)
                }
            }
            .sheet(isPresented: $showingPreview) {
                if let candidate { FeasibilityView(store: store, candidate: candidate) }
            }
            .confirmationDialog("Delete this and its recorded progress?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteEvent(eventID); store.replan(); dismiss() }
            }
        }
        .studySheetPresentation()
    }
}

// MARK: - New to-do

struct ChecklistTaskEditor: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var classID: UUID?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            StudyForm {
                Section {
                    TextField("Like bring calculator", text: $title, axis: .vertical)
                        .lineLimit(1...6).font(.title3.weight(.semibold))
                        .focused($focused)
                    CalendarSelector(calendars: store.data.classes, selection: $classID, noneTitle: "Personal")
                } footer: {
                    Text("To-dos have no due date or study time.").foregroundStyle(Palette.text3)
                }
            }
            .studySheet("New to-do")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if store.data.checklistTasks == nil { store.data.checklistTasks = [] }
                        store.data.checklistTasks?.append(ChecklistTask(classID: classID, title: title.trimmingCharacters(in: .whitespacesAndNewlines)))
                        store.save(); dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
        .studySheetPresentation()
    }
}

// MARK: - Completed tasks

struct CompletedTasksView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let tasks = (store.data.checklistTasks ?? []).filter { $0.done }
        let assignments = store.data.events.filter { $0.kind == .assignment && $0.assignmentDone }
            .sorted { ($0.assignmentCompletedAt ?? $0.date) > ($1.assignmentCompletedAt ?? $1.date) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if tasks.isEmpty && assignments.isEmpty {
                        Text("Things you check off land here, so you can bring them back.")
                            .font(.body).foregroundStyle(Palette.text3).padding(.top, 20)
                    }
                    if !assignments.isEmpty {
                        section("Assignments", items: assignments.map { ($0.id, $0.title, store.className($0.classID)) }) { id in
                            store.toggleAssignment(id)
                        }
                    }
                    if !tasks.isEmpty {
                        section("To-dos", items: tasks.map { ($0.id, $0.title, store.className($0.classID)) }) { id in
                            if let index = store.data.checklistTasks?.firstIndex(where: { $0.id == id }) {
                                store.data.checklistTasks?[index].done = false; store.save()
                            }
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
            }
            .background(Palette.raised)
            .studySheet("Completed")
            .toolbar { Button("Done") { dismiss() } }
        }
        .studySheetPresentation()
    }

    private func section(_ title: String, items: [(UUID, String, String)], restore: @escaping (UUID) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelHeading(title)
            ForEach(Array(items.enumerated()), id: \.element.0) { index, item in
                if index > 0 { Hairline().padding(.leading, 39) }
                HStack(alignment: .top, spacing: 6) {
                    CheckCircleButton(done: true, label: "Bring back \(item.1)") {
                        withAnimation(.easeInOut(duration: 0.28)) { restore(item.0) }
                    }
                    .padding(.leading, -11)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.1).strikethrough(true, color: Palette.text3).foregroundStyle(Palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(item.2).font(.subheadline).foregroundStyle(Palette.text3)
                    }
                    .padding(.top, 11)
                    Spacer(minLength: 0)
                }
                .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
    }
}

// MARK: - Class editor

struct ClassEditor: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    let classID: UUID
    @State private var name: String
    @State private var color: ClassColor

    init(store: StudyStore, schoolClass: SchoolClass) {
        self.store = store
        classID = schoolClass.id
        _name = State(initialValue: schoolClass.name)
        _color = State(initialValue: schoolClass.color)
    }

    var body: some View {
        StudyForm {
            Section {
                TextField("Class name", text: $name).font(.title3.weight(.semibold))
                ClassColorChooser(selection: $color)
            }
        }
        .studySheet("Edit class")
        .toolbar {
            Button("Save") { store.updateClass(classID, name: name, color: color); dismiss() }
                .fontWeight(.semibold)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

// MARK: - Study insights

struct StudyInsightsView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var proposed: Int = 60
    @State private var days: Set<Int> = Set(1...5)
    @State private var applied = false

    var body: some View {
        let history = StudyInsights.loggedDays(store.data)
        let suggestion = StudyInsights.suggestion(store.data)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if history.isEmpty {
                        Text("Record study on a few days and your usual pace shows up here.")
                            .font(.body).foregroundStyle(Palette.text3).padding(.top, 12)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 32) {
                            stat(shortMinutes(StudyInsights.median(history.map { $0.1 })), "typical study day")
                            stat("\(history.count)", history.count == 1 ? "day with study" : "days with study")
                        }
                        Text("From the last 28 days, counting only days you recorded.")
                            .font(.footnote).foregroundStyle(Palette.text3)
                    }
                    if let suggestion {
                        VStack(alignment: .leading, spacing: 12) {
                            PanelHeading("Try this as your budget")
                            DurationControl(minutes: $proposed, maximum: 1440, step: 15, presets: [suggestion, 30, 60, 90, 120].reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
                            weekdayToggles
                            if applied {
                                Label("Budgets updated", systemImage: "checkmark.circle").font(.subheadline).foregroundStyle(Palette.text2)
                            }
                        }
                        .onAppear { if !applied { proposed = suggestion } }
                    } else if !history.isEmpty {
                        Text("Record study on at least three days to get a suggested budget.")
                            .font(.subheadline).foregroundStyle(Palette.text3)
                    }
                    if !history.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            PanelHeading("Recent days")
                            ForEach(Array(history.reversed().prefix(10).enumerated()), id: \.element.0) { index, item in
                                if index > 0 { Hairline() }
                                HStack {
                                    Text(item.0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).foregroundStyle(Palette.text)
                                    Spacer()
                                    Text(shortMinutes(item.1)).monospacedDigit().foregroundStyle(Palette.text2)
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 16)
            }
            .background(Palette.raised)
            .studySheet("Study insights")
            .toolbar { Button("Done") { dismiss() } }
            .modifier(OptionalPrimary(show: suggestion != nil,
                                      title: "Use for \(days.count) \(days.count == 1 ? "day" : "days")",
                                      disabled: days.isEmpty || store.data.focus != nil) {
                for index in days { store.setWeekly(index, minutes: proposed) }
                withAnimation { applied = true }
            })
        }
        .studySheetPresentation()
    }

    private var weekdayToggles: some View {
        HStack(spacing: 0) {
            ForEach((0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 }, id: \.self) { index in
                let on = days.contains(index)
                Button {
                    if on { days.remove(index) } else { days.insert(index) }
                } label: {
                    Text(Calendar.current.veryShortWeekdaySymbols[index])
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(on ? Palette.canvas : Palette.text2)
                        .frame(width: 38, height: 38)
                        .background(on ? Palette.text : .clear, in: Circle())
                        .overlay(Circle().strokeBorder(on ? .clear : Palette.line))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.weekdaySymbols[index])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Palette.text)
            Text(label).font(.subheadline).foregroundStyle(Palette.text2)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OptionalPrimary: ViewModifier {
    let show: Bool
    let title: String
    let disabled: Bool
    let action: () -> Void
    func body(content: Content) -> some View {
        if show { content.primaryAction(title, disabled: disabled, action: action) } else { content }
    }
}
