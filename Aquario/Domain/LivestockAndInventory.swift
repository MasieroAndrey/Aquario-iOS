import Foundation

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
    var catalogSpeciesID: Int? = nil
    var contributesToFishPlan: Bool { kind == .fish && (planned > 0 || current > 0) }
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
