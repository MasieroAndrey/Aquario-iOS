#if DEBUG
import Foundation

enum DemoAquariums {
    private struct Series {
        let goal: Goal
        let readings: [Reading]

        init(_ values: [Double], min: Double? = nil, max: Double? = nil, days: Int = 7) {
            goal = Goal(minimum: min, maximum: max, days: days)
            readings = values.map { Reading(kind: .number, value: $0) }
        }

        static var undetectable: Self {
            Self(goal: Goal(undetected: true, days: 7), readings: [Reading(kind: .undetected)])
        }

        static var ammonia: Self {
            Self(goal: Goal(undetected: true, days: 7),
                 readings: [0.12, 0.09, 0.05, 0.04, 0.02, 0, 0.02, 0, 0, 0].map {
                     Reading(kind: .number, value: $0)
                 })
        }

        func reading(at day: Int, over duration: Int) -> Reading {
            let position = Double(day) * Double(readings.count - 1) / Double(duration)
            let index = Int(position)
            let first = readings[index]
            guard index + 1 < readings.count, let base = first.value, let next = readings[index + 1].value else {
                return first
            }
            let value = base + (next - base) * (position - Double(index))
            return Reading(kind: .number, value: (value * 1000).rounded() / 1000)
        }

        private init(goal: Goal, readings: [Reading]) {
            self.goal = goal
            self.readings = readings
        }
    }

    static func tanks(now: Date = .now) throws -> [Tank] {
        let date = Calendar.current
        func daysAgo(_ days: Int) -> Date {
            date.date(byAdding: .day, value: -days, to: now) ?? now
        }

        func group(_ name: String, _ planned: Int, current: Int? = nil, catalogID: Int? = nil) -> Animal {
            let quantity = current ?? planned
            return Animal(name: name, planned: planned,
                          lots: [Lot(date: daysAgo(45), amount: quantity, notes: "Lote inicial da demonstração.")],
                          catalogSpeciesID: catalogID)
        }

        let reef = try aquarium(
            name: "Recife da sala", kind: .reef, gross: 220, net: 180,
            series: [
                .temperature: Series([25, 25.3, 25.1, 25.6, 25.4, 25.2, 25.5, 25.3, 25.1, 25.4], min: 24, max: 26),
                .ph: Series([8.05, 8.1, 8.15, 8.2, 8.12, 8.18, 8.22, 8.17, 8.14, 8.19], min: 8, max: 8.35),
                .salinity: Series([34.5, 35, 34.9, 35.1, 35.4, 35.2, 35, 34.9, 35.1, 35], min: 34, max: 36),
                .alkalinity: Series([8.4, 8.2, 8.1, 8, 8.3, 8.1, 7.9, 8.2, 8.1, 8], min: 7.5, max: 9),
                .calcium: Series([425, 421, 418, 415, 428, 422, 419, 414, 424, 420], min: 400, max: 450),
                .magnesium: Series([1340, 1335, 1330, 1325, 1350, 1345, 1340, 1335, 1330, 1325], min: 1250, max: 1400),
                .phosphate: Series([0.04, 0.06, 0.055, 0.07, 0.08, 0.09, 0.07, 0.06, 0.065, 0.06], max: 0.12),
                .nitrate: Series([5, 7, 8, 9, 7, 6, 8, 9, 8, 7], max: 15)
            ],
            animals: [group("Peixe-palhaço ocellaris", 2), group("Góbio amarelo", 1),
                      group("Cardinal de Banggai", 1)],
            inventory: [Item(name: "Skimmer", kind: .equipment), Item(name: "Luminária de recife", kind: .light, lightHours: 9),
                        Item(name: "Rocha de recife", kind: .setup), Item(name: "Sal marinho", kind: .product)],
            food: "Grânulos marinhos",
            cover: "preview-reef", now: now
        )
        let acidic = try aquarium(
            name: "Igarapé amazônico · ácido", kind: .fresh, gross: 250, net: 205,
            series: [
                .temperature: Series([27, 27.2, 27.4, 27.1, 27.5, 27.3, 27.6, 27.4, 27.2, 27.4], min: 27, max: 28),
                .ph: Series([6.5, 6.45, 6.4, 6.35, 6.4, 6.3, 6.35, 6.4, 6.35, 6.3], min: 6, max: 6.5),
                .gh: Series([6, 6, 5.5, 6, 6.5, 6, 6, 5.5, 6, 6], min: 5, max: 8),
                .kh: Series([2, 2, 2.5, 2, 2, 2, 1.5, 2, 2, 2], min: 1, max: 3),
                .nitrate: Series([8, 10, 12, 14, 9, 11, 13, 15, 10, 12], max: 20)
            ],
            animals: [group("Neon-cardinal", 24, current: 18, catalogID: 8195),
                      group("Ramirezi", 2, catalogID: 12305), group("Corydora sterbai", 10, catalogID: 46235)],
            inventory: [Item(name: "Anúbia", kind: .plant), Item(name: "Canister", kind: .filter, nominalFlow: 1000),
                        Item(name: "Tronco central", kind: .setup)],
            food: "Microgrânulos e ração de fundo",
            cover: nil, now: now
        )
        let alkaline = try aquarium(
            name: "Pedras do Malawi · alcalino", kind: .fresh, gross: 330, net: 270,
            series: [
                .temperature: Series([25, 25.2, 25.5, 25.3, 25.6, 25.8, 25.4, 25.2, 25.5, 25.6], min: 24, max: 27),
                .ph: Series([7.95, 8.05, 8.1, 8.2, 8.15, 8.1, 8.22, 8.18, 8.24, 8.2], min: 7.8, max: 8.5),
                .gh: Series([11, 11, 12, 12, 12, 13, 12, 12, 13, 13], min: 9, max: 16),
                .kh: Series([7, 7, 8, 8, 7.5, 8, 8.5, 8, 8.5, 8], min: 6, max: 10),
                .nitrate: Series([14, 17, 19, 15, 18, 21, 24, 27, 29, 31], max: 25)
            ],
            animals: [group("Labidocromis-amarelo", 7, catalogID: 2327),
                      group("Mbuna ferrugem", 7, current: 5, catalogID: 8349)],
            inventory: [Item(name: "Canister", kind: .filter, nominalFlow: 1600, actualFlow: 1100),
                        Item(name: "Rochas e tocas", kind: .setup)],
            food: "Ração vegetal para mbunas",
            cover: nil, now: now
        )
        let neutral = try aquarium(
            name: "Jardim submerso · neutro", kind: .fresh, gross: 130, net: 105,
            series: [
                .temperature: Series([24, 24.2, 24.4, 24.5, 24.1, 24.2, 24.6, 24.4, 24.3, 24.5], min: 23, max: 26),
                .ph: Series([7, 7.02, 6.95, 7.12, 7.06, 7, 6.99, 7.03, 7.05, 7], min: 6.8, max: 7.2),
                .gh: Series([7, 7, 8, 8, 7.5, 7, 7, 8, 7.5, 7.5], min: 5, max: 10),
                .kh: Series([4, 4, 4.5, 4, 4, 3.5, 4, 4.5, 4, 4], min: 3, max: 6),
                .nitrate: Series([6, 8, 10, 7, 9, 12, 8, 10, 12, 9], max: 20)
            ],
            animals: [group("Tetra-foguinho", 16, catalogID: 12376), group("Corydora-pigmeu", 10, catalogID: 12194),
                      group("Tetra-luz", 12, current: 8, catalogID: 10642)],
            inventory: [Item(name: "Musgo de Java", kind: .plant), Item(name: "Anúbia nana", kind: .plant),
                        Item(name: "Luminária LED", kind: .light, lightHours: 8)],
            food: "Microgrânulos",
            cover: "preview-planted", now: now
        )
        return [reef, acidic, alkaline, neutral]
    }

