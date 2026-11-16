import Foundation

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
            (tank.dimensions.map { $0.grossLiters == tank.gross } ?? true) &&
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
