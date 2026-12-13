import SwiftUI

/// Shared form surfaces use the same shared materials as the event editor.
struct ReferenceForm<Content: View>: View {
    private let content: Content
    private let lazyContent: Bool
    init(lazyContent: Bool = false, @ViewBuilder content: () -> Content) { self.lazyContent = lazyContent; self.content = content() }
    var body: some View {
        ScrollView {
            if lazyContent {
                LazyVStack(alignment: .leading, spacing: 16) { content }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            } else {
                VStack(alignment: .leading, spacing: 24) { content }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            }
        }.scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden)
            .pickerStyle(.menu).datePickerStyle(.compact).textFieldStyle(.plain)
            .font(.subheadline).background(ReferenceStyle.canvas)
            .foregroundStyle(ReferenceStyle.text.opacity(0.9)).tint(ReferenceStyle.orange)
            .buttonStyle(ReferenceFormActionStyle()).disclosureGroupStyle(ReferenceDisclosureStyle()).preferredColorScheme(IgniteAppearance.shared.scheme).buttonStyle(.plain)
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct ReferenceFormSection<Content: View>: View {
    private let content: Content
    private var header: AnyView?
    private var footer: AnyView?
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    init(_ title: String, @ViewBuilder content: () -> Content) { self.content = content(); header = AnyView(Text(title)) }
    init<H: View>(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> H) { self.content = content(); self.header = AnyView(header()) }
    init<H: View, F: View>(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> H, @ViewBuilder footer: () -> F) {
        self.content = content(); self.header = AnyView(header()); self.footer = AnyView(footer())
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let header { header.font(.caption.weight(.semibold)).foregroundStyle(ReferenceStyle.muted) }
            VStack(alignment: .leading, spacing: 16) { content }
                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                .background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ReferenceStyle.line.opacity(0.65)))
            if let footer { footer.font(.caption).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct ReferenceEditorScreen<Content: View>: View {
    @State private var swipeEditorID = UUID()
    @Environment(\.dismiss) private var dismiss
    let title: String
    let actionTitle: String
    var dismissTitle = "Cancel"
    var canSave = true
    var lazyContent = false
    let action: () -> Void
    private let content: () -> Content
    init(title: String, actionTitle: String, dismissTitle: String = "Cancel", canSave: Bool = true, lazyContent: Bool = false, action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.actionTitle = actionTitle; self.dismissTitle = dismissTitle; self.canSave = canSave; self.lazyContent = lazyContent; self.action = action; self.content = content
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(dismissTitle) { dismiss() }.font(.subheadline).foregroundStyle(ReferenceStyle.muted).frame(minHeight: 44)
                Spacer()
                Image(systemName: "square.and.pencil").foregroundStyle(ReferenceStyle.muted).accessibilityHidden(true)
            }.padding(.horizontal, 24).padding(.top, 8)
            HStack { Text(title).font(.system(.title, weight: .bold)).tracking(-0.6); Spacer(minLength: 0) }
                .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 12)
            ReferenceForm(lazyContent: lazyContent, content: content)
            Button(action: action) { Text(actionTitle).frame(maxWidth: .infinity) }
                .buttonStyle(ReferencePrimaryButton()).disabled(!canSave).opacity(canSave ? 1 : 0.4)
                .padding(.horizontal, 20).padding(.vertical, 14).background(ReferenceStyle.canvas)
        }.background(ReferenceStyle.canvas).foregroundStyle(ReferenceStyle.text.opacity(0.9))
            .tint(ReferenceStyle.orange).buttonStyle(.plain).preferredColorScheme(IgniteAppearance.shared.scheme).buttonStyle(.plain)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { StudySwipeCoordinator.shared.beginEditor(swipeEditorID) }
            .onDisappear { StudySwipeCoordinator.shared.endEditor(swipeEditorID) }
    }
}

struct ReferenceFormActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()).padding(.horizontal, 12)
            .foregroundStyle(configuration.role == .destructive ? Color.red : ReferenceStyle.orange)
            .background((configuration.role == .destructive ? Color.red : ReferenceStyle.orange).opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .opacity(enabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
    }
}

struct ReferenceReadHeader: ViewModifier {
    let title: String
    let close: () -> Void
    func body(content: Content) -> some View {
        content.toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 12) {
                    Text(title).font(.headline.weight(.semibold)).foregroundStyle(ReferenceStyle.text.opacity(0.9))
                    Spacer()
                    ReferenceCloseButton(action: close)
                }.padding(.leading, 22).padding(.trailing, 14).padding(.top, 8).padding(.bottom, 6)
                    .background(ReferenceStyle.canvas)
            }
    }
}

extension View {
    func referenceReadHeader(_ title: String, close: @escaping () -> Void) -> some View {
        modifier(ReferenceReadHeader(title: title, close: close))
    }
}

struct ReferenceSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.caption.weight(.medium)).foregroundStyle(ReferenceStyle.text)
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(ReferenceStyle.raised.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ReferenceStyle.line.opacity(0.3)))
            .opacity(enabled ? 1 : 0.4)
    }
}

/// Explicit disclosure buttons avoid the system's link-like underline treatment.
struct ReferenceDisclosureStyle: DisclosureGroupStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    configuration.isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    configuration.label
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ReferenceStyle.orange)
                        .rotationEffect(.degrees(configuration.isExpanded ? 180 : 0))
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            if configuration.isExpanded { configuration.content }
        }
    }
}

/// Guide headers render their own labels so native disclosure link decoration cannot leak in.
struct ReferenceGuideDisclosure<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Text(title).underline(false).font(.subheadline.weight(.medium))
                        .foregroundStyle(ReferenceStyle.text.opacity(0.92))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                        .foregroundStyle(ReferenceStyle.orange).rotationEffect(.degrees(expanded ? 180 : 0))
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue(expanded ? "Expanded" : "Collapsed")
            if expanded { content() }
        }
    }
}
