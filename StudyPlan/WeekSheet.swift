import SwiftUI

/// The planning horizon: study load per day against capacity, deadlines named inline,
/// and the full calendar one segment away. Used as the Week page and inside WeekSheet.
struct WeekPage: View {
    @ObservedObject var store: StudyStore
    @Binding var mode: Int
    @Binding var selectedDay: Date
    @Binding var classFilter: UUID?
    @State private var editing: Deadline?
    @State private var reviewing = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(rangeTitle).font(.title3.weight(.semibold)).foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                SegmentedChoice(options: [("Load", 0), ("Calendar", 1)], selection: $mode).frame(width: 196)
            }
            .padding(.horizontal, 24)
            Button { reviewing = true } label: {
                HStack(spacing: 12) {
                    lastWeekText.font(.subheadline).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text("Review").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text2)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.text3)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .accessibilityHint("Opens the weekly review")
            filters
            if mode == 0 { weekList } else { CalendarPane(store: store, classFilter: classFilter, selectedDay: $selectedDay) }
        }
        .sheet(item: $editing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
        .sheet(isPresented: $reviewing) { WeeklyReviewView(store: store) }
    }

    /// New deadlines from the calendar default to the selected day, at the current hour.
    static func addDate(mode: Int, selectedDay: Date) -> Date {
        guard mode == 1 else { return Date() }
        let time = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return Calendar.current.date(bySettingHour: time.hour ?? 9, minute: time.minute ?? 0, second: 0, of: selectedDay) ?? selectedDay
    }

    private var rangeTitle: String {
        let start = Date(), end = dayAdding(6, to: Date())
        let sameMonth = Calendar.current.isDate(start, equalTo: end, toGranularity: .month)
        let first = start.formatted(.dateTime.month(.abbreviated).day())
        let last = sameMonth ? end.formatted(.dateTime.day()) : end.formatted(.dateTime.month(.abbreviated).day())
        return "\(first) to \(last)"
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                Button("All classes") { classFilter = nil }
                    .buttonStyle(FilterButtonStyle(selected: classFilter == nil))
                    .accessibilityAddTraits(classFilter == nil ? .isSelected : [])
                ForEach(store.data.classes) { schoolClass in
                    Button { classFilter = classFilter == schoolClass.id ? nil : schoolClass.id } label: {
                        HStack(spacing: 7) {
                            Circle().fill(schoolClass.color.color).frame(width: 8, height: 8)
                            Text(schoolClass.name)
                        }
                    }
                    .buttonStyle(FilterButtonStyle(selected: classFilter == schoolClass.id))
                    .accessibilityAddTraits(classFilter == schoolClass.id ? .isSelected : [])
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Week

    private var weekList: some View {
        let plan = store.plan()
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<7, id: \.self) { offset in
                    let day = dayAdding(offset, to: dayStart(Date()))
                    if offset > 0 { Hairline() }
                    dayRow(day, plan: plan)
                }
                if !plan.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        PanelHeading("Fit check")
                        ForEach(plan.warnings, id: \.self) { warning in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.accentText).frame(width: 24)
                                    .accessibilityLabel("Warning")
                                Text(warning).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 20)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func dayRow(_ day: Date, plan: StudyPlan) -> some View {
        let isToday = sameDay(day, Date())
        let planned = plan.blocks.filter { sameDay($0.date, day) }.reduce(0) { $0 + $1.minutes }
        let recorded = isToday ? store.records(on: day).reduce(0) { $0 + $1.minutes } : 0
        let capacity = Planner.fullCapacity(data: store.data, on: day)
        let deadlines = store.data.events
            .filter { sameDay($0.date, day) && !($0.kind == .assignment && $0.assignmentDone) }
            .filter { classFilter == nil || $0.classID == classFilter }
            .sorted { $0.date < $1.date }
        let over = planned + recorded > capacity
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(isToday ? "Today" : day.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isToday ? Palette.accentText : Palette.text)
                Text(day.formatted(.dateTime.day())).font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Palette.text3)
            }
            .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    LoadTrack(recorded: recorded, planned: planned, capacity: capacity).frame(width: 96)
                    Text(loadText(recorded: recorded, planned: planned, capacity: capacity, isToday: isToday))
                        .font(over ? .subheadline.weight(.semibold) : .subheadline).monospacedDigit()
                        .foregroundStyle(over ? Palette.accentText : Palette.text3)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                .frame(minHeight: 22)
                .accessibilityElement(children: .combine)
                ForEach(deadlines) { event in
                    Button { editing = event } label: {
                        HStack(spacing: 8) {
                            Circle().fill(store.color(event.classID)).frame(width: 8, height: 8)
                            Text(event.title).foregroundStyle(Palette.text).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 6)
                            Text(event.date.formatted(date: .omitted, time: .shortened)).monospacedDigit().foregroundStyle(Palette.text3)
                        }
                        .font(.subheadline)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(event.kind.rawValue), \(event.title), \(store.className(event.classID)), \(event.date.formatted(date: .omitted, time: .shortened))")
                    .accessibilityHint("Opens the deadline to edit")
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func loadText(recorded: Int, planned: Int, capacity: Int, isToday: Bool) -> String {
        if isToday { return "\(recorded) done, \(planned) left" }
        if capacity == 0 && planned == 0 { return "No study time" }
        return "\(planned) of \(capacity) min"
    }

    private var lastWeekText: Text {
        let thisWeek = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? dayStart(Date())
        let start = dayAdding(-7, to: thisWeek)
        let recorded = store.data.records.filter { $0.date >= start && $0.date < thisWeek }.reduce(0) { $0 + $1.minutes }
        let planned = (store.data.dailySnapshots ?? []).filter { $0.date >= start && $0.date < thisWeek }.reduce(0) { $0 + $1.plannedMinutes }
        let done = store.data.events.filter {
            guard let at = $0.assignmentCompletedAt else { return false }
            return $0.assignmentDone && at >= start && at < thisWeek
        }.count
        let plannedPart = planned > 0 ? " of \(shortMinutes(planned)) planned" : " recorded"
        let summary = "\(shortMinutes(recorded))\(plannedPart), \(done == 1 ? "1 assignment" : "\(done) assignments") done."
        return Text("\(Text("Last week ").foregroundStyle(Palette.text).fontWeight(.semibold))\(Text(summary).foregroundStyle(Palette.text2))")
    }
}

