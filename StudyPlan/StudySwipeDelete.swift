import SwiftUI

/// Scroll-view rows need their own horizontal reveal; native swipeActions require a List.
private struct StudySwipeDelete: ViewModifier {
    let title: String
    let message: String
    let enabled: Bool
    let surface: Color
    let action: () -> Void
    @State private var offset: CGFloat = 0
    @State private var startingOffset: CGFloat = 0
    @State private var horizontal = false
    @State private var vertical = false
    @State private var confirming = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let reveal: CGFloat = 88
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(surface)
            .offset(x: offset)
            // Background content never participates in row sizing. The former
            // ZStack stretched the reveal and could leave a surface strip over it.
            .background(alignment: .trailing) {
                Button(role: .destructive) { confirming = true } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "trash").font(.system(size: 18, weight: .semibold))
                        Text("Delete").font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: reveal).frame(maxHeight: .infinity)
                    .background(Color(red: 0.75, green: 0.22, blue: 0.22))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel("Delete \(title)")
                    .opacity(offset < -3 ? 1 : 0)
                    .accessibilityHidden(offset >= -3).disabled(!enabled)
            }
        .frame(minHeight: 48).clipShape(RoundedRectangle(cornerRadius: 12))
        .simultaneousGesture(DragGesture(minimumDistance: 20)
            .onChanged { value in
                guard enabled, !vertical else { return }
                if !horizontal {
                    if abs(value.translation.height) >= abs(value.translation.width) {
                        vertical = true
                        return
                    }
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                    horizontal = true; startingOffset = offset
                }
                offset = min(0, max(-reveal, startingOffset + value.translation.width))
            }
            .onEnded { value in
                defer { vertical = false; horizontal = false }
                guard enabled else { offset = 0; horizontal = false; return }
                guard horizontal else { return }
                let open = offset < -reveal / 2 || value.predictedEndTranslation.width < -reveal
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { offset = open ? -reveal : 0 }
                horizontal = false
            })
        .contextMenu {
            if enabled { Button("Delete", systemImage: "trash", role: .destructive) { confirming = true } }
        }
        .accessibilityAction(named: Text("Delete \(title)")) { if enabled { confirming = true } }
        .confirmationDialog("Delete \(title)?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { offset = 0; action() }
            Button("Cancel", role: .cancel) { offset = 0 }
        } message: { Text(message) }
        .onChange(of: enabled) { _, allowed in if !allowed { offset = 0; horizontal = false } }
        .onChange(of: confirming) { _, showing in if !showing { offset = 0 } }
    }
}

extension View {
    func referenceSwipeDelete(_ title: String, message: String = "This removes the item and its related study records.", enabled: Bool = true, surface: Color = ReferenceStyle.sheet, action: @escaping () -> Void) -> some View {
        modifier(StudySwipeDelete(title: title, message: message, enabled: enabled, surface: surface, action: action))
    }
}
