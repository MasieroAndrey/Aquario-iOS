import SwiftUI

struct DailyProgressCard: View {
    var completed: Int
    var total: Int
    var body: some View {
        AquaCard {
            HStack(spacing: 20) {
                ZStack {
                    Circle().stroke(AquaTheme.accent.opacity(0.15), lineWidth: 6)
                    Circle().trim(from: 0, to: total > 0 ? CGFloat(completed) / CGFloat(total) : 0)
                        .stroke(AquaTheme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(completed)/\(total)").font(.subheadline.bold())
                }.frame(width: 54, height: 54).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Seu cuidado faz diferença").font(.headline)
                    Text(total == 0 ? "Nenhuma tarefa prevista para este dia." : "\(completed) de \(total) tarefas concluídas")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct WeekSelector: View {
    @Binding var selected: Date
    private var dates: [Date] {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: selected)?.start ?? selected
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button("Semana anterior", systemImage: "chevron.left") { move(-7) }.labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                Spacer()
                Text(selected, format: .dateTime.month(.wide).year()).font(.headline)
                Spacer()
                Button("Próxima semana", systemImage: "chevron.right") { move(7) }.labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(dates, id: \.self) { day in
                        let chosen = Calendar.current.isDate(day, inSameDayAs: selected)
                        Button { selected = day } label: {
                            VStack(spacing: 8) {
                                Text(day, format: .dateTime.weekday(.abbreviated)).font(.caption)
                                Text(day, format: .dateTime.day()).font(.headline)
                            }.frame(minWidth: 32).padding(10)
                                .foregroundStyle(chosen ? AquaTheme.onAccent : AquaTheme.ink)
                                .background(chosen ? AquaTheme.accent : AquaTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        }.buttonStyle(.plain).accessibilityLabel(day.formatted(date: .complete, time: .omitted))
                            .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
            }
        }
    }
    private func move(_ days: Int) {
        selected = Calendar.current.date(byAdding: .day, value: days, to: selected) ?? selected
    }
}

struct DiaryCard: View {
    let tank: Tank
    var date = Date()
    @State private var editing = false
    private var entry: DiaryEntry? { tank.diary.first { $0.day == dayKey(date) } }
    var body: some View {
        Button { editing = true } label: {
            AquaCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Diário do dia", systemImage: "book.closed").font(.headline)
                        Spacer()
                        Image(systemName: entry == nil ? "plus" : "pencil")
                    }
                    if let photo = entry?.photo, let image = UIImage(data: photo) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 200)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    Text(entry.flatMap { $0.notes.isEmpty ? nil : $0.notes } ?? "Uma observação, uma foto, uma nova história.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }.buttonStyle(.plain)
            .sheet(isPresented: $editing) {
                DiaryEditor(tankID: tank.id, entry: entry ?? DiaryEntry(date: date, day: dayKey(date)))
            }
    }
}

struct DiaryEditor: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    @State var entry: DiaryEntry
    @State private var loading = false
    var body: some View {
        EditorShell(title: "Diário do aquário", valid: !loading, save: {
            try store.update(tankID) { tank in
                var entries = tank.diary
                entries.removeAll { $0.day == entry.day }
                if !entry.notes.trimmed.isEmpty || entry.photo != nil { entries.append(entry) }
                tank.diary = entries
            }
        }) {
            Text(entry.date, format: .dateTime.day().month(.wide).year())
            NotesField(value: $entry.notes)
            PhotoField(title: "Adicionar foto do dia", data: $entry.photo, loading: $loading)
        }
    }
}

struct DailyChecklist: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    @State private var selection: TaskSelection?
    @State private var test: TaskSelection?
    @State private var error: String?
    private var due: [RoutineTask] {
        let end = Calendar.current.dateInterval(of: .day, for: Date())!.end
        return tank.tasks.filter { !$0.finished && !$0.draft && $0.due < end }.sorted { $0.due < $1.due }
    }
    var body: some View {
        let progress = tank.progress(on: Date())
        VStack(alignment: .leading, spacing: 12) {
            DailyProgressCard(completed: progress.completed, total: progress.total)
            ForEach(due.prefix(3)) { task in
                AquaCard(padding: 16) {
                    HStack(spacing: 14) {
                        Button { complete(task) } label: {
                            Image(systemName: "circle").font(.title2).frame(minWidth: 44, minHeight: 44)
                        }.accessibilityLabel("Concluir \(task.title)")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title).font(.headline)
                            Text(Calendar.current.isDateInToday(task.due) ? shortDate(task.due) : "Atrasada · \(shortDate(task.due))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .sheet(item: $selection) { selected in
            TaskCompletionEditor(selection: selected) { log in try store.complete(selected, log: log) }
        }
        .sheet(item: $test) { WaterTestEditor(tank: $0.tank, task: $0.task) }
        .errorAlert($error)
    }
    private func complete(_ task: RoutineTask) {
        let selected = TaskSelection(tank: tank, task: task)
        if task.kind == .test { test = selected }
        else if [.feed, .trim].contains(task.kind) && task.notes.isEmpty {
            do { try store.complete(selected, log: TaskLog(title: task.title, kind: task.kind)) }
            catch { self.error = error.localizedDescription }
        } else { selection = selected }
    }
}