/// Week as a sheet, for places outside the pages (the assistant's options).
struct WeekSheet: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var selectedDay = Date()
    @State private var classFilter: UUID?
    @State private var adding = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                HStack {
                    Text("Week").font(.title2.weight(.semibold)).tracking(-0.5).foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { adding = true } label: { Label("Deadline", systemImage: "plus") }
                        .buttonStyle(PrimaryButtonStyle(height: 44, fullWidth: false))
                        .fixedSize()
                        .disabled(store.data.classes.isEmpty)
                    CircleIconButton(systemImage: "xmark", label: "Close") { dismiss() }
                }
                .padding(.leading, 24).padding(.trailing, 16).padding(.top, 20)
                WeekPage(store: store, mode: $mode, selectedDay: $selectedDay, classFilter: $classFilter)
            }
            .background(Palette.raised)
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationBackground(Palette.raised)
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $adding) {
            EventEditor(store: store, initialDate: WeekPage.addDate(mode: mode, selectedDay: selectedDay), preferredClass: classFilter)
        }
    }
}

/// Planned minutes against a day's capacity. Recorded time is solid, planned is muted,
/// anything past capacity is accent, and a tick marks the capacity itself.
struct LoadTrack: View {
    let recorded: Int
    let planned: Int
    let capacity: Int

    var body: some View {
        GeometryReader { proxy in
            let total = recorded + planned
            let scale = Double(max(1, capacity, total))
            let width = proxy.size.width
            let doneWidth = width * Double(recorded) / scale
            let usedWidth = width * Double(min(total, capacity)) / scale
            let overWidth = width * Double(max(0, total - capacity)) / scale
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.raised3)
                Capsule().fill(Palette.text3).frame(width: usedWidth)
                Capsule().fill(Palette.text).frame(width: min(doneWidth, usedWidth))
                if overWidth > 0 {
                    Capsule().fill(Palette.accent).frame(width: overWidth).offset(x: usedWidth)
                    Capsule().fill(Palette.text).frame(width: 2, height: 16).offset(x: usedWidth - 1)
                }
            }
            .frame(height: 8)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

// MARK: - Calendar pane

struct CalendarEntry: Identifiable {
    var id: String
    var eventID: UUID
    var classID: UUID
    var date: Date
    var title: String
    var studyMinutes: Int?
}

/// Month and week calendars inside the Week sheet. Class filtering comes from the sheet.
struct CalendarPane: View {
    @ObservedObject var store: StudyStore
    var classFilter: UUID?
    @Binding var selectedDay: Date
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var month = Date()
    @State private var weekMode = false
    @State private var editing: Deadline?
    @AppStorage("showStudyOnCalendar") private var showStudy = true
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)

