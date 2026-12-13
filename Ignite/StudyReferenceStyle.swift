import SwiftUI

enum ReferenceStyle {
    static func adaptive(_ dark: (Double, Double, Double), _ light: (Double, Double, Double)) -> Color {
        // Read the observable preference in the rendering view, rather than
        // waiting for UIKit to refresh a cached dynamic color on sheet dismissal.
        switch IgniteAppearance.shared.mode {
        case "dark": return Color(red: dark.0, green: dark.1, blue: dark.2)
        case "light": return Color(red: light.0, green: light.1, blue: light.2)
        default:
            return Color(uiColor: UIColor { traits in
                let c = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
            })
        }
    }

    static var canvas: Color { adaptive((0.090, 0.086, 0.082), (0.976, 0.969, 0.949)) }
    static var sheet: Color { adaptive((0.122, 0.118, 0.110), (1.0, 0.996, 0.984)) }
    static var raised: Color { adaptive((0.173, 0.165, 0.153), (0.933, 0.922, 0.894)) }
    static var onAccent: Color { adaptive((0.02, 0.04, 0.03), (1, 1, 1)) }
    static var text: Color { adaptive((0.94, 0.93, 0.90), (0.16, 0.15, 0.13)) }
    static var inverse: Color { adaptive((0.10, 0.09, 0.08), (1, 0.996, 0.984)) }
    static var orange: Color {
        let c = IgniteAppearance.shared.theme.rgb
        return adaptive(c, (c.0 * 0.53, c.1 * 0.53, c.2 * 0.53))
    }
    static var muted: Color { adaptive((0.66, 0.64, 0.60), (0.43, 0.41, 0.37)) }
    static var line: Color { adaptive((0.23, 0.22, 0.20), (0.86, 0.84, 0.80)) }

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
                .frame(width: 32, height: 32).background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 10))
                .frame(minWidth: 44, minHeight: 44)
        }.buttonStyle(.plain).accessibilityLabel("Close")
    }
}

struct ReferencePrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            .foregroundStyle(ReferenceStyle.inverse).frame(minHeight: 50)
            .padding(.horizontal, 18)
            .background(ReferenceStyle.text.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(enabled ? 1 : 0.4)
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
    private var fill: Color { ReferenceStyle.windowColor(level).opacity(0.12) }
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Label(level.displayTitle, systemImage: level == .unavailable ? "moon.fill" : "circle.fill").font(.subheadline.bold()).foregroundStyle(ReferenceStyle.windowColor(level))
                Text(level == .focus ? "Preferred for study" : level == .light ? "Short sessions, 20 min a day" : level == .reserve ? "Only if goals can’t fit" : "No study scheduled")
                    .font(.caption).fixedSize(horizontal: false, vertical: true).opacity(0.72)
            }
            Spacer(minLength: 0)
            Text(intervalLabel)
                .font(.caption2).opacity(0.65)
        }.padding(12).frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
            .foregroundStyle(ReferenceStyle.text)
            .background(fill, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ReferenceStyle.windowColor(level).opacity(0.4)))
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

/// Custom tab headers draw their own surface; native scroll-edge scrims would
/// add a second, rectangular shade above them on newer iOS releases.
private struct ReferencePageSurface: ViewModifier {
    let color: Color
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.background(color.ignoresSafeArea(edges: .top))
                .scrollEdgeEffectHidden(true, for: .top)
        } else {
            content.background(color.ignoresSafeArea(edges: .top))
        }
    }
}

extension View {
    func referencePageSurface(_ color: Color) -> some View {
        modifier(ReferencePageSurface(color: color))
    }
}

/// A shared inset surface for custom headers and summary panels.
extension View {
    func referencePanel(cornerRadius: CGFloat = 22) -> some View {
        background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(ReferenceStyle.line))
    }
}

struct ReferenceSettingsButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape").font(.system(size: 17, weight: .medium))
                .foregroundStyle(ReferenceStyle.muted)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel("Settings")
    }
}

