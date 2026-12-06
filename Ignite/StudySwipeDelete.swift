import SwiftUI
import Combine
import UIKit

/// Keep directional intent separate from the distance needed to open a closed row.
enum StudySwipeDeletePolicy {
    static let reveal: CGFloat = 88
    static func horizontal(_ translation: CGSize) -> Bool {
        abs(translation.width) > abs(translation.height) * 1.1
    }
    static func settledOffset(start: CGFloat, translation: CGSize, predictedX: CGFloat, interrupted: Bool = false) -> CGFloat {
        guard !interrupted, horizontal(translation) else { return 0 }
        // A short swipe back should close an open row even while most of it is revealed.
        if translation.width > 12 { return 0 }
        let position = min(0, max(-reveal, start + translation.width))
        return position <= -28 || (translation.width < -12 && predictedX < -60) ? -reveal : 0
    }
}

/// One source of truth prevents a row from restoring an old reveal after a sheet closes.
@MainActor final class StudySwipeCoordinator: ObservableObject {
    static let shared = StudySwipeCoordinator()
    @Published private(set) var activeRowID: UUID?
    private(set) var revision = 0
    private var editors: Set<UUID> = []
    private var blockedUntil = Date.distantPast
    func reveal(_ id: UUID, now: Date = Date()) {
        guard editors.isEmpty, now >= blockedUntil else { return }
        revision += 1; activeRowID = id
    }
    func beginEditor(_ id: UUID) { editors.insert(id); dismiss() }
    func endEditor(_ id: UUID, now: Date = Date()) {
        editors.remove(id)
        blockedUntil = now.addingTimeInterval(0.4)
        dismiss()
    }
    func dismiss() { revision += 1; activeRowID = nil }
}

/// Reject vertical movement before recognizing, so scrolling stays native while
/// a leftward row pan takes precedence over the enclosing page's horizontal pan.
@available(iOS 18.0, *)
private struct StudyRowPanGesture: UIGestureRecognizerRepresentable {
    var enabled: Bool
    var isOpen: Bool
    var began: () -> Void
    var changed: (CGSize) -> Void
    var ended: (CGSize, CGFloat) -> Void
    var cancelled: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(enabled: enabled, isOpen: isOpen)
    }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = true
        pan.delegate = context.coordinator
        return pan
    }
    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.isOpen = isOpen
    }
    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let point = recognizer.translation(in: recognizer.view)
        let value = CGSize(width: point.x, height: point.y)
        switch recognizer.state {
        case .began: began(); changed(value)
        case .changed: changed(value)
        case .ended:
            let projected = point.x + recognizer.velocity(in: recognizer.view).x * 0.12
            ended(value, projected)
        case .cancelled, .failed: cancelled()
        default: break
        }
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var enabled: Bool
        var isOpen: Bool
        init(enabled: Bool, isOpen: Bool) { self.enabled = enabled; self.isOpen = isOpen }
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard enabled, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return (isOpen || velocity.x < 0) && StudySwipeDeletePolicy.horizontal(CGSize(width: velocity.x, height: velocity.y))
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            guard let scroll = other.view as? UIScrollView else { return false }
            return !scroll.isPagingEnabled
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // Only horizontal page navigation waits. Vertical scrolling must
            // be free to cancel a pressed item immediately.
            guard otherGestureRecognizer is UIPanGestureRecognizer,
                  let scroll = otherGestureRecognizer.view as? UIScrollView else { return false }
            return scroll.isPagingEnabled && scroll.contentSize.width > scroll.bounds.width
        }
    }
}

