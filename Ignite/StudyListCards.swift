import SwiftUI
import UIKit
import Combine

/// Persist first, then keep the completed row visible just long enough to
/// acknowledge the action. The task is already saved if the app is closed.
@MainActor final class StudyCompletionPresentation: ObservableObject {
    static let shared = StudyCompletionPresentation()
    @Published private(set) var pending: Set<UUID> = []
    @discardableResult
    func complete(_ id: UUID, reduceMotion: Bool, commit: () -> Void) -> Bool {
        guard !pending.contains(id) else { return false }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) { _ = pending.insert(id) }
        commit()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.22)) { _ = pending.remove(id) }
        }
        return true
    }
}

/// The same readable task layout is used for checklists, assignments, and history.
struct StudyTaskCard: View {
    let title: String
    let calendar: String
    let color: Color
    var detail: String? = nil
    var completionID: UUID? = nil
    var completed = false
    var overdue = false
    let toggle: () -> Void
    var edit: (() -> Void)? = nil

    @ObservedObject private var completion = StudyCompletionPresentation.shared
    private var acknowledging: Bool { completionID.map { completion.pending.contains($0) } ?? false }
    private var checked: Bool { completed || acknowledging }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button {
                guard !acknowledging else { return }
                if completed { UISelectionFeedbackGenerator().selectionChanged() }
                else { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                if !completed, let completionID {
                    completion.complete(completionID, reduceMotion: reduceMotion, commit: toggle)
                } else {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { toggle() }
                }
            } label: {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(checked ? ReferenceStyle.orange : overdue ? Color(red: 0.85, green: 0.44, blue: 0.48) : ReferenceStyle.text.opacity(0.45))
                    .frame(width: 44, height: 44)
            }.buttonStyle(StudyQuietButtonStyle()).disabled(acknowledging)
                .accessibilityLabel((completed ? "Restore " : "Complete ") + title)
            if let edit {
                Button(action: edit) { details(showEdit: true) }
                    .buttonStyle(StudyQuietButtonStyle()).disabled(acknowledging).accessibilityHint("Edit details")
            } else {
                details(showEdit: false)
            }
        }.padding(.horizontal, 4).padding(.vertical, 12)
            .background(ReferenceStyle.canvas)
            .overlay(alignment: .bottom) { Rectangle().fill(ReferenceStyle.line.opacity(0.7)).frame(height: 0.5).padding(.leading, 58).allowsHitTesting(false) }
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ReferenceStyle.orange.opacity(acknowledging ? 0.65 : 0), lineWidth: 1.5)
                .allowsHitTesting(false))
            .studyScrollSafeTap()
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97)))
    }

    private func details(showEdit: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(ReferenceStyle.text.opacity(checked ? 0.5 : 1))
                    .strikethrough(checked).studyItemTitle(lines: 3)
                IgniteCalendarBadge(name: calendar, color: color)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(overdue ? ReferenceStyle.orange : ReferenceStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if showEdit { Image(systemName: "ellipsis").font(.caption).foregroundStyle(ReferenceStyle.muted).padding(.top, 4).accessibilityHidden(true) }
        }.padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(Rectangle())
    }
}

struct StudyCardSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(ReferenceStyle.text.opacity(0.92))
            VStack(alignment: .leading, spacing: 12, content: content)
        }
    }
}

extension View {
    func studyListCard() -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(ReferenceStyle.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ReferenceStyle.line.opacity(0.3)).allowsHitTesting(false))
    }
}

/// List previews stay compact; editors retain the complete title and VoiceOver reads it in full.
private struct StudyItemTitle: ViewModifier {
    let lines: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View {
        content.lineLimit(typeSize.isAccessibilitySize ? lines + 2 : lines)
            .truncationMode(.tail).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
    }
}
extension View {
    func studyItemTitle(lines: Int = 3) -> some View { modifier(StudyItemTitle(lines: lines)) }
}

/// Once a finger moves, cancel pressed row buttons while the scroll view keeps
/// ownership of the drag. A normal stationary tap still opens/completes items.
private struct StudyScrollSafeTap: ViewModifier {
    func body(content: Content) -> some View {
        // Native buttons already cancel their tap when a ScrollView takes the drag.
        // A competing SwiftUI DragGesture here can prevent that scroll from starting.
        content.buttonStyle(StudyQuietButtonStyle())
    }
}
struct StudyQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}
extension View {
    func studyScrollSafeTap() -> some View { modifier(StudyScrollSafeTap()) }
}
