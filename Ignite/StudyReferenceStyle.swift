import SwiftUI

enum ReferenceStyle {
    static let canvas = Color(red: 0.071, green: 0.078, blue: 0.090)
    static let sheet = Color(red: 0.102, green: 0.114, blue: 0.141)
    static let raised = Color(red: 0.137, green: 0.157, blue: 0.196)
    static let orange = Color(red: 0.220, green: 0.882, blue: 0.627)
    static let muted = Color(red: 0.65, green: 0.70, blue: 0.72)
    static let line = Color(red: 0.200, green: 0.227, blue: 0.282)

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
                .frame(width: 36, height: 36).background(ReferenceStyle.sheet, in: Circle()).overlay(Circle().strokeBorder(ReferenceStyle.line))
                .frame(minWidth: 44, minHeight: 44)
        }.buttonStyle(.plain).accessibilityLabel("Close")
    }
}

struct ReferencePrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            .foregroundStyle(Color(red: 0.020, green: 0.180, blue: 0.086)).frame(minHeight: 48)
            .padding(.horizontal, 18)
            .background(ReferenceStyle.orange.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            .foregroundStyle(.white)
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

/// One fixed, full-page surface avoids a color seam at the top safe area.
struct StudyTodayBackdrop: View {
    let accent: Color
    var body: some View {
        ReferenceStyle.canvas
            .allowsHitTesting(false).accessibilityHidden(true)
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
                        .foregroundStyle(selection == option.1 ? Color.white : ReferenceStyle.muted)
                        .background(selection == option.1 ? ReferenceStyle.raised : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                }.buttonStyle(StudyQuietButtonStyle())
                    .accessibilityAddTraits(selection == option.1 ? .isSelected : [])
            }
        }.padding(4).background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 10))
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
            Text(name).font(.caption.weight(.semibold)).lineLimit(2)
        }.foregroundStyle(.white.opacity(0.9))
    }
}

struct IgniteMetricCard: View {
    let title: String
    let value: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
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
    static let pageTitle = Font.system(.title2, design: .default, weight: .semibold)
    static let sectionTitle = Font.system(.headline, design: .default, weight: .semibold)
    static let body = Font.system(.subheadline, design: .default)
    static let metadata = Font.system(.caption, design: .default)
}

private struct IgniteCalendarBlock: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ReferenceStyle.line.opacity(0.25)).allowsHitTesting(false))
    }
}
extension View {
    func calendarBlockCard() -> some View { modifier(IgniteCalendarBlock()) }
}