    private var monthStart: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: month)) ?? month
    }

    private var dates: [Date?] {
        let calendar = Calendar.current
        let count = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let weekday = calendar.component(.weekday, from: monthStart)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        var result: [Date?] = Array(repeating: nil, count: offset)
        result += (0..<count).map { Optional(dayAdding($0, to: monthStart)) }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    private var weekdayLabels: [String] {
        let names = Calendar.current.veryShortWeekdaySymbols
        let offset = Calendar.current.firstWeekday - 1
        return Array(names[offset...]) + Array(names[..<offset])
    }

    private var entries: [CalendarEntry] {
        var result = store.data.events.filter { !($0.kind == .assignment && $0.assignmentDone) }.map {
            CalendarEntry(id: $0.id.uuidString, eventID: $0.id, classID: $0.classID, date: $0.date, title: $0.title, studyMinutes: nil)
        }
        if showStudy {
            result += store.plan().blocks.compactMap { block in
                guard let event = store.event(block.eventID) else { return nil }
                return CalendarEntry(id: block.id.uuidString, eventID: event.id, classID: event.classID, date: block.date, title: store.topicName(block) ?? "Study \(store.className(event.classID))", studyMinutes: block.minutes)
            }
        }
        return result.filter { classFilter == nil || $0.classID == classFilter }.sorted { $0.date < $1.date }
    }

    var body: some View {
        let currentEntries = entries
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Text(weekMode ? weekTitle : month.formatted(.dateTime.month(.wide).year()))
                        .font(.title3.weight(.semibold)).foregroundStyle(Palette.text)
                    Spacer()
                    if !sameDay(selectedDay, Date()) || !Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month) {
                        Button("Today") { month = Date(); selectedDay = Date() }
                            .buttonStyle(QuietButtonStyle(color: Palette.accentText))
                            .padding(.trailing, 4)
                    }
                    CircleIconButton(systemImage: "chevron.left", label: weekMode ? "Previous week" : "Previous month") { changeMonth(-1) }
                    CircleIconButton(systemImage: "chevron.right", label: weekMode ? "Next week" : "Next month") { changeMonth(1) }
                }
                HStack {
                    SegmentedChoice(options: [("Month", false), ("Week", true)], selection: $weekMode).frame(width: 160)
                    Spacer()
                    Toggle("Study sessions", isOn: $showStudy).font(.subheadline).foregroundStyle(Palette.text2)
                        .fixedSize().tint(Palette.accent)
                }
                if textSize.isAccessibilitySize {
                    DatePicker("Choose calendar date", selection: $selectedDay, displayedComponents: .date)
                } else if weekMode {
                    WeekCalendarGrid(store: store, selectedDay: $selectedDay, entries: currentEntries) { editing = store.event($0.eventID) }
                } else {
                    monthGrid(currentEntries)
                }
                agenda(currentEntries)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $editing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
    }

    private var weekTitle: String {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: selectedDay)?.start ?? selectedDay
        return "Week of \(start.formatted(.dateTime.month(.abbreviated).day()))"
    }

    private func monthGrid(_ entries: [CalendarEntry]) -> some View {
        VStack(spacing: 6) {
            LazyVGrid(columns: columns) {
                ForEach(weekdayLabels.indices, id: \.self) {
                    Text(weekdayLabels[$0]).font(.caption.weight(.semibold)).foregroundStyle(Palette.text3)
                }
            }
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(dates.indices, id: \.self) { index in
                    if let date = dates[index] {
                        dayCell(date, entries: entries.filter { sameDay($0.date, date) })
                    } else { Color.clear.frame(height: 56) }
                }
            }
        }
    }

    private func dayCell(_ date: Date, entries: [CalendarEntry]) -> some View {
        let selected = sameDay(date, selectedDay)
        let today = sameDay(date, Date())
        return Button { selectedDay = date } label: {
            VStack(spacing: 5) {
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(.subheadline.weight(selected || today ? .semibold : .regular)).monospacedDigit()
                    .foregroundStyle(selected ? Palette.canvas : today ? Palette.accentText : Palette.text)
                    .frame(width: 30, height: 30)
                    .background(selected ? Palette.text : .clear, in: Circle())
                HStack(spacing: 3) {
                    let classes = entries.map(\.classID).reduce(into: [UUID]()) { if !$0.contains($1) { $0.append($1) } }
                    ForEach(classes.prefix(3), id: \.self) { id in
                        Circle().fill(store.color(id)).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityValue(entries.isEmpty ? "No events" : entries.map(\.title).joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func agenda(_ entries: [CalendarEntry]) -> some View {
        let items = entries.filter { sameDay($0.date, selectedDay) }
        return VStack(alignment: .leading, spacing: 0) {
            Text(selectedDay.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(.headline).foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            if items.isEmpty {
                Text(store.data.classes.isEmpty ? "Add a class in Plan first." : "Nothing on this day. Use Add deadline to plan for one.")
                    .font(.body).foregroundStyle(Palette.text3).frame(minHeight: 44)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
                if index > 0 { Hairline().padding(.leading, 15) }
                Button { editing = store.event(entry.eventID) } label: {
                    HStack(spacing: 12) {
                        Capsule().fill(store.color(entry.classID)).frame(width: 3, height: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title).font(.body).foregroundStyle(Palette.text).multilineTextAlignment(.leading)
                            Text("\(store.className(entry.classID)), \(entry.date.formatted(date: .omitted, time: .shortened))")
                                .font(.subheadline).foregroundStyle(Palette.text3)
                        }
                        Spacer()
                        if let minutes = entry.studyMinutes {
                            Text("\(minutes) min").font(.subheadline).monospacedDigit().foregroundStyle(Palette.text3)
                        }
                    }
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func changeMonth(_ amount: Int) {
        if weekMode {
            selectedDay = dayAdding(amount * 7, to: selectedDay)
            month = selectedDay
            return
        }
        let next = Calendar.current.date(byAdding: .month, value: amount, to: monthStart) ?? month
        month = next
        selectedDay = next
    }
}
