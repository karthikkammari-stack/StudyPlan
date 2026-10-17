import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

private let appGroup = "group.com.karthikkammari.StudyPlan"

struct WidgetDayPayload: Codable {
    var date: Date
    var nextTask: String
    var studyMinutes: Int
    var assignments: Int
}

struct StudyEntry: TimelineEntry {
    var date: Date
    var task: String
    var minutes: Int
    var assignments: Int
    var timer: StudyTimerSnapshot?
}

struct StudyProvider: TimelineProvider {
    func placeholder(in context: Context) -> StudyEntry {
        StudyEntry(date: Date(), task: "Study: Calculus Test", minutes: 45, assignments: 2, timer: nil)
    }
    func getSnapshot(in context: Context, completion: @escaping (StudyEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(for: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StudyEntry>) -> Void) {
        let now = Date()
        var entries = [entry(for: now)]
        if let end = StudyTimerSnapshot.load()?.finishDate, end > now {
            entries.append(entry(for: end))
        }
        let today = Calendar.current.startOfDay(for: now)
        for offset in 1..<7 {
            if let day = Calendar.current.date(byAdding: .day, value: offset, to: today) { entries.append(entry(for: day)) }
        }
        completion(Timeline(entries: entries.sorted { $0.date < $1.date }, policy: .after(now.addingTimeInterval(3600))))
    }
    private func entry(for date: Date) -> StudyEntry {
        let bytes = UserDefaults(suiteName: appGroup)?.data(forKey: "widgetDays")
        let days = bytes.flatMap { try? JSONDecoder().decode([WidgetDayPayload].self, from: $0) }
        let day = days?.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
        return StudyEntry(date: date, task: day?.nextTask ?? "Open StudyPlan to update your plan",
            minutes: day?.studyMinutes ?? 0, assignments: day?.assignments ?? 0, timer: StudyTimerSnapshot.load())
    }
}

struct StudyTimerReadout: View {
    let timer: StudyTimerSnapshot
    var body: some View {
        if let end = timer.finishDate, end > Date(), let started = timer.runningSince {
            Text(timerInterval: started.addingTimeInterval(-timer.accumulatedSeconds)...end, countsDown: false)
                .monospacedDigit().accessibilityLabel("Elapsed study time")
        } else {
            let seconds = Int(timer.elapsed(at: Date()))
            Text(String(format: "%02d:%02d", seconds / 60, seconds % 60)).monospacedDigit()
        }
    }
}

struct StudyTimerButtons: View {
    let timer: StudyTimerSnapshot
    var body: some View {
        HStack {
            Button(intent: PauseStudyTimerIntent(session: timer.sessionID)) {
                Label(timer.runningSince == nil ? "Resume" : "Pause", systemImage: timer.runningSince == nil ? "play.fill" : "pause.fill")
            }.disabled(timer.elapsed(at: Date()) >= Double(timer.targetMinutes * 60))
            Button(intent: SubmitStudyTimerIntent(session: timer.sessionID)) {
                Label("Submit", systemImage: "checkmark")
            }
        }.buttonStyle(.bordered).font(.caption.weight(.semibold))
    }
}

struct StudyWidgetView: View {
    let entry: StudyEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("StudyPlan", systemImage: "book.closed.fill").font(.headline)
            if let timer = entry.timer {
                Text(timer.title).font(.subheadline.weight(.medium)).lineLimit(2)
                StudyTimerReadout(timer: timer).font(.title2.bold())
                Text("Goal: \(timer.targetMinutes) min").font(.caption)
                if family == .systemMedium {
                    StudyTimerButtons(timer: timer)
                } else {
                    HStack {
                        Button(intent: PauseStudyTimerIntent(session: timer.sessionID)) {
                            Image(systemName: timer.runningSince == nil ? "play.fill" : "pause.fill")
                        }.accessibilityLabel(timer.runningSince == nil ? "Resume" : "Pause")
                            .disabled(timer.elapsed(at: Date()) >= Double(timer.targetMinutes * 60))
                        Button(intent: SubmitStudyTimerIntent(session: timer.sessionID)) { Image(systemName: "checkmark") }
                            .accessibilityLabel("Submit study minutes")
                    }.buttonStyle(.bordered)
                }
            } else {
                Text(entry.task).font(.subheadline.weight(.medium)).lineLimit(2)
                Spacer(minLength: 0)
                Text("\(entry.minutes) min study left").font(.title3.bold())
                Text("\(entry.assignments) assignments due or overdue").font(.caption).foregroundStyle(.white.opacity(0.85))
            }
        }.foregroundStyle(.white)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.26, green: 0.18, blue: 0.22), Color(red: 0.06, green: 0.06, blue: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
    }
}

struct StudyPlanWidget: Widget {
    let kind = "StudyPlanWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StudyProvider()) { StudyWidgetView(entry: $0) }
            .configurationDisplayName("Your Study Plan")
            .description("Your study plan and timer controls.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct StudyPlanTimerActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StudyTimerAttributes.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                Label("StudyPlan · Focus", systemImage: "book.closed.fill").font(.headline)
                Text(context.state.timer.title).font(.subheadline).lineLimit(2)
                HStack {
                    StudyTimerReadout(timer: context.state.timer).font(.title2.bold())
                    Spacer()
                    Text("\(context.state.timer.targetMinutes) min goal").font(.caption)
                }
                StudyTimerButtons(timer: context.state.timer)
            }.padding().activityBackgroundTint(Color(red: 0.06, green: 0.06, blue: 0.08)).activitySystemActionForegroundColor(.white).foregroundStyle(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "book.closed.fill") }
                DynamicIslandExpandedRegion(.trailing) { StudyTimerReadout(timer: context.state.timer) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        Text(context.state.timer.title).lineLimit(1)
                        StudyTimerButtons(timer: context.state.timer)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                StudyTimerReadout(timer: context.state.timer).frame(maxWidth: 60)
            } minimal: {
                Image(systemName: context.state.timer.runningSince == nil ? "pause.fill" : "timer")
            }
        }
    }
}

@main
struct StudyPlanWidgetBundle: WidgetBundle {
    var body: some Widget {
        StudyPlanWidget()
        StudyPlanTimerActivity()
    }
}

