import SwiftUI
import Charts

struct TodayScreen: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    let openWater: () -> Void
    let openAgenda: () -> Void
    @State private var test = false
    @State private var confirmCycle = false
    @State private var error: String?
    var body: some View {
        AquaPage {
            AquariumCover(tank: tank, height: 242, detail: Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
            if tank.phase == .setup {
                PrimaryAction(title: "Iniciar ciclagem", icon: "play.fill") {
                    change { $0.phase = .cycling; $0.cycle = .start }
                }
                NavigationLink {
                    FaunaScreen(tankID: tank.id)
                } label: {
                    Label("Planejar fauna", systemImage: "fish")
                }.buttonStyle(AquaActionStyle(prominent: false))
            } else {
                PrimaryAction(title: "Registrar teste", icon: "testtube.2") { test = true }
            }
            if tank.phase == .cycling {
                AquaCard(fill: AquaTheme.tint) {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeading(title: "Ciclagem")
                        DetailRow(title: "Etapa", value: tank.cycle.rawValue)
                        switch tank.cycle {
                        case .start:
                            Button("Começar acompanhamento") { change { $0.cycle = .monitor } }
                        case .monitor:
                            Button("Iniciar teste de verificação") { change { $0.cycle = .verify } }
                        case .verify:
                            Text("Registre a dose na Agenda e as leituras de verificação em Água.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Button("Confirmar conclusão") { confirmCycle = true }
                            Button("Voltar ao acompanhamento") { change { $0.cycle = .monitor } }
                        case .done:
                            EmptyView()
                        }
                    }
                }
            }
            PageHeading(title: "Cuidados do dia", compact: true) {
                Button("Agenda", systemImage: "arrow.right", action: openAgenda)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            DailyChecklist(tank: tank)
            PageHeading(title: "Água", compact: true) {
                Button("Ver detalhes", systemImage: "arrow.right", action: openWater)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            WaterStatusCard(tank: tank)
            if !tank.tests.isEmpty {
                ParameterGrid(tank: tank, limit: 4, readingsOnly: true)
            }
            DiaryCard(tank: tank)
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

struct WaterScreen: View {
    let tank: Tank
    @State private var editing: WaterTest?
    @State private var goals = false
    @State private var parameter = Parameter.temperature
    var body: some View {
        AquaPage {
            PageHeading(title: "Qualidade da água") {
                Button("Metas e intervalos", systemImage: "slider.horizontal.3") { goals = true }
                    .buttonStyle(AquaIconButtonStyle())
            }
            WaterStatusCard(tank: tank)
            PrimaryAction(title: "Registrar teste", icon: "plus") { editing = WaterTest() }
            SectionHeading(title: "Parâmetros")
            ParameterGrid(tank: tank)
            SectionHeading(title: "Evolução")
            AquaCard {
                VStack(alignment: .leading, spacing: 14) {
                    ChoiceField(title: "Parâmetro", selection: $parameter, options: tank.parameters)
                        .pickerStyle(.menu)
                    ParameterChart(tests: tank.tests, parameter: parameter)
                }
            }
            SectionHeading(title: "Histórico de testes")
            if tank.tests.isEmpty {
                EmptyCard(title: "Sem testes registrados", icon: "testtube.2", detail: "As medições salvas aparecem aqui.")
            }
            ForEach(tank.tests.sorted { $0.date > $1.date }) { test in
                Button { editing = test } label: {
                    AquaCard(padding: 16) { TestRow(test: test, parameters: tank.parameters) }
                }.buttonStyle(.plain)
            }
            if !tank.reference.isEmpty {
                SectionHeading(title: "Leituras de referência", detail: "Valores sem data")
                AquaCard {
                    VStack(spacing: 12) {
                        ForEach(tank.parameters, id: \.self) { parameter in
                            if let reading = tank.reference[parameter] {
                                DetailRow(title: parameter.rawValue, value: reading.label(parameter))
                            }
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
            HStack {
                Text(shortDate(test.date)).font(.headline)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.accent)
            }.padding(.bottom, 4)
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
                        .foregroundStyle(AquaTheme.water)
                        .symbolSize(48)
                        .accessibilityLabel(shortDate(test.date))
                        .accessibilityValue(reading.label(parameter))
                }
            }
            .chartPlotStyle { plot in
                plot.background(AquaTheme.waterTint.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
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
    private var required: [Parameter] { (task?.testParameters ?? []).filter { tank.parameters.contains($0) } }
    private var parameters: [Parameter] { required.isEmpty ? tank.parameters : required }

    var body: some View {
        let valid = drafts.values.contains { $0.choice != .empty } &&
            drafts.allSatisfy { $0.value.valid(for: $0.key) } &&
            required.allSatisfy { drafts[$0]?.reading != nil }
        EditorShell(title: "Teste da água", valid: valid, save: save) {
            Section("Registro") {
                DatePicker("Data e hora", selection: $test.date, in: ...Date())
            }
            Section {
                ForEach(parameters) { parameter in
                    ReadingField(parameter: parameter, draft: Binding(
                        get: { drafts[parameter] ?? ReadingDraft() }, set: { drafts[parameter] = $0 }
                    ))
                }
            } header: {
                Text("Resultados")
            } footer: {
                if !required.isEmpty { Text("Preencha todos os resultados para concluir o teste programado.") }
            }
            Section { NotesField(value: $test.notes) }
        }
        .onAppear { drafts = test.readings.mapValues { ReadingDraft($0) } }
    }

    private func save() throws {
        test.readings = drafts.compactMapValues(\.reading)
        if let task {
            try store.complete(TaskSelection(tankID: tank.id, task: task),
                               log: TaskLog(title: task.title, kind: .test, date: test.date, notes: test.notes),
                               test: test)
        } else {
            try store.update(tank.id) { current in
                if let index = current.tests.firstIndex(where: { $0.id == test.id }) {
                    current.tests[index] = test
                    for logIndex in current.logs.indices where current.logs[logIndex].testID == test.id {
                        current.logs[logIndex].date = test.date
                        current.logs[logIndex].notes = test.notes
                    }
                } else {
                    current.tests.append(test)
                }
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
