import Foundation
import SwiftData

enum TankKind: String, Codable, CaseIterable { case fresh = "Água doce", marine = "Marinho", reef = "Recife" }
enum Phase: String, Codable, CaseIterable, Hashable { case setup = "Montagem", cycling = "Ciclagem", active = "Em funcionamento" }
enum Parameter: String, Codable, CaseIterable, Hashable {
    case temperature = "Temperatura", ph = "pH", gh = "GH", kh = "KH", ammonia = "Amônia", nitrite = "Nitrito", nitrate = "Nitrato"
    case salinity = "Salinidade", alkalinity = "Alcalinidade", calcium = "Cálcio", magnesium = "Magnésio", phosphate = "Fosfato"
    var unit: String {
        switch self {
        case .temperature: return "°C"
        case .ph: return ""
        case .gh: return "°dGH"
        case .kh: return "°dKH"
        case .salinity: return "ppt"
        case .alkalinity: return "dKH"
        default: return "mg/L"
        }
    }
}
enum ReadingKind: String, Codable, CaseIterable {
    case number = "Valor", undetected = "Indetectável", above = "Acima de", below = "Abaixo de"
}
struct Reading: Codable, Equatable {
    var kind: ReadingKind
    var value: Double?
    func label(_ parameter: Parameter) -> String {
        guard let value else { return kind.rawValue }
        return [kind == .number ? "" : kind.rawValue, decimal(value), parameter.unit].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
struct WaterTest: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var readings: [Parameter: Reading] = [:]
    var notes = ""
}
struct Goal: Codable {
    var minimum: Double?
    var maximum: Double?
    var undetected = false
    var days: Int
    func matches(_ reading: Reading) -> Bool? {
        if undetected {
            if reading.kind == .undetected { return true }
            if reading.kind == .number { return reading.value == 0 }
            return reading.kind == .above ? false : nil
        }
        guard minimum != nil || maximum != nil, let value = reading.value else { return nil }
        switch reading.kind {
        case .number: return (minimum.map { value >= $0 } ?? true) && (maximum.map { value <= $0 } ?? true)
        case .above:
            if let maximum, value >= maximum { return false }
            if maximum == nil, let minimum, value >= minimum { return true }
        case .below:
            if let minimum, value <= minimum { return false }
            if minimum == nil, let maximum, value <= maximum { return true }
        case .undetected: break
        }
        return nil
    }
}
enum CycleStage: String, Codable, CaseIterable {
    case start = "Início", monitor = "Acompanhamento", verify = "Teste de verificação", done = "Concluída"
}
enum FaunaKind: String, Codable, CaseIterable { case fish = "Peixe", invert = "Invertebrado", coral = "Coral" }
enum Movement: String, Codable, CaseIterable { case add = "Introdução", remove = "Retirada", loss = "Perda" }
struct Lot: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var movement: Movement = .add
    var amount = 1
    var notes = ""
}
struct Animal: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var kind: FaunaKind = .fish
    var planned = 0
    var provisional = false
    var notes = ""
    var lots: [Lot] = []
    var introduced: Int { lots.filter { $0.movement == .add }.reduce(0) { $0 + $1.amount } }
    var current: Int { lots.reduce(0) { $0 + ($1.movement == .add ? $1.amount : -$1.amount) } }
    var validHistory: Bool {
        var total = 0
        for lot in lots.sorted(by: { ($0.date, $0.movement != .add ? 1 : 0) < ($1.date, $1.movement != .add ? 1 : 0) }) {
            total += lot.movement == .add ? lot.amount : -lot.amount
            if total < 0 { return false }
        }
        return true
    }
}
enum ItemKind: String, Codable, CaseIterable {
    case plant = "Planta", filter = "Filtro", light = "Iluminação", equipment = "Equipamento", product = "Produto", setup = "Montagem"
}
struct Item: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var kind: ItemKind = .equipment
    var notes = ""
    var photo: Data?
    var nominalFlow: Double?
    var actualFlow: Double?
    var lightHours: Double?
}
enum TaskKind: String, Codable, CaseIterable {
    case test = "Teste da água", feed = "Alimentação", change = "Troca de água", trim = "Poda", clean = "Limpeza", dose = "Dosagem", other = "Outra"
}
enum RepeatRule: String, Codable, CaseIterable {
    case once = "Uma vez", daily = "Diariamente", weekly = "Semanalmente", biweekly = "A cada 2 semanas", triweekly = "A cada 3 semanas", fourWeeks = "A cada 4 semanas", monthly = "Mensalmente"
    func next(after date: Date) -> Date? {
        let calendar = Calendar.current
        switch self {
        case .once: return nil
        case .daily: return calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly: return calendar.date(byAdding: .day, value: 7, to: date)
        case .biweekly: return calendar.date(byAdding: .day, value: 14, to: date)
        case .triweekly: return calendar.date(byAdding: .day, value: 21, to: date)
        case .fourWeeks: return calendar.date(byAdding: .day, value: 28, to: date)
        case .monthly: return calendar.date(byAdding: .month, value: 1, to: date)
        }
    }
}
struct RoutineTask: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var kind: TaskKind = .other
    var due = Date()
    var anchor: Date?
    var rule: RepeatRule = .once
    var reminder = false
    var draft = false
    var finished = false
    var notes = ""
    var testParameters: [Parameter]?
    func occurrence(on date: Date) -> Date? {
        guard !draft, !finished, let interval = Calendar.current.dateInterval(of: .day, for: date) else { return nil }
        if interval.contains(due), due < interval.end { return due }
        guard due < interval.start else { return nil }
        var occurrence = due
        var next = nextDue
        for _ in 0..<3660 {
            if occurrence >= interval.end { return nil }
            if occurrence >= interval.start { return occurrence }
            guard let following = next, following > occurrence else { return nil }
            occurrence = following
            next = rule.next(after: occurrence)
        }
        return nil
    }

    var nextDue: Date? {
        var next = rule.next(after: anchor ?? due)
        guard anchor != nil else { return next }
        let calendar = Calendar.current
        // Keep the original cadence and merge occurrences covered by the postponement.
        while let date = next, calendar.compare(date, to: due, toGranularity: .day) != .orderedDescending {
            next = rule.next(after: date)
        }
        return next
    }

    mutating func advance() {
        if let next = nextDue { due = next; anchor = nil }
        else { finished = true }
    }
}
struct TaskSelection: Identifiable {
    let tankID: UUID
    let task: RoutineTask
    var id: UUID { task.id }
}

