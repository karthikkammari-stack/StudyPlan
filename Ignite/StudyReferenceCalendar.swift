import SwiftUI

struct FocusWeekView: View {
    @ObservedObject var store: StudyStore
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var calendarID: UUID?
    private enum CalendarLayout: String, CaseIterable { case week = "Week", month = "Month", agenda = "Agenda" }
    @State private var layout = CalendarLayout.week
    @State private var query = ""
    @State private var searching = false
    @State private var showingOptions = false
    private var monthMode: Bool { layout == .month }
    @State private var start = dayStart(Date())
    @State private var selected = dayStart(Date())
    @State private var adding = false
    @State private var editing: Deadline?
    @State private var review = false
    @State private var hourly = false
    @State private var hourlyEditing: Deadline?
    @State private var canvasImport = false
    @State private var classroomImport = false
    @State private var googleCalendarConnection = false
    @State private var screenshotImport = false
    @AppStorage("showStudyOnCalendar") private var showStudy = true
    private var visibleBlocks: [StudyBlock] {
        let blocks = store.plan().blocks
        guard let calendarID else { return blocks }
        let eventIDs = Set(store.data.events.lazy.filter { $0.classID == calendarID }.map(\.id))
        return blocks.filter { eventIDs.contains($0.eventID) }
    }
    private var visibleEvents: [Deadline] {
        let calendars = Dictionary(store.data.classes.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return store.data.events.filter {
            !($0.kind == .assignment && $0.assignmentDone)
                && (calendarID == nil || $0.classID == calendarID)
                && (query.isEmpty || ($0.title + " " + (calendars[$0.classID] ?? "Personal")).localizedCaseInsensitiveContains(query))
        }
    }
    private var monthStart: Date { Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: start)) ?? dayStart(start) }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        IgnitePageHeading(title: "Calendar", subtitle: "Deadlines & study time", symbol: "calendar")
                        Spacer(minLength: 0)
                        headerActions
                    }.padding(.horizontal, 20)
                    monthHeading.padding(.horizontal, 20)
                    IgniteViewPicker(title: "Calendar layout", options: CalendarLayout.allCases.map { ($0.rawValue, $0) }, selection: $layout)
                        .padding(.horizontal, 20)
                    calendarFilters
                    if searching {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(ReferenceStyle.muted)
                        TextField("Search events or calendars", text: $query).font(.subheadline).autocorrectionDisabled().submitLabel(.search)
                        if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(ReferenceStyle.muted) }.accessibilityLabel("Clear search") }
                    }.padding(12).background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 14)).padding(.horizontal, 20)
                    }
                    if !monthMode && query.isEmpty {
                        weekStrip.padding(.horizontal, 20)
                    }
                }.padding(.top, 18).padding(.bottom, 14)
                    .overlay(alignment: .bottom) { Rectangle().fill(ReferenceStyle.line.opacity(0.7)).frame(height: 1) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if showingOptions { optionsPanel }
                        if !query.isEmpty {
                            Text("Search results · \(visibleEvents.count)").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted)
                            if visibleEvents.isEmpty { ContentUnavailableView.search(text: query) }
                            ForEach(Array(Set(visibleEvents.map { dayStart($0.date) })).sorted(), id: \.self) { date in dayRow(date) }
                        } else if monthMode { monthGrid }
                        else if layout == .agenda {
                            dateNavigation
                            ForEach(0..<7, id: \.self) { offset in dayRow(dayAdding(offset, to: start)) }
                        } else {
                            selectedDayDetails
                        }
                    }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
                }.scrollDismissesKeyboard(.interactively)
                .clipped()
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ReferenceStyle.canvas)
                .referencePageSurface(ReferenceStyle.canvas)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar(.hidden, for: .navigationBar).buttonStyle(StudyQuietButtonStyle())
                .onChange(of: layout) { _, _ in start = dayStart(selected) }
                .sheet(isPresented: $adding) { EventEditor(store: store, initialDate: selected, preferredClass: calendarID) }
                .sheet(item: $editing) { event in
                    if event.googleCalendarSourceKey != nil { NavigationStack { GoogleCalendarEventView(event: event, store: store) } }
                    else { EventEditor(store: store, initialDate: event.date, existing: event) }
                }
                .sheet(isPresented: $review) { WeeklyReviewView(store: store) }
                .sheet(isPresented: $googleCalendarConnection) { NavigationStack { GoogleCalendarConnectionView() } }
                .sheet(isPresented: $classroomImport) { NavigationStack { GoogleClassroomImportView(store: store) } }
                .sheet(isPresented: $canvasImport) { NavigationStack { CanvasConnectionView(store: store) } }
                .sheet(isPresented: $screenshotImport) { ScreenshotImportView(store: store) }
                .sheet(isPresented: $hourly) {
                    NavigationStack {
                        ScrollView { WeekCalendarGrid(store: store, selectedDay: $selected, entries: calendarEntries) { hourlyEditing = store.event($0.eventID) } }.background(ReferenceStyle.sheet)
                            .navigationTitle("Hour by hour").navigationBarTitleDisplayMode(.inline).referenceReadHeader("Hour by hour") { hourly = false }
                            .sheet(item: $hourlyEditing) { event in
                                if event.googleCalendarSourceKey != nil { NavigationStack { GoogleCalendarEventView(event: event, store: store) } }
                                else { EventEditor(store: store, initialDate: event.date, existing: event) }
                            }
                    }
                }
        }
    }
    private var calendarFilters: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    filter("All calendars", color: nil, selected: calendarID == nil) { calendarID = nil }
                    ForEach(store.data.classes) { item in filter(item.name, color: item.color.color, selected: calendarID == item.id) { calendarID = item.id } }
                }
            }.scrollIndicators(.hidden)
        }.padding(.horizontal, 20)
    }
    private var monthHeading: some View {
        HStack(spacing: 8) {
            Text(start.formatted(.dateTime.month(.wide).year())).font(.title3.weight(.semibold)).tracking(-0.3)
                .lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            Button { jumpToToday() } label: { Text("Today").font(.caption.weight(.semibold)).padding(.horizontal, 8).frame(minHeight: 28).foregroundStyle(ReferenceStyle.orange).background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ReferenceStyle.line)).frame(minHeight: 44) }
                .buttonStyle(StudyQuietButtonStyle()).accessibilityLabel("Jump to today")
        }
    }
    private var headerActions: some View {
        HStack(spacing: 2) {
            Button { searching.toggle(); if !searching { query = "" } } label: { calendarIcon("magnifyingglass") }.accessibilityLabel("Search events")
            Button { showingOptions.toggle() } label: { calendarIcon("slider.horizontal.3") }.accessibilityLabel("Calendar options and imports").accessibilityValue(showingOptions ? "Expanded" : "Collapsed")
            Button { adding = true } label: { calendarIcon("plus", primary: true) }.accessibilityLabel("Add event or study goal on selected date")
            if !embedded { ReferenceCloseButton { dismiss() } }
        }.buttonStyle(StudyQuietButtonStyle())
    }
    private func calendarIcon(_ symbol: String, primary: Bool = false) -> some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .medium))
            .foregroundStyle(primary ? ReferenceStyle.inverse : ReferenceStyle.text.opacity(0.9))
            .frame(width: 34, height: 34).background(primary ? ReferenceStyle.text : ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(primary ? .clear : ReferenceStyle.line.opacity(0.5)))
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
    private var optionsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Calendars & imports").font(.subheadline.weight(.medium)); Spacer(); Image(systemName: "slider.horizontal.3") }.foregroundStyle(ReferenceStyle.muted)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                option("Canvas import", icon: "arrow.down.doc", color: .orange) { canvasImport = true }
                option("Google Calendar", icon: "calendar.badge.clock", color: ReferenceStyle.orange) { googleCalendarConnection = true }
                option("Google Classroom", icon: "graduationcap", color: ReferenceStyle.orange) { classroomImport = true }
                option("Screenshot import", icon: "text.viewfinder", color: .cyan) { screenshotImport = true }
                option("Weekly review", icon: "chart.bar", color: ReferenceStyle.orange) { review = true }
            }
            Toggle("Show session blocks", isOn: $showStudy).font(.subheadline).tint(ReferenceStyle.orange)
            HStack {
                Button("Hour-by-hour view") { hourly = true }
                Spacer()
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous period")
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next period")
            }.font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
        }.padding(12).background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(ReferenceStyle.line))
    }
    private func option(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) { Image(systemName: icon).foregroundStyle(color); Text(title).font(.caption.weight(.medium)).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 10)
                .background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
        }.buttonStyle(StudyQuietButtonStyle())
    }
    private func jumpToToday() { start = dayStart(Date()); selected = start }
    private func filter(_ name: String, color: Color?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { if let color { Circle().fill(color).frame(width: 6, height: 6) }; Text(name).font(.caption.weight(.medium)) }
                .padding(.horizontal, 12).frame(minHeight: 44)
                .foregroundStyle(selected ? ReferenceStyle.orange : ReferenceStyle.muted)
                .background(selected ? ReferenceStyle.raised : .clear, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? ReferenceStyle.line : .clear))
        }.buttonStyle(StudyQuietButtonStyle()).accessibilityAddTraits(selected ? .isSelected : [])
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
                        .foregroundStyle(sameDay(date, selected) ? ReferenceStyle.onAccent : sameDay(date, Date()) ? ReferenceStyle.orange : ReferenceStyle.text.opacity(0.85))
                        .background(sameDay(date, selected) ? ReferenceStyle.orange : .clear, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(StudyQuietButtonStyle()).accessibilityLabel("Select " + date.formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(sameDay(date, selected) ? .isSelected : [])
            }.frame(width: 44)
            VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(ReferenceStyle.text.opacity(0.13))
                                Capsule().fill(reserve > 0 ? ReferenceStyle.orange : ReferenceStyle.text.opacity(0.5))
                                    .frame(width: geometry.size.width * CGFloat(min(logged + scheduled, max(1, capacity))) / CGFloat(max(1, capacity)))
                                if logged > 0 { Capsule().fill(ReferenceStyle.text.opacity(0.9)).frame(width: geometry.size.width * CGFloat(min(logged, max(1, capacity))) / CGFloat(max(1, capacity))) }
                            }
                        }.frame(width: 80, height: 5)
                        Text((sameDay(date, Date()) ? "\(logged) done, \(scheduled) left" : "\(scheduled) of \(capacity) min") + (reserve > 0 ? ", uses Reserve" : ""))
                            .font(.caption2).foregroundStyle(reserve > 0 ? ReferenceStyle.orange : ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
                Button { selected = dayStart(date); adding = true } label: {
                    Image(systemName: "plus").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
                        .foregroundStyle(ReferenceStyle.orange)
                        .background(ReferenceStyle.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(StudyQuietButtonStyle()).accessibilityLabel("Add a deadline or event on " + date.formatted(date: .complete, time: .omitted))
                    }.padding(.top, 2)
                if events.isEmpty { Text("No deadlines").font(.caption).foregroundStyle(ReferenceStyle.muted) }
                ForEach(events) { event in
                    Button { editing = event } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 10) {
                                Text(event.title).font(.body.weight(.medium)).studyItemTitle()
                                if event.preparationReadyAt != nil { Label("Ready", systemImage: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange) }
                                Image(systemName: "pencil").font(.caption).foregroundStyle(ReferenceStyle.muted).padding(.top, 4)
                            }
                            HStack(spacing: 6) {
                                Circle().fill(store.color(event.classID)).frame(width: 6, height: 6)
                                Text(store.className(event.classID)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                            }
                            Text(event.kind.rawValue + " · " + event.date.formatted(.dateTime.hour().minute())).font(.caption).foregroundStyle(ReferenceStyle.muted)
                            if let rule = event.repeatRule { Label(rule.frequency.rawValue, systemImage: "repeat").font(.caption).foregroundStyle(ReferenceStyle.muted) }
                        }.studyListCard()
                    }.buttonStyle(StudyQuietButtonStyle()).studyScrollSafeTap()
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
        let dates = monthDates
        let eventsByDay = Dictionary(grouping: visibleEvents, by: { dayStart($0.date) })
        return VStack(spacing: 12) {
            dateNavigation
            if textSize.isAccessibilitySize { DatePicker("Choose date", selection: $selected, displayedComponents: .date) }
            else {
                let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
                let first = Calendar.current.firstWeekday - 1
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 8) {
                    ForEach(0..<7, id: \.self) { index in Text(symbols[(index + first) % 7]).font(.caption2).foregroundStyle(ReferenceStyle.muted).frame(maxWidth: .infinity) }
                    ForEach(dates.indices, id: \.self) { index in
                        if let date = dates[index] {
                            Button { selected = date } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(date.formatted(.dateTime.day())).font(.caption.weight(.medium)).foregroundStyle(sameDay(date, selected) ? ReferenceStyle.onAccent : ReferenceStyle.text)
                                        .frame(width: 24, height: 24).background(sameDay(date, selected) ? ReferenceStyle.orange : .clear, in: Circle())
                                    let events = eventsByDay[date] ?? []
                                    ForEach(events.prefix(2)) { event in
                                        Text(event.title).font(.caption2.weight(.medium)).lineLimit(1).padding(.horizontal, 2).frame(maxWidth: .infinity, alignment: .leading)
                                            .foregroundStyle(store.schoolClass(event.classID)?.color.ink ?? .white).background(store.color(event.classID), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    }
                                    if events.count > 2 { Text("+\(events.count - 2)").font(.caption2).foregroundStyle(ReferenceStyle.muted) }
                                    Spacer(minLength: 0)
                                }.frame(maxWidth: .infinity, minHeight: 66, alignment: .topLeading)
                            }.buttonStyle(StudyQuietButtonStyle()).studyScrollSafeTap().accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                        } else { Color.clear.frame(height: 66) }
                    }
                }
            }
            selectedDayDetails
        }
    }
    private var selectedDayDetails: some View {
        let events = visibleEvents.filter { sameDay($0.date, selected) }.sorted { $0.date < $1.date }
        let blocks = showStudy ? visibleBlocks.filter { sameDay($0.date, selected) } : []
        let eventsByTime = Dictionary(grouping: events, by: \.date)
        let blocksByTime = Dictionary(grouping: blocks, by: \.date)
        let times = Set(eventsByTime.keys).union(blocksByTime.keys).sorted()
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(selected.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).font(.subheadline.weight(.semibold))
                    Text(calendarID.map { store.className($0) } ?? "All calendars").font(.caption).foregroundStyle(ReferenceStyle.muted)
                }
                Spacer()
                Button { adding = true } label: { Image(systemName: "plus").frame(width: 44, height: 44) }.foregroundStyle(ReferenceStyle.orange).accessibilityLabel("Add item on selected day")
            }
            if times.isEmpty { Label("No events. Room for a fresh start.", systemImage: "calendar").font(.subheadline).foregroundStyle(ReferenceStyle.muted).studyListCard() }
            ForEach(times, id: \.self) { time in
                HStack(alignment: .top, spacing: 12) {
                    Text(ReferenceStyle.time(time)).font(.caption2).monospacedDigit().foregroundStyle(ReferenceStyle.muted).frame(width: 60, alignment: .leading).padding(.top, 12)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(eventsByTime[time] ?? []) { event in
                            Button { editing = event } label: {
                                VStack(alignment: .leading, spacing: 9) {
                                    Text(event.title).font(.subheadline.weight(.semibold)).studyItemTitle(lines: 4)
                                    IgniteCalendarBadge(name: store.className(event.classID), color: store.color(event.classID))
                                    HStack { Text(event.kind.rawValue); if event.preparationReadyAt != nil { Label("Ready", systemImage: "checkmark.seal.fill").foregroundStyle(ReferenceStyle.orange) }; if event.repeatRule != nil { Image(systemName: "repeat") } }.font(.caption).foregroundStyle(ReferenceStyle.muted)
                                }.calendarBlockCard().overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(store.color(event.classID)).frame(width: 4).padding(.vertical, 8) }
                            }.buttonStyle(StudyQuietButtonStyle()).studyScrollSafeTap()
                                .referenceSwipeDelete(event.title, message: "Removes this event and its study records.", enabled: store.data.focus == nil, surface: ReferenceStyle.sheet) { store.deleteEvent(event.id); store.replan() }
                        }
                        ForEach(blocksByTime[time] ?? []) { block in
                            Button { if store.data.focus == nil { store.startTimer(block) }; store.presentFocusTimer = store.data.focus != nil } label: {
                                VStack(alignment: .leading, spacing: 9) {
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("Study").font(.caption2.weight(.medium)).padding(.horizontal, 7).padding(.vertical, 4).foregroundStyle(ReferenceStyle.orange).background(ReferenceStyle.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
                                        Text(store.event(block.eventID).map { store.className($0.classID) } ?? "Study").font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 0)
                                        Text(minutesLabel(block.minutes)).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(ReferenceStyle.orange).fixedSize()
                                    }
                                    Text(store.topicName(block) ?? store.event(block.eventID)?.title ?? "Study").font(.subheadline.weight(.semibold)).studyItemTitle()
                                    Text(windowLabel(block)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                                    Label(store.data.focus == nil ? "Start timer" : "Open running timer", systemImage: "play.fill").font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                                }.calendarBlockCard().overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(store.event(block.eventID).map { store.color($0.classID) } ?? ReferenceStyle.orange).frame(width: 4).padding(.vertical, 8) }
                            }.buttonStyle(StudyQuietButtonStyle()).studyScrollSafeTap()
                        }
                    }
                }
            }
            Button { selected = dayAdding(1, to: selected); if selected >= dayAdding(7, to: start) { start = selected } } label: {
                HStack(spacing: 8) {
                    let tomorrow = dayAdding(1, to: selected)
                    let nextBlocks = visibleBlocks.filter { sameDay($0.date, tomorrow) }
                    Text(tomorrow.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) + " · \(nextBlocks.count) sessions · " + minutesLabel(nextBlocks.reduce(0) { $0 + $1.minutes })).font(.caption).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption)
                }.foregroundStyle(ReferenceStyle.muted).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(StudyQuietButtonStyle()).padding(.top, 4)
        }
    }
    private func windowLabel(_ block: StudyBlock) -> String {
        let calendar = Calendar.current
        let minute = calendar.component(.hour, from: block.date) * 60 + calendar.component(.minute, from: block.date)
        let levels = store.data.windows(on: block.date).filter { $0.startMinute <= minute && minute < $0.endMinute }.map { $0.level ?? .focus }.filter { $0 != .unavailable }
        let level = levels.min { $0.priority < $1.priority }
        return level.map { $0.rawValue + " window" } ?? "Study window"
    }
    private var dateNavigation: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous period")
            Spacer()
            Button("Today") { start = dayStart(Date()); selected = start }.buttonStyle(ReferenceSecondaryButtonStyle())
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next period")
        }.foregroundStyle(ReferenceStyle.muted)
    }
    private var weekStrip: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { offset in
                let date = dayAdding(offset, to: start)
                let active = sameDay(date, selected)
                Button { selected = date } label: {
                    VStack(spacing: 5) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2)
                        Text(date.formatted(.dateTime.day())).font(.subheadline.weight(.semibold))
                    }.frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(active ? ReferenceStyle.orange : ReferenceStyle.text.opacity(0.85))
                        .background(active ? ReferenceStyle.orange.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(active ? ReferenceStyle.orange : .clear))
                        .contentShape(Rectangle())
                }.buttonStyle(StudyQuietButtonStyle()).accessibilityLabel(date.formatted(date: .complete, time: .omitted)).accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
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
