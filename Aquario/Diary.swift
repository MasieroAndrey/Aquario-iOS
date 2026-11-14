import SwiftUI

struct DailyProgressCard: View {
    var completed: Int
    var total: Int
    var body: some View {
        AquaCard(padding: 16, fill: AquaTheme.tint) {
            HStack(spacing: 14) {
                if total > 0 {
                    let fraction = CGFloat(completed) / CGFloat(total)
                    ZStack {
                        Circle().stroke(AquaTheme.accent.opacity(0.22), lineWidth: 4)
                        Circle().trim(from: 0, to: fraction)
                            .stroke(AquaTheme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.accent)
                    }.frame(width: 36, height: 36).accessibilityHidden(true)
                } else {
                    AquaIcon(symbol: "checkmark.circle")
                }
                Text(total == 0 ? "Nenhuma tarefa prevista para hoje" : "\(completed) de \(total) tarefas concluídas")
                    .font(.subheadline.weight(.semibold))
            }
        }
    }
}

struct WeekSelector: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var selected: Date
    let tank: Tank

    private var dates: [Date] {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: selected)?.start ?? selected
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        AquaCard(padding: 12) {
            VStack(spacing: 6) {
                HStack {
                    Button("Semana anterior", systemImage: "chevron.left") { move(-7) }
                        .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                    Spacer(minLength: 0)
                    Text(selected, format: .dateTime.month(.wide).year())
                        .font(AquaTheme.title(.title3)).multilineTextAlignment(.center)
                    Spacer(minLength: 0)
                    Button("Próxima semana", systemImage: "chevron.right") { move(7) }
                        .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                }
                if typeSize >= .xxxLarge {
                    wrappedDays
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 2) { days }
                        wrappedDays
                    }
                }
                HStack {
                    Label("TPA", systemImage: "drop.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.water)
                    Spacer(minLength: 0)
                    if !Calendar.current.isDateInToday(selected) {
                        Button("Voltar para hoje") { selected = .now }
                            .font(.caption.weight(.semibold)).frame(minHeight: 44)
                    }
                }.padding(.horizontal, 4)
            }
        }
    }

    private var wrappedDays: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
            days
        }
    }

    private var days: some View {
        ForEach(dates, id: \.self) { day in
            let calendar = Calendar.current
            let chosen = calendar.isDate(day, inSameDayAs: selected)
            let hasChange = tank.tasks.contains { $0.kind == .change && $0.occurrence(on: day) != nil } ||
                tank.logs(on: day).contains { $0.kind == .change && !$0.skipped }
            Button { selected = day } label: {
                VStack(spacing: 4) {
                    Text(day, format: .dateTime.weekday(.narrow)).font(.caption.weight(.medium))
                    Text(day, format: .dateTime.day()).font(AquaTheme.title(.title3)).monospacedDigit()
                    Image(systemName: "drop.fill").font(.system(size: 7))
                        .foregroundStyle(hasChange ? (chosen ? AquaTheme.onAccent : AquaTheme.water) : .clear)
                }
                .padding(.vertical, 7)
                .frame(minWidth: 36, maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(chosen ? AquaTheme.onAccent : AquaTheme.ink)
                .background(chosen ? AquaTheme.accent : (hasChange ? AquaTheme.waterTint : .clear),
                            in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            .accessibilityValue(hasChange ? "Dia de TPA" : "")
            .accessibilityAddTraits(chosen ? .isSelected : [])
        }
    }

    private func move(_ days: Int) {
        selected = Calendar.current.date(byAdding: .day, value: days, to: selected) ?? selected
    }
}

struct DiaryCard: View {
    let tank: Tank
    var date = Date()
    var historyDay: String? = nil
    @State private var editing = false
    private var entry: DiaryEntry? { tank.diary.first { $0.day == (historyDay ?? dayKey(date)) } }
    var body: some View {
        Button { editing = true } label: {
            AquaCard(fill: AquaTheme.warmTint) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        AquaIcon(symbol: "book.closed", color: AquaTheme.warning, fill: AquaTheme.warning.opacity(0.12))
                        Text(historyDay == nil ? "Diário do dia" : date.formatted(.dateTime.day().month(.wide).year()))
                            .font(AquaTheme.title(.title3))
                        Spacer(minLength: 0)
                        Image(systemName: entry == nil ? "plus" : "pencil").foregroundStyle(AquaTheme.accent)
                    }
                    if let photo = entry?.photo, let image = UIImage(data: photo) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 200)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    if let notes = entry?.notes, !notes.trimmed.isEmpty {
                        Text(notes).font(.subheadline).foregroundStyle(.secondary)
                    } else if entry == nil {
                        Text("Adicionar observação ou foto").font(.subheadline).foregroundStyle(.secondary)
                    }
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
    @Environment(\.dismiss) private var dismiss
    @State private var loading = false
    @State private var confirmRemoval = false
    @State private var error: String?
    private var exists: Bool {
        store.tanks.first { $0.id == tankID }?.diary.contains { $0.id == entry.id } == true
    }
    var body: some View {
        EditorShell(title: "Diário do aquário", valid: !loading && (!entry.notes.trimmed.isEmpty || entry.photo != nil), save: {
            entry.notes = entry.notes.trimmed
            try store.update(tankID) { tank in
                var entries = tank.diary.filter { $0.day != entry.day }
                entries.append(entry)
                tank.diary = entries
            }
        }) {
            Text(entry.date, format: .dateTime.day().month(.wide).year())
            NotesField(value: $entry.notes)
            PhotoField(title: "Adicionar foto do dia", data: $entry.photo, loading: $loading)
            if exists {
                Button("Remover anotação", systemImage: "trash", role: .destructive) { confirmRemoval = true }
                    .alert("Remover esta anotação?", isPresented: $confirmRemoval) {
                        Button("Remover", role: .destructive) {
                            do {
                                try store.update(tankID) { $0.diary.removeAll { $0.id == entry.id } }
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                        }
                        Button("Cancelar", role: .cancel) {}
                    }
                    .errorAlert($error)
            }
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
        let calendar = Calendar.current
        return tank.tasks.filter { !$0.finished && !$0.draft && calendar.compare($0.due, to: .now, toGranularity: .day) != .orderedDescending }
            .sorted {
                let first = calendar.isDateInToday($0.due)
                let second = calendar.isDateInToday($1.due)
                return first == second ? $0.due < $1.due : first
            }
    }
    var body: some View {
        let progress = tank.progress(on: Date())
        VStack(alignment: .leading, spacing: 12) {
            DailyProgressCard(completed: progress.completed, total: progress.total)
            ForEach(due.prefix(3)) { task in
                AquaCard(padding: 16) {
                    HStack(spacing: 12) {
                        AquaIcon(symbol: task.kind.symbol)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title).font(.subheadline.weight(.semibold))
                            Text(Calendar.current.isDateInToday(task.due) ? shortDate(task.due) : "Atrasada · \(shortDate(task.due))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Button { complete(task) } label: {
                            Image(systemName: "circle").font(.title2).frame(minWidth: 44, minHeight: 44)
                        }.accessibilityLabel("Concluir \(task.title)")
                    }
                }
            }
        }
        .sheet(item: $selection) { selected in
            TaskCompletionEditor(task: selected.task, tankName: tank.name) { log in try store.complete(selected, log: log) }
        }
        .sheet(item: $test) { WaterTestEditor(tank: tank, task: $0.task) }
        .errorAlert($error)
    }
    private func complete(_ task: RoutineTask) {
        let selected = TaskSelection(tankID: tank.id, task: task)
        if task.kind == .test { test = selected }
        else if [.feed, .trim].contains(task.kind) && task.notes.isEmpty {
            do { try store.complete(selected, log: TaskLog(title: task.title, kind: task.kind)) }
            catch { self.error = error.localizedDescription }
        } else { selection = selected }
    }
}