struct TaskLog: Codable, Identifiable {
    var id = UUID()
    var title: String
    var kind: TaskKind
    var date = Date()
    var skipped = false
    var quantity = ""
    var notes = ""
    var testID: UUID?
    var taskID: UUID?
    var scheduledFor: Date?
    var originalDue: Date?
    var scheduledDate: Date? { scheduledFor ?? originalDue }
}
struct Tank: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var kind: TankKind = .fresh
    var gross = 0.0
    var net: Double?
    var phase: Phase = .setup
    var cycle: CycleStage = .start
    var cycleCompleted: Date?
    var goals: [Phase: [Parameter: Goal]] = [:]
    var tests: [WaterTest] = []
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

    static func template() -> Tank {
        var tank = Tank(name: "Aquário plantado", gross: 250, phase: .cycling, cycle: .monitor)
        tank.reference = [.ph: .init(kind: .number, value: 7.2), .gh: .init(kind: .number, value: 3), .kh: .init(kind: .number, value: 3),
                          .ammonia: .init(kind: .number, value: 0.8), .nitrite: .init(kind: .number, value: 1), .nitrate: .init(kind: .above, value: 50)]
        tank.goals[.cycling] = [.ammonia: Goal(undetected: true, days: 1), .nitrite: Goal(undetected: true, days: 1)]
        tank.goals[.active] = [
            .ph: Goal(minimum: 6.5, maximum: 6.6, days: 7), .gh: Goal(minimum: 6, maximum: 8, days: 7),
            .kh: Goal(minimum: 4, maximum: 5, days: 7), .temperature: Goal(minimum: 26.7, maximum: 26.7, days: 1),
            .ammonia: Goal(undetected: true, days: 7), .nitrite: Goal(undetected: true, days: 7), .nitrate: Goal(maximum: 20, days: 7)
        ]
        tank.animals = [
            Animal(name: "Rodóstomos", planned: 50), Animal(name: "Corydoras", planned: 20, provisional: true),
            Animal(name: "Kuhlis", planned: 8), Animal(name: "Acarás-bandeira", planned: 5), Animal(name: "Ramirezis", planned: 2),
            Animal(name: "Cascudo", planned: 1, provisional: true, notes: "Ancistrus Albino Véu em consideração."),
            Animal(name: "Lagostas filtradoras", kind: .invert, planned: 2, provisional: true)
        ]
        tank.inventory = [
            Item(name: "SunSun ZW-3000", kind: .filter, notes: "Canister com 5 kg de Ocean Tech Rings Bacterial.", nominalFlow: 3000),
            Item(name: "Color Pro Aquário Plantado", kind: .light, notes: "150 W, 13.500 lm. Sem injeção de CO₂.", lightHours: 12),
            Item(name: "Montagem de 100 × 50 × 50 cm", kind: .setup, notes: "Substrato fértil Solomon e areia (8–10 cm), tronco e pedra."),
            Item(name: "Spatifilum willisi", kind: .plant, notes: "Nome informado. Emite folhas novas submersas.")
        ] + ["Anúbia", "Musgo Spike", "Alternanthera reineckii (variegata)", "Hygrophila corymbosa"].map { Item(name: $0, kind: .plant) }
          + ["Seachem Stability", "Prodibio BioDigest", "Prodibio BioOptim", "Seachem Alkaline Buffer", "Seachem Acid Buffer"].map { Item(name: $0, kind: .product) }
        let schedule = [
            (2, 12, "Meia-água · Poytara Dia a Dia"), (5, 12, "Meia-água · Poytara Dia a Dia"),
            (3, 12, "Meia-água · Poytara Spirulina"), (6, 12, "Meia-água · Poytara Spirulina"),
            (4, 12, "Meia-água · Poytara BSF Crisps"), (7, 12, "Meia-água · Poytara BSF Crisps")
        ]
        let calendar = Calendar.current
        tank.tasks = schedule.compactMap { weekday, hour, title in
            calendar.nextDate(after: Date(), matching: DateComponents(hour: hour, minute: 0, weekday: weekday), matchingPolicy: .nextTime)
                .map { RoutineTask(title: title, kind: .feed, due: $0, rule: .weekly, draft: true, notes: "Distribuir a ração em dois pontos.") }
        }
        let bottom = calendar.nextDate(after: Date(), matching: DateComponents(hour: 22, minute: 0), matchingPolicy: .nextTime) ?? Date()
        tank.tasks.append(RoutineTask(title: "Fundo e tocas · Poytara Peixes de Fundo", kind: .feed, due: bottom, rule: .daily, draft: true,
                                     notes: "Corydoras e kuhlis. Dividir entre a área aberta e as tocas."))
        for weekday in 1...7 {
            let food = [1, 2, 4, 6].contains(weekday) ? "Poytara Cascudo" : "Poytara Peixes de Fundo"
            if let date = calendar.nextDate(after: Date(), matching: DateComponents(hour: 22, minute: 0, weekday: weekday), matchingPolicy: .nextTime) {
                tank.tasks.append(RoutineTask(title: "Cascudo · \(food)", kind: .feed, due: date, rule: .weekly, draft: true,
                                              notes: "Colocar a porção perto do tronco ou abrigo."))
            }
        }
        tank.tasks.append(RoutineTask(title: "Lagostas · alimento fino em suspensão", kind: .feed, draft: true,
                                     notes: "Oferecer na corrente que passa pelos leques quando abertos. Ajustar a frequência antes de ativar."))
        return tank
    }
}

