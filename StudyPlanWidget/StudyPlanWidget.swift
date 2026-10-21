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
        HStack(spacing: 10) {
            Button(intent: PauseStudyTimerIntent(session: timer.sessionID)) {
                Label(timer.runningSince == nil ? "Resume" : "Pause", systemImage: timer.runningSince == nil ? "play.fill" : "pause.fill")
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(StudyActivityStyle.peach, in: Capsule())
            }.disabled(timer.elapsed(at: Date()) >= Double(timer.targetMinutes * 60))
                .foregroundStyle(StudyActivityStyle.canvas)
            Button(intent: SubmitStudyTimerIntent(session: timer.sessionID)) {
                Label("Save time", systemImage: "checkmark")
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(StudyActivityStyle.raised, in: Capsule())
                    .overlay(Capsule().strokeBorder(StudyActivityStyle.peach.opacity(0.45), lineWidth: 1))
            }.foregroundStyle(StudyActivityStyle.ink)
                .accessibilityLabel("Submit study minutes")
        }.buttonStyle(.plain).font(.caption.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct StudyWidgetView: View {
    let entry: StudyEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let timer = entry.timer {
                if family == .systemSmall {
                    HStack(spacing: 8) {
                        StudyActivityBrand(size: 22)
                        Text(timer.title).font(.caption.weight(.semibold)).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        StudyTimerReadout(timer: timer).font(.title3.weight(.semibold)).minimumScaleFactor(0.7).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(timer.runningSince == nil ? "Paused" : "\(timer.targetMinutes)m goal")
                            .font(.caption2).foregroundStyle(StudyActivityStyle.muted).lineLimit(1)
                    }
                    HStack(spacing: 10) {
                        Button(intent: PauseStudyTimerIntent(session: timer.sessionID)) {
                            Image(systemName: timer.runningSince == nil ? "play.fill" : "pause.fill")
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(StudyActivityStyle.peach, in: Capsule())
                        }.foregroundStyle(StudyActivityStyle.canvas)
                            .accessibilityLabel(timer.runningSince == nil ? "Resume study timer" : "Pause study timer")
                            .disabled(timer.elapsed(at: Date()) >= Double(timer.targetMinutes * 60))
                        Button(intent: SubmitStudyTimerIntent(session: timer.sessionID)) {
                            Image(systemName: "checkmark").frame(maxWidth: .infinity, minHeight: 44)
                                .background(StudyActivityStyle.raised, in: Capsule())
                        }.foregroundStyle(StudyActivityStyle.ink).accessibilityLabel("Submit study minutes")
                    }.buttonStyle(.plain)
                } else {
                    HStack(alignment: .center, spacing: 10) {
                        StudyActivityBrand(size: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("StudyPlan").font(.caption2.weight(.semibold)).foregroundStyle(StudyActivityStyle.peach)
                            Text(timer.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 3) {
                            StudyTimerReadout(timer: timer).font(.title2.weight(.semibold)).minimumScaleFactor(0.7).lineLimit(1)
                            Text(timer.runningSince == nil ? "Paused" : "\(timer.targetMinutes) min goal")
                                .font(.caption2).foregroundStyle(StudyActivityStyle.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    StudyTimerButtons(timer: timer)
                }
            } else {
                HStack(spacing: 8) {
                    StudyActivityBrand(size: 22)
                    Text("StudyPlan").font(.caption.weight(.semibold)).foregroundStyle(StudyActivityStyle.peach)
                }
                Text(entry.task).font(.subheadline.weight(.medium)).lineLimit(2)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(entry.minutes) min study left").font(.headline).minimumScaleFactor(0.8).lineLimit(1)
                    Text("\(entry.assignments) assignments due or overdue").font(.caption2).foregroundStyle(StudyActivityStyle.muted).lineLimit(2)
                }
            }
        }.foregroundStyle(StudyActivityStyle.ink)
            .containerBackground(for: .widget) { StudyActivityStyle.background }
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
            StudyLockScreenTimer(timer: context.state.timer)
                .activityBackgroundTint(StudyActivityStyle.sheet)
                .activitySystemActionForegroundColor(StudyActivityStyle.peach)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 7) {
                        StudyActivityBrand(size: 28)
                        Text("StudyPlan").font(.caption.weight(.semibold)).foregroundStyle(StudyActivityStyle.peach)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StudyTimerReadout(timer: context.state.timer)
                        .font(.title3.weight(.semibold)).foregroundStyle(StudyActivityStyle.peach)
                        .minimumScaleFactor(0.7).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(context.state.timer.title).font(.subheadline.weight(.semibold))
                                .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                            Text(context.state.timer.runningSince == nil ? "Paused" : "Studying")
                                .font(.caption2.weight(.medium)).foregroundStyle(StudyActivityStyle.muted)
                        }
                        StudyTimerButtons(timer: context.state.timer)
                    }.padding(12).foregroundStyle(StudyActivityStyle.ink)
                        .background(StudyActivityStyle.background, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(StudyActivityStyle.peach.opacity(0.18), lineWidth: 1))
                }
            } compactLeading: {
                StudyActivityBrand(size: 20)
            } compactTrailing: {
                StudyTimerReadout(timer: context.state.timer).font(.caption.weight(.semibold))
                    .foregroundStyle(StudyActivityStyle.peach).frame(maxWidth: 60)
            } minimal: {
                StudyActivityBrand(size: 20)
            }
            .keylineTint(StudyActivityStyle.peach)
        }
    }
}