/// Scroll-view rows need their own horizontal reveal; native swipeActions require a List.
private struct StudySwipeDelete: ViewModifier {
    let title: String
    let message: String
    let enabled: Bool
    let surface: Color
    let action: () -> Void
    @ObservedObject private var coordinator = StudySwipeCoordinator.shared
    @State private var dragStarted = false
    @State private var dragRevision = 0
    @State private var dragStartOffset: CGFloat = 0
    @State private var rowID = UUID()
    // GestureState resets even when a parent scroll view cancels the gesture.
    @GestureState private var legacyTranslation: CGSize = .zero
    @State private var panTranslation: CGSize = .zero
    private var translation: CGSize { panTranslation == .zero ? legacyTranslation : panTranslation }
    @State private var confirming = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let reveal = StudySwipeDeletePolicy.reveal
    private var offset: CGFloat { coordinator.activeRowID == rowID ? -reveal : 0 }
    private var displayedOffset: CGFloat {
        guard enabled, dragRevision == coordinator.revision, StudySwipeDeletePolicy.horizontal(translation) else { return offset }
        return min(0, max(-reveal, offset + translation.width))
    }
    func body(content: Content) -> some View {
        let row = content.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
            .disabled(offset < 0)
            .background(surface)
            .overlay {
                if offset < 0 {
                    Color.clear.contentShape(Rectangle())
                        .highPriorityGesture(TapGesture().onEnded { close() })
                        .accessibilityElement()
                        .accessibilityLabel("Close delete action for " + title)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { close() }
                }
            }
            .offset(x: displayedOffset)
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
                    .opacity(displayedOffset < -3 ? 1 : 0)
                    .accessibilityHidden(displayedOffset >= -3)
                    .disabled(!enabled || displayedOffset >= -3)
            }
            .frame(minHeight: 48).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        directionalSwipe(row)
            .accessibilityAction(named: Text("Delete \(title)")) { if enabled { confirming = true } }
            .accessibilityAction(named: Text("Close delete action"), close)
            .confirmationDialog("Delete \(title)?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { close(); action() }
                Button("Cancel", role: .cancel, action: close)
            } message: { Text(message) }
            .onChange(of: coordinator.revision) { _, _ in dragStarted = false; panTranslation = .zero }
            .onChange(of: enabled) { _, allowed in if !allowed { close() } }
            .onChange(of: confirming) { _, showing in if !showing { close() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in close() }
            .onDisappear { if coordinator.activeRowID == rowID { coordinator.dismiss() } }
    }
    @ViewBuilder private func directionalSwipe<Row: View>(_ row: Row) -> some View {
        if #available(iOS 18.0, *) {
            row.gesture(StudyRowPanGesture(enabled: enabled && !confirming, isOpen: offset < 0,
                began: beginDrag,
                changed: { panTranslation = $0 },
                ended: { value, predicted in finishDrag(value, predicted: predicted); panTranslation = .zero },
                cancelled: { dragStarted = false; panTranslation = .zero; close() }))

        } else {
            row.simultaneousGesture(DragGesture(minimumDistance: 8)
                .onChanged { _ in if !dragStarted { beginDrag() } }
                .updating($legacyTranslation) { value, state, _ in if enabled { state = value.translation } }
                .onEnded { finishDrag($0.translation, predicted: $0.predictedEndTranslation.width) })
                .onChange(of: legacyTranslation == .zero) { _, reset in if reset { dragStarted = false } }
        }
    }
    private func beginDrag() {
        guard enabled, !confirming else { return }
        dragStarted = true
        dragRevision = coordinator.revision
        dragStartOffset = offset
    }
    private func finishDrag(_ value: CGSize, predicted: CGFloat) {
        dragStarted = false
        guard enabled, dragRevision == coordinator.revision else { return }
        let destination = StudySwipeDeletePolicy.settledOffset(start: dragStartOffset, translation: value, predictedX: predicted)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            if destination < 0 { coordinator.reveal(rowID) } else { coordinator.dismiss() }
        }
    }
    private func close() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { coordinator.dismiss() }
    }
}

extension View {
    func referenceSwipeDelete(_ title: String, message: String = "This removes the item and its related study records.", enabled: Bool = true, surface: Color = ReferenceStyle.sheet, action: @escaping () -> Void) -> some View {
        modifier(StudySwipeDelete(title: title, message: message, enabled: enabled, surface: surface, action: action))
    }
}
