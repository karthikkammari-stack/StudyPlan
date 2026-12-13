import SwiftUI
import Observation
import UIKit

enum IgniteTheme: String, CaseIterable, Identifiable {
    case mint, ocean, violet, ember
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var rgb: (Double, Double, Double) {
        switch self {
        case .mint: (0.220, 0.882, 0.627)
        case .ocean: (0.35, 0.70, 1.0)
        case .violet: (0.74, 0.60, 1.0)
        case .ember: (1.0, 0.64, 0.36)
        }
    }
    var color: Color { Color(red: rgb.0, green: rgb.1, blue: rgb.2) }
    func icon(mode: String) -> String { "Ignite" + title + (mode == "system" ? "Auto" : mode == "light" ? "Light" : "Dark") }
    var brandImage: String { self == .mint ? "IgniteMintBrand" : "Ignite" + title + "Brand" }
}

@MainActor @Observable
final class IgniteAppearance {
    static let shared = IgniteAppearance()
    var mode: String {
        didSet {
            UserDefaults.standard.set(mode, forKey: "ignite.appearance")
            Task { await synchronizeIcon() }
        }
    }
    private(set) var theme: IgniteTheme
    var changingIcon = false
    var iconError: String?
    var scheme: ColorScheme? { mode == "light" ? .light : mode == "dark" ? .dark : nil }
    private init() {
        mode = UserDefaults.standard.string(forKey: "ignite.appearance") ?? "dark"
        theme = IgniteTheme(rawValue: UserDefaults.standard.string(forKey: "ignite.theme") ?? "mint") ?? .mint
    }
    func select(_ next: IgniteTheme) async {
        guard !changingIcon else { return }
        theme = next
        UserDefaults.standard.set(next.rawValue, forKey: "ignite.theme")
        await synchronizeIcon()
    }
    func synchronizeIcon() async {
        guard UIApplication.shared.applicationState == .active, !changingIcon else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            iconError = "This installation doesn’t support alternate icons. Install the updated app and try again."
            return
        }
        changingIcon = true
        defer { changingIcon = false }
        do {
            // Re-read the desired variant after each await: fast picker changes
            // must finish on the latest mode rather than an older request.
            while UIApplication.shared.alternateIconName != theme.icon(mode: mode) {
                try await UIApplication.shared.setAlternateIconName(theme.icon(mode: mode))
            }
        } catch { iconError = "The icon couldn’t change. Please try again. " + error.localizedDescription }
    }

}

struct IgniteAppearanceSettings: View {
    @Bindable private var appearance = IgniteAppearance.shared
    var body: some View {
        ReferenceFormSection("Appearance") {
            Picker("Display", selection: $appearance.mode) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }.pickerStyle(.segmented)
            ForEach(IgniteTheme.allCases) { theme in
                Button { Task { await appearance.select(theme) } } label: {
                    HStack(spacing: 12) {
                        Image(theme.brandImage).resizable().scaledToFit().frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 9))
                        Text(theme.title).foregroundStyle(ReferenceStyle.text)
                        Spacer()
                        Circle().fill(theme.color).frame(width: 16, height: 16)
                        Image(systemName: appearance.theme == theme ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(appearance.theme == theme ? ReferenceStyle.orange : ReferenceStyle.muted)
                    }.frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(appearance.changingIcon)
                    .accessibilityAddTraits(appearance.theme == theme ? .isSelected : [])
            }
            if appearance.changingIcon { ProgressView("Changing theme…") }
            Text("Icon matches your theme and display mode.").font(.caption).foregroundStyle(ReferenceStyle.muted)
        }
        .preferredColorScheme(appearance.scheme)
        .alert("Theme", isPresented: Binding(get: { appearance.iconError != nil }, set: { if !$0 { appearance.iconError = nil } })) {
            Button("Try again") { appearance.iconError = nil; Task { await appearance.synchronizeIcon() } }
            Button("Cancel", role: .cancel) { appearance.iconError = nil }
        } message: { Text(appearance.iconError ?? "") }
    }
}

/// Keep the short explanation visible; reveal the full instructions on request.
struct StudyFeatureExplanation: View {
    let summary: String
    let detail: String
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var additionalDetail: String {
        let full = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if full.hasPrefix(short) { return String(full.dropFirst(short.count)).trimmingCharacters(in: .whitespacesAndNewlines) }
        return full
    }
    init(_ summary: String, detail: String) { self.summary = summary; self.detail = detail }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(summary).fixedSize(horizontal: false, vertical: true)
            if expanded { Text(additionalDetail).fixedSize(horizontal: false, vertical: true).foregroundStyle(ReferenceStyle.muted) }
            if !additionalDetail.isEmpty {
            Button(expanded ? "Show less" : "Learn more") {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { expanded.toggle() }
            }.font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.orange)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
        }
    }
}
