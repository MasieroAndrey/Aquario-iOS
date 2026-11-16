import SwiftUI
import Charts

struct ParameterChart: View {
    @ScaledMetric(relativeTo: .body) private var height = 150.0
    let tests: [WaterTest]
    let parameter: Parameter

    var body: some View {
        let measurement = parameter.unit.isEmpty ? parameter.rawValue : "\(parameter.rawValue) (\(parameter.unit))"
        let values = tests.filter { $0.readings[parameter]?.numericValue != nil }.sorted { $0.date < $1.date }
        let hasLimits = values.contains { $0.readings[parameter]?.isLimit == true }
        if values.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.title2)
                    .accessibilityHidden(true)
                Text("Sem pontos no gráfico").font(.headline)
                Text("Registre uma leitura numérica ou com limite para ver a evolução.")
                    .font(.footnote).multilineTextAlignment(.center)
            }
            .foregroundStyle(AquaTheme.accent)
            .frame(maxWidth: .infinity, minHeight: 108)
            .padding(12)
            .background(AquaTheme.tint, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
        } else {
            Chart(values) { test in
                if let reading = test.readings[parameter], let value = reading.numericValue {
                    if !reading.isLimit {
                        LineMark(x: .value("Data do teste", test.date), y: .value(measurement, value))
                            .foregroundStyle(AquaTheme.accent)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .accessibilityHidden(true)
                    }
                    PointMark(x: .value("Data do teste", test.date), y: .value(measurement, value))
                        .symbol(by: .value("Resultado", reading.isLimit ? reading.kind.rawValue : ReadingKind.number.rawValue))
                        .foregroundStyle(AquaTheme.accent)
                        .symbolSize(48)
                        .accessibilityLabel(test.date.formatted(date: .complete, time: .shortened))
                        .accessibilityValue(reading.label(parameter))
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisValueLabel(format: .dateTime.day(.twoDigits).month(.twoDigits).locale(Locale(identifier: "pt_BR")), collisionResolution: .greedy)
                        .foregroundStyle(AquaTheme.muted)
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisGridLine().foregroundStyle(AquaTheme.border)
                    AxisValueLabel().foregroundStyle(AquaTheme.muted)
                }
            }
            .chartXScale(range: .plotDimension(startPadding: 8, endPadding: 8))
            .chartYScale(domain: .automatic(includesZero: false), range: .plotDimension(startPadding: 8, endPadding: 8))
            .chartLegend(hasLimits ? .visible : .hidden)
            .accessibilityLabel("Evolução de \(parameter.rawValue)")
            .frame(height: height)
            if hasLimits {
                Text("Pontos de limite mostram o valor informado no teste.")
                    .font(.footnote).foregroundStyle(AquaTheme.muted)
            }
        }
    }
}

struct NumericSparkline: View {
    var tests: [WaterTest]
    var parameter: Parameter
    var color = AquaTheme.accent
    var highlightsLatest = false
    var body: some View {
        let values = tests.filter { $0.readings[parameter]?.isLimit == false }.sorted { $0.date < $1.date }.suffix(12)
        if values.count > 1 {
            Chart(Array(values)) { test in
                if let value = test.readings[parameter]?.numericValue {
                    LineMark(x: .value("Data", test.date), y: .value("Valor", value))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    if highlightsLatest && test.id == values.last?.id {
                        PointMark(x: .value("Data", test.date), y: .value("Valor", value))
                            .foregroundStyle(color)
                            .symbolSize(20)
                    }
                }
            }
            .frame(height: 28)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartXScale(range: .plotDimension(startPadding: 3, endPadding: 3))
            .chartYScale(domain: .automatic(includesZero: false), range: .plotDimension(startPadding: 3, endPadding: 3))
        }
    }
}
