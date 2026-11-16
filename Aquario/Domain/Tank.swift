import Foundation

enum TankKind: String, Codable, CaseIterable { case fresh = "Água doce", marine = "Marinho", reef = "Recife" }
enum Phase: String, Codable, CaseIterable, Hashable { case setup = "Montagem", cycling = "Ciclagem", active = "Em funcionamento" }
enum CycleStage: String, Codable, CaseIterable {
    case start = "Início", monitor = "Acompanhamento", verify = "Teste de verificação", done = "Concluída"
}

struct TankDimensions: Codable {
    let lengthCm: Double
    let widthCm: Double
    let heightCm: Double

    var grossLiters: Double? {
        guard [lengthCm, widthCm, heightCm].allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        let liters = lengthCm * widthCm * heightCm / 1_000
        return liters.isFinite && liters > 0 ? liters : nil
    }
}

struct Tank: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var kind: TankKind = .fresh
    var gross = 0.0
    var net: Double?
    var dimensions: TankDimensions?
    var phase: Phase = .setup
    var cycle: CycleStage = .start
    var cycleCompleted: Date?
    var goals: [Phase: [Parameter: Goal]] = [:]
    var tests: [WaterTest] = []
    var fishPlanGoals: [Phase: [Parameter: ComparisonRange]]?
    var reference: [Parameter: Reading] = [:]
    var animals: [Animal] = []
    var inventory: [Item] = []
    var tasks: [RoutineTask] = []
    var logs: [TaskLog] = []
    var coverPhoto: Data?
    var diaryEntries: [DiaryEntry]?
    var diary: [DiaryEntry] {
        get { diaryEntries ?? [] }
        set { diaryEntries = newValue }
    }

    mutating func applyFishPlanGoals(_ recommended: [Parameter: ComparisonRange]) {
        var tracked = fishPlanGoals ?? [:]
        let phases = Set(tracked.keys).union([phase, .active])
        for targetPhase in phases {
            var previous = tracked[targetPhase] ?? [:]
            for parameter in Parameter.fishPlanningParameters {
                let current = goals[targetPhase]?[parameter]
                if let range = recommended[parameter] {
                    goals[targetPhase, default: [:]][parameter] = Goal(
                        minimum: range.min, maximum: range.max, days: current?.days ?? 7
                    )
                    previous[parameter] = range
                } else if let range = previous.removeValue(forKey: parameter),
                          current?.minimum == range.min, current?.maximum == range.max, current?.undetected == false {
                    goals[targetPhase]?[parameter] = nil
                }
            }
            tracked[targetPhase] = previous.isEmpty ? nil : previous
        }
        fishPlanGoals = tracked.isEmpty ? nil : tracked
    }

    var parameters: [Parameter] {
        let base: [Parameter] = [.temperature, .ph, .ammonia, .nitrite, .nitrate]
        return base + (kind == .fresh ? [.gh, .kh] : [.salinity, .alkalinity, .calcium, .magnesium, .phosphate])
    }

    struct Check: Identifiable {
        var id: Parameter
        var test: WaterTest?
        var due: Date?
        var result: Bool?
    }
    func latestTest(for parameter: Parameter) -> WaterTest? {
        tests.lazy.filter { $0.readings[parameter] != nil }.max { $0.date < $1.date }
    }

    var checks: [Check] {
        parameters.compactMap { parameter in
            guard let goal = goals[phase]?[parameter] else { return nil }
            let latest = latestTest(for: parameter)
            let due = latest.flatMap { Calendar.current.date(byAdding: .day, value: goal.days, to: $0.date) }
            return Check(id: parameter, test: latest, due: due, result: latest?.readings[parameter].flatMap(goal.matches))
        }
    }
    enum WaterStatus {
        case outside(Parameter), overdue(Parameter), missing(Parameter), unconfigured, healthy

        var needsAttention: Bool {
            switch self {
            case .outside, .overdue, .missing: true
            case .unconfigured, .healthy: false
            }
        }

        var title: String {
            switch self {
            case .outside: "Fora da meta"
            case .overdue: "Medição vencida"
            case .missing: "Dados insuficientes"
            case .unconfigured: "Metas a configurar"
            case .healthy: "Dentro das metas"
            }
        }

        var detail: String {
            switch self {
            case .outside(let parameter), .overdue(let parameter), .missing(let parameter): parameter.rawValue
            case .unconfigured: "Defina as metas para acompanhar as leituras."
            case .healthy: "Leituras em dia"
            }
        }
    }

    var waterStatus: WaterStatus {
        let entries = checks
        if let entry = entries.first(where: { $0.result == false }) { return .outside(entry.id) }
        let now = Date()
        if let entry = entries.filter({ ($0.due ?? .distantFuture) <= now }).min(by: { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }) {
            return .overdue(entry.id)
        }
        if let entry = entries.first(where: { $0.result == nil }) { return .missing(entry.id) }
        return entries.isEmpty ? .unconfigured : .healthy
    }

    var nextMeasurement: String? {
        let entries = checks
        if let missing = entries.first(where: { $0.test == nil }) { return "\(missing.id.rawValue) · sem leitura" }
        guard let check = entries.filter({ $0.due != nil }).min(by: { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }),
              let due = check.due else { return nil }
        return "\(check.id.rawValue) · \(shortDate(due))"
    }
}

struct ComparisonRange: Codable {
    var min: Double?
    var max: Double?

    private enum CodingKeys: String, CodingKey { case min, max }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(min, forKey: .min)
        try values.encode(max, forKey: .max)
    }

    var bounds: ClosedRange<Double>? {
        guard let min, let max, min.isFinite, max.isFinite, min <= max else { return nil }
        return min...max
    }

    func label(unit: String) -> String {
        switch (min, max) {
        case let (min?, max?) where min == max: return "\(decimal(min)) \(unit)".trimmed
        case let (min?, max?): return "\(decimal(min))–\(decimal(max)) \(unit)".trimmed
        case let (min?, nil): return "Mín. \(decimal(min)) · máximo pendente"
        case let (nil, max?): return "Máx. \(decimal(max)) · mínimo pendente"
        default: return "Pendente de verificação"
        }
    }
}
