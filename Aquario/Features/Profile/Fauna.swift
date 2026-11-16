import SwiftUI

struct FaunaScreen: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    @State private var error: String?

    var body: some View {
        if let tank = store.tanks.first(where: { $0.id == tankID }) {
            FishPlanner(tank: Binding(get: {
                store.tanks.first(where: { $0.id == tankID }) ?? tank
            }, set: { updated in
                do { try store.save(updated) }
                catch { self.error = error.localizedDescription }
            }), liveTankID: tankID)
            .errorAlert($error)
        }
    }
}

struct AnimalEditor: View {
    @State var animal: Animal
    var onSave: (Animal) throws -> Void
    @State private var planned = ""
    var body: some View {
        EditorShell(title: "Grupo de fauna", valid: !animal.name.trimmed.isEmpty && Int(planned).map { (0...1_000_000).contains($0) } == true, save: {
            animal.name = animal.name.trimmed
            animal.planned = Int(planned) ?? 0
            try onSave(animal)
        }) {
            AquaGroup(title: "Identificação") {
                EditorField(title: "Nome") { TextField("Nome", text: $animal.name) }
                ChoiceField(title: "Categoria", selection: $animal.kind, options: FaunaKind.allCases)
                    .onChange(of: animal.kind) { _, kind in
                        if kind != .fish { animal.catalogSpeciesID = nil }
                    }
                Toggle("Identificação provisória", isOn: $animal.provisional)
                    .onChange(of: animal.provisional) { _, provisional in
                        if provisional { animal.catalogSpeciesID = nil }
                    }
            }
            AquaGroup(title: "Planejamento", fill: AquaTheme.tint) {
                EditorField(title: "Quantidade planejada") {
                    TextField("Quantidade planejada", text: $planned).keyboardType(.numberPad)
                }
            }
            AquaGroup(title: "Observações") {
                EditorField(title: "Notas do grupo") { NotesField(value: $animal.notes) }
            }
        }.onAppear { planned = String(animal.planned) }
    }
}

struct LotEditor: View {
    let animal: Animal
    @State var lot: Lot
    var onSave: (Animal) throws -> Void
    @State private var amount = ""
    @State private var confirmed = false
    var body: some View {
        let candidate = revisedAnimal
        let exceeds = lot.movement == .add && candidate.current > animal.planned
        EditorShell(title: "Lote · \(animal.name)",
                    valid: Int(amount).map { (1...1_000_000).contains($0) } == true && candidate.validHistory && (!exceeds || confirmed),
                    save: { try onSave(candidate) }) {
            AquaGroup(title: "Movimentação", fill: AquaTheme.tint) {
                ChoiceField(title: "Tipo", selection: $lot.movement, options: Movement.allCases)
                EditorField(title: "Quantidade") { TextField("Quantidade", text: $amount).keyboardType(.numberPad) }
                if !candidate.validHistory {
                    Label("Esta movimentação deixaria o histórico com quantidade negativa.", systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(AquaTheme.warning)
                }
                if exceeds { Toggle("Confirmar quantidade acima do planejado", isOn: $confirmed) }
            }
            AquaGroup(title: "Detalhes do lote") {
                DatePicker("Data e hora", selection: $lot.date, in: ...Date())
                EditorField(title: "Observações") { NotesField(value: $lot.notes) }
            }
        }
        .onAppear { amount = String(lot.amount) }
        .onChange(of: amount) { confirmed = false }
        .onChange(of: lot.movement) { confirmed = false }
    }

    private var revisedAnimal: Animal {
        var revised = animal
        var updated = lot
        updated.amount = Int(amount).flatMap { (1...1_000_000).contains($0) ? $0 : nil } ?? 0
        revised.lots.removeAll { $0.id == updated.id }
        revised.lots.append(updated)
        return revised
    }
}

private struct CatalogSpecies: Decodable {
    struct Water: Decodable {
        let temperature: ComparisonRange?
        let ph: ComparisonRange?
        let gh: ComparisonRange?
    }

