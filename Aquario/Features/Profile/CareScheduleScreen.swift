import SwiftUI

struct CareScheduleScreen: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    let kind: TaskKind

    private var isTPA: Bool { kind == .change }
    private var title: String { isTPA ? "Programação de TPA" : "Alimentação" }
    @State private var editing: RoutineTask?
    @State private var removal: RoutineTask?
    @State private var confirmRemoval = false
    @State private var error: String?
    var body: some View {
        let tank = store.tanks.first { $0.id == tankID }
        let tasks = tank?.tasks.filter { $0.kind == kind }.sorted { $0.due < $1.due } ?? []
        let scheduled = tasks.filter { !$0.draft && !$0.finished }
        let drafts = tasks.filter(\.draft)
        let finished = tasks.filter { !$0.draft && $0.finished }

        AquaPage {
            if tasks.isEmpty {
                emptySchedule
            } else {
                PageHeading(title: isTPA ? "Trocas de água" : "Horários de alimentação")
                scheduleSection("Programados", tasks: scheduled)
                scheduleSection("Rascunhos", tasks: drafts)
                scheduleSection("Concluídos", tasks: finished)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isTPA ? "Programar TPA" : "Adicionar horário", systemImage: "plus", action: addSchedule)
                    .labelStyle(.iconOnly)
            }
        }
        .sheet(item: $editing) { task in
            TaskEditor(task: task, parameters: tank?.parameters ?? Parameter.allCases, kinds: [kind]) { updated in
                try store.saveTask(updated, in: tankID)
            }
        }
        .alert(isTPA ? "Remover programação de TPA?" : "Remover horário de alimentação?", isPresented: $confirmRemoval, presenting: removal) { task in
            Button("Remover", role: .destructive) {
                do { try store.update(tankID) { $0.tasks.removeAll { $0.id == task.id } } }
                catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { task in
            Text(task.title)
        }
        .errorAlert($error)
    }

    private var emptySchedule: some View {
        EmptyCard(title: isTPA ? "Nenhuma TPA programada" : "Monte a rotina de alimentação",
                  icon: kind.symbol,
                  detail: isTPA ? "Use + para definir o dia, o horário e a frequência da troca."
                    : "Toque em + para cadastrar a ração, o horário e a frequência.")
    }

    private func addSchedule() {
        editing = RoutineTask(title: isTPA ? "TPA" : "", kind: kind, rule: .weekly)
    }

    @ViewBuilder
    private func scheduleSection(_ title: String, tasks: [RoutineTask]) -> some View {
        if !tasks.isEmpty {
            AquaGroup(title: title, spacing: 0) {
                ForEach(tasks) { task in
                    if task.id != tasks.first?.id { Divider() }
                    HStack(spacing: 8) {
                        Button { editing = task } label: {
                            CareScheduleLabel(task: task)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Abre a edição do horário")

                        Menu {
                            Button("Editar horário", systemImage: "pencil") { editing = task }
                            Button("Remover horário", systemImage: "trash", role: .destructive) {
                                removal = task
                                confirmRemoval = true
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.title3)
                                .foregroundStyle(AquaTheme.accent)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Ações de \(task.title)")
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }
}

private struct CareScheduleLabel: View {
    let task: RoutineTask

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                time
                description.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 8) {
                time
                description
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var time: some View {
        Text(task.due.formatted(.dateTime.hour().minute().locale(Locale(identifier: "pt_BR"))))
            .font(.headline.monospacedDigit())
            .foregroundStyle(AquaTheme.accent)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(AquaTheme.tint, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
    }

    private var description: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(task.title).font(.headline).foregroundStyle(AquaTheme.ink)
            Text(task.due.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "pt_BR"))))
                .font(.subheadline)
                .foregroundStyle(AquaTheme.muted)
            Text(([task.rule.rawValue] + [task.plannedQuantity].compactMap { $0 }).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(AquaTheme.muted)
        }
    }
}
