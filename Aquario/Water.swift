import SwiftUI
import Charts

struct TodayScreen: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    let openProfile: () -> Void
    let openWater: () -> Void
    let openAgenda: () -> Void
    @State private var test = false
    @State private var confirmCycle = false
    @State private var error: String?
    var body: some View {
        AquaPage {
            AquariumCover(photo: tank.coverPhoto, title: tank.name, subtitle: tank.phase.rawValue, height: 150)
            WaterStatusCard(tank: tank)
            VStack(alignment: .leading, spacing: 12) {
                if tank.phase == .setup {
                    Button("Planejar fauna", systemImage: "fish", action: openProfile)
                    PrimaryAction(title: "Iniciar ciclagem", icon: "play") {
                        change { $0.phase = .cycling; $0.cycle = .start }
                    }
                } else {
                    PrimaryAction(title: "Registrar teste", icon: "drop") { test = true }
                    DetailRow(title: "Próxima medição", value: tank.nextMeasurement, icon: "clock")
                }
            }
            if tank.phase == .cycling {
                AquaCard {
                    VStack(alignment: .leading, spacing: 14) {
                    SectionHeading(title: "Ciclagem")
                    DetailRow(title: "Etapa", value: tank.cycle.rawValue)
                    switch tank.cycle {
                    case .start:
                        Text("Registre os testes e as dosagens no histórico conforme acompanha a água.")
                        Button("Começar acompanhamento") { change { $0.cycle = .monitor } }
                    case .monitor:
                        Button("Iniciar teste de verificação") { change { $0.cycle = .verify } }
                    case .verify:
                        Text("Registre a dose na Agenda e as leituras de verificação em Água.")
                        Button("Confirmar conclusão") { confirmCycle = true }
                        Button("Voltar ao acompanhamento") { change { $0.cycle = .monitor } }
                    case .done:
                        EmptyView()
                    }
                    }
                }
            }
            if tank.phase != .setup {
                SectionHeading(title: "Últimas leituras", detail: "Os resultados que merecem seu olhar.")
                ParameterGrid(tank: tank, limit: 4)
                Button("Ver todas as leituras", action: openWater)
            }
            SectionHeading(title: "Checklist do dia")
            DailyChecklist(tank: tank)
            Button("Abrir agenda", action: openAgenda)
            DiaryCard(tank: tank)
            if tank.phase == .active {
                AquaCard {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeading(title: "Equipamentos")
                        ForEach(tank.inventory.filter { [.equipment, .filter, .light].contains($0.kind) }.prefix(3)) { item in
                            DetailRow(title: item.name, value: item.kind.rawValue)
                        }
                        Button("Abrir ficha", action: openProfile)
                    }
                }
            }
        }
        .sheet(isPresented: $test) { WaterTestEditor(tank: tank) }
        .confirmationDialog("Concluir a ciclagem?", isPresented: $confirmCycle, titleVisibility: .visible) {
            Button("Concluir ciclagem") { change { $0.cycle = .done; $0.cycleCompleted = Date(); $0.phase = .active } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Confirme depois de revisar suas leituras de verificação. Ajuste as metas e os intervalos da nova fase em Água.")
        }
        .errorAlert($error)
    }

    private func change(_ action: (inout Tank) -> Void) {
        do { try store.update(tank.id, action) } catch { self.error = error.localizedDescription }
    }
}

struct LatestReadings: View {
    let tank: Tank
    var limit: Int? = nil

    var body: some View {
        let checks = tank.checks
        let rows = tank.parameters.map { parameter in
            checks.first { $0.id == parameter } ?? Tank.Check(
                id: parameter, test: tank.tests.filter { $0.readings[parameter] != nil }.max { $0.date < $1.date }
            )
        }
        let prioritized = rows.filter { $0.test != nil || $0.due != nil } + rows.filter { $0.test == nil && $0.due == nil }
        ForEach(prioritized.prefix(limit ?? prioritized.count)) { check in
            CheckRow(check: check, monitored: tank.goals[tank.phase]?[check.id] != nil)
        }
    }
}