struct StudyLockScreenTimer: View {
    let timer: StudyTimerSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                StudyActivityBrand(size: 28)
                VStack(alignment: .leading, spacing: 4) {
                    Text(timer.calendarName ?? "StudyPlan")
                        .font(.caption.weight(.semibold)).foregroundStyle(StudyActivityStyle.peach)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(timer.isGeneralStudy == true ? "General study" : timer.title)
                        .font(.subheadline.weight(.semibold)).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 3) {
                    StudyTimerReadout(timer: timer)
                        .font(.title2.weight(.semibold)).minimumScaleFactor(0.65).lineLimit(1)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    Text(timer.runningSince == nil ? "Paused" : "of \(timer.targetMinutes) min")
                        .font(.caption2).foregroundStyle(StudyActivityStyle.muted)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                // A live Text(timerInterval:) otherwise expands into all free
                // width and can squeeze the class/title column down to zero.
                .frame(width: 96, alignment: .trailing)
            }
            StudyTimerButtons(timer: timer)
        }.padding(16).foregroundStyle(StudyActivityStyle.ink)
            .background(StudyActivityStyle.background)
    }
}

#Preview("Lock Screen · Running", as: .content, using: StudyTimerAttributes(sessionID: UUID())) {
    StudyPlanTimerActivity()
} contentStates: {
    StudyTimerAttributes.ContentState(timer: .init(sessionID: UUID(), title: "Unit 3 review", targetMinutes: 45, accumulatedSeconds: 1122, runningSince: Date(), calendarName: "Calculus BC", isGeneralStudy: false))
    StudyTimerAttributes.ContentState(timer: .init(sessionID: UUID(), title: "A longer assignment title that wraps onto another line", targetMinutes: 90, accumulatedSeconds: 4800, runningSince: nil, calendarName: "Statistics", isGeneralStudy: false))
}

#Preview("Dynamic Island · Expanded", as: .dynamicIsland(.expanded), using: StudyTimerAttributes(sessionID: UUID())) {
    StudyPlanTimerActivity()
} contentStates: {
    StudyTimerAttributes.ContentState(timer: .init(sessionID: UUID(), title: "Statistics review", targetMinutes: 45, accumulatedSeconds: 1122, runningSince: Date()))
    StudyTimerAttributes.ContentState(timer: .init(sessionID: UUID(), title: "General study · Chemistry", targetMinutes: 30, accumulatedSeconds: 600, runningSince: nil))
}

@main
struct StudyPlanWidgetBundle: WidgetBundle {
    var body: some Widget {
        StudyPlanWidget()
        StudyPlanTimerActivity()
    }
}