    private static func aquarium(
        name: String, kind: TankKind, gross: Double, net: Double,
        series: [Parameter: Series], animals: [Animal], inventory: [Item],
        food: String, cover: String?, now: Date
    ) throws -> Tank {
        let calendar = Calendar.current
        func date(daysAgo: Int) -> Date {
            calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        }

        let chemistry = series.merging([.ammonia: .ammonia, .nitrite: .undetectable]) { existing, _ in existing }
        var tank = Tank(name: name, kind: kind, gross: gross, net: net, phase: .active,
                        cycle: .done, cycleCompleted: date(daysAgo: 55))
        tank.goals[.active] = chemistry.mapValues(\.goal)
        tank.animals = animals
        tank.inventory = inventory
        tank.coverPhoto = cover.flatMap { Bundle.main.url(forResource: $0, withExtension: "jpg") }
            .flatMap { try? Data(contentsOf: $0) }

        let duration = 35
        let tests = (0...duration).map { day in
            let offset = duration - day
            return WaterTest(date: date(daysAgo: offset),
                             readings: chemistry.mapValues { $0.reading(at: day, over: duration) },
                             notes: offset == 15 ? "Medição após a troca parcial de água." : "")
        }
        tank.tests = Array(tests.dropLast())
        if let latest = tests.last {
            let check = RoutineTask(title: "Medir parâmetros da água", kind: .test, due: latest.date,
                                    rule: .weekly, testParameters: tank.parameters)
            tank.tasks.append(check)
            try tank.completeTask(check, log: TaskLog(title: check.title, kind: .test, date: latest.date), test: latest)
        }

        let night = kind == .reef ? "Alimento marinho congelado" : "Porção noturna · \(food)"
        for (title, hour) in [(food, 8), (night, 18)] {
            let yesterday = date(daysAgo: 1)
            let due = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: yesterday) ?? yesterday
            let feeding = RoutineTask(title: title, kind: .feed, due: due, rule: .daily)
            tank.tasks.append(feeding)
            try tank.completeTask(feeding, log: TaskLog(title: title, kind: .feed, date: due, quantity: "1 porção"), test: nil)
        }
        tank.tasks.append(RoutineTask(title: "Troca parcial de água", kind: .change, due: date(daysAgo: -2),
                                      rule: .weekly, waterChangePercent: 25))
        return tank
    }
}
#endif