@Model final class StoredTank {
    @Attribute(.unique) var id: UUID
    @Attribute(.externalStorage) var payload: Data
    init(id: UUID, payload: Data) { self.id = id; self.payload = payload }
}

struct Backup: Codable {
    var version = 2
    var tanks: [Tank]
    func validate() throws {
        func unique<T: Identifiable>(_ values: [T]) -> Bool { Set(values.map(\.id)).count == values.count }
        func validReadings(_ readings: [Parameter: Reading], in tank: Tank) -> Bool {
            readings.allSatisfy { parameter, reading in
                tank.parameters.contains(parameter) && (reading.kind == .undetected
                    ? reading.value == nil
                    : reading.value.map { validValue($0, for: parameter) } == true)
            }
        }
        guard (1...2).contains(version), unique(tanks), tanks.allSatisfy({ tank in
            !tank.name.trimmed.isEmpty && tank.gross.isFinite && tank.gross > 0 &&
            (tank.net.map { $0.isFinite && $0 > 0 && $0 <= tank.gross } ?? true) &&
            unique(tank.tests) && unique(tank.animals) && unique(tank.inventory) && unique(tank.tasks) && unique(tank.logs) &&
            tank.tests.allSatisfy { !$0.readings.isEmpty && validReadings($0.readings, in: tank) } &&
            validReadings(tank.reference, in: tank) &&
            tank.goals.values.allSatisfy { goals in
                goals.allSatisfy { parameter, goal in
                    tank.parameters.contains(parameter) && (1...365).contains(goal.days) &&
                    (goal.minimum.map { validValue($0, for: parameter) } ?? true) &&
                    (goal.maximum.map { validValue($0, for: parameter) } ?? true) &&
                    (goal.minimum ?? -.infinity) <= (goal.maximum ?? .infinity)
                }
            } &&
            tank.animals.allSatisfy { animal in
                !animal.name.trimmed.isEmpty && (0...1_000_000).contains(animal.planned) && unique(animal.lots) &&
                animal.lots.allSatisfy { (1...1_000_000).contains($0.amount) } && animal.validHistory
            } &&
            tank.inventory.allSatisfy { !$0.name.trimmed.isEmpty && ($0.photo?.count ?? 0) <= 5_000_000 } &&
            tank.tasks.allSatisfy { !$0.title.trimmed.isEmpty } &&
            (tank.coverPhoto?.count ?? 0) <= 5_000_000 &&
            unique(tank.diary) &&
            Set(tank.diary.map(\.day)).count == tank.diary.count &&
            tank.diary.allSatisfy { $0.day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil && ($0.photo?.count ?? 0) <= 5_000_000 }
        }) else { throw AppError.invalidBackup }
    }
}
enum AppError: LocalizedError {
    case invalidBackup, missingTank, invalidPhoto, taskChanged, invalidTaskTest
    var errorDescription: String? {
        switch self {
        case .invalidBackup: return "O arquivo não é um backup válido do Aquario."
        case .missingTank: return "Este aquário não está mais disponível."
        case .invalidPhoto: return "Não foi possível carregar a foto."
        case .taskChanged: return "A tarefa mudou. Abra a agenda para conferir a programação atual."
        case .invalidTaskTest: return "Registre todos os resultados programados para concluir este teste."
        }
    }
}
extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var numeric: Double? {
        let input = trimmed
        guard input.range(of: #"^-?[0-9]+([,.][0-9]+)?$"#, options: .regularExpression) != nil,
              let value = Double(input.replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
        return value
    }
}
func validValue(_ value: Double, for parameter: Parameter) -> Bool {
    value.isFinite && (parameter == .temperature ? value >= -273.15 : value >= 0) && (parameter != .ph || value <= 14)
}
func decimal(_ value: Double) -> String {
    value.formatted(.number.locale(Locale(identifier: "pt_BR")).grouping(.never).precision(.fractionLength(0...8)))
}
func shortDate(_ date: Date) -> String {
    date.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: "pt_BR")))
}