/// Equal-width view selectors keep the same tap targets across the planner.
struct IgniteViewPicker<Value: Hashable>: View {
    let title: String
    let options: [(String, Value)]
    @Binding var selection: Value
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                Button { selection = option.1 } label: {
                    Text(option.0).font(.subheadline.weight(selection == option.1 ? .semibold : .medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(selection == option.1 ? ReferenceStyle.text : ReferenceStyle.muted)
                        .background(selection == option.1 ? ReferenceStyle.sheet : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                }.buttonStyle(StudyQuietButtonStyle())
                    .accessibilityAddTraits(selection == option.1 ? .isSelected : [])
            }
        }.padding(3).background(ReferenceStyle.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}


extension ReferenceStyle {
    static func windowColor(_ level: StudyWindowLevel) -> Color {
        switch level {
        case .focus: Color(red: 0.063, green: 0.725, blue: 0.506)
        case .light: Color(red: 0.220, green: 0.741, blue: 0.973)
        case .reserve: Color(red: 0.961, green: 0.620, blue: 0.043)
        case .unavailable: Color(red: 0.392, green: 0.455, blue: 0.545)
        }
    }
}

struct IgniteCalendarBadge: View {
    let name: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name).font(.caption).lineLimit(2)
        }.foregroundStyle(ReferenceStyle.muted)
    }
}

struct IgniteMetricCard: View {
    let title: String
    let value: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit().foregroundStyle(ReferenceStyle.text)
                .minimumScaleFactor(0.7).lineLimit(1)
            Text(detail).font(.caption).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).studyListCard()
    }
}


struct IgniteWeeklyBars: View {
    let start: Date
    let actual: [Int]
    let planned: [Int]
    private var peak: Int { max(1, max(actual.max() ?? 0, planned.max() ?? 0)) }
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            ForEach(0..<7, id: \.self) { offset in
                let day = dayAdding(offset, to: start)
                let recorded = actual.indices.contains(offset) ? actual[offset] : 0
                let goal = planned.indices.contains(offset) ? planned[offset] : 0
                VStack(spacing: 8) {
                    HStack(alignment: .bottom, spacing: 3) {
                        RoundedRectangle(cornerRadius: 3).fill(ReferenceStyle.line).frame(height: max(2, CGFloat(goal) / CGFloat(peak) * 110))
                        RoundedRectangle(cornerRadius: 3).fill(ReferenceStyle.orange).frame(height: max(2, CGFloat(recorded) / CGFloat(peak) * 110))
                    }.frame(height: 110, alignment: .bottom)
                    Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(ReferenceStyle.muted)
                }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.formatted(.dateTime.weekday(.wide)) + ", \(recorded) minutes recorded, \(goal) minutes first planned")
            }
        }.padding(.top, 12)
    }
}


/// One SF family throughout; semantic styles retain Dynamic Type.
enum IgniteTypography {
    static let pageTitle = Font.system(.largeTitle, design: .default, weight: .bold)
    static let sectionTitle = Font.system(.headline, design: .default, weight: .semibold)
    static let body = Font.system(.subheadline, design: .default)
    static let metadata = Font.system(.caption, design: .default)
}

private struct IgniteCalendarBlock: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ReferenceStyle.line.opacity(0.7)).allowsHitTesting(false))
    }
}
extension View {
    func calendarBlockCard() -> some View { modifier(IgniteCalendarBlock()) }
}

/// Page furniture shared across the workspace and utility screens.
struct IgnitePageHeading: View {
    let title: String
    let subtitle: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: symbol).foregroundStyle(ReferenceStyle.orange)
                Text(subtitle).foregroundStyle(ReferenceStyle.muted)
            }.font(.caption.weight(.medium))
            Text(title).font(IgniteTypography.pageTitle).tracking(-0.8)
                .foregroundStyle(ReferenceStyle.text).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
}
