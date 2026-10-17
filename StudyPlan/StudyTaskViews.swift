import SwiftUI

struct CalendarSelector: View {
    var calendars: [SchoolClass]
    @Binding var selection: UUID?
    var noneTitle: String? = nil
    @State private var choosing = false
    private var current: SchoolClass? { calendars.first { $0.id == selection } }
    var body: some View {
        Button { choosing = true } label: {
            HStack(spacing: 10) {
                Text("Calendar").foregroundStyle(.primary)
                Spacer()
                if let current { Circle().fill(current.color.color).frame(width: 12, height: 12) }
                Text(current?.name ?? noneTitle ?? "Choose calendar").foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
            }.frame(minHeight: 44)
        }.buttonStyle(.plain)
            .accessibilityLabel("Calendar").accessibilityValue(current.map { "\($0.name), \($0.color.name)" } ?? noneTitle ?? "Not selected")
            .sheet(isPresented: $choosing) {
                NavigationStack {
                    List {
                        if let noneTitle {
                            Button { selection = nil; choosing = false } label: {
                                HStack { Text(noneTitle).foregroundStyle(.primary); Spacer(); if selection == nil { Image(systemName: "checkmark").foregroundStyle(Brand.accent) } }.frame(minHeight: 44)
                            }.buttonStyle(.plain)
                        }
                        ForEach(calendars) { calendar in
                            Button { selection = calendar.id; choosing = false } label: {
                                HStack(spacing: 12) {
                                    Circle().fill(calendar.color.color).frame(width: 18, height: 18)
                                    Text(calendar.name).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                                    Spacer()
                                    if selection == calendar.id { Image(systemName: "checkmark").foregroundStyle(Brand.accent) }
                                }.frame(minHeight: 44)
                            }.buttonStyle(.plain)
                                .accessibilityLabel("\(calendar.name), \(calendar.color.name)")
                                .accessibilityAddTraits(selection == calendar.id ? .isSelected : [])
                        }
                    }.navigationTitle("Choose calendar").navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Done") { choosing = false } }
                }
            }
    }
}

struct CompletedTasksView: View {
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let tasks = (store.data.checklistTasks ?? []).filter { $0.done }
        let assignments = store.data.events.filter { $0.kind == .assignment && $0.assignmentDone }
        NavigationStack {
            List {
                if tasks.isEmpty && assignments.isEmpty {
                    ContentUnavailableView("No completed tasks yet", systemImage: "checkmark.circle", description: Text("Completed checklist tasks and assignments will appear here."))
                }
                if !tasks.isEmpty {
                    Section("Checklist") {
                        ForEach(tasks) { task in
                            HStack(alignment: .top) {
                                Button {
                                    if let index = store.data.checklistTasks?.firstIndex(where: { $0.id == task.id }) {
                                        store.data.checklistTasks?[index].done = false; store.save()
                                    }
                                } label: { Image(systemName: "checkmark.circle.fill").font(.title2).frame(width: 44, height: 44) }
                                    .buttonStyle(.borderless).accessibilityLabel("Restore \(task.title) to active tasks")
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(task.title).fixedSize(horizontal: false, vertical: true)
                                    Text(store.className(task.classID)).font(.caption).foregroundStyle(.secondary)
                                }.padding(.vertical, 8)
                            }
                        }
                    }
                }
                if !assignments.isEmpty {
                    Section("Assignments") {
                        ForEach(assignments) { assignment in
                            HStack(alignment: .top) {
                                Button { store.toggleAssignment(assignment.id) } label: { Image(systemName: "checkmark.circle.fill").font(.title2).frame(width: 44, height: 44) }
                                    .buttonStyle(.borderless).accessibilityLabel("Restore \(assignment.title) to active assignments")
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(assignment.title).fixedSize(horizontal: false, vertical: true)
                                    Text(store.className(assignment.classID)).font(.caption).foregroundStyle(.secondary)
                                }.padding(.vertical, 8)
                            }
                        }
                    }
                }
            }.navigationTitle("Completed tasks").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }
    }
}
