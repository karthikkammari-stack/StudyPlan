import Foundation
import AppIntents
import ActivityKit

nonisolated let studyTimerGroup = "group.com.karthikkammari.StudyPlan.shared"

nonisolated struct StudyTimerSnapshot: Codable, Hashable {
    var sessionID: UUID
    var title: String
    var targetMinutes: Int
    var accumulatedSeconds: Double
    var runningSince: Date?
    var calendarName: String? = nil
    var isGeneralStudy: Bool? = nil
    func elapsed(at date: Date) -> Double {
        min(Double(targetMinutes * 60), accumulatedSeconds + max(0, runningSince.map { date.timeIntervalSince($0) } ?? 0))
    }
    var finishDate: Date? {
        runningSince.map { $0.addingTimeInterval(max(0, Double(targetMinutes * 60) - accumulatedSeconds)) }
    }
    static func load() -> StudyTimerSnapshot? {
        guard let data = UserDefaults(suiteName: studyTimerGroup)?.data(forKey: "studyTimer") else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}

nonisolated struct StudyTimerAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var timer: StudyTimerSnapshot
    }
    var sessionID: UUID
}

struct PauseStudyTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or resume study timer"
    static let openAppWhenRun: Bool = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    @Parameter(title: "Session") var session: String
    init() { }
    init(session: UUID) { self.session = session.uuidString }
    func perform() async throws -> some IntentResult {
        #if STUDYPLAN_APP
        await MainActor.run {
            let store = StudyStore.shared
            guard store.data.focus?.blockID.uuidString == session else { return }
            store.toggleTimer()
        }
        await StudyTimerActivities.sync()
        #endif
        return .result()
    }
}

struct SubmitStudyTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Submit study minutes"
    static let openAppWhenRun: Bool = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    @Parameter(title: "Session") var session: String
    init() { }
    init(session: UUID) { self.session = session.uuidString }
    func perform() async throws -> some IntentResult {
        #if STUDYPLAN_APP
        await MainActor.run {
            let store = StudyStore.shared
            guard store.data.focus?.blockID.uuidString == session else { return }
            store.finishTimer()
        }
        await StudyTimerActivities.sync()
        #endif
        return .result()
    }
}

#if STUDYPLAN_APP
@MainActor
enum StudyTimerActivities {
    static func sync() async {
        let snapshot = StudyTimerSnapshot.load()
        for activity in Activity<StudyTimerAttributes>.activities {
            guard let snapshot, activity.attributes.sessionID == snapshot.sessionID else {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            await activity.update(ActivityContent(state: .init(timer: snapshot), staleDate: snapshot.finishDate))
        }
        guard let snapshot, ActivityAuthorizationInfo().areActivitiesEnabled,
              !Activity<StudyTimerAttributes>.activities.contains(where: { $0.attributes.sessionID == snapshot.sessionID }) else { return }
        // iOS permits starting an activity while the app is in the foreground.
        do {
            _ = try Activity.request(attributes: StudyTimerAttributes(sessionID: snapshot.sessionID),
                content: ActivityContent(state: .init(timer: snapshot), staleDate: snapshot.finishDate), pushType: nil)
        } catch { /* Home Screen controls remain available if Live Activities are disabled. */ }
    }
}
#endif

