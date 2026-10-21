import SwiftUI

enum ReferenceStyle {
    // Warm dark neutrals, lightest last. Raised surfaces are for real objects only.
    static let canvas = Color(red: 0.063, green: 0.055, blue: 0.043)
    static let sheet = Color(red: 0.102, green: 0.09, blue: 0.078)
    static let raised = Color(red: 0.14, green: 0.123, blue: 0.111)
    static let raisedHigh = Color(red: 0.185, green: 0.166, blue: 0.151)
    // Solid hairlines read as quiet structure rather than a pasted-on border.
    static let line = Color(red: 0.179, green: 0.161, blue: 0.148)
    static let lineStrong = Color(red: 0.256, green: 0.235, blue: 0.219)
    static let secondary = Color(red: 0.748, green: 0.727, blue: 0.705)
    static let muted = Color.white.opacity(0.56)
    // Peach is reserved for primary actions and the one plan-review signal.
    static let orange = Color(red: 1, green: 0.65, blue: 0.43)
    static let orangePressed = Color(red: 0.87, green: 0.56, blue: 0.37)
    static let onOrange = Color(red: 0.139, green: 0.079, blue: 0.045)
    static let orangeText = Color(red: 0.987, green: 0.694, blue: 0.493)
    static let orangeWash = Color(red: 0.239, green: 0.144, blue: 0.084)
    static let overdue = Color(red: 0.92, green: 0.54, blue: 0.60)

    // Text roles on top of the system Dynamic Type scale.
    static let sectionFont = Font.subheadline.weight(.semibold)
    static let rowFont = Font.body
    static let detailFont = Font.subheadline

    static func readableAccent(_ color: Color) -> Color {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return Color(red: Double(red * 0.65 + 0.35), green: Double(green * 0.65 + 0.35), blue: Double(blue * 0.65 + 0.35))
    }
    static func time(_ date: Date) -> String {
        StudyTimeText.clock(date)
    }
    /// "3:30 – 6:00 PM" style interval for minutes after midnight.
    static func interval(_ start: Int, _ end: Int) -> String {
        let style = Date.IntervalFormatStyle(date: .omitted, time: .shortened)
        let from = clockDate(start, on: Date()), to = clockDate(end, on: Date())
        guard to > from else { return time(from) + " – " + time(to) }
        return (from..<to).formatted(style)
    }
    /// Compact durations for summaries: "45 min", "1 hr", "1 hr 30 min".
    static func duration(_ minutes: Int) -> String { minutesLabel(minutes) }
}

/// A section label with an optional quiet trailing action, such as "6 done".
struct ReferenceSectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(ReferenceStyle.sectionFont).foregroundStyle(ReferenceStyle.secondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.frame(minHeight: 32)
    }
}

/// A full-width hairline between quiet rows.
struct ReferenceHairline: View {
    var body: some View { Rectangle().fill(ReferenceStyle.line).frame(height: 1).accessibilityHidden(true) }
}

struct ReferenceCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.subheadline.weight(.semibold))
                .foregroundStyle(ReferenceStyle.secondary)
                .frame(width: 36, height: 36).background(ReferenceStyle.raised, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
        }.buttonStyle(.plain).accessibilityLabel("Close")
    }
}

struct ReferencePrimaryButton: ButtonStyle {
    enum Size { case compact, regular, hero }
    var size: Size = .regular
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(size == .compact ? .subheadline.weight(.semibold) : .headline)
            .foregroundStyle(ReferenceStyle.onOrange)
            .frame(minHeight: size == .hero ? 56 : size == .compact ? 44 : 50)
            .padding(.horizontal, size == .compact ? 14 : 20)
            .background(configuration.isPressed ? ReferenceStyle.orangePressed : ReferenceStyle.orange, in: Capsule())
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Capsule())
    }
}

struct ReferenceSectionTitle: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        ReferenceSectionHeader(title: title, actionTitle: actionTitle, action: action)
    }
}

