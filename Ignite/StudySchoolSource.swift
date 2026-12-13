import SwiftUI

struct StudySchoolSourceView: View {
    let store: StudyStore
    let accountID: String?
    var onFinish: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var destination: StudySchoolSource?
    @State private var selection: StudySchoolSource?

    var body: some View {
        ReferenceForm {
            ReferenceFormSection("School platform") {
                Text("Where do you get schoolwork?")
                    .font(.title2.weight(.semibold))
                StudyFeatureExplanation("Choose a platform to open its setup.", detail: "Choose a platform to open its setup. You can switch anytime in Plan → Settings → School platform. Switching keeps the work you’ve already imported.")
                    .font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                row(.canvas, icon: "calendar", detail: "Connect your Canvas calendar feed.")
                row(.classroom, icon: "graduationcap", detail: "Connect Google and review coursework.")
            }
            Button(onFinish == nil ? "Done" : "Skip for now") {
                if let onFinish {
                    StudySchoolSource.save(.later, accountID: accountID)
                    onFinish()
                } else { dismiss() }
            }
            .buttonStyle(ReferenceSecondaryButtonStyle())
        }
        .navigationTitle("School platform")
        .onAppear { selection = StudySchoolSource.saved(accountID: accountID) }
        .sheet(item: $destination, onDismiss: {
            if let onFinish, let selection {
                StudySchoolSource.save(selection, accountID: accountID)
                onFinish()
            }
        }) { source in
            NavigationStack {
                switch source {
                case .canvas: CanvasConnectionView(store: store)
                case .classroom:
                    GoogleClassroomImportView(store: store)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { destination = nil }
                            }
                        }
                case .later: EmptyView()
                }
            }
            .preferredColorScheme(IgniteAppearance.shared.scheme)
        }
    }

    private func row(_ source: StudySchoolSource, icon: String, detail: String) -> some View {
        Button {
            selection = source
            if onFinish == nil { StudySchoolSource.save(source, accountID: accountID) }
            destination = source
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(ReferenceStyle.orange).frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text(source == .canvas ? "I use Canvas" : "I use Google Classroom").font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                }
                Spacer(minLength: 8)
                Image(systemName: selection == source ? "checkmark.circle.fill" : "chevron.right")
                    .foregroundStyle(selection == source ? ReferenceStyle.orange : ReferenceStyle.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == source ? .isSelected : [])
    }
}
