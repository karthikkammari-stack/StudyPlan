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
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Calendar").accessibilityValue(current.map { "\($0.name), \($0.color.name)" } ?? noneTitle ?? "Not selected")
            .sheet(isPresented: $choosing) {
                NavigationStack {
                    ReferenceForm {
                        if let noneTitle {
                            Button { selection = nil; choosing = false } label: {
                                HStack { Text(noneTitle).foregroundStyle(.primary); Spacer(); if selection == nil { Image(systemName: "checkmark").foregroundStyle(Brand.accent) } }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain).studyScrollSafeTap()
                        }
                        ForEach(calendars) { calendar in
                            Button { selection = calendar.id; choosing = false } label: {
                                HStack(spacing: 12) {
                                    Circle().fill(calendar.color.color).frame(width: 18, height: 18)
                                    Text(calendar.name).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                                    Spacer()
                                    if selection == calendar.id { Image(systemName: "checkmark").foregroundStyle(Brand.accent) }
                                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain).studyScrollSafeTap()
                                .accessibilityLabel("\(calendar.name), \(calendar.color.name)")
                                .accessibilityAddTraits(selection == calendar.id ? .isSelected : [])
                        }
                    }.navigationTitle("Choose calendar").navigationBarTitleDisplayMode(.inline)
                        .referenceReadHeader("Choose calendar") { choosing = false }
                }
            }
    }
}

struct CompletedTasksView: View {
    @State private var editingTask: ChecklistTask?
    @ObservedObject var store: StudyStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let tasks = (store.data.checklistTasks ?? []).filter { $0.done }
        let assignments = store.data.events.filter { $0.kind == .assignment && $0.assignmentDone }
        NavigationStack {
            ReferenceForm {
                if tasks.isEmpty && assignments.isEmpty {
                    ContentUnavailableView("No completed tasks yet", systemImage: "checkmark.circle", description: Text("Completed checklist tasks and assignments will appear here."))
                }
                if !tasks.isEmpty {
                    StudyCardSection("Checklist") {
                        ForEach(tasks) { task in
                            StudyTaskCard(title: task.title, calendar: store.className(task.classID), color: task.classID == nil ? ReferenceStyle.muted : store.color(task.classID), completed: true, toggle: {
                                if let index = store.data.checklistTasks?.firstIndex(where: { $0.id == task.id }) {
                                    store.data.checklistTasks?[index].done = false; store.save()
                                }
                            }, edit: { editingTask = task })
                            .referenceSwipeDelete(task.title, message: "Removes this completed checklist task.", surface: ReferenceStyle.raised) { store.data.checklistTasks?.removeAll { $0.id == task.id }; store.save() }
                        }
                    }
                }
                if !assignments.isEmpty {
                    StudyCardSection("Assignments") {
                        ForEach(assignments) { assignment in
                            StudyTaskCard(title: assignment.title, calendar: store.className(assignment.classID), color: store.color(assignment.classID),
                                detail: assignment.assignmentCompletedAt.map { "Completed " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "Completed assignment",
                                completed: true, toggle: { store.toggleAssignment(assignment.id) })
                            .referenceSwipeDelete(assignment.title, message: "Removes this completed assignment and its study records. Deleted Canvas items stay hidden from automatic imports.", enabled: store.data.focus == nil, surface: ReferenceStyle.raised) { store.deleteEvent(assignment.id); store.replan() }
                        }
                    }
                }
            }.navigationTitle("Completed tasks").navigationBarTitleDisplayMode(.inline)
                .referenceReadHeader("Completed tasks") { dismiss() }
                .sheet(item: $editingTask) { ChecklistTaskEditor(store: store, existing: $0) }
        }
    }
}