extension StudyWindowLevel {
    /// Plain-language purpose shown beside a window's interval.
    var purpose: String {
        switch self {
        case .focus: return "Preferred for study"
        case .light: return "Short sessions, 20 min a day"
        case .reserve: return "Only if goals can’t fit"
        case .unavailable: return "No study scheduled"
        }
    }
}

/// A small fill that identifies a window's level; Reserve keeps its hatch, Unavailable its dashed edge.
struct ReferenceWindowSwatch: View {
    let level: StudyWindowLevel
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(fill)
            .overlay {
                if level == .reserve {
                    Canvas { context, size in
                        var path = Path()
                        for x in stride(from: -size.height, to: size.width, by: 5) {
                            path.move(to: CGPoint(x: x, y: size.height))
                            path.addLine(to: CGPoint(x: x + size.height, y: 0))
                        }
                        context.stroke(path, with: .color(Color(red: 0.42, green: 0.3, blue: 0.22)), lineWidth: 1.5)
                    }.clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(level == .unavailable ? ReferenceStyle.lineStrong : .clear, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])))
            .frame(width: 14, height: 14).accessibilityHidden(true)
    }
    private var fill: Color {
        switch level {
        case .focus: return ReferenceStyle.orange
        case .light: return Color(red: 0.45, green: 0.27, blue: 0.16)
        case .reserve: return ReferenceStyle.raisedHigh
        case .unavailable: return .clear
        }
    }
}

/// One availability window as a list row: level, its purpose, then the interval.
struct ReferenceWindowRow: View {
    let window: StudyWindow
    @Environment(\.dynamicTypeSize) private var typeSize
    private var level: StudyWindowLevel { window.level ?? .focus }
    var body: some View {
        // At accessibility sizes the interval moves under the level instead of squeezing beside it.
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            ReferenceWindowSwatch(level: level).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
            VStack(alignment: .leading, spacing: 2) {
                Text(level.rawValue).font(.body)
                if typeSize.isAccessibilitySize { interval }
                Text(level.purpose).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !typeSize.isAccessibilitySize { interval.multilineTextAlignment(.trailing) }
        }.frame(minHeight: 44)
            .accessibilityElement(children: .combine)
    }
    private var interval: some View {
        Text(ReferenceStyle.interval(window.startMinute, window.endMinute)).font(.subheadline).monospacedDigit()
            .foregroundStyle(ReferenceStyle.secondary)
    }
}

/// Settings-like hubs use the system grouped list on the warm canvas.
struct ReferenceGroupedList: ViewModifier {
    var surface: Color = ReferenceStyle.canvas
    func body(content: Content) -> some View {
        // The app root defaults buttons to plain; lists restore system rows so links keep their chevrons.
        content.listStyle(.insetGrouped).scrollContentBackground(.hidden).background(surface)
            .buttonStyle(.automatic)
            .environment(\.defaultMinListRowHeight, 48)
            .tint(ReferenceStyle.orangeText)
    }
}

extension View {
    func referenceGroupedList(surface: Color = ReferenceStyle.canvas) -> some View { modifier(ReferenceGroupedList(surface: surface)) }
    /// Rows in a grouped list sit on the one raised surface.
    func referenceListRow() -> some View { listRowBackground(ReferenceStyle.raised) }
}

/// A grouped-list row: optional icon, title, a current summary, and a disclosure chevron when it opens something.
struct ReferenceSummaryRow: View {
    let title: String
    var detail: String? = nil
    var icon: String? = nil
    var iconColor: Color = ReferenceStyle.secondary
    var value: String? = nil
    var body: some View {
        HStack(spacing: 14) {
            if let icon { Image(systemName: icon).font(.body).foregroundStyle(iconColor).frame(width: 24) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).foregroundStyle(.white.opacity(0.94)).fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail).font(.subheadline).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let value { Text(value).font(.subheadline).monospacedDigit().foregroundStyle(ReferenceStyle.secondary).multilineTextAlignment(.trailing) }
        }.padding(.vertical, 2).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }
}

/// A chevron for rows presented as sheets, matching navigation links.
struct ReferenceDisclosure: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(ReferenceStyle.muted).accessibilityHidden(true)
    }
}
