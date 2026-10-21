import SwiftUI

enum ReferenceStyle {
    static let canvas = Color(red: 0.063, green: 0.055, blue: 0.043)
    static let sheet = Color(red: 0.102, green: 0.09, blue: 0.078)
    static let raised = Color(red: 0.15, green: 0.135, blue: 0.12)
    static let orange = Color(red: 1, green: 0.65, blue: 0.43)
    static let muted = Color.white.opacity(0.56)
    static let line = Color.white.opacity(0.075)

    static func readableAccent(_ color: Color) -> Color {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return Color(red: Double(red * 0.65 + 0.35), green: Double(green * 0.65 + 0.35), blue: Double(blue * 0.65 + 0.35))
    }
    static func time(_ date: Date) -> String {
        StudyTimeText.clock(date)
    }
}

struct ReferenceCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 12, weight: .medium))
                .foregroundStyle(ReferenceStyle.muted)
                .frame(width: 36, height: 36).background(.white.opacity(0.045), in: Circle())
                .frame(minWidth: 44, minHeight: 44)
        }.buttonStyle(.plain).accessibilityLabel("Close")
    }
}

struct ReferencePrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold))
            .foregroundStyle(.black.opacity(0.88)).frame(minHeight: 48)
            .padding(.horizontal, 18)
            .background(ReferenceStyle.orange.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
    }
}

struct ReferenceSectionTitle: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action).font(.caption).foregroundStyle(ReferenceStyle.muted).frame(minHeight: 36)
            }
        }
    }
}

struct ReferenceWindowCard: View {
    let window: StudyWindow
    var height: CGFloat = 88
    private var level: StudyWindowLevel { window.level ?? .focus }
    private var intervalLabel: String {
        let start = clockDate(window.startMinute, on: Date())
        let end = clockDate(window.endMinute, on: Date())
        if window.endMinute - window.startMinute >= 360 {
            return start.formatted(date: .omitted, time: .shortened) + " to " + end.formatted(date: .omitted, time: .shortened)
        }
        return ReferenceStyle.time(start) + " to " + ReferenceStyle.time(end)
    }
    private var fill: Color {
        switch level {
        case .focus: return ReferenceStyle.orange
        case .light: return Color(red: 0.34, green: 0.20, blue: 0.12)
        case .reserve, .unavailable: return ReferenceStyle.sheet
        }
    }
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(level.rawValue).font(.subheadline.bold())
                Text(level == .focus ? "Preferred for study" : level == .light ? "Short sessions, 20 min a day" : level == .reserve ? "Only if goals can’t fit" : "No study scheduled")
                    .font(.caption).fixedSize(horizontal: false, vertical: true).opacity(0.72)
            }
            Spacer(minLength: 0)
            Text(intervalLabel)
                .font(.caption2).opacity(0.65)
        }.padding(12).frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
            .foregroundStyle(level == .focus ? Color.black : .white)
            .background(fill, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if level == .reserve {
                    Canvas { context, size in
                        var path = Path()
                        for x in stride(from: -size.height, to: size.width, by: 9) {
                            path.move(to: CGPoint(x: x, y: size.height))
                            path.addLine(to: CGPoint(x: x + size.height, y: 0))
                        }
                        context.stroke(path, with: .color(.white.opacity(0.045)), lineWidth: 2)
                    }.clipShape(RoundedRectangle(cornerRadius: 9)).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(level == .unavailable || level == .reserve ? .white.opacity(0.16) : .clear, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
    }
}
