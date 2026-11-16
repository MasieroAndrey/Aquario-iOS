import SwiftUI

struct DailyProgressCard: View {
    var completed: Int
    var total: Int
    var body: some View {
        AquaCard(padding: 14, fill: AquaTheme.tint) {
            VStack(alignment: .leading, spacing: 8) {
                Text(total == 0 ? "Nenhuma tarefa prevista" : "\(completed) de \(total) cuidados concluídos")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AquaTheme.accent)
                if total > 0 {
                    ProgressView(value: Double(completed), total: Double(total))
                        .tint(AquaTheme.accent)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

struct DailyChecklist: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    let sections: [DayCareSection]
    @State private var selection: TaskSelection?
    @State private var test: TaskSelection?
    @State private var editing: RoutineTask?
    @State private var openingTest: WaterTest?
    @State private var skipping: RoutineTask?
    @State private var removal: ItemRemoval?
    @State private var error: String?

    private enum ItemRemoval {
        case schedule(RoutineTask), record(TaskLog)

        var title: String {
            switch self {
            case .schedule(let task): task.title
            case .record(let log): log.title
            }
        }

        var message: String {
            switch self {
            case .schedule: "A programação de \(title) será removida. Os registros anteriores ficam salvos."
            case .record: "O registro de \(title) será removido."
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(sections) { section in
                if section.category == .waterChange {
                    if section.count == 0 {
                        tpaLegend("Sem TPA no dia")
                            .accessibilityValue("Sem TPA no dia")
                            .accessibilityIdentifier("care-empty-TPA")
                    } else {
                        sectionRows(section)
                    }
                } else {
                    CareSectionCard(section: section) {
                        sectionRows(section)
                    }
                }
            }
        }
        .sheet(item: $selection) { selected in
            TaskCompletionEditor(task: selected.task, tankName: tank.name) { log in try store.complete(selected, log: log) }
        }
        .sheet(item: $test) { WaterTestEditor(tank: tank, task: $0.task) }
        .sheet(item: $editing) { task in
            TaskEditor(task: task, parameters: tank.parameters, kinds: task.kind.editorKinds) {
                try store.saveTask($0, in: tank.id)
            }
        }
        .sheet(item: $openingTest) { WaterTestEditor(tank: tank, test: $0) }
        .alert("Remover item?", isPresented: Binding(
            get: { removal != nil }, set: { if !$0 { removal = nil } }
        ), presenting: removal) { item in
            Button("Remover", role: .destructive) { remove(item) }
            Button("Cancelar", role: .cancel) {}
        } message: { item in
            Text(item.message)
        }
        .confirmationDialog("Pular esta ocorrência?", isPresented: Binding(
            get: { skipping != nil }, set: { if !$0 { skipping = nil } }
        ), titleVisibility: .visible, presenting: skipping) { task in
            Button("Pular ocorrência", role: .destructive) {
                do {
                    try store.complete(TaskSelection(tankID: tank.id, task: task),
                                       log: TaskLog(title: task.title, kind: task.kind, skipped: true))
                } catch { self.error = error.localizedDescription }
            }
        }
        .errorAlert($error)
    }

    @ViewBuilder private func sectionRows(_ section: DayCareSection) -> some View {
        ForEach(section.pending) { occurrence in
            if occurrence.id != section.pending.first?.id { Divider() }
            taskRow(occurrence, showTPATime: section.count > 1)
        }
        ForEach(section.logs) { log in
            if !section.pending.isEmpty || log.id != section.logs.first?.id { Divider() }
            logRow(log, showTPATime: section.count > 1)
        }
    }

    private func tpaLegend(_ title: String, time: String? = nil, statusSymbol: String? = nil) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "drop.fill")
                .font(.caption2)
                .accessibilityHidden(true)
            Text(title)
            if let time {
                Text(time).monospacedDigit()
            }
            if let statusSymbol {
                Image(systemName: statusSymbol)
                    .font(.caption2)
                    .accessibilityHidden(true)
            }
        }
        .font(.caption)
        .foregroundStyle(AquaTheme.muted)
        .accessibilityElement(children: .combine)
    }

    private func remove(_ item: ItemRemoval) {
        do {
            try store.update(tank.id) { tank in
                switch item {
                case .schedule(let task): tank.tasks.removeAll { $0.id == task.id }
                case .record(let log): tank.logs.removeAll { $0.id == log.id }
                }
            }
        } catch { self.error = error.localizedDescription }
    }

    private func logRow(_ log: TaskLog, showTPATime: Bool) -> some View {
        Menu {
            if let associatedTest = tank.tests.first(where: { $0.id == log.testID }) {
                Button("Editar teste", systemImage: "testtube.2") { openingTest = associatedTest }
            }
            if tank.taskBeforeCompletion(log) != nil {
                Button("Desfazer registro", systemImage: "arrow.uturn.backward") {
                    do { try store.undoCompletion(tank.id, logID: log.id) }
                    catch { self.error = error.localizedDescription }
                }
            }
            Button("Remover registro", systemImage: "trash", role: .destructive) {
                removal = .record(log)
            }
        } label: {
            if log.kind == .change {
                tpaLegend("TPA", time: showTPATime ? log.date.formatted(.dateTime.hour().minute()) : nil,
                          statusSymbol: log.skipped ? "forward.end" : "checkmark")
                    .accessibilityLabel(log.title)
                    .accessibilityValue(log.skipped ? "Pulada" : "Concluída")
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            } else {
                TaskLogRow(log: log)
                    .padding(.horizontal, 7)
                    .contentShape(Rectangle())
            }
        }
        .accessibilityHint("Abre as ações do registro")
        .accessibilityIdentifier("care-log-\(log.title)")
    }

    private func taskRow(_ occurrence: DayCareSection.Occurrence, showTPATime: Bool) -> some View {
        let task = occurrence.task
        let schedule = occurrence.date.formatted(.dateTime.hour().minute())

        return Menu {
            Button("Editar", systemImage: "pencil") { editing = task }
            if occurrence.isActionable {
                Button("Concluir", systemImage: "checkmark") { complete(task) }
                Button("Pular ocorrência", systemImage: "forward.end") { skipping = task }
            }
            Button("Remover programação", systemImage: "trash", role: .destructive) {
                removal = .schedule(task)
            }
        } label: {
            if task.kind == .change {
                tpaLegend("TPA", time: showTPATime ? schedule : nil,
                          statusSymbol: occurrence.isOverdue ? "exclamationmark.circle" : nil)
                    .accessibilityLabel(task.title)
                    .accessibilityValue(schedule)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            } else {
                careTaskLabel(occurrence, schedule: schedule)
            }
        }
        .accessibilityHint("Abre as ações do cuidado")
        .accessibilityIdentifier("care-task-\(task.title)")
    }

    private func careTaskLabel(_ occurrence: DayCareSection.Occurrence, schedule: String) -> some View {
        let task = occurrence.task
        return HStack(spacing: 8) {
            TaskKindMark(kind: task.kind)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AquaTheme.ink)
                if task.draft {
                    Text("Rascunho").font(.caption).foregroundStyle(AquaTheme.muted)
                } else if occurrence.isOverdue {
                    Label("Atrasada · \(schedule)", systemImage: "clock.badge.exclamationmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AquaTheme.warning)
                } else {
                    Text(schedule).font(.caption).monospacedDigit().foregroundStyle(AquaTheme.muted)
                }
                if let quantity = task.plannedQuantity {
                    Text(quantity).font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.accent)
                }
                if !task.draft && !occurrence.isActionable {
                    Text("Há uma ocorrência anterior pendente")
                        .font(.caption)
                        .foregroundStyle(AquaTheme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(7)
        .background(occurrence.isOverdue ? AquaTheme.warmTint : .clear, in: RoundedRectangle(cornerRadius: AquaTheme.rowRadius))
        .contentShape(Rectangle())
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