struct CheckRow: View {
    let check: Tank.Check
    var monitored = true
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            DetailRow(title: check.id.rawValue, value: check.test?.readings[check.id]?.label(check.id) ?? "Sem leitura")
            if let date = check.due {
                Text(date <= Date() ? "Medição vencida · \(shortDate(date))" : "Medir até \(shortDate(date))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if check.result == false {
                Label("Fora da meta", systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
            } else if monitored, check.result == nil, check.test != nil {
                Text("Comparação inconclusiva").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct WaterScreen: View {
    let tank: Tank
    @State private var editing: WaterTest?
    @State private var goals = false
    @State private var parameter = Parameter.temperature
    var body: some View {
        AquaPage {
            Section {
                PrimaryAction(title: "Registrar teste", icon: "drop") { editing = WaterTest() }
                Button("Metas e intervalos", systemImage: "slider.horizontal.3") { goals = true }
            }
            SectionHeading(title: "Sua água, de perto")
            ParameterGrid(tank: tank)
            Section("Evolução") {
                ChoiceField(title: "Parâmetro", selection: $parameter, options: tank.parameters)
                ParameterChart(tests: tank.tests, parameter: parameter)
            }
            Section("Histórico de testes") {
                if tank.tests.isEmpty { Text("Nenhum teste registrado.").foregroundStyle(.secondary) }
                ForEach(tank.tests.sorted { $0.date > $1.date }) { test in
                    Button { editing = test } label: { TestRow(test: test, parameters: tank.parameters) }
                        .buttonStyle(.plain)
                }
            }
            if !tank.reference.isEmpty {
                Section("Referência · leituras sem data") {
                    ForEach(tank.parameters, id: \.self) { parameter in
                        if let reading = tank.reference[parameter] {
                            DetailRow(title: parameter.rawValue, value: reading.label(parameter))
                        }
                    }
                }
            }
        }
        .sheet(item: $editing) { WaterTestEditor(tank: tank, test: $0) }
        .sheet(isPresented: $goals) { GoalScreen(tank: tank) }
    }
}

struct TestRow: View {
    let test: WaterTest
    let parameters: [Parameter]
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(shortDate(test.date)).font(.headline)
            ForEach(parameters, id: \.self) { parameter in
                if let reading = test.readings[parameter] {
                    DetailRow(title: parameter.rawValue, value: reading.label(parameter))
                }
            }
            if !test.notes.isEmpty { Text(test.notes).font(.footnote).foregroundStyle(.secondary) }
        }.padding(.vertical, 4)
    }
}

struct ParameterChart: View {
    let tests: [WaterTest]
    let parameter: Parameter
    var body: some View {
        let values = tests.filter { $0.readings[parameter]?.value != nil }.sorted { $0.date < $1.date }
        if values.isEmpty {
            Text("Nenhuma leitura numérica ou com limite para este parâmetro.").font(.footnote).foregroundStyle(.secondary)
        } else {
            Chart(values) { test in
                if let reading = test.readings[parameter], let value = reading.value {
                    PointMark(x: .value("Data", test.date), y: .value(parameter.rawValue, value))
                        .symbol(by: .value("Resultado", reading.kind.rawValue))
                        .accessibilityLabel(shortDate(test.date))
                        .accessibilityValue(reading.label(parameter))
                }
            }
            .chartYAxisLabel(parameter.unit)
            .frame(height: 180)
            Text("Pontos de limite indicam o limite informado. Resultados indetectáveis aparecem no histórico.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

enum ReadingChoice: String, CaseIterable {
    case empty = "Não medido", number = "Valor", undetected = "Indetectável", above = "Acima de", below = "Abaixo de"
    var kind: ReadingKind? { ReadingKind(rawValue: rawValue) }
}
struct ReadingDraft {
    var choice = ReadingChoice.empty
    var text = ""
    init(_ reading: Reading? = nil) {
        choice = reading.flatMap { ReadingChoice(rawValue: $0.kind.rawValue) } ?? .empty
        text = reading?.value.map(decimal) ?? ""
    }
    func valid(for parameter: Parameter) -> Bool {
        choice == .empty || choice == .undetected || text.numeric.map { validValue($0, for: parameter) } == true
    }
    var reading: Reading? {
        guard let kind = choice.kind else { return nil }
        return Reading(kind: kind, value: kind == .undetected ? nil : text.numeric)
    }
}

struct ReadingField: View {
    let parameter: Parameter
    @Binding var draft: ReadingDraft
    var body: some View {
        ChoiceField(title: parameter.rawValue, selection: $draft.choice, options: ReadingChoice.allCases)
            .accessibilityIdentifier("reading-kind-\(parameter.rawValue)")
        if [.number, .above, .below].contains(draft.choice) {
            DecimalField(title: [parameter.rawValue, parameter.unit].filter { !$0.isEmpty }.joined(separator: " "), value: $draft.text,
                         signed: parameter == .temperature)
                .accessibilityIdentifier("reading-value-\(parameter.rawValue)")
        }
    }
}

struct WaterTestEditor: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    var task: RoutineTask? = nil
    @State var test = WaterTest()
    @State private var drafts: [Parameter: ReadingDraft] = [:]
    var body: some View {
        let valid = drafts.contains { $0.value.choice != .empty } && drafts.allSatisfy { $0.value.valid(for: $0.key) }
        EditorShell(title: "Teste da água", valid: valid, save: save) {
            DatePicker("Data e hora", selection: $test.date, in: ...Date())
            Section("Resultados") {
                ForEach(tank.parameters, id: \.self) { parameter in
                    ReadingField(parameter: parameter, draft: Binding(
                        get: { drafts[parameter] ?? ReadingDraft() }, set: { drafts[parameter] = $0 }
                    ))
                }
            }
            NotesField(value: $test.notes)
        }
        .onAppear { drafts = test.readings.mapValues { ReadingDraft($0) } }
    }

    private func save() throws {
        test.readings = drafts.compactMapValues(\.reading)
        try store.update(tank.id) { current in
            current.tests.removeAll { $0.id == test.id }
            current.tests.append(test)
            if let task, let index = current.tasks.firstIndex(where: {
                $0.id == task.id && !$0.finished && $0.due == task.due && $0.anchor == task.anchor
            }) {
                current.logs.append(TaskLog(title: task.title, kind: .test, notes: test.notes, testID: test.id,
                                           taskID: task.id, scheduledFor: task.due, originalDue: task.anchor ?? task.due))
                current.tasks[index].advance()
            }
        }
    }
}

struct GoalScreen: View {
    @Environment(TankStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    @State private var phase = Phase.setup
    @State private var editing: Parameter?
    var body: some View {
        NavigationStack {
            List {
                ChoiceField(title: "Fase", selection: $phase, options: Phase.allCases)
                ForEach(tank.parameters, id: \.self) { parameter in
                    Button { editing = parameter } label: {
                        let goal = store.tanks.first { $0.id == tank.id }?.goals[phase]?[parameter]
                        DetailRow(title: parameter.rawValue, value: goal.map { "A cada \($0.days) dia(s)" } ?? "Sem meta")
                    }
                }
            }.navigationTitle("Metas e intervalos")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .sheet(item: $editing) { parameter in
                let current = store.tanks.first { $0.id == tank.id }
                GoalEditor(parameter: parameter, goal: current?.goals[phase]?[parameter]) { goal in
                    try store.update(tank.id) { $0.goals[phase, default: [:]][parameter] = goal }
                }
            }
        }
        .onAppear { phase = tank.phase }
    }
}
extension Parameter: Identifiable { var id: Self { self } }

struct GoalEditor: View {
    let parameter: Parameter
    var goal: Goal?
    var onSave: (Goal?) throws -> Void
    @State private var enabled = false
    @State private var undetected = false
    @State private var minimum = ""
    @State private var maximum = ""
    @State private var days = ""
    private var valid: Bool {
        if !enabled { return true }
        guard let days = Int(days), (1...365).contains(days) else { return false }
        if undetected { return true }
        return (!minimum.isEmpty || !maximum.isEmpty) &&
            (minimum.isEmpty || minimum.numeric.map { validValue($0, for: parameter) } == true) &&
            (maximum.isEmpty || maximum.numeric.map { validValue($0, for: parameter) } == true) &&
            (minimum.numeric ?? -.infinity) <= (maximum.numeric ?? .infinity)
    }
    var body: some View {
        EditorShell(title: parameter.rawValue, valid: valid, save: {
            try onSave(enabled ? Goal(minimum: undetected ? nil : minimum.numeric, maximum: undetected ? nil : maximum.numeric,
                                      undetected: undetected, days: Int(days) ?? 1) : nil)
        }) {
            Toggle("Monitorar nesta fase", isOn: $enabled)
            if enabled {
                Toggle("Meta indetectável", isOn: $undetected)
                if !undetected {
                    DecimalField(title: "Mínimo \(parameter.unit)", value: $minimum, signed: parameter == .temperature)
                    DecimalField(title: "Máximo \(parameter.unit)", value: $maximum, signed: parameter == .temperature)
                }
                TextField("Intervalo em dias (1 a 365)", text: $days).keyboardType(.numberPad)
            }
        }.onAppear {
            enabled = goal != nil
            undetected = goal?.undetected ?? false
            minimum = goal?.minimum.map(decimal) ?? ""
            maximum = goal?.maximum.map(decimal) ?? ""
            days = String(goal?.days ?? 1)
        }
    }
}
