import SwiftUI

/// The same readable task layout is used for checklists, assignments, and history.
struct StudyTaskCard: View {
    let title: String
    let calendar: String
    let color: Color
    var detail: String? = nil
    var completed = false
    var overdue = false
    let toggle: () -> Void
    var edit: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: toggle) {
                Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(completed ? ReferenceStyle.orange : overdue ? Color(red: 0.85, green: 0.44, blue: 0.48) : Color.white.opacity(0.45))
                    .frame(width: 44, height: 44)
            }.buttonStyle(.plain)
                .accessibilityLabel((completed ? "Restore " : "Complete ") + title)
            if let edit {
                Button(action: edit) { details(showEdit: true) }
                    .buttonStyle(.plain).accessibilityHint("Edit details")
            } else {
                details(showEdit: false)
            }
        }.studyListCard()
    }

    private func details(showEdit: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.white.opacity(completed ? 0.75 : 0.94))
                    .strikethrough(completed).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Circle().fill(color).frame(width: 6, height: 6)
                    Text(calendar).font(.caption).foregroundStyle(ReferenceStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(overdue ? ReferenceStyle.orange : ReferenceStyle.muted)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if showEdit { Image(systemName: "pencil").font(.caption).foregroundStyle(ReferenceStyle.muted).padding(.top, 4) }
        }.padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).contentShape(Rectangle())
    }
}

struct StudyCardSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.92))
            VStack(alignment: .leading, spacing: 12, content: content)
        }
    }
}

extension View {
    func studyListCard() -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ReferenceStyle.line).allowsHitTesting(false))
    }
}
