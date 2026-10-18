import SwiftUI
import UIKit

// MARK: - One Thing palette

// Warm dark neutrals with one orange accent. Class colors carry meaning, so the accent
// is reserved for the single primary action on a screen and for over-capacity warnings.
enum Palette {
    static let canvas = Color(red: 0.071, green: 0.057, blue: 0.047)
    static let raised = Color(red: 0.102, green: 0.088, blue: 0.077)
    static let raised2 = Color(red: 0.140, green: 0.123, blue: 0.111)
    static let raised3 = Color(red: 0.185, green: 0.166, blue: 0.151)
    static let line = Color(red: 0.179, green: 0.161, blue: 0.148)
    static let lineStrong = Color(red: 0.256, green: 0.235, blue: 0.219)
    static let text = Color(red: 0.951, green: 0.939, blue: 0.924)
    static let text2 = Color(red: 0.748, green: 0.727, blue: 0.705)
    static let text3 = Color(red: 0.592, green: 0.569, blue: 0.543)
    static let accent = Color(red: 0.970, green: 0.643, blue: 0.440)
    static let accentPressed = Color(red: 0.868, green: 0.561, blue: 0.369)
    static let onAccent = Color(red: 0.139, green: 0.079, blue: 0.045)
    static let accentText = Color(red: 0.987, green: 0.694, blue: 0.493)
    static let accentWash = Color(red: 0.239, green: 0.144, blue: 0.084)
    static let overdue = Color(red: 0.923, green: 0.540, blue: 0.602)
    static let scrim = Color(red: 0.009, green: 0.006, blue: 0.004).opacity(0.62)
}

extension Color {
    /// Linear mix in sRGB. Used to derive class tints that sit quietly on the dark canvas.
    func mixed(with other: Color, by amount: Double) -> Color {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(min(1, max(0, amount)))
        return Color(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t)
    }

    /// Class color lifted for text and small marks on the dark canvas.
    var onDark: Color { mixed(with: .white, by: 0.32) }
    /// Deep class field behind the focus timer.
    var field: Color { mixed(with: Palette.canvas, by: 0.38) }
    /// Ambient wash at the top of Today.
    var wash: Color { mixed(with: Palette.canvas, by: 0.72) }
}

// MARK: - Button styles

private struct PressFeedback: ViewModifier {
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

/// The one primary action on a screen: a full accent capsule.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56
    var fullWidth = true
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(enabled ? Palette.onAccent : Palette.text3)
            .padding(.horizontal, 20)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .background(enabled ? (configuration.isPressed ? Palette.accentPressed : Palette.accent) : Palette.raised3, in: Capsule())
            .contentShape(Capsule())
            .modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

/// A secondary action that still belongs to the accent family.
struct TonalButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(enabled ? Palette.accentText : Palette.text3)
            .padding(.horizontal, 18)
            .frame(minHeight: 46)
            .background(configuration.isPressed ? Palette.accentWash.mixed(with: .white, by: 0.06) : (enabled ? Palette.accentWash : Palette.raised2), in: Capsule())
            .contentShape(Capsule())
            .modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

/// A neutral raised capsule, for controls that sit beside the primary.
struct RaisedButtonStyle: ButtonStyle {
    var tint: Color = Palette.raised2
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(enabled ? Palette.text : Palette.text3)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(configuration.isPressed ? tint.mixed(with: .white, by: 0.08) : tint, in: Capsule())
            .contentShape(Capsule())
            .modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

/// Plain text action. Brightens while pressed.
struct QuietButtonStyle: ButtonStyle {
    var color: Color = Palette.text2
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(enabled ? (configuration.isPressed ? Palette.text : color) : Palette.text3.opacity(0.6))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// Toggleable filter capsule. Selected state inverts so it never relies on color alone.
struct FilterButtonStyle: ButtonStyle {
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(selected ? Palette.canvas : Palette.text2)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(selected ? Palette.text : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Palette.text : Palette.line))
            .contentShape(Capsule())
            .modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

/// Scale-on-press for custom-drawn buttons.
struct PressScaleStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.88 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Forms and sheets

/// A form without cards: rows sit directly on the sheet, separated by hairlines.
struct StudyForm<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Form {
            content
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(Palette.line)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.raised)
    }
}

extension View {
    /// Shared sheet chrome: dark, inline title, matching bar and sheet background.
    func studySheet(_ title: String) -> some View {
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.raised, for: .navigationBar)
    }

    func studySheetPresentation() -> some View {
        self
            .presentationBackground(Palette.raised)
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.dark)
    }

    /// One primary action pinned at the bottom of a sheet, within thumb reach.
    func primaryAction(_ title: String, systemImage: String? = nil, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: action) {
                if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
            }
            .buttonStyle(PrimaryButtonStyle(height: 54))
            .disabled(disabled)
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 8)
            .background(Palette.raised)
        }
    }
}

