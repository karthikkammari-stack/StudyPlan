import SwiftUI

/// Full-screen running session. The class color rises from the bottom as the session fills,
/// so progress reads at a glance without a ring or a percentage.
struct FocusTimerView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmingDiscard = false
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize = 104

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let focus = store.data.focus
            let event = focus.flatMap { store.event($0.eventID) }
            let target = max(0, (focus?.targetMinutes ?? 0) * 60)
            let seconds = min(Int(focus?.seconds(at: context.date) ?? 0), target == 0 ? Int.max : target)
            let progress = target == 0 ? 0 : Double(seconds) / Double(target)
            let tint = event.map { store.color($0.classID) } ?? Palette.accent

            GeometryReader { proxy in
                let fieldHeight = (proxy.size.height + proxy.safeAreaInsets.bottom) * progress
                ZStack(alignment: .bottom) {
                    Palette.canvas
                    VStack(spacing: 0) {
                        Rectangle().fill(tint.onDark.opacity(0.7)).frame(height: 2)
                        Rectangle().fill(tint.field)
                    }
                    .frame(height: max(0, fieldHeight))
                    .overlay(alignment: .topTrailing) {
                        if target > 0 {
                            Text("\(max(0, (target - seconds + 59) / 60)) min to go")
                                .font(.subheadline).monospacedDigit().foregroundStyle(Palette.text3)
                                .padding(.trailing, 24)
                                .offset(y: -26)
                                .opacity(fieldHeight > proxy.size.height * 0.85 ? 0 : 1)
                        }
                    }
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: seconds)
                    .accessibilityHidden(true)
                }
                .ignoresSafeArea()
            }
            .overlay(alignment: .top) {
                VStack(spacing: 0) {
                    topBar
                    sessionTitle(event: event, tint: tint)
                        .padding(.top, 48)
                    Text(clock(seconds))
                        .font(.system(size: clockSize, weight: .medium, design: .rounded))
                        .tracking(-3).monospacedDigit()
                        .foregroundStyle(Palette.text)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.top, 40)
                        .accessibilityLabel("Elapsed \(seconds / 60) minutes \(seconds % 60) seconds")
                    if target > 0 {
                        Text("of \(clock(target))").font(.title3).monospacedDigit().foregroundStyle(Palette.text2)
                            .padding(.top, 6)
                        Text("Saves and checks off automatically when time is up.")
                            .font(.footnote).foregroundStyle(Palette.text3).multilineTextAlignment(.center)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 24)
            }
            .overlay(alignment: .bottom) {
                controls(focus: focus, seconds: seconds, target: target, tint: tint)
                    .padding(.bottom, 32)
            }
        }
        .background(Palette.canvas)
        .preferredColorScheme(.dark)
        .onChange(of: store.data.focus == nil) { _, finished in if finished { dismiss() } }
        .confirmationDialog("Discard this session without recording time?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard session", role: .destructive) { store.discardTimer(); dismiss() }
        } message: {
            Text("The planned minutes stay in your plan.")
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityLabel("Hide timer")
            Spacer()
            Button("Discard") { confirmingDiscard = true }
                .buttonStyle(QuietButtonStyle(color: Palette.text3))
                .disabled(store.data.focus == nil)
        }
        .padding(.horizontal, -12)
        .frame(height: 56)
    }

    private func sessionTitle(event: Deadline?, tint: Color) -> some View {
        let topic = store.data.focus?.topicID.flatMap { id in event?.topics?.first { $0.id == id }?.name }
        return VStack(spacing: 6) {
            if let event {
                Text(store.className(event.classID)).font(.headline).foregroundStyle(tint.onDark)
            }
            Text(topic ?? event?.title ?? "Study session")
                .font(.system(size: 30, weight: .semibold)).tracking(-0.7)
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if topic != nil, let event {
                Text(event.title).font(.body).foregroundStyle(Palette.text3).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func controls(focus: FocusSession?, seconds: Int, target: Int, tint: Color) -> some View {
        let running = focus?.runningSince != nil
        let saveable = min(seconds, target == 0 ? seconds : target) / 60
        return VStack(spacing: 8) {
            Button { store.toggleTimer() } label: {
                Image(systemName: running ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Palette.onAccent)
                    .frame(width: 96, height: 96)
                    .background(Palette.accent, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle())
            .disabled(focus == nil)
            .accessibilityLabel(running ? "Pause" : "Resume")
            Text(running ? "Pause" : "Resume").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text)
                .accessibilityHidden(true)
            Button(saveable > 0 ? "Finish and save \(saveable) min" : "End without saving") {
                store.finishTimer(); dismiss()
            }
            .buttonStyle(RaisedButtonStyle(tint: tint.field.mixed(with: .white, by: 0.1)))
            .disabled(focus == nil)
            .padding(.top, 12)
        }
    }

    private func clock(_ seconds: Int) -> String {
        seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