    let name: String
    let scientific: String
    let aliases: [String]
    let maintenanceWater: Water?
}

private struct FishCatalogData: Decodable {
    let schemaVersion: Int
    let species: [CatalogSpecies]

    static let bundled: FishCatalogData? = {
        guard let url = Bundle.main.url(forResource: "FishCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Self.self, from: data),
              catalog.schemaVersion == 1 else { return nil }
        return catalog
    }()
}

struct OfflineFishCatalog: Decodable, Sendable {
    let species: [OfflineFishSpecies]

    static let bundled = Task.detached(priority: .userInitiated) { () throws -> [OfflineFishSpecies] in
        guard let url = Bundle.main.url(forResource: "catalog_simple", withExtension: "json", subdirectory: "Peixes") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url)).species
    }
}

struct OfflineFishSpecies: Decodable, Identifiable, Sendable {
    struct Names: Decodable, Sendable {
        let pt: [String]?
        let en: [String]?
    }

    struct Identification: Decodable, Sendable {
        let family: String?
        let order: String?
        let maxSizeCm: Double?
    }

    struct Water: Decodable, Sendable {
        struct Range: Decodable, Sendable {
            let min: Double?
            let max: Double?

            var range: ClosedRange<Double>? {
                guard let min, let max, min.isFinite, max.isFinite, min <= max else { return nil }
                return min...max
            }

            func label(unit: String = "", allowed: ClosedRange<Double>? = nil) -> String? {
                guard let range else { return nil }
                let min = range.lowerBound
                let max = range.upperBound
                if let allowed, !(allowed.contains(min) && allowed.contains(max)) { return nil }
                let value = min == max ? decimal(min) : "\(decimal(min))–\(decimal(max))"
                return unit.isEmpty ? value : "\(value) \(unit)"
            }
        }

        let temperatureC: Range?
        let ph: Range?
        let gh: Range?
        let kh: Range?
    }

    let id: Int
    let scientificName: String
    let commonNames: Names?
    let aliases: [String]?
    let identification: Identification?
    let waterParameters: Water?

    var popularName: String? { commonNames?.pt?.first ?? commonNames?.en?.first }

    var searchableNames: [String] {
        [scientificName] + (commonNames?.pt ?? []) + (commonNames?.en ?? []) + (aliases ?? [])
    }
}

extension OfflineFishSpecies {
    var displayName: String { selection.name }

    func planningRange(_ parameter: Parameter) -> ClosedRange<Double>? {
        let guide = selection.guide?.maintenanceWater
        let imported: Water.Range?
        let maintenance: ClosedRange<Double>?
        switch parameter {
        case .temperature: imported = waterParameters?.temperatureC; maintenance = guide?.temperature?.bounds
        case .ph: imported = waterParameters?.ph; maintenance = guide?.ph?.bounds
        case .gh: imported = waterParameters?.gh; maintenance = guide?.gh?.bounds
        default: return nil
        }
        guard let bounds = maintenance ?? imported?.range,
              validValue(bounds.lowerBound, for: parameter), validValue(bounds.upperBound, for: parameter) else { return nil }
        return bounds
    }

    func details(planned: Int?, conflicts: [String], animal: Animal? = nil,
                 onMovement: ((Animal) throws -> Void)? = nil, onSave: @escaping (Int) -> Void) -> some View {
        OfflineFishDetails(entry: self, planned: planned, conflicts: conflicts,
                           animal: animal, onMovement: onMovement, onSave: onSave)
    }

    func matchingAnimal(in animals: [Animal]) -> Animal? {
        animals.first(where: selection.matches)
    }

    func save(planned: Int, in animals: inout [Animal]) {
        selection.save(planned: planned, in: &animals)
    }

