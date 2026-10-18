import SwiftUI

enum PlanTab: Hashable { case availability, classes, settings }

/// Everything that shapes the plan: when you can study, which classes exist, and settings.
struct PlanSheet: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @State private var tab: PlanTab

    init(store: StudyStore, initialTab: PlanTab = .availability) {
        self.store = store
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Text("Plan").font(.title2.weight(.semibold)).tracking(-0.5).foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    CircleIconButton(systemImage: "xmark", label: "Close") { dismiss() }
                }
                .padding(.leading, 24).padding(.trailing, 16).padding(.top, 20)
                SegmentedChoice(options: [("Availability", PlanTab.availability), ("Classes", .classes), ("Settings", .settings)], selection: $tab)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                switch tab {
                case .availability: AvailabilityPane(store: store)
                case .classes: ClassesPane(store: store)
                case .settings: AppSettingsView(store: store)
                }
            }
            .background(Palette.raised)
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationBackground(Palette.raised)
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Availability

struct AvailabilityPane: View {
    @ObservedObject var store: StudyStore
    @State private var weekday = Calendar.current.component(.weekday, from: Date()) - 1
    @State private var overrideDate = dayAdding(1, to: Date())

    private var windows: [StudyWindow] {
        (store.data.weeklyWindows ?? AppData.defaultWindows)[weekday].sorted { $0.startMinute < $1.startMinute }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                weekdayPicker
                budget
                windowStack
                oneDate
            }
            .padding(.horizontal, 24).padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }

    private var weekdayPicker: some View {
        HStack(spacing: 0) {
            ForEach(orderedWeekdays, id: \.self) { index in
                let selected = index == weekday
                Button { weekday = index } label: {
                    Text(Calendar.current.veryShortWeekdaySymbols[index])
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Palette.canvas : Palette.text2)
                        .frame(width: 40, height: 40)
                        .background(selected ? Palette.text : .clear, in: Circle())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.weekdaySymbols[index])
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var orderedWeekdays: [Int] {
        let first = Calendar.current.firstWeekday - 1
        return (0..<7).map { (first + $0) % 7 }
    }

    private var budget: some View {
        let value = store.data.weeklyMinutes[weekday]
        let minutes = value == -1 ? 1440 : value
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(Calendar.current.weekdaySymbols[weekday])s").font(.title3.weight(.semibold)).foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                Text("Daily budget").font(.body).foregroundStyle(Palette.text).lineLimit(1)
                Spacer()
                CircleIconButton(systemImage: "minus", label: "Fifteen minutes less") { setBudget(minutes - 15) }
                    .disabled(value == -1 || minutes <= 0)
                Text(value == -1 ? "No limit" : shortMinutes(minutes))
                    .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                    .foregroundStyle(Palette.text)
                    .frame(minWidth: 72)
                    .accessibilityLabel(value == -1 ? "No daily limit" : "Budget \(minutesLabel(minutes))")
                CircleIconButton(systemImage: "plus", label: "Fifteen minutes more") { setBudget(minutes + 15) }
                    .disabled(value == -1 || minutes >= 1440)
            }
            .padding(.top, 8)
            Text(value == -1
                 ? "Uses any free time. Set a limit in Edit windows."
                 : "Includes time already recorded.")
                .font(.footnote).foregroundStyle(Palette.text3).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func setBudget(_ minutes: Int) {
        store.setWeekly(weekday, minutes: min(1440, max(0, minutes)))
    }

    private var windowStack: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeading(title: "Study windows") {
                NavigationLink {
                    WeekdayEditor(store: store, index: weekday, title: Calendar.current.weekdaySymbols[weekday])
                } label: {
                    Label("Edit windows", systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.accentText).frame(minHeight: 44)
                }
            }
            if windows.isEmpty {
                Text("No study time on this day. Add a window to make room.").font(.body).foregroundStyle(Palette.text3)
            }
            ForEach(windows) { window in
                NavigationLink {
                    WeekdayEditor(store: store, index: weekday, title: Calendar.current.weekdaySymbols[weekday])
                } label: {
                    WindowBand(window: window)
                }
                .buttonStyle(PressScaleStyle())
            }
        }
    }

    private var oneDate: some View {
        let upcoming = store.data.overrides.filter { $0.date >= dayStart(Date()) }.sorted { $0.date < $1.date }
        return VStack(alignment: .leading, spacing: 4) {
            PanelHeading("One date only")
            ForEach(Array(upcoming.enumerated()), id: \.element.date) { index, item in
                if index > 0 { Hairline() }
                NavigationLink { DateScheduleEditor(store: store, date: item.date) } label: {
                    HStack {
                        Text(item.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).foregroundStyle(Palette.text)
                        Spacer()
                        Text(item.minutes == -1 ? "No limit" : shortMinutes(item.minutes)).monospacedDigit().foregroundStyle(Palette.text3)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.text3)
                    }
                    .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            HStack {
                DatePicker("Change one date", selection: $overrideDate, in: dayStart(Date())..., displayedComponents: .date)
                    .foregroundStyle(Palette.text2)
                NavigationLink { DateScheduleEditor(store: store, date: overrideDate) } label: {
                    Text("Edit").font(.body.weight(.semibold)).foregroundStyle(Palette.accentText).frame(minWidth: 44, minHeight: 44)
                }
            }
        }
    }
}

