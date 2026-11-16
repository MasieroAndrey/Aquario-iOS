import SwiftUI
import UserNotifications

struct TaskEditor: View {
    @Environment(TankStore.self) private var store
    @State var task: RoutineTask
    var parameters: [Parameter] = Parameter.allCases
    var kinds = TaskKind.allCases
    var onSave: (RoutineTask) throws -> Void
    @State private var notificationMessage: String?
    @State private var changePercent = ""

    private var title: String {
        switch task.kind {
        case .feed: "Alimentação"
        case .medication: "Medicação"
        case .change: "Programar TPA"
        default: "Tarefa"
        }
    }

    private var nameLabel: String {
        switch task.kind {
        case .feed: "Nome da ração"
        case .medication: "Nome da medicação"
        default: "Nome"
        }
    }

    private var validPercent: Bool {
        if changePercent.trimmed.isEmpty { return true }
        guard let percent = changePercent.numeric else { return false }
        return percent > 0 && percent <= 100
    }

    private var valid: Bool {
        !task.title.trimmed.isEmpty &&
            (task.kind != .test || task.draft || task.testParameters?.isEmpty != true) &&
            (task.kind != .change || validPercent)
    }
    var body: some View {
        EditorShell(title: title, valid: valid, save: {
            task.title = task.title.trimmed
            if task.kind != .test { task.testParameters = nil }
            task.waterChangePercent = task.kind == .change ? changePercent.numeric : nil
            let dose = task.medicationDose?.trimmed ?? ""
            task.medicationDose = task.kind == .medication && !dose.isEmpty ? dose : nil
            try onSave(task)
        }) {
            EditorGroup(title: task.kind == .feed ? "Ração" : "Identificação") {
                EditorField(title: nameLabel) {
                    TextField(nameLabel, text: $task.title, prompt: Text("Digite o nome"))
                }
                if task.kind == .medication {
                    EditorField(title: "Dose planejada") {
                        TextField("Quantidade e unidade", text: Binding(
                            get: { task.medicationDose ?? "" }, set: { task.medicationDose = $0 }
                        ))
                    }
                }
                if task.kind == .change {
                    EditorField(title: "Percentual de água a trocar") {
                        DecimalField(title: "Percentual de água a trocar", value: $changePercent, prompt: "Opcional (%)")
                    }
                    if !validPercent {
                        Text("Informe um percentual maior que 0 e até 100%.")
                            .font(.footnote).foregroundStyle(AquaTheme.warning)
                    }
                }
                if kinds.count > 1 {
                    ChoiceField(title: "Tipo", selection: $task.kind, options: kinds)
                }
                if task.finished {
                    Button("Reativar tarefa", systemImage: "arrow.clockwise") {
                        task.finished = false
                        task.due = .now
                        task.anchor = nil
                    }
                }
            }
            EditorGroup(title: "Programação") {
                let due = Binding(get: { task.due }, set: { task.due = $0; task.anchor = nil })
                VStack(spacing: 8) {
                    DatePicker("Data", selection: due, displayedComponents: .date)
                    Divider()
                    DatePicker("Horário", selection: due, displayedComponents: .hourAndMinute)
                    Divider()
                    ChoiceField(title: "Repetir", selection: $task.rule, options: RepeatRule.allCases)
                        .accessibilityIdentifier("task-repeat")
                }
            }
            .disabled(task.finished)
            if task.kind == .test {
                EditorGroup(title: "Parâmetros do teste") {
                    ForEach(parameters, id: \.self) { parameter in
                        Toggle(parameter.rawValue, isOn: Binding(
                            get: { selectedParameters.contains(parameter) },
                            set: { selected in
                                var values = Set(selectedParameters)
                                if selected { values.insert(parameter) } else { values.remove(parameter) }
                                task.testParameters = parameters.filter { values.contains($0) }
                            }
                        ))
                    }
                    if selectedParameters.isEmpty && !task.draft {
                        Text("Selecione ao menos um parâmetro para agendar o teste.")
                            .font(.footnote).foregroundStyle(AquaTheme.warning)
                    }
                }
            }
            EditorGroup(title: "Detalhes opcionais") {
                Toggle("Lembrete no iPhone", isOn: $task.reminder)
                Divider()
                Toggle("Manter como rascunho", isOn: $task.draft)
                if let notificationMessage {
                    Text(notificationMessage).font(.footnote).foregroundStyle(AquaTheme.muted)
                }
                Divider()
                EditorField(title: "Observações") { NotesField(value: $task.notes) }
            }
        }
        .onChange(of: task.reminder) { _, enabled in
            guard enabled, store.remindersEnabled else { return }
            Task {
                do {
                    let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                    notificationMessage = allowed ? nil : "As notificações estão desativadas. Você pode ativá-las nos Ajustes do iPhone."
                    store.refreshReminders()
                } catch { notificationMessage = error.localizedDescription }
            }
        }
        .onChange(of: task.rule) { _, _ in task.anchor = nil }
        .onAppear {
            changePercent = task.waterChangePercent.map(decimal) ?? ""
            if task.kind == .test && !task.draft && task.testParameters?.isEmpty == true,
               store.tanks.contains(where: { tank in tank.tasks.contains { $0.id == task.id } }) {
                task.testParameters = nil
            }
        }
    }

    private var selectedParameters: [Parameter] { task.testParameters ?? parameters }
}

struct TaskCompletionEditor: View {
    var task: RoutineTask
    var tankName: String
    var onSave: (TaskLog) throws -> Void
    @State private var quantity = ""
    @State private var notes = ""
    @State private var date = Date()
    var body: some View {
        EditorShell(title: "Concluir tarefa", valid: true, save: {
            try onSave(TaskLog(title: task.title, kind: task.kind, date: date,
                               quantity: quantity.trimmed, notes: notes.trimmed))
        }) {
            PageHeading(title: task.title, detail: tankName)
            EditorGroup(title: "Registro") {
                DatePicker("Realizada em", selection: $date, in: ...Date())
                EditorField(title: "Quantidade e unidade") {
                    TextField(task.plannedQuantity ?? "Opcional", text: $quantity)
                        .accessibilityLabel("Quantidade e unidade")
                }
                EditorField(title: "Observações") { NotesField(value: $notes) }
            }
        }
    }
}
