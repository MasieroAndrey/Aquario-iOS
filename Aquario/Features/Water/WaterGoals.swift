import SwiftUI

struct GoalScreen: View {
    @Environment(TankStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    @State private var phase: Phase

    init(tank: Tank) {
        self.tank = tank
        _phase = State(initialValue: tank.phase)
    }

    var body: some View {
        let selectedPhase = phase
        let current = store.tanks.first { $0.id == tank.id } ?? tank
        NavigationStack {
            AquaPage {
                AquaCard {
                    ChoiceField(title: "Fase do aquário", selection: $phase, options: Phase.allCases)
                }
                AquaGroup(title: "Parâmetros da água") {
                    ForEach(tank.parameters) { parameter in
                        if parameter != tank.parameters.first { Divider() }
                        let goal = current.goals[selectedPhase]?[parameter]
                        NavigationLink {
                            GoalEditor(parameter: parameter, phase: selectedPhase, goal: goal) { updated in
                                try store.update(tank.id) { $0.goals[selectedPhase, default: [:]][parameter] = updated }
                            }
                        } label: {
                            goalRow(parameter, goal: goal)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .tint(AquaTheme.accent)
            .navigationTitle("Metas e intervalos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Concluir") { dismiss() } } }
        }
    }

    private func goalRow(_ parameter: Parameter, goal: Goal?) -> some View {
        HStack(alignment: .center, spacing: 10) {
            AquaIcon(symbol: parameter.symbol)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(parameter.rawValue).font(.subheadline.weight(.semibold))
                if let goal {
                    Text(goal.days == 1 ? "Todos os dias" : "A cada \(goal.days) dias")
                        .font(.caption).foregroundStyle(AquaTheme.muted)
                }
            }
            Spacer(minLength: 4)
            Text(goal?.targetLabel(unit: parameter.unit) ?? "Sem meta")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(goal == nil ? AquaTheme.muted : AquaTheme.accent)
                .multilineTextAlignment(.trailing)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .foregroundStyle(AquaTheme.muted).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct GoalEditor: View {
    @Environment(\.dismiss) private var dismiss
    let parameter: Parameter
    let phase: Phase
    let onSave: (Goal?) throws -> Void
    @State private var enabled: Bool
    @State private var undetected: Bool
    @State private var minimum: String
    @State private var maximum: String
    @State private var days: String
    @State private var error: String?

    init(parameter: Parameter, phase: Phase, goal: Goal?, onSave: @escaping (Goal?) throws -> Void) {
        self.parameter = parameter
        self.phase = phase
        self.onSave = onSave
        _enabled = State(initialValue: goal != nil)
        _undetected = State(initialValue: goal?.undetected ?? false)
        _minimum = State(initialValue: goal?.minimum.map(decimal) ?? "")
        _maximum = State(initialValue: goal?.maximum.map(decimal) ?? "")
        _days = State(initialValue: String(goal?.days ?? 1))
    }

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
        AquaPage {
            AquaGroup(title: phase.rawValue, fill: AquaTheme.tint) {
                Toggle("Monitorar nesta fase", isOn: $enabled)
                if !enabled {
                    Text("Ative para definir a meta e a frequência de medição.")
                        .font(.subheadline).foregroundStyle(AquaTheme.muted)
                }
            }
            if enabled {
                AquaGroup(title: "Faixa desejada") {
                    Toggle("Meta indetectável", isOn: $undetected)
                    if !undetected {
                        EditorFieldPair {
                            EditorField(title: boundLabel("Mínimo")) {
                                DecimalField(title: boundLabel("Mínimo"), value: $minimum, signed: parameter == .temperature, prompt: "Sem mínimo")
                            }
                            EditorField(title: boundLabel("Máximo")) {
                                DecimalField(title: boundLabel("Máximo"), value: $maximum, signed: parameter == .temperature, prompt: "Sem máximo")
                            }
                        }
                    }
                }
                AquaGroup(title: "Frequência de medição") {
                    EditorField(title: "Intervalo em dias") {
                        TextField("1 a 365", text: $days).keyboardType(.numberPad)
                            .accessibilityLabel("Intervalo em dias")
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(parameter.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Salvar") {
                    do {
                        try onSave(enabled ? Goal(minimum: undetected ? nil : minimum.numeric,
                                                  maximum: undetected ? nil : maximum.numeric,
                                                  undetected: undetected, days: Int(days) ?? 1) : nil)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
                .disabled(!valid)
            }
        }
        .errorAlert($error)
    }

    private func boundLabel(_ title: String) -> String {
        parameter.unit.isEmpty ? title : "\(title) · \(parameter.unit)"
    }
}