/// One availability window, drawn so its level reads without color:
/// Focus is solid, Light is tinted, Reserve is hatched, Unavailable is outlined.
struct WindowBand: View {
    let window: StudyWindow
    private var level: StudyWindowLevel { window.level ?? .focus }

    var body: some View {
        let duration = max(0, window.endMinute - window.startMinute)
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(level.rawValue).font(.body.weight(.semibold))
                Text(shortDetail).font(.footnote).opacity(0.85)
            }
            Spacer()
            Text("\(time(window.startMinute)) to \(time(window.endMinute))").font(.footnote.weight(.medium)).monospacedDigit()
        }
        .foregroundStyle(level == .focus ? Palette.onAccent : Palette.text)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: min(140, max(56, CGFloat(duration) * 0.6)), alignment: .topLeading)
        .background { fill }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            if level == .unavailable {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.lineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Edit this day's windows")
    }

    @ViewBuilder private var fill: some View {
        switch level {
        case .focus: Palette.accent
        case .light: Palette.accentWash.mixed(with: Palette.accent, by: 0.18)
        case .reserve:
            ZStack {
                Palette.raised2
                Hatch().stroke(Palette.lineStrong, lineWidth: 1.5)
            }
        case .unavailable: Color.clear
        }
    }

    private var shortDetail: String {
        switch level {
        case .focus: return "Preferred for study"
        case .light: return "Short sessions, 20 min a day"
        case .reserve: return "Only if goals cannot fit"
        case .unavailable: return "Never used for study"
        }
    }

    private func time(_ minute: Int) -> String {
        clockDate(minute, on: Date()).formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Classes

struct ClassesPane: View {
    @ObservedObject var store: StudyStore
    @State private var name = ""
    @State private var color = ClassColor.blue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    PanelHeading("Your classes")
                    if store.data.classes.isEmpty {
                        Text("Add a class, club, sport, or personal calendar. Its color marks everything that belongs to it.")
                            .font(.body).foregroundStyle(Palette.text3).fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(Array(store.data.classes.enumerated()), id: \.element.id) { index, schoolClass in
                        if index > 0 { Hairline().padding(.leading, 26) }
                        NavigationLink { ClassEditor(store: store, schoolClass: schoolClass) } label: {
                            HStack(spacing: 12) {
                                Circle().fill(schoolClass.color.color).frame(width: 14, height: 14)
                                Text(schoolClass.name).foregroundStyle(Palette.text)
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.text3)
                            }
                            .font(.body).frame(minHeight: 50).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    PanelHeading("New class")
                    TextField("Class name", text: $name)
                        .font(.body).foregroundStyle(Palette.text)
                        .padding(.horizontal, 14).frame(minHeight: 48)
                        .background(Palette.raised2, in: RoundedRectangle(cornerRadius: 12))
                        .submitLabel(.done)
                    ClassColorChooser(selection: $color)
                    Button("Add class") { store.addClass(name: name, color: color); name = "" }
                        .buttonStyle(PrimaryButtonStyle(height: 50))
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }
}
