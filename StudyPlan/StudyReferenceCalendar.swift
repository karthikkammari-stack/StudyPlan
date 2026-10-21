import SwiftUI

struct FocusWeekView: View {
    @ObservedObject var store: StudyStore
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var calendarID: UUID?
    @State private var monthMode = false
    @State private var start = dayStart(Date())
    @State private var selected = dayStart(Date())
    @State private var adding = false
    @State private var editing: Deadline?
    @State private var review = false
    @State private var hourly = false
    @State private var hourlyEditing: Deadline?
    @State private var canvasImport = false
    @State private var screenshotImport = false
    @AppStorage("showStudyOnCalendar") private var showStudy = true
    private var visibleBlocks: [StudyBlock] { store.plan().blocks.filter { calendarID == nil || store.event($0.eventID)?.classID == calendarID } }
    private var visibleEvents: [Deadline] { store.data.events.filter { !($0.kind == .assignment && $0.assignmentDone) && (calendarID == nil || $0.classID == calendarID) } }
    private var monthStart: Date { Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: start)) ?? dayStart(start) }
    private var title: String {
        monthMode ? start.formatted(.dateTime.month(.wide).year()) : start.formatted(.dateTime.month(.abbreviated).day()) + " – " + dayAdding(6, to: start).formatted(.dateTime.day())
    }
    private var showingCurrentRange: Bool {
        monthMode ? Calendar.current.isDate(monthStart, equalTo: Date(), toGranularity: .month) : dayAdding(7, to: start) > Date() && start <= Date()
    }
    var body: some View {
        // Embedded, the workspace tab supplies the navigation stack, title, Ask, and Settings.
        if embedded { page } else {
            NavigationStack {
                page.navigationTitle("Calendar").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() }.buttonStyle(.automatic) } }
            }
        }
    }
    private var page: some View {
        ScrollView {
            VStack(spacing: 0) {
                controls.padding(.bottom, 16)
                if monthMode { monthGrid }
                else { ForEach(0..<7, id: \.self) { offset in dayRow(dayAdding(offset, to: start), first: offset == 0) } }
                weekReview.padding(.top, 8)
            }.padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 28)
        }.background(embedded ? ReferenceStyle.canvas : ReferenceStyle.sheet).buttonStyle(.plain)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Add on " + selected.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()), systemImage: "plus") { adding = true }
                        Divider()
                        Button("Import from Canvas", systemImage: "arrow.down.doc") { canvasImport = true }
                        Button("Import screenshot", systemImage: "text.viewfinder") { screenshotImport = true }
                    } label: { Label("Add", systemImage: "plus") }
                        .buttonStyle(.automatic).tint(.primary).accessibilityLabel("Add or import")
                }
            }
            .onChange(of: monthMode) { _, _ in start = monthMode ? firstOfMonth(selected) : dayStart(selected) }
            .sheet(isPresented: $adding) { EventEditor(store: store, initialDate: selected, preferredClass: calendarID) }
            .sheet(item: $editing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
            .sheet(isPresented: $review) { WeeklyReviewView(store: store) }
            .sheet(isPresented: $canvasImport) { NavigationStack { CanvasConnectionView(store: store) } }
            .sheet(isPresented: $screenshotImport) { ScreenshotImportView(store: store) }
            .sheet(isPresented: $hourly) {
                NavigationStack {
                    ScrollView { WeekCalendarGrid(store: store, selectedDay: $selected, entries: calendarEntries) { hourlyEditing = store.event($0.eventID) } }.background(ReferenceStyle.sheet)
                        .navigationTitle("Hour by hour").navigationBarTitleDisplayMode(.inline).referenceReadHeader("Hour by hour") { hourly = false }
                        .sheet(item: $hourlyEditing) { EventEditor(store: store, initialDate: $0.date, existing: $0) }
                }
            }
    }
    private func firstOfMonth(_ date: Date) -> Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: date)) ?? dayStart(date)
    }
    /// Layout and filter first, then the range with its own stepping controls.
    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { layoutPicker.frame(maxWidth: 200); Spacer(minLength: 0); filterMenu }
                VStack(alignment: .leading, spacing: 8) { layoutPicker; filterMenu }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { rangeTitle.fixedSize(); Spacer(minLength: 8); stepper }
                VStack(alignment: .leading, spacing: 4) { rangeTitle; stepper }
            }
        }
    }
    private var layoutPicker: some View {
        Picker("Calendar layout", selection: $monthMode) {
            Text("Week").tag(false)
            Text("Month").tag(true)
        }.pickerStyle(.segmented)
    }
    private var filterName: String { store.data.classes.first { $0.id == calendarID }?.name ?? "All calendars" }
    /// View options and filtering, with the active calendar named when filtered.
    private var filterMenu: some View {
        Menu {
            Picker("Show", selection: $calendarID) {
                Text("All calendars").tag(UUID?.none)
                ForEach(store.data.classes) { item in
                    Label { Text(item.name) } icon: { Image(systemName: "circle.fill").foregroundStyle(item.color.color) }.tag(Optional(item.id))
                }
            }
            Section {
                Toggle("Show study sessions", isOn: $showStudy)
                Button("Hour by hour", systemImage: "clock") { hourly = true }
            }
        } label: {
            HStack(spacing: 6) {
                if let color = store.data.classes.first(where: { $0.id == calendarID })?.color.color { Circle().fill(color).frame(width: 8, height: 8) }
                Text(calendarID == nil ? "View" : "View · " + filterName).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
            }.font(.subheadline.weight(.medium)).foregroundStyle(ReferenceStyle.secondary).frame(minHeight: 44).contentShape(Rectangle())
        }.accessibilityLabel("Calendars and view options").accessibilityValue(filterName)
    }
    private var rangeTitle: some View {
        Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
    }
    private var stepper: some View {
        HStack(spacing: 0) {
            if !showingCurrentRange {
                Button("Today") { start = monthMode ? firstOfMonth(Date()) : dayStart(Date()); selected = dayStart(Date()) }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.secondary).frame(minWidth: 44, minHeight: 44).padding(.trailing, 4)
            }
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel("Previous \(monthMode ? "month" : "week")")
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel("Next \(monthMode ? "month" : "week")")
        }.font(.body.weight(.semibold)).foregroundStyle(ReferenceStyle.secondary).padding(.trailing, -12)
    }
    /// Study time for a day, in words: what's recorded and left today, otherwise planned or free time.
    private func studySummary(_ date: Date, scheduled: Int, logged: Int) -> String {
        let capacity = Planner.fullCapacity(data: store.data, on: date)
        if sameDay(date, Date()) {
            if logged > 0 { return "\(minutesLabel(logged)) done" + (scheduled > 0 ? " · \(minutesLabel(scheduled)) left" : "") }
            return scheduled > 0 ? "\(minutesLabel(scheduled)) study" : "No study left"
        }
        if scheduled > 0 { return "\(minutesLabel(scheduled)) study" }
        if date < dayStart(Date()) { return logged > 0 ? "\(minutesLabel(logged)) done" : "" }
        return capacity > 0 ? "\(minutesLabel(capacity)) free" : "No study time"
    }
    /// A day reads as a heading with its study time in words, then its dated items.
    private func dayRow(_ date: Date, first: Bool = true) -> some View {
        let blocks = visibleBlocks.filter { sameDay($0.date, date) }
        let events = visibleEvents.filter { sameDay($0.date, date) }.sorted { $0.date < $1.date }
        let logged = store.records(on: date).filter { calendarID == nil || store.recordClassID($0) == calendarID }.reduce(0) { $0 + $1.minutes }
        let scheduled = blocks.reduce(0) { $0 + $1.minutes }
        let reserve = reserveTime(blocks, day: date)
        let today = sameDay(date, Date())
        let isSelected = sameDay(date, selected)
        let summary = studySummary(date, scheduled: scheduled, logged: logged)
        return VStack(alignment: .leading, spacing: 0) {
            if !first { ReferenceHairline() }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button { selected = dayStart(date) } label: {
                    (textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))) {
                        (Text(date.formatted(.dateTime.weekday(.abbreviated))).fontWeight(.semibold)
                         + Text(" " + date.formatted(.dateTime.day())).foregroundColor(ReferenceStyle.secondary))
                            .font(.headline).monospacedDigit()
                            .foregroundStyle(today ? ReferenceStyle.orangeText : Color.white.opacity(0.94))
                        if today { Text("Today").font(.subheadline).foregroundStyle(ReferenceStyle.orangeText) }
                        if !textSize.isAccessibilitySize { Spacer(minLength: 8) }
                        VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                            if !summary.isEmpty { Text(summary).foregroundStyle(ReferenceStyle.muted) }
                            if reserve > 0 { Text("Uses Reserve").foregroundStyle(ReferenceStyle.orangeText) }
                        }.font(.subheadline).monospacedDigit().multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8).padding(.horizontal, 10)
                        .background(isSelected ? ReferenceStyle.raised : .clear, in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).padding(.horizontal, -10)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Select " + date.formatted(date: .complete, time: .omitted))
                    .accessibilityValue(summary + (reserve > 0 ? ", uses Reserve" : ""))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                Button { selected = dayStart(date); adding = true } label: {
                    Image(systemName: "plus").font(.body.weight(.medium)).foregroundStyle(ReferenceStyle.muted)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).padding(.trailing, -12).padding(.leading, 4)
                    .accessibilityLabel("Add a deadline or event on " + date.formatted(date: .complete, time: .omitted))
            }.padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(events) { event in
                    Button { editing = event } label: { eventRow(event) }.buttonStyle(.plain)
                        .referenceSwipeDelete(event.title, message: "Removes this event and its study records. Deleted Canvas items stay hidden from automatic imports.", enabled: store.data.focus == nil, surface: embedded ? ReferenceStyle.canvas : ReferenceStyle.sheet) { store.deleteEvent(event.id); store.replan() }
                }
            }.padding(.bottom, events.isEmpty ? 4 : 8)
        }
    }
    private func eventRow(_ event: Deadline) -> some View {
        let time = Text(ReferenceStyle.time(event.date)).font(.subheadline).monospacedDigit().foregroundStyle(ReferenceStyle.secondary)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(store.color(event.classID)).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Text((calendarID == nil ? store.className(event.classID) + " · " : "") + event.kind.rawValue)
                        .fixedSize(horizontal: false, vertical: true)
                    if let rule = event.repeatRule { Image(systemName: "repeat").accessibilityLabel(rule.frequency.rawValue) }
                }.font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                // At accessibility sizes the time joins the stack so the title keeps the full width.
                if textSize.isAccessibilitySize { time }
            }
            if !textSize.isAccessibilitySize { Spacer(minLength: 8); time }
        }.padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            .accessibilityElement(children: .combine).accessibilityHint("Edit details")
    }
    /// Last week's result, after the days it summarizes.
    private var weekReview: some View {
        VStack(spacing: 0) {
            ReferenceHairline()
            Button { review = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last week").font(.body)
                        Text(lastWeekSummary).font(.subheadline).foregroundStyle(ReferenceStyle.muted).monospacedDigit()
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    ReferenceDisclosure()
                }.padding(.vertical, 12).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Opens the weekly review")
        }
    }
    private func reserveTime(_ blocks: [StudyBlock], day: Date) -> Int {
        let slots = Planner.freeSlots(data: store.data, on: day).filter { $0.priority == 2 }
        return blocks.reduce(0) { total, block in
            total + slots.reduce(0) { $0 + max(0, Int(min(block.end, $1.end).timeIntervalSince(max(block.date, $1.start)) / 60)) }
        }
    }
    private var monthDates: [Date?] {
        let calendar = Calendar.current
        let count = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let offset = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        var dates = Array<Date?>(repeating: nil, count: offset) + (0..<count).map { Optional(dayAdding($0, to: monthStart)) }
        while dates.count % 7 != 0 { dates.append(nil) }
        return dates
    }
    private var monthGrid: some View {
        VStack(spacing: 12) {
            if textSize.isAccessibilitySize {
                DatePicker("Choose date", selection: $selected, displayedComponents: .date)
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            else {
                let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
                let first = Calendar.current.firstWeekday - 1
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 6) {
                    ForEach(0..<7, id: \.self) { index in Text(symbols[(index + first) % 7]).font(.footnote.weight(.medium)).foregroundStyle(ReferenceStyle.muted).frame(maxWidth: .infinity) }
                    ForEach(monthDates.indices, id: \.self) { index in
                        if let date = monthDates[index] {
                            let events = visibleEvents.filter { sameDay($0.date, date) }
                            let isSelected = sameDay(date, selected)
                            Button { selected = date } label: {
                                // Dots mark deadlines by class; the selected day below lists them by name.
                                VStack(spacing: 5) {
                                    Text(date.formatted(.dateTime.day())).font(.callout.weight(sameDay(date, Date()) ? .bold : .regular)).monospacedDigit()
                                        .foregroundStyle(isSelected ? ReferenceStyle.canvas : sameDay(date, Date()) ? ReferenceStyle.orangeText : Color.white.opacity(0.9))
                                        .frame(width: 34, height: 34).background(isSelected ? Color.white.opacity(0.94) : .clear, in: Circle())
                                    HStack(spacing: 3) {
                                        ForEach(events.prefix(3)) { Circle().fill(store.color($0.classID)).frame(width: 5, height: 5) }
                                    }.frame(height: 5)
                                }.frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                                .accessibilityValue(events.isEmpty ? "" : events.count == 1 ? "1 deadline" : "\(events.count) deadlines")
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                        } else { Color.clear.frame(height: 50) }
                    }
                }
            }
            ReferenceHairline()
            dayRow(selected)
            if showStudy {
                ForEach(visibleBlocks.filter { sameDay($0.date, selected) }) { block in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "book").font(.footnote).foregroundStyle(ReferenceStyle.muted)
                            .fixedSize().accessibilityHidden(true)
                        let time = Text(ReferenceStyle.time(block.date)).font(.subheadline).monospacedDigit().foregroundStyle(ReferenceStyle.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.topicName(block) ?? store.event(block.eventID)?.title ?? "Study").font(.body).fixedSize(horizontal: false, vertical: true)
                            Text("Study · \(block.minutes) min").font(.subheadline).monospacedDigit().foregroundStyle(ReferenceStyle.muted)
                            if textSize.isAccessibilitySize { time }
                        }
                        if !textSize.isAccessibilitySize { Spacer(minLength: 8); time }
                    }.padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).accessibilityElement(children: .combine)
                }
            }
        }
    }
    private var lastWeekSummary: String {
        let last = dayAdding(-7, to: dayStart(Date()))
        let recorded = store.data.records.filter { $0.date >= last && $0.date < dayStart(Date()) }.reduce(0) { $0 + $1.minutes }
        let planned = (store.data.dailySnapshots ?? []).filter { $0.date >= last && $0.date < dayStart(Date()) }.reduce(0) { $0 + $1.plannedMinutes }
        let finished = store.data.events.filter { event in event.kind == .assignment && event.assignmentDone && event.assignmentCompletedAt.map { $0 >= last && $0 < dayStart(Date()) } == true }.count
        return "\(minutesLabel(recorded))" + (planned > 0 ? " of \(minutesLabel(planned)) planned" : " recorded") + " · \(finished) " + (finished == 1 ? "assignment" : "assignments") + " done"
    }
    private func move(_ amount: Int) {
        start = monthMode ? Calendar.current.date(byAdding: .month, value: amount, to: monthStart) ?? start : dayAdding(amount * 7, to: start)
        selected = start
    }
    private var calendarEntries: [CalendarEntry] {
        var entries = visibleEvents.map { CalendarEntry(id: $0.id.uuidString, eventID: $0.id, classID: $0.classID, date: $0.date, title: $0.title, studyMinutes: nil) }
        if showStudy {
            entries += visibleBlocks.compactMap { block in
                guard let event = store.event(block.eventID) else { return nil }
                return CalendarEntry(id: block.id.uuidString, eventID: event.id, classID: event.classID, date: block.date, title: store.topicName(block) ?? event.title, studyMinutes: block.minutes)
            }
        }
        return entries
    }
}
