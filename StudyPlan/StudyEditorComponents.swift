import SwiftUI

/// Shared form surfaces use the same warm materials as the event editor.
struct ReferenceForm<Content: View>: View {
    private let content: Content
    private let lazyContent: Bool
    init(lazyContent: Bool = false, @ViewBuilder content: () -> Content) { self.lazyContent = lazyContent; self.content = content() }
    var body: some View {
        ScrollView {
            if lazyContent {
                LazyVStack(alignment: .leading, spacing: 16) { content }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(22)
            } else {
                VStack(alignment: .leading, spacing: 24) { content }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
        }.scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden)
            .pickerStyle(.menu).datePickerStyle(.compact).textFieldStyle(.plain)
            .font(.subheadline).background(ReferenceStyle.sheet)
            .foregroundStyle(.white.opacity(0.9)).tint(ReferenceStyle.orange)
            .buttonStyle(ReferenceFormActionStyle()).preferredColorScheme(.dark)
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
            if let header { header.font(ReferenceStyle.sectionFont).foregroundStyle(ReferenceStyle.secondary) }
            VStack(alignment: .leading, spacing: 16) { content }
                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                .background(ReferenceStyle.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
            if let footer { footer.font(.caption).foregroundStyle(ReferenceStyle.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct ReferenceEditorScreen<Content: View>: View {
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
                ReferenceCloseButton { dismiss() }.accessibilityLabel(dismissTitle)
                Spacer()
                Text(title).font(.headline).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Spacer()
                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
            }.padding(.horizontal, 20).padding(.top, 8)
            ReferenceForm(lazyContent: lazyContent, content: content)
            Button(action: action) { Text(actionTitle).frame(maxWidth: .infinity) }
                .buttonStyle(ReferencePrimaryButton()).disabled(!canSave).opacity(canSave ? 1 : 0.4)
                .padding(.horizontal, 22).padding(.vertical, 14).background(ReferenceStyle.sheet)
        }.background(ReferenceStyle.sheet).foregroundStyle(.white.opacity(0.9))
            .tint(ReferenceStyle.orange).buttonStyle(.plain).preferredColorScheme(.dark)
            .toolbar(.hidden, for: .navigationBar)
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
                    Text(title).font(.headline).foregroundStyle(.white.opacity(0.92)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    ReferenceCloseButton(action: close)
                }.padding(.leading, 22).padding(.trailing, 14).padding(.top, 8).padding(.bottom, 6)
                    .background(ReferenceStyle.sheet)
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
        configuration.label.font(.subheadline.weight(.semibold)).foregroundStyle(ReferenceStyle.orangeText)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(ReferenceStyle.orangeWash.opacity(configuration.isPressed ? 0.7 : 1), in: Capsule())
            .opacity(enabled ? 1 : 0.4).contentShape(Capsule())
    }
}
