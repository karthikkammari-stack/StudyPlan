import SwiftUI

struct CalendarSelector: View {
    private func option(title: String, color: Color?, colorName: String? = nil, selected: Bool, choose: @escaping () -> Void) -> some View {
        Button { choose(); choosing = false } label: {
            HStack(spacing: 12) {
                Circle().fill(color ?? Palette.raised3).frame(width: 14, height: 14)
                Text(title).foregroundStyle(Palette.text)
                Spacer()
                if selected { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Palette.accentText) }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(colorName.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var calendars: [SchoolClass]
    @Binding var selection: UUID?
    var noneTitle: String? = nil
    @State private var choosing = false
    private var current: SchoolClass? { calendars.first { $0.id == selection } }
    var body: some View {
        Button { choosing = true } label: {
            HStack(spacing: 10) {
                Text("Class").foregroundStyle(Palette.text)
                Spacer()
                if let current { Circle().fill(current.color.color).frame(width: 12, height: 12) }
                Text(current?.name ?? noneTitle ?? "Choose").foregroundStyle(Palette.text2)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
            }.frame(minHeight: 44)
        }.buttonStyle(.plain)
            .accessibilityLabel("Class").accessibilityValue(current.map { "\($0.name), \($0.color.name)" } ?? noneTitle ?? "Not selected")
            .sheet(isPresented: $choosing) {
                NavigationStack {
                    StudyForm {
                        if let noneTitle {
                            option(title: noneTitle, color: nil, selected: selection == nil) { selection = nil }
                        }
                        ForEach(calendars) { calendar in
                            option(title: calendar.name, color: calendar.color.color, colorName: calendar.color.name, selected: selection == calendar.id) { selection = calendar.id }
                        }
                    }
                    .studySheet("Class")
                    .toolbar { Button("Done") { choosing = false } }
                }
                .presentationDetents([.medium, .large])
                .studySheetPresentation()
            }
    }
}
