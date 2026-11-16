import Foundation

extension Tank {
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
