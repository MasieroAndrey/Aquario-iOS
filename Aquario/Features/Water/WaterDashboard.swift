import SwiftUI

extension Parameter {
    var symbol: String {
        switch self {
        case .temperature: "thermometer.medium"
        case .ph: "testtube.2"
        case .salinity: "water.waves"
        case .gh, .kh, .alkalinity: "gauge.with.dots.needle.33percent"
        default: "drop"
        }
    }
}

struct WaterStatusCard: View {
    let tank: Tank

    var body: some View {
        let status = tank.waterStatus
        AquaGroup(title: "Qualidade da água", fill: status.needsAttention ? AquaTheme.warmTint : AquaTheme.surface) {
            HStack(alignment: .top, spacing: 10) {
                AquaIcon(symbol: status.symbol, color: status.color,
                         fill: status.needsAttention ? AquaTheme.surface : AquaTheme.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(status.title).font(.headline).foregroundStyle(status.color)
                    Text(status.detail).font(.subheadline).foregroundStyle(AquaTheme.muted)
                    if let next = tank.nextMeasurement {
                        Label(next, systemImage: "clock")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AquaTheme.muted)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

extension Tank.WaterStatus {
    var symbol: String {
        switch self {
        case .outside: "exclamationmark.circle"
        case .overdue: "clock"
        case .missing, .unconfigured: "drop"
        case .healthy: "checkmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .outside, .overdue: AquaTheme.warning
        case .missing, .unconfigured, .healthy: AquaTheme.accent
        }
    }

}

extension Goal {
    var summary: String {
        targetLabel().map { "Meta · \($0)" } ?? "Meta não definida"
    }

    func targetLabel(unit: String = "") -> String? {
        let suffix = unit.isEmpty ? "" : " \(unit)"
        if undetected { return "indetectável" }
        if let minimum, let maximum {
            return (minimum == maximum ? decimal(minimum) : "\(decimal(minimum))–\(decimal(maximum))") + suffix
        }
        if let maximum { return "até \(decimal(maximum))" + suffix }
        if let minimum { return "a partir de \(decimal(minimum))" + suffix }
        return nil
    }
}

struct ParameterTile: View {
    let tank: Tank
    let parameter: Parameter
    var check: Tank.Check? = nil
    var body: some View {
        let latest = tank.latestTest(for: parameter)
        let reading = latest?.readings[parameter]
        let goal = tank.goals[tank.phase]?[parameter]
        AquaCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                AquaIcon(symbol: parameter.symbol)
                VStack(alignment: .leading, spacing: 3) {
                    Text(parameter.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(AquaTheme.muted)
                    if let reading {
                        if reading.kind == .number, let value = reading.value {
                            numericReading(value)
                        } else {
                            Text(reading.label(parameter)).font(AquaTheme.title(.title3))
                        }
                    } else {
                        Text("Sem leitura").font(.subheadline).foregroundStyle(AquaTheme.muted)
                    }
                }
                if let goal {
                    Text(goal.summary).font(.caption).foregroundStyle(AquaTheme.muted)
                }
                if check?.result == false {
                    StatusBadge(title: "Fora da meta", icon: "exclamationmark.circle", color: AquaTheme.warning)
                } else if let due = check?.due, due <= Date() {
                    StatusBadge(title: "Medição vencida", icon: "clock", color: AquaTheme.warning)
                } else if check?.result == true {
                    StatusBadge(title: "Dentro da meta", icon: "checkmark.circle")
                } else if reading != nil, goal != nil {
                    Text("Resultado inconclusivo").font(.caption).foregroundStyle(AquaTheme.muted)
                }
                NumericSparkline(tests: tank.tests, parameter: parameter).accessibilityHidden(true)
                if let latest {
                    Text(shortDate(latest.date)).font(.caption2).foregroundStyle(AquaTheme.muted)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
    }

    private func numericReading(_ value: Double) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) { measurement(value) }
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 3) { measurement(value) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Reading(kind: .number, value: value).label(parameter))
    }

    @ViewBuilder private func measurement(_ value: Double) -> some View {
        Text(decimal(value)).font(AquaTheme.title(.title)).monospacedDigit()
        if !parameter.unit.isEmpty {
            Text(parameter.unit).font(.caption.weight(.medium)).foregroundStyle(AquaTheme.muted)
        }
    }
}

struct ParameterDetail: View {
    @Environment(TankStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    let parameter: Parameter
    let day: Date
    @State private var editing: WaterTest?

    var body: some View {
        let current = store.tanks.first { $0.id == tank.id } ?? tank
        let tests = current.tests.filter { $0.readings[parameter] != nil }.sorted { $0.date > $1.date }
        let selected = tests.first { Calendar.current.isDate($0.date, inSameDayAs: day) }
        let goal = current.goals[current.phase]?[parameter]
        let canRecord = Calendar.current.startOfDay(for: day) <= .now

        NavigationStack {
            AquaPage {
                AquaGroup(title: "Leitura do dia") {
                    HStack(alignment: .top, spacing: 10) {
                        AquaIcon(symbol: parameter.symbol)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(selected?.readings[parameter]?.label(parameter) ?? "Sem leitura neste dia")
                                .font(AquaTheme.title(.title2))
                                .monospacedDigit()
                            Text(day, format: .dateTime.day().month(.wide).year())
                                .font(.subheadline)
                                .foregroundStyle(AquaTheme.muted)
                            if let target = goal?.targetLabel(unit: parameter.unit) {
                                Text("Meta atual · \(target)")
                                    .font(.caption)
                                    .foregroundStyle(AquaTheme.muted)
                            }
                            if let reference = current.reference[parameter] {
                                Text("Referência · \(reference.label(parameter))")
                                    .font(.caption)
                                    .foregroundStyle(AquaTheme.muted)
                            }
                        }
                    }
                }
                AquaGroup(title: "Evolução") {
                    ParameterChart(tests: tests, parameter: parameter)
                }
                AquaGroup(title: "Histórico") {
                    if tests.isEmpty {
                        Text("Nenhuma leitura registrada")
                            .font(.subheadline)
                            .foregroundStyle(AquaTheme.muted)
                    }
                    ForEach(tests) { test in
                        if test.id != tests.first?.id { Divider() }
                        Button { editing = test } label: {
                            HStack(spacing: 10) {
                                DetailRow(title: shortDate(test.date), value: test.readings[parameter]?.label(parameter) ?? "")
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AquaTheme.muted)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Abre o teste para edição")
                    }
                }
            }
            .navigationTitle(parameter.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Concluir") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Registrar leitura", systemImage: "plus") {
                        editing = WaterTest(date: Calendar.current.isDateInToday(day) ? .now : day)
                    }
                    .labelStyle(.iconOnly)
                    .disabled(!canRecord)
                }
            }
            .sheet(item: $editing) { test in
                WaterTestEditor(tank: current, test: test, singleParameter: test.readings.count <= 1 ? parameter : nil)
            }
        }
    }
}
