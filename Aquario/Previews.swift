import SwiftUI
import SwiftData

#if DEBUG
enum PreviewScenario: String {
    case overview, empty, setup, cycling, healthy, attention, water, agenda, profile, components
}

@MainActor enum PreviewFixtures {
    static func tanks() -> [Tank] {
        var planted = Tank.template()
        planted.name = "Jardim submerso"
        planted.coverPhoto = Bundle.main.url(forResource: "preview-planted", withExtension: "jpg").flatMap { try? Data(contentsOf: $0) }
        planted.phase = .active
        planted.cycle = .done
        planted.tasks = [
            RoutineTask(title: "Alimentar os peixes", kind: .feed),
            RoutineTask(title: "Medir os parâmetros", kind: .test),
            RoutineTask(title: "Limpar o filtro", kind: .clean, due: Date().addingTimeInterval(-86400))
        ]
        for day in (0..<8).reversed() {
            planted.tests.append(WaterTest(date: Date().addingTimeInterval(Double(-day) * 86400),
                                          readings: [.ph: Reading(kind: .number, value: 6.5 + Double(day % 3) * 0.05),
                                                     .temperature: Reading(kind: .number, value: 26.7),
                                                     .gh: Reading(kind: .number, value: 7),
                                                     .kh: Reading(kind: .number, value: 4.5),
                                                     .ammonia: Reading(kind: .undetected),
                                                     .nitrite: Reading(kind: .undetected),
                                                     .nitrate: Reading(kind: .number, value: 12 + Double(day))]))
        }
        planted.diary = [DiaryEntry(day: dayKey(Date()), notes: "Novas folhas nas anúbias. Os rodóstomos estão explorando a área aberta.", photo: planted.coverPhoto)]
        var reef = Tank(name: "Recife da sala", kind: .reef, gross: 120, phase: .active)
        reef.coverPhoto = Bundle.main.url(forResource: "preview-reef", withExtension: "jpg").flatMap { try? Data(contentsOf: $0) }
        reef.goals[.active] = [.ph: Goal(minimum: 8, maximum: 8.4, days: 7), .salinity: Goal(minimum: 34, maximum: 36, days: 7)]
        reef.tests = [WaterTest(date: Date().addingTimeInterval(-86400 * 9), readings: [.ph: Reading(kind: .number, value: 8.6),
                                                                                     .salinity: Reading(kind: .number, value: 35)])]
        return [planted, reef]
    }
}

struct PreviewHost: View {
    let scenario: PreviewScenario
    private let result: Result<TankStore, Error>
    init(_ scenario: PreviewScenario = .overview) {
        self.scenario = scenario
        result = Result {
            let store = try TankStore(configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none), remindersEnabled: false)
            if scenario != .empty {
                for var tank in PreviewFixtures.tanks() {
                    if scenario == .setup { tank.phase = .setup; tank.tests = [] }
                    if scenario == .cycling { tank.phase = .cycling; tank.cycle = .monitor }
                    try store.save(tank)
                }
            }
            return store
        }
    }
    var body: some View {
        switch result {
        case .failure(let error):
            Text(error.localizedDescription)
        case .success(let store):
            Group {
                if scenario == .overview || scenario == .empty { AquariumList() }
                else if let tank = (scenario == .attention ? store.tanks.last : store.tanks.first) {
                    NavigationStack {
                        switch scenario {
                        case .water: WaterScreen(tank: tank)
                        case .agenda: RoutineScreen(tank: tank)
                        case .profile: ProfileScreen(tank: tank)
                        case .components:
                            AquaPage {
                                TankCard(tank: tank)
                                WaterStatusCard(tank: tank)
                                ParameterGrid(tank: tank, limit: 2)
                                DailyProgressCard(completed: 3, total: 5)
                                DiaryCard(tank: tank)
                            }
                        default: TankDestination(id: tank.id)
                        }
                    }
                }
            }.environment(store).tint(AquaTheme.accent)
                .environment(\.locale, Locale(identifier: "pt_BR"))
        }
    }
}

#Preview("Aquários · claro") { PreviewHost().preferredColorScheme(.light) }
#Preview("Aquários · escuro") { PreviewHost().preferredColorScheme(.dark) }
#Preview("Primeiro aquário") { PreviewHost(.empty) }
#Preview("Montagem") { PreviewHost(.setup) }
#Preview("Ciclagem") { PreviewHost(.cycling).preferredColorScheme(.dark) }
#Preview("Hoje · em dia") { PreviewHost(.healthy) }
#Preview("Hoje · atenção") { PreviewHost(.attention).preferredColorScheme(.dark) }
#Preview("Água") { PreviewHost(.water) }
#Preview("Agenda") { PreviewHost(.agenda).preferredColorScheme(.dark) }
#Preview("Ficha") { PreviewHost(.profile) }
#Preview("Componentes") { PreviewHost(.components) }
#Preview("Texto ampliado") { PreviewHost(.water).environment(\.dynamicTypeSize, .accessibility2) }
#endif