/// Minutes with a large readout, plus and minus, and a row of common amounts.
struct DurationControl: View {
    @Binding var minutes: Int
    var maximum = 1440
    var step = 5
    var presets: [Int] = [15, 30, 45, 60, 90]
    @State private var typing = false
    @State private var typed = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if typing {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        TextField("0", text: $typed)
                            .keyboardType(.numberPad)
                            .focused($focused)
                            .font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Palette.text)
                            .fixedSize()
                            .onChange(of: typed) { _, value in
                                let digits = String(value.filter(\.isNumber).prefix(5))
                                if digits != value { typed = digits; return }
                                // Keep the bound value current so a Save tapped mid-typing uses what is shown.
                                if let typedValue = Int(digits) {
                                    if typedValue > maximum { typed = String(maximum); return }
                                    minutes = typedValue
                                }
                            }
                            .onSubmit(commit)
                        Text("min").font(.title3).foregroundStyle(Palette.text2)
                        Button("Done", action: commit).font(.body.weight(.semibold)).foregroundStyle(Palette.accentText)
                            .frame(minHeight: 44)
                    }
                } else {
                    Button {
                        typed = String(minutes); typing = true; focused = true
                    } label: {
                        Text(minutes == 0 ? "0 min" : shortMinutes(minutes))
                            .font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Palette.text)
                            .contentTransition(.numericText(value: Double(minutes)))
                            .animation(.snappy(duration: 0.2), value: minutes)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Type an exact number of minutes")
                }
                Spacer()
                CircleIconButton(systemImage: "minus", label: "\(step) minutes less") { adjust(by: -step) }
                    .disabled(minutes <= 0)
                CircleIconButton(systemImage: "plus", label: "\(step) minutes more") { adjust(by: step) }
                    .disabled(minutes >= maximum)
            }
            .accessibilityElement(children: typing ? .contain : .ignore)
            .accessibilityLabel("Duration")
            .accessibilityValue(minutesLabel(minutes))
            .accessibilityAction(named: "Type exact minutes") { typed = String(minutes); typing = true; focused = true }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: adjust(by: step)
                case .decrement: adjust(by: -step)
                @unknown default: break
                }
            }
            .onChange(of: focused) { _, isFocused in if !isFocused && typing { commit() } }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(presets.filter { $0 <= maximum }, id: \.self) { value in
                        Button(shortMinutes(value)) { typing = false; minutes = value }
                            .buttonStyle(FilterButtonStyle(selected: minutes == value))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 6)
    }

    private func adjust(by delta: Int) {
        minutes = min(maximum, max(0, minutes + delta))
        if typing { typed = String(minutes) }
    }

    private func commit() {
        if let value = Int(typed) { minutes = min(maximum, max(0, value)) }
        typing = false
        focused = false
    }
}

/// Topic confidence from 1 to 5 as tappable dots.
struct ConfidenceDots: View {
    @Binding var value: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { level in
                Button { value = level } label: {
                    Circle()
                        .fill(level <= value ? Palette.accent : Palette.raised3)
                        .frame(width: 12, height: 12)
                        .frame(width: 28, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Confidence")
        .accessibilityValue("\(value) of 5")
        .accessibilityAdjustableAction { direction in
            if direction == .increment { value = min(5, value + 1) } else if direction == .decrement { value = max(1, value - 1) }
        }
    }
}

// MARK: - Small shared parts

struct Hairline: View {
    var body: some View { Rectangle().fill(Palette.line).frame(height: 1).accessibilityHidden(true) }
}

/// Section heading inside panels and sheets. Plain sentence case, no eyebrow styling.
struct PanelHeading<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text2)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }.frame(minHeight: 32)
    }
}

extension PanelHeading where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

/// Round completion control with a 44pt hit area. Fills with a small spring when done.
struct CheckCircleButton: View {
    var done = false
    var tint: Color = Palette.lineStrong
    let label: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(done ? Palette.text : tint, lineWidth: 1.75)
                Circle().fill(Palette.text).scaleEffect(done ? 1 : 0.2).opacity(done ? 1 : 0)
                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Palette.canvas)
                    .scaleEffect(done ? 1 : 0.4).opacity(done ? 1 : 0)
            }
            .frame(width: 24, height: 24)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.6), value: done)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}

/// Circular icon button used in headers and sheet corners.
struct CircleIconButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.body.weight(.semibold))
        }
        .buttonStyle(CircleIconButtonStyle())
        .accessibilityLabel(label)
    }
}

struct CircleIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Palette.text2)
            .frame(width: 44, height: 44)
            .background(configuration.isPressed ? Palette.raised3 : Palette.raised2, in: Circle())
            .contentShape(Circle())
    }
}

/// Two or three option segmented control. Native, so it behaves and sounds like iOS.
struct SegmentedChoice<Value: Hashable>: View {
    let options: [(String, Value)]
    @Binding var selection: Value
    var body: some View {
        Picker("View", selection: $selection) {
            ForEach(options.indices, id: \.self) { index in
                Text(options[index].0).tag(options[index].1)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

/// A thin progress line. Values are clamped to 0...1.
struct ProgressLine: View {
    var value: Double
    var tint: Color = Palette.text
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.line)
                Capsule().fill(tint).frame(width: proxy.size.width * min(1, max(0, value)))
            }
        }.frame(height: 3).accessibilityHidden(true)
    }
}

/// Diagonal hatch used for Reserve time, so levels never depend on color alone.
struct Hatch: Shape {
    var spacing: CGFloat = 7
    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = -rect.height
        while x < rect.width {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += spacing
        }
        return path
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

/// Compact duration for tight spots: "45 min", "2 h", "1 h 35 m".
/// Uses no-break spaces so a duration never splits across lines.
func shortMinutes(_ value: Int) -> String {
    if value < 60 { return "\(value)\u{00A0}min" }
    if value % 60 == 0 { return "\(value / 60)\u{00A0}h" }
    return "\(value / 60)\u{00A0}h \(value % 60)\u{00A0}m".replacingOccurrences(of: " ", with: "\u{00A0}")
}