struct DiaryEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var day: String
    var notes = ""
    var photo: Data?
}

func dayKey(_ date: Date) -> String {
    let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
}

extension Tank {
    func logs(on date: Date) -> [TaskLog] {
        logs.filter { log in
            log.scheduledDate.map { Calendar.current.isDate($0, inSameDayAs: date) } == true
        }
    }

    func progress(on date: Date) -> (completed: Int, total: Int) {
        let recorded = logs(on: date)
        let pending = tasks.filter { $0.occurrence(on: date) != nil }
        return (recorded.filter { !$0.skipped }.count, recorded.count + pending.count)
    }

    func taskBeforeCompletion(_ log: TaskLog) -> RoutineTask? {
        guard let taskID = log.taskID, let scheduled = log.scheduledFor,
              let current = tasks.first(where: { $0.id == taskID }), !current.draft,
              logs.last(where: { $0.taskID == taskID })?.id == log.id else { return nil }
        var previous = current
        previous.due = scheduled
        previous.anchor = log.originalDue == scheduled ? nil : log.originalDue
        previous.finished = false
        var advanced = previous
        advanced.advance()
        let legacyDue = previous.rule.next(after: previous.anchor ?? previous.due)
        let matches = current.due == advanced.due && current.anchor == advanced.anchor && current.finished == advanced.finished
        let matchesLegacy = current.anchor == nil && !current.finished && legacyDue == current.due
        return matches || matchesLegacy ? previous : nil
    }
}
