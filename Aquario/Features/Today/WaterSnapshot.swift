import SwiftUI

struct WaterSnapshot: View {
    let tank: Tank
    let day: Date
    let openParameter: (Parameter) -> Void

    var body: some View {
        let calendar = Calendar.current
        let tests = tank.tests.filter { calendar.isDate($0.date, inSameDayAs: day) }
        let goals = calendar.isDateInToday(day) ? tank.goals[tank.phase] ?? [:] : [:]
        let latestReadings = tests.sorted { $0.date < $1.date }.reduce(into: [Parameter: Reading]()) { readings, test in
            readings.merge(test.readings) { _, newest in newest }
        }
        let parameters = tank.parameters + Parameter.allCases.filter {
            !tank.parameters.contains($0) && latestReadings[$0] != nil
        }
        let readings = parameters.map {
            SnapshotReading(parameter: $0, reading: latestReadings[$0], goal: goals[$0])
        }
        let ordered = readings.filter(\.outOfRange) + readings.filter { !$0.outOfRange }

        AquaGroup(title: "Parâmetros da água", spacing: 7) {
            if latestReadings.isEmpty {
                Label("Nenhuma medição registrada neste dia", systemImage: "drop")
                    .font(.subheadline)
                    .foregroundStyle(AquaTheme.muted)
                    .padding(7)
                    .accessibilityIdentifier("daily-water-empty")
                Divider()
            }
            ForEach(ordered) { metric in
                if metric.id != ordered.first?.id { Divider() }
                Button { openParameter(metric.parameter) } label: {
                    row(metric)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abre os detalhes e o gráfico")
                .accessibilityIdentifier("daily-parameter-\(metric.parameter.rawValue)")
            }
        }
    }

    private func row(_ metric: SnapshotReading) -> some View {
        HStack(alignment: .top, spacing: 9) {
            AquaIcon(symbol: metric.parameter.symbol)
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 7) {
                        Text(metric.parameter.rawValue).foregroundStyle(AquaTheme.muted).fixedSize()
                        Spacer(minLength: 0)
                        value(metric).fixedSize()
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(metric.parameter.rawValue).foregroundStyle(AquaTheme.muted)
                        value(metric)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.subheadline)

                if let target = metric.goal?.targetLabel(unit: metric.parameter.unit) {
                    Text("Meta · \(target)").font(.caption).foregroundStyle(AquaTheme.muted)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AquaTheme.muted)
                .frame(minHeight: 36)
                .accessibilityHidden(true)
        }
        .padding(7)
        .background(metric.outOfRange ? AquaTheme.warmTint : .clear, in: RoundedRectangle(cornerRadius: AquaTheme.rowRadius))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func value(_ metric: SnapshotReading) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if metric.outOfRange {
                Image(systemName: "exclamationmark.circle")
                    .font(.caption2)
                    .accessibilityLabel("Fora da meta")
            }
            Text(metric.reading?.label(metric.parameter) ?? "Sem leitura")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(metric.outOfRange ? AquaTheme.warning : (metric.reading == nil ? AquaTheme.muted : AquaTheme.ink))
    }
}

private struct SnapshotReading: Identifiable {
    let parameter: Parameter
    let reading: Reading?
    let goal: Goal?

    var id: Parameter { parameter }
    var outOfRange: Bool { reading.flatMap { goal?.matches($0) } == false }
}