    private var selection: FishSelection {
        let guide = FishCatalogData.bundled?.species.first { $0.catalogScientificName == scientificName }
        return FishSelection(name: guide?.name ?? popularName ?? scientificName, entry: self, guide: guide)
    }
}

private extension CatalogSpecies {
    var catalogScientificName: String {
        scientific == "Hemigrammus bleheri" ? "Petitella bleheri" : scientific
    }
}

private struct OfflineFishDetails: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let entry: OfflineFishSpecies
    let planned: Int?
    let conflicts: [String]
    let animal: Animal?
    let onMovement: ((Animal) throws -> Void)?
    let onSave: (Int) -> Void
    @State private var quantity = ""
    @State private var movement: Lot?

    var body: some View {
        let amount = Int(quantity.trimmed)
        let minimum = planned == nil ? 1 : 0
        let canSave = amount.map { (minimum...1_000_000).contains($0) && $0 != planned } == true
        AquaPage {
            FishSpeciesHeader(name: entry.displayName, scientificName: entry.scientificName)
            if let animal, onMovement != nil {
                AquaCard(padding: 16) {
                    Label("\(animal.current) no aquário", systemImage: "fish").font(.headline)
                }
            }
            let parameters = Parameter.fishPlanningParameters.map { parameter in
                let range = entry.planningRange(parameter)
                let value = range.map {
                    ComparisonRange(min: $0.lowerBound, max: $0.upperBound).label(unit: parameter.unit)
                } ?? "Sem dados"
                let icon = parameter == .temperature ? "thermometer.medium" : parameter == .ph ? "testtube.2" : "drop"
                return FishFact(title: parameter.rawValue, value: value, icon: icon)
            }
            if !conflicts.isEmpty {
                AquaCard(padding: 16, fill: AquaTheme.warmTint, radius: AquaTheme.cardRadius) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Conflita com sua seleção", systemImage: "exclamationmark.triangle.fill").font(.headline)
                        ForEach(Array(conflicts.enumerated()), id: \.offset) { _, conflict in Text(conflict).font(.subheadline) }
                    }
                    .foregroundStyle(AquaTheme.warning)
                }
            }
            if !parameters.isEmpty {
                SectionHeading(title: "Parâmetros da água")
                let columns = Array(repeating: GridItem(.flexible(), spacing: 10),
                                    count: typeSize.isAccessibilitySize ? 1 : 2)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(parameters) { fact in
                        AquaCard(padding: 14, fill: AquaTheme.tint, radius: AquaTheme.cardRadius) {
                            FishFactLabel(fact: fact, tint: AquaTheme.accent)
                        }
                    }
                }
            }

            let identification = availableFacts([
                ("Família", entry.identification?.family, "fish"),
                ("Ordem", entry.identification?.order, "list.bullet"),
                ("Comprimento máximo", entry.identification?.maxSizeCm.map { "\(decimal($0)) cm" }, "ruler")
            ])
            if !identification.isEmpty {
                SectionHeading(title: "Identificação")
                AquaCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(identification) { fact in
                            if fact.id != identification.first?.id {
                                Divider().overlay(AquaTheme.border)
                            }
                            HStack(alignment: .center, spacing: 12) {
                                AquaIcon(symbol: fact.icon)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(fact.title).font(.subheadline).foregroundStyle(AquaTheme.muted)
                                    Text(fact.value).font(.body.weight(.semibold))
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                EditorField(title: "Quantidade planejada") {
                    TextField("Quantidade", text: $quantity)
                        .keyboardType(.numberPad)
                        .accessibilityLabel("Quantidade planejada")
                }
                if planned != nil {
                    PrimaryAction(title: "Salvar quantidade", icon: "checkmark") {
                        if let amount { onSave(amount) }
                    }
                    .disabled(!canSave)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .background(AquaTheme.background.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Divider() }
        }
        .onAppear { if quantity.isEmpty { quantity = String(planned ?? 1) } }
        .sheet(item: $movement) { lot in
            if let animal, let onMovement {
                LotEditor(animal: animal, lot: lot, onSave: onMovement)
            }
        }
        .navigationTitle("Espécie").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if planned == nil {
                    Button("Adicionar ao aquário", systemImage: "plus") {
                        if let amount { onSave(amount) }
                    }
                    .labelStyle(.iconOnly)
                    .disabled(!canSave)
                } else if animal != nil, onMovement != nil {
                    Button("Registrar movimentação", systemImage: "plus") { movement = Lot() }
                        .labelStyle(.iconOnly)
                }
            }
        }
    }

    private func availableFacts(_ fields: [(String, String?, String)]) -> [FishFact] {
        fields.compactMap { title, value, icon in
            guard let value, !value.trimmed.isEmpty else { return nil }
            return FishFact(title: title, value: value, icon: icon)
        }
    }
}

