import SwiftUI

/// The same quiet task row is used for checklists, assignments, and history.
/// Rows sit directly on the page; separators belong to the list, not the row.
struct StudyTaskCard: View {
    let title: String
    let calendar: String
    let color: Color
    var detail: String? = nil
    var completed = false
    var overdue = false
    /// The full date, read in place of the short label.
    var accessibilityDetail: String? = nil
    let toggle: () -> Void
    var edit: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Button(action: toggle) {
                Group {
                    if completed {
                        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(ReferenceStyle.orange)
                    } else {
                        Circle().strokeBorder(overdue ? ReferenceStyle.overdue : ReferenceStyle.lineStrong, lineWidth: 1.75)
                            .frame(width: 24, height: 24)
                    }
                }.frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .padding(.leading, -10)
                .accessibilityLabel((completed ? "Restore " : "Complete ") + title)
            if let edit {
                Button(action: edit) { details }
                    .buttonStyle(.plain).accessibilityHint("Edit details")
            } else {
                details
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Translucent colors mark personal items; class colors are lifted for dark text.
    private var calendarInk: Color {
        var alpha: CGFloat = 1
        UIColor(color).getWhite(nil, alpha: &alpha)
        return alpha < 1 ? ReferenceStyle.muted : ReferenceStyle.readableAccent(color)
    }
    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(ReferenceStyle.rowFont).foregroundStyle(.white.opacity(completed ? 0.6 : 0.94))
                .strikethrough(completed).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            // Calendar and a short due label read as one line, wrapping only when they must.
            (Text(calendar).foregroundColor(calendarInk)
             + Text(detail.map { " · " + $0 } ?? "").foregroundColor(overdue ? ReferenceStyle.overdue : ReferenceStyle.muted))
                .font(ReferenceStyle.detailFont).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(calendar + ((accessibilityDetail ?? detail).map { ", " + $0 } ?? ""))
        }.padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }
}

struct StudyCardSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ReferenceSectionHeader(title: title)
            VStack(alignment: .leading, spacing: 8, content: content)
        }
    }
}

extension View {
    /// A raised object, for items that stand on their own inside a sheet.
    func studyListCard() -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(ReferenceStyle.raised, in: RoundedRectangle(cornerRadius: 14))
    }
}
