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
        monthMode ? start.formatted(.dateTime.month(.wide).year()) : start.formatted(.dateTime.month(.abbreviated).day()) + " to " + dayAdding(6, to: start).formatted(.dateTime.day())
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text(title).font(.title3.bold()).lineLimit(2)
                    Spacer(minLength: 0)
                    Picker("Calendar layout", selection: $monthMode) { Text("Week").tag(false); Text("Month").tag(true) }
                        .pickerStyle(.segmented).frame(maxWidth: 130)
                    if !embedded { ReferenceCloseButton { dismiss() } }
                }.padding(.leading, 20).padding(.trailing, 12).padding(.top, 8)
                calendarFilters.padding(.top, 8).padding(.bottom, 16)
                ScrollView {
                    VStack(spacing: 0) {
                        if monthMode { monthGrid }
                        else { ForEach(0..<7, id: \.self) { offset in dayRow(dayAdding(offset, to: start)) } }
                    }.padding(.horizontal, 20)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            }.background(ReferenceStyle.sheet).toolbar(.hidden, for: .navigationBar).buttonStyle(.plain)
                .onChange(of: monthMode) { _, _ in start = dayStart(selected) }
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
    }
    private var calendarFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                filter("All calendars", color: nil, selected: calendarID == nil) { calendarID = nil }
                ForEach(store.data.classes) { item in filter(item.name, color: item.color.color, selected: calendarID == item.id) { calendarID = item.id } }
                Menu {
                    Button("Import from Canvas", systemImage: "arrow.down.doc") { canvasImport = true }
                    Button("Import screenshot", systemImage: "text.viewfinder") { screenshotImport = true }
                    Divider()
                    Toggle("Show session blocks", isOn: $showStudy)
                    Button("Hour-by-hour view") { hourly = true }
                    Button("Jump to today") { start = dayStart(Date()); selected = start }
                    Button("Previous \(monthMode ? "month" : "week")") { move(-1) }
                    Button("Next \(monthMode ? "month" : "week")") { move(1) }
                } label: { Image(systemName: "ellipsis").frame(width: 36, height: 36).overlay(Circle().strokeBorder(ReferenceStyle.line)) }.accessibilityLabel("Calendar options")
            }.padding(.horizontal, 20)
        }.scrollIndicators(.hidden)
    }
    private func filter(_ name: String, color: Color?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { if let color { Circle().fill(color).frame(width: 6, height: 6) }; Text(name).font(.caption.weight(.medium)) }
                .padding(.horizontal, 12).frame(minHeight: 36)
                .foregroundStyle(selected ? .black : .white.opacity(0.65))
                .background(selected ? Color.white.opacity(0.95) : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(ReferenceStyle.line))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func dayRow(_ date: Date) -> some View {
        let blocks = visibleBlocks.filter { sameDay($0.date, date) }
        let events = visibleEvents.filter { sameDay($0.date, date) }.sorted { $0.date < $1.date }
        let logged = store.records(on: date).filter { calendarID == nil || store.recordClassID($0) == calendarID }.reduce(0) { $0 + $1.minutes }
        let scheduled = blocks.reduce(0) { $0 + $1.minutes }
        let capacity = Planner.fullCapacity(data: store.data, on: date)
        let reserve = reserveTime(blocks, day: date)
        return HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 6) {
                Button { selected = dayStart(date) } label: {
                    VStack(spacing: 5) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(.semibold))
                        Text(date.formatted(.dateTime.day())).font(.title3.weight(.semibold))
                    }.frame(width: 44).frame(minHeight: 60)
                        .foregroundStyle(sameDay(date, selected) ? Color.black : sameDay(date, Date()) ? ReferenceStyle.orange : Color.white.opacity(0.85))
                        .background(sameDay(date, selected) ? ReferenceStyle.orange : .clear, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain).accessibilityLabel("Select " + date.formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(sameDay(date, selected) ? .isSelected : [])
            }.frame(width: 44)
            VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.13))
                                Capsule().fill(reserve > 0 ? ReferenceStyle.orange : .white.opacity(0.5))
                                    .frame(width: geometry.size.width * CGFloat(min(logged + scheduled, max(1, capacity))) / CGFloat(max(1, capacity)))
                                if logged > 0 { Capsule().fill(.white.opacity(0.9)).frame(width: geometry.size.width * CGFloat(min(logged, max(1, capacity))) / CGFloat(max(1, capacity))) }
                            }
                        }.frame(width: 80, height: 5)
                        Text((sameDay(date, Date()) ? "\(logged) done, \(scheduled) left" : "\(scheduled) of \(capacity) min") + (reserve > 0 ? ", uses Reserve" : ""))
                            .font(.caption2).foregroundStyle(reserve > 0 ? ReferenceStyle.orange : ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
                Button { selected = dayStart(date); adding = true } label: {
                    Image(systemName: "plus").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
                        .foregroundStyle(ReferenceStyle.orange)
                        .background(ReferenceStyle.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain).accessibilityLabel("Add a deadline or event on " + date.formatted(date: .complete, time: .omitted))
                    }.padding(.top, 2)
                if events.isEmpty { Text("No deadlines").font(.caption).foregroundStyle(ReferenceStyle.muted) }
                ForEach(events) { event in
                    Button { editing = event } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 10) {
                                Text(event.title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "pencil").font(.caption).foregroundStyle(ReferenceStyle.muted).padding(.top, 4)
                            }
                            HStack(spacing: 6) {
                                Circle().fill(store.color(event.classID)).frame(width: 6, height: 6)
                                Text(store.className(event.classID)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                            Text(event.kind.rawValue + " · " + event.date.formatted(.dateTime.hour().minute())).font(.caption).foregroundStyle(ReferenceStyle.muted)
                            if let rule = event.repeatRule { Label(rule.frequency.rawValue, systemImage: "repeat").font(.caption).foregroundStyle(ReferenceStyle.muted) }
                        }.studyListCard()
                    }.buttonStyle(.plain)
                    .referenceSwipeDelete(event.title, message: "Removes this event and its study records. Deleted Canvas items stay hidden from automatic imports.", enabled: store.data.focus == nil, surface: ReferenceStyle.raised) { store.deleteEvent(event.id); store.replan() }
                }
                Rectangle().fill(ReferenceStyle.line).frame(height: 1).padding(.top, 6)
            }
        }.padding(.vertical, 10).frame(minHeight: 72, alignment: .top)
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
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous month")
                Spacer()
                Button("Today") { start = dayStart(Date()); selected = start }.font(.caption)
                Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next month")
            }.foregroundStyle(ReferenceStyle.muted)
            if textSize.isAccessibilitySize { DatePicker("Choose date", selection: $selected, displayedComponents: .date) }
            else {
                let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
                let first = Calendar.current.firstWeekday - 1
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 8) {
                    ForEach(0..<7, id: \.self) { index in Text(symbols[(index + first) % 7]).font(.caption2).foregroundStyle(ReferenceStyle.muted).frame(maxWidth: .infinity) }
                    ForEach(monthDates.indices, id: \.self) { index in
                        if let date = monthDates[index] {
                            Button { selected = date } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(date.formatted(.dateTime.day())).font(.caption.weight(.medium)).foregroundStyle(sameDay(date, selected) ? .black : .white)
                                        .frame(width: 24, height: 24).background(sameDay(date, selected) ? ReferenceStyle.orange : .clear, in: Circle())
                                    let events = visibleEvents.filter { sameDay($0.date, date) }
                                    ForEach(events.prefix(2)) { event in
                                        Text(event.title).font(.system(size: 8, weight: .medium)).lineLimit(1).padding(.horizontal, 2).frame(maxWidth: .infinity, alignment: .leading)
                                            .foregroundStyle(store.schoolClass(event.classID)?.color.ink ?? .white).background(store.color(event.classID), in: RoundedRectangle(cornerRadius: 2))
                                    }
                                    if events.count > 2 { Text("+\(events.count - 2)").font(.system(size: 8)).foregroundStyle(ReferenceStyle.muted) }
                                    Spacer(minLength: 0)
                                }.frame(maxWidth: .infinity, minHeight: 66, alignment: .topLeading)
                            }.buttonStyle(.plain).accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                        } else { Color.clear.frame(height: 66) }
                    }
                }
            }
            dayRow(selected)
            if showStudy {
                ForEach(visibleBlocks.filter { sameDay($0.date, selected) }) { block in
                    HStack { Text(ReferenceStyle.time(block.date)).font(.caption).foregroundStyle(ReferenceStyle.muted); Text(store.topicName(block) ?? store.event(block.eventID)?.title ?? "Study").font(.subheadline); Spacer(); Text("\(block.minutes) min").font(.caption).foregroundStyle(ReferenceStyle.muted) }.padding(.vertical, 6)
                }
            }
        }
    }
    private var footer: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("For " + selected.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                Button { review = true } label: { Text(lastWeekSummary).font(.caption2).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain)
            }
            Button("Add item", systemImage: "plus") { adding = true }.buttonStyle(ReferencePrimaryButton())
        }.padding(.horizontal, 20).padding(.vertical, 14).background(ReferenceStyle.sheet)
    }
    private var lastWeekSummary: String {
        let last = dayAdding(-7, to: dayStart(Date()))
        let recorded = store.data.records.filter { $0.date >= last && $0.date < dayStart(Date()) }.reduce(0) { $0 + $1.minutes }
        let planned = (store.data.dailySnapshots ?? []).filter { $0.date >= last && $0.date < dayStart(Date()) }.reduce(0) { $0 + $1.plannedMinutes }
        let finished = store.data.events.filter { event in event.kind == .assignment && event.assignmentDone && event.assignmentCompletedAt.map { $0 >= last && $0 < dayStart(Date()) } == true }.count
        return "Last week \(minutesLabel(recorded))" + (planned > 0 ? " of \(minutesLabel(planned)) planned" : " recorded") + ", \(finished) assignments done."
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