private struct FishFact: Identifiable {
    let title: String
    let value: String
    let icon: String
    var id: String { title }
}

private struct FishFactLabel: View {
    let fact: FishFact
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(fact.title, systemImage: fact.icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(tint)
            Text(fact.value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct FishSpeciesHeader: View {
    let name: String
    let scientificName: String

    var body: some View {
        AquaCard {
            HStack(alignment: .top, spacing: 12) {
                AquaIcon(symbol: "fish.fill")
                VStack(alignment: .leading, spacing: 5) {
                    Text(name)
                        .font(AquaTheme.title(.title2))
                        .accessibilityAddTraits(.isHeader)
                    if name != scientificName {
                        Text(scientificName)
                            .font(.subheadline.italic())
                            .foregroundStyle(AquaTheme.muted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct FishSelection {
    let name: String
    let entry: OfflineFishSpecies?
    let guide: CatalogSpecies?

    func save(planned: Int, in animals: inout [Animal]) {
        if let index = animals.firstIndex(where: matches) {
            animals[index].planned = planned
            if let id = entry?.id { animals[index].catalogSpeciesID = id }
        } else if planned > 0 {
            animals.append(Animal(name: name, planned: planned, catalogSpeciesID: entry?.id))
        }
    }

    func matches(_ animal: Animal) -> Bool {
        guard animal.kind == .fish else { return false }
        guard !animal.provisional else { return false }
        if let id = animal.catalogSpeciesID, let entry { return entry.id == id }
        if animal.catalogSpeciesID != nil && guide == nil { return false }
        let names = [name, entry?.scientificName, guide?.scientific].compactMap { $0 } + (guide?.aliases ?? [])
        return names.contains { $0.localizedStandardCompare(animal.name) == .orderedSame }
    }
}

struct FishReferenceIndex: Sendable {
    let byID: [Int: OfflineFishSpecies]
    let idsByName: [String: Set<Int>]

    static let bundled = Task.detached(priority: .userInitiated) {
        let entries = (try? await OfflineFishCatalog.bundled.value) ?? []
        var idsByName: [String: Set<Int>] = [:]
        for fish in entries {
            for name in fish.searchableNames {
                idsByName[key(for: name), default: []].insert(fish.id)
            }
        }
        return Self(byID: Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
                    idsByName: idsByName)
    }

    func entry(for animal: Animal) -> OfflineFishSpecies? {
        guard animal.kind == .fish, !animal.provisional else { return nil }
        if let id = animal.catalogSpeciesID { return byID[id] }
        let guide = FishCatalogData.bundled?.species.first {
            FishSelection(name: $0.name, entry: nil, guide: $0).matches(animal)
        }
        return uniqueMatch(guide?.catalogScientificName ?? animal.name)
    }

    func uniqueMatch(_ name: String) -> OfflineFishSpecies? {
        guard let ids = idsByName[Self.key(for: name)], ids.count == 1, let id = ids.first else { return nil }
        return byID[id]
    }

    private static func key(for name: String) -> String {
        name.trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
    }
}
