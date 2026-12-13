import SwiftUI

/// Keeps only the calendar date on which access becomes eligible, on this device.
nonisolated enum IgniteAgeAccess {
    static let key = "ignite.ageAccess.v1"
    static let eligibilityKey = "ignite.ageEligibleOn.v2"
    static func eligibility(for birthday: Date, now: Date = Date()) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let birth = calendar.startOfDay(for: birthday)
        guard birth <= calendar.startOfDay(for: now),
              let oldest = calendar.date(byAdding: .year, value: -120, to: now), birth >= calendar.startOfDay(for: oldest),
              let eligible = calendar.date(byAdding: .year, value: 13, to: birth) else { return nil }
        let c = calendar.dateComponents([.year, .month, .day], from: eligible)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func eligibleDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return c.year == year && c.month == month && c.day == day ? date : nil
    }
    static func isEligible(_ value: String?, now: Date = Date()) -> Bool {
        guard let date = eligibleDate(value) else { return false }
        return date <= now
    }
    static var allowed: Bool {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: key) == "13plus" && isEligible(defaults.string(forKey: eligibilityKey))
    }
}

struct IgniteAccessRoot: View {
    @AppStorage(IgniteAgeAccess.key) private var choice = ""
    @AppStorage(IgniteAgeAccess.eligibilityKey) private var eligibleOn = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var now = Date()
    var body: some View {
        Group {
            if choice == "13plus" && IgniteAgeAccess.isEligible(eligibleOn, now: now) {
                IgniteEligibleContent()
            } else {
                IgniteAgeAccessView(choice: $choice, eligibleOn: $eligibleOn)
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = Date() } }
        .onChange(of: eligibleOn) { _, _ in now = Date() }
        .onChange(of: choice) { _, _ in now = Date() }
    }
}

private struct IgniteEligibleContent: View {
    init() { StudyAccount.configure() }
    var body: some View {
        StudyLaunchView()
            .task {
                StudyAccount.shared.start()
                await StudyAccount.shared.checkAppleAuthorization()
            }
    }
}

private struct IgniteAgeAccessView: View {
    @Binding var choice: String
    @Binding var eligibleOn: String
    @State private var birthday = Date()
    @State private var selectedBirthday = false
    @State private var confirmBirthday = false
    private var hasDate: Bool { IgniteAgeAccess.eligibleDate(eligibleOn) != nil }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let ready = IgniteAgeAccess.isEligible(eligibleOn, now: context.date)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(IgniteAppearance.shared.theme.brandImage).resizable().scaledToFit().frame(width: 72, height: 72).accessibilityHidden(true)
                    Text(hasDate ? (ready ? "You can get started" : "Thanks for checking in") : "Before you begin")
                        .font(.largeTitle.weight(.semibold))
                    if hasDate {
                        if ready {
                            Text("You now meet Ignite’s age requirement. Continue to sign in or use your saved plan on this iPhone.")
                            Button("Continue to Ignite") { choice = "13plus" }
                                .buttonStyle(ReferencePrimaryButton())
                        } else {
                            Text("This version of Ignite is available to people ages 13 and older. Return when you turn 13 and we’ll check your eligibility again automatically.")
                            if let date = IgniteAgeAccess.eligibleDate(eligibleOn) {
                                Text("Eligible from " + date.formatted(date: .long, time: .omitted))
                                    .font(.subheadline).foregroundStyle(ReferenceStyle.orange)
                            }
                            Text("Your saved plan has not been erased. A parent or guardian can contact us about access to or deletion of existing account data, or an incorrectly entered birthday.")
                                .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                            Link("Contact privacy support", destination: URL(string: "mailto:karthikkammari5@gmail.com?subject=Ignite%20privacy%20request")!)
                                .buttonStyle(ReferencePrimaryButton())
                            Text("Please do not email passwords, private Canvas links, or identity documents.")
                                .font(.caption).foregroundStyle(ReferenceStyle.muted)
                        }
                    } else {
                        Text("What’s your birthday?")
                        DatePicker("Birthday", selection: $birthday, in: ...Date(), displayedComponents: .date)
                            .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                            .onChange(of: birthday) { _, _ in selectedBirthday = true }
                        Text("Ignite is for ages 13 and older. We use your birthday here to calculate when you can use the app. Only that eligibility date stays on this iPhone; your birthday is not saved or sent to Google, Firebase, or AI. Existing users complete this check too, without losing their plan.")
                            .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                        Button("Continue") { confirmBirthday = true }
                            .buttonStyle(ReferencePrimaryButton())
                            .disabled(!selectedBirthday || IgniteAgeAccess.eligibility(for: birthday) == nil)
                    }
                    Link("Privacy policy", destination: URL(string: "https://studyplan-6332a.firebaseapp.com/privacy.html")!)
                        .foregroundStyle(ReferenceStyle.orange)
                }.padding(24).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }
        }
        .background(ReferenceStyle.canvas).foregroundStyle(ReferenceStyle.text)
        .preferredColorScheme(IgniteAppearance.shared.scheme).buttonStyle(StudyQuietButtonStyle())
        .confirmationDialog("Is this your birthday?", isPresented: $confirmBirthday, titleVisibility: .visible) {
            Button("Confirm birthday") {
                guard let date = IgniteAgeAccess.eligibility(for: birthday) else { return }
                eligibleOn = date
                choice = IgniteAgeAccess.isEligible(date) ? "13plus" : "under13"
                birthday = Date()
            }
            Button("Go back", role: .cancel) {}
        } message: {
            Text(birthday.formatted(date: .long, time: .omitted) + ". Check carefully. If you’re under 13, this device will remember when you become eligible.")
        }
    }
}
