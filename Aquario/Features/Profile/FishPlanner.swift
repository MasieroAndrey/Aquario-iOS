import SwiftUI

struct TankFishCatalog: View {
    @Environment(\.dismiss) private var dismiss
    let currentTank: () -> Tank
    let save: (Tank) throws -> Void
    @State private var index: FishReferenceIndex?
    @State private var error: String?

    var body: some View {
        Group {
            if let index {
                let context = FishPlan(animals: currentTank().animals, index: index).accepted
                FishCatalogPicker(context: context, plannedQuantity: { fish in
                    fish.matchingAnimal(in: currentTank().animals)?.planned
                }, onPlan: { fish, quantity in
                    var tank = currentTank()
                    fish.save(planned: quantity, in: &tank.animals)
                    tank.refreshFishGoals(using: index)
                    do {
                        try save(tank)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                })
            } else {
                ProgressView("Carregando catálogo…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { index = await FishReferenceIndex.bundled.value }
        .errorAlert($error)
    }
}

private enum FishWaterRanges {
    static func overlap(_ left: ClosedRange<Double>, _ right: ClosedRange<Double>) -> ClosedRange<Double>? {
        let lower = max(left.lowerBound, right.lowerBound)
        let upper = min(left.upperBound, right.upperBound)
        return lower <= upper ? lower...upper : nil
    }

    static func intersection(_ ranges: [ClosedRange<Double>]) -> ClosedRange<Double>? {
        guard let first = ranges.first else { return nil }
        return ranges.dropFirst().reduce(Optional(first)) { common, next in common.flatMap { overlap($0, next) } }
    }
}

private struct FishCatalogPicker: View {
    @Environment(\.dismiss) private var dismiss
    let context: [FishPlanEntry]
    let plannedQuantity: (OfflineFishSpecies) -> Int?
    let onPlan: (OfflineFishSpecies, Int) -> Void
    @State private var query = ""
    @State private var species: [OfflineFishSpecies]?
    @State private var failed = false

    @State private var filters = FishCatalogFilters()
    @State private var editingFilters = false
    @FocusState private var searching: Bool

    var body: some View {
        NavigationStack {
            let search = query.trimmed.replacingOccurrences(of: "-", with: " ")
            let selectionRanges = Dictionary(uniqueKeysWithValues: Parameter.fishPlanningParameters.compactMap { parameter in
                FishWaterRanges.intersection(context.compactMap { $0.range(parameter) }).map { (parameter, $0) }
            })
            let matches = (species ?? []).filter { fish in
                let namesMatch = search.isEmpty || ([fish.displayName] + fish.searchableNames).contains {
                    $0.replacingOccurrences(of: "-", with: " ").localizedStandardContains(search)
                }
                return namesMatch && filters.includes(fish, selectionRanges: selectionRanges)
            }
            VStack(spacing: 0) {
                searchHeader
                AquaPage {
                    if failed {
                        Text("Catálogo indisponível.")
                    } else if species == nil {
                        ProgressView("Carregando espécies…")
                    } else if matches.isEmpty {
                        EmptyCard(title: "Nenhuma espécie encontrada", icon: "magnifyingglass",
                                      detail: filters.isActive ? "Ajuste os filtros ou a busca para ver mais espécies." :
                                          "Tente outro nome popular ou científico.")
                    }
                    LazyVStack(spacing: 8) {
                        ForEach(matches) { fish in
                            NavigationLink {
                                fish.details(planned: plannedQuantity(fish), conflicts: conflicts(for: fish)) { quantity in
                                    onPlan(fish, quantity)
                                }
                            } label: { result(fish) }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(AquaTheme.background.ignoresSafeArea())
            .navigationTitle("Catálogo de peixes")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $editingFilters) {
                FishCatalogFilterEditor(filters: filters, canMatchSelection: !selectionRanges.isEmpty) {
                    filters = $0
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
        .task {
            do { species = try await OfflineFishCatalog.bundled.value }
            catch { failed = true }
        }
    }

    private var searchHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").accessibilityHidden(true)
                    TextField("Nome popular ou científico", text: $query)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($searching)
                        .onSubmit { searching = false }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("Limpar busca")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                }
                .padding(.leading, 12)
                .frame(minHeight: 48)
                .background(AquaTheme.surface, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
                Button {
                    searching = false
                    editingFilters = true
                } label: {
                    Image(systemName: filters.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .font(.title2)
                        .frame(width: 48, height: 48)
                        .background(filters.isActive ? AquaTheme.primaryFill : AquaTheme.tint,
                                    in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
                        .foregroundStyle(filters.isActive ? AquaTheme.primaryInk : AquaTheme.accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Filtros")
                .accessibilityValue(filters.isActive ? "Ativos" : "Nenhum ativo")
            }
            if filters.isActive {
                HStack {
                    Label("Filtros ativos", systemImage: "line.3.horizontal.decrease")
                        .foregroundStyle(AquaTheme.muted)
                    Spacer()
                    Button("Limpar filtros") { filters = FishCatalogFilters() }
                        .frame(minHeight: 44)
                }
                .font(.subheadline)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(AquaTheme.background)
        .overlay(alignment: .bottom) { Divider() }
        .foregroundStyle(AquaTheme.ink)
    }

    private func conflicts(for fish: OfflineFishSpecies) -> [String] {
        let entry = FishPlanEntry(name: fish.displayName, fish: fish)
        return context.filter { $0.fish?.id != fish.id }.flatMap { entry.conflicts(with: $0) }
    }

    private func result(_ fish: OfflineFishSpecies) -> some View {
        let conflicts = conflicts(for: fish)
        return AquaCard(padding: 13, radius: AquaTheme.cardRadius) {
            HStack(alignment: .top, spacing: 10) {
                AquaIcon(symbol: "fish").accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(fish.displayName).font(.headline)
                    if fish.displayName != fish.scientificName {
                        Text(fish.scientificName).font(.subheadline.italic()).foregroundStyle(AquaTheme.muted)
                    }
                    if !conflicts.isEmpty {
                        Label("Conflita com a seleção", systemImage: "exclamationmark.triangle")
                            .font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.warning)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(AquaTheme.muted).accessibilityHidden(true)
            }
        }
    }
}

private struct FishCatalogFilters {
    var values: [Parameter: Double] = [:]
    var matchesSelection = false

    var isActive: Bool { matchesSelection || !values.isEmpty }

    func includes(_ fish: OfflineFishSpecies, selectionRanges: [Parameter: ClosedRange<Double>]) -> Bool {
        Parameter.fishPlanningParameters.allSatisfy { parameter in
            let value = values[parameter]
            let selection = matchesSelection ? selectionRanges[parameter] : nil
            guard value != nil || selection != nil else { return true }
            guard let fishRange = fish.planningRange(parameter) else { return false }
            if let value {
                return fishRange.contains(value) && (selection?.contains(value) ?? true)
            }
            return selection.map { fishRange.overlaps($0) } ?? true
        }
    }
}

private struct FishCatalogFilterEditor: View {
    let canMatchSelection: Bool
    let save: (FishCatalogFilters) -> Void
    @State private var drafts: [Parameter: String]
    @State private var matchesSelection: Bool

    init(filters: FishCatalogFilters, canMatchSelection: Bool, save: @escaping (FishCatalogFilters) -> Void) {
        self.canMatchSelection = canMatchSelection
        self.save = save
        _drafts = State(initialValue: filters.values.mapValues(decimal))
        _matchesSelection = State(initialValue: filters.matchesSelection && canMatchSelection)
    }

    var body: some View {
        let filled = drafts.filter { !$0.value.trimmed.isEmpty }
        let values = filled.compactMapValues { $0.numeric }
        let invalid = filled.keys.filter { parameter in
            values[parameter].map { validValue($0, for: parameter) } != true
        }
        EditorShell(title: "Filtrar peixes", valid: invalid.isEmpty, save: {
            save(FishCatalogFilters(values: values, matchesSelection: matchesSelection))
        }) {
            AquaGroup(title: "Valores desejados") {
                ForEach(Parameter.fishPlanningParameters) { parameter in
                    let label = [parameter.rawValue, parameter.unit].filter { !$0.isEmpty }.joined(separator: " · ")
                    EditorField(title: label) {
                        DecimalField(title: label, value: Binding(get: { drafts[parameter] ?? "" }, set: { drafts[parameter] = $0 }),
                                     signed: parameter == .temperature)
                    }
                    if invalid.contains(parameter) {
                        Text("Informe um valor válido para \(parameter.rawValue).")
                            .font(.footnote).foregroundStyle(AquaTheme.warning)
                    }
                }
                Text("Campos em branco ficam sem filtro.")
                    .font(.footnote).foregroundStyle(AquaTheme.muted)
            }
            if canMatchSelection {
                AquaGroup(title: "Peixes selecionados", fill: AquaTheme.tint) {
                    Toggle("Com faixas em comum com a seleção", isOn: $matchesSelection)
                }
            }
        }
    }
}

struct FishPlanner: View {
    @Binding var tank: Tank
    var liveTankID: UUID?
    private var animals: [Animal] { tank.animals }
    private var usesFreshwaterCatalog: Bool { tank.kind == .fresh }
    @State private var index: FishReferenceIndex?
    @State private var sheet: Sheet?
    @State private var removal: Animal?

    private enum Sheet: Identifiable {
        case catalog, quantity(Animal), manual(Animal), history(Animal), details(UUID)
        var id: String {
            switch self {
            case .catalog: "catalog"
            case .quantity: "quantity"
            case .manual: "manual"
            case .history: "history"
            case .details: "details"
            }
        }
    }

    var body: some View {
        let plan = index.map { FishPlan(animals: animals, index: $0) }
        AquaPage {
            PageHeading(title: "Peixes do aquário")
            if usesFreshwaterCatalog {
                if let plan, !plan.rows.isEmpty {
                    FishPlanSummary(goals: plan.goals)
                }
                if index == nil { ProgressView("Carregando catálogo…") }
            }
            if animals.isEmpty {
                EmptyCard(title: "Nenhum peixe selecionado", icon: "fish",
                          detail: "Adicione o primeiro peixe para definir as metas da água.")
            } else {
                if let plan {
                    planSection("Faixas em comum", rows: plan.rows.filter { $0.conflicts.isEmpty && $0.missing.isEmpty })
                    planSection("Dados pendentes", rows: plan.rows.filter { $0.conflicts.isEmpty && !$0.missing.isEmpty })
                    planSection("Incompatíveis", rows: plan.rows.filter { !$0.conflicts.isEmpty })
                }
                let other = animals.filter { animal in plan?.rows.contains { $0.animal.id == animal.id } != true }
                if !other.isEmpty {
                    SectionHeading(title: usesFreshwaterCatalog ? "Outros na fauna" : "Grupos cadastrados")
                    ForEach(other) { animalRow($0) }
                }
            }

        }
        .navigationTitle(liveTankID == nil ? "Escolher peixes" : "Fauna")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if usesFreshwaterCatalog && liveTankID != nil {
                    Menu {
                        Button("Adicionar peixe", systemImage: "fish") { sheet = .catalog }
                            .disabled(index == nil)
                        Button("Adicionar outra fauna", systemImage: "plus") { sheet = .manual(Animal()) }
                    } label: {
                        Label("Adicionar fauna", systemImage: "plus").labelStyle(.iconOnly)
                    }
                } else if usesFreshwaterCatalog {
                    Button("Adicionar peixe", systemImage: "plus") { sheet = .catalog }
                        .labelStyle(.iconOnly)
                        .disabled(index == nil)
                } else if liveTankID != nil {
                    Button("Adicionar fauna", systemImage: "plus") { sheet = .manual(Animal()) }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .task {
            guard usesFreshwaterCatalog, index == nil else { return }
            index = await FishReferenceIndex.bundled.value
        }
        .sheet(item: $sheet) { action in
            switch action {
            case .catalog:
                TankFishCatalog(currentTank: { tank }) { tank = $0 }
            case .quantity(let animal):
                FishPlanQuantity(name: animal.name, initial: animal.planned, minimum: 0) { quantity in
                    var updated = animal
                    updated.planned = quantity
                    save(updated)
                }
            case .manual(let animal):
                AnimalEditor(animal: animal, onSave: save)
            case .history(let animal):
                FishMovementHistory(animal: animal, onSave: save)
            case .details(let id):
                NavigationStack {
                    if let animal = animals.first(where: { $0.id == id }) {
                        Group {
                            if let fish = index?.entry(for: animal) {
                                fish.details(planned: animal.planned,
                                             conflicts: plan?.rows.first { $0.animal.id == id }?.conflicts ?? [],
                                             animal: liveTankID == nil ? nil : animal,
                                             onMovement: save) { quantity in
                                    var updated = animal
                                    updated.planned = quantity
                                    updated.catalogSpeciesID = fish.id
                                    save(updated)
                                }
                            } else {
                                FishGroupDetails(animal: animal, allowsMovements: liveTankID != nil, onSave: save)
                            }
                        }
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Concluir") { sheet = nil }
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog("Remover da seleção?", isPresented: Binding(
            get: { removal != nil }, set: { if !$0 { removal = nil } }
        ), titleVisibility: .visible, presenting: removal) { animal in
            Button("Remover \(animal.name)", role: .destructive) {
                remove(animal.id)
            }
        } message: { animal in
            if !animal.lots.isEmpty { Text("O histórico de movimentações também será removido.") }
        }
    }

    private func remove(_ id: UUID) {
        Task { @MainActor in
            if usesFreshwaterCatalog, index == nil {
                index = await FishReferenceIndex.bundled.value
            }
            update(animals.filter { $0.id != id })
        }
    }

    private func update(_ animals: [Animal]) {
        var updated = tank
        updated.animals = animals
        updated.refreshFishGoals(using: index)
        tank = updated
    }

    private func save(_ animal: Animal) {
        var updated = animals
        if let position = updated.firstIndex(where: { $0.id == animal.id }) { updated[position] = animal }
        else { updated.append(animal) }
        update(updated)
    }

    @ViewBuilder
    private func planSection(_ title: String, rows: [FishPlan.Row]) -> some View {
        if !rows.isEmpty {
            SectionHeading(title: title)
            ForEach(rows, id: \.animal.id) { row in
                animalRow(row.animal, conflicts: row.conflicts, missing: row.missing)
            }
        }
    }

    private func animalRow(_ animal: Animal, conflicts: [String] = [], missing: [Parameter] = []) -> some View {
        AquaCard(padding: 14, fill: conflicts.isEmpty ? AquaTheme.surface : AquaTheme.warmTint, radius: AquaTheme.cardRadius) {
            HStack(alignment: .top, spacing: 10) {
                Button { sheet = .details(animal.id) } label: {
                    animalSummary(animal, conflicts: conflicts, missing: missing)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abre os dados de \(animal.name)")
                .accessibilityIdentifier("fauna-group-\(animal.name)")
                Menu {
                    Button("Editar quantidade", systemImage: "number") { sheet = .quantity(animal) }
                    if liveTankID != nil {
                        if !animal.lots.isEmpty {
                            Button("Histórico de movimentações", systemImage: "clock") { sheet = .history(animal) }
                        }
                        if animal.catalogSpeciesID == nil {
                            Button("Editar identificação", systemImage: "pencil") { sheet = .manual(animal) }
                        }
                    }
                    Button("Remover", systemImage: "trash", role: .destructive) { removal = animal }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3).foregroundStyle(AquaTheme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Ações de \(animal.name)")
            }
        }
    }

    private func animalSummary(_ animal: Animal, conflicts: [String], missing: [Parameter]) -> some View {
        HStack(alignment: .top, spacing: 10) {
            AquaIcon(symbol: animal.kind == .fish ? "fish" : "leaf").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(animal.name).font(.headline)
                Text(liveTankID == nil ? "\(animal.planned) planejados" :
                        "\(animal.planned) planejados · \(animal.current) no aquário")
                    .font(.subheadline).foregroundStyle(AquaTheme.muted)
                ForEach(Array(conflicts.enumerated()), id: \.offset) { _, conflict in
                    Label(conflict, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(AquaTheme.warning)
                }
                if conflicts.isEmpty, !missing.isEmpty {
                    Text("Sem dados de " + missing.map(\.rawValue).joined(separator: ", "))
                        .font(.caption).foregroundStyle(AquaTheme.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct FishGroupDetails: View {
    let animal: Animal
    let allowsMovements: Bool
    let onSave: (Animal) -> Void
    @State private var editing = false
    @State private var movement: Lot?

    var body: some View {
        AquaPage {
            PageHeading(title: animal.name, detail: animal.kind.rawValue)
            AquaCard {
                VStack(alignment: .leading, spacing: 10) {
                    DetailRow(title: "Planejados", value: String(animal.planned))
                    if allowsMovements {
                        DetailRow(title: "No aquário", value: String(animal.current))
                    }
                    if !animal.notes.trimmed.isEmpty {
                        Text(animal.notes).font(.subheadline).foregroundStyle(AquaTheme.muted)
                    }
                }
            }
            Button("Editar grupo", systemImage: "pencil") { editing = true }
                .buttonStyle(AquaActionStyle(prominent: false))

            if allowsMovements, !animal.lots.isEmpty {
                SectionHeading(title: "Movimentações")
                ForEach(animal.lots.sorted { $0.date > $1.date }) { lot in
                    Button { movement = lot } label: {
                        AquaCard(padding: 14) {
                            SummaryTile(title: "\(lot.movement.rawValue) · \(lot.amount)", subtitle: shortDate(lot.date),
                                        detail: lot.notes, icon: "arrow.left.arrow.right")
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("Fauna")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if allowsMovements {
                    Button("Registrar movimentação", systemImage: "plus") { movement = Lot() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .sheet(isPresented: $editing) { AnimalEditor(animal: animal, onSave: onSave) }
        .sheet(item: $movement) { lot in LotEditor(animal: animal, lot: lot, onSave: onSave) }
    }
}

private struct FishMovementHistory: View {
    @Environment(\.dismiss) private var dismiss
    @State var animal: Animal
    let onSave: (Animal) -> Void
    @State private var movement: Lot?

    var body: some View {
        NavigationStack {
            AquaPage {
                ForEach(animal.lots.sorted { $0.date > $1.date }) { lot in
                    Button { movement = lot } label: {
                        SummaryTile(title: "\(lot.movement.rawValue) · \(lot.amount)", subtitle: shortDate(lot.date),
                                    detail: lot.notes, icon: "arrow.left.arrow.right")
                    }.buttonStyle(.plain)
                    Divider()
                }
            }
            .navigationTitle("Movimentações").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Concluir") { dismiss() } } }
            .sheet(item: $movement) { lot in
                LotEditor(animal: animal, lot: lot) { updated in
                    animal = updated
                    onSave(updated)
                }
            }
        }
    }
}

private struct FishPlanQuantity: View {
    let name: String
    let initial: Int
    let minimum: Int
    let save: (Int) -> Void
    @State private var quantity = ""

    var body: some View {
        let amount = Int(quantity.trimmed)
        EditorShell(title: "Quantidade planejada", valid: amount.map { (minimum...1_000_000).contains($0) } == true, save: {
            if let amount { save(amount) }
        }) {
            AquaGroup(title: name, fill: AquaTheme.tint) {
                EditorField(title: "Quantidade") { TextField("Quantidade", text: $quantity).keyboardType(.numberPad) }
            }
        }.onAppear { quantity = String(initial) }
    }
}


private struct FishPlanEntry {
    let name: String
    let fish: OfflineFishSpecies?

    func range(_ parameter: Parameter) -> ClosedRange<Double>? {
        fish?.planningRange(parameter)
    }

    func conflicts(with other: FishPlanEntry) -> [String] {
        Parameter.fishPlanningParameters.compactMap { parameter -> String? in
            guard let left = range(parameter), let right = other.range(parameter),
                  FishWaterRanges.overlap(left, right) == nil else { return nil }
            func label(_ bounds: ClosedRange<Double>) -> String {
                ComparisonRange(min: bounds.lowerBound, max: bounds.upperBound).label(unit: parameter.unit)
            }
            return "\(parameter.rawValue): \(name) (\(label(left))) × \(other.name) (\(label(right)))"
        }
    }
}

private struct FishPlan {
    struct Row {
        let animal: Animal
        let conflicts: [String]
        let missing: [Parameter]
    }

    private(set) var rows: [Row] = []
    private(set) var accepted: [FishPlanEntry] = []
    private(set) var goals: [Parameter: ComparisonRange] = [:]

    init(animals: [Animal], index: FishReferenceIndex) {
        for animal in animals where animal.contributesToFishPlan {
            let entry = FishPlanEntry(name: animal.name, fish: index.entry(for: animal))
            let conflicts = accepted.flatMap { entry.conflicts(with: $0) }
            let missing = Parameter.fishPlanningParameters.filter { entry.range($0) == nil }
            rows.append(Row(animal: animal, conflicts: conflicts, missing: missing))

            guard conflicts.isEmpty else { continue }
            if missing.count < Parameter.fishPlanningParameters.count { accepted.append(entry) }
            for parameter in Parameter.fishPlanningParameters {
                guard let range = entry.range(parameter) else { continue }
                let common = goals[parameter]?.bounds.flatMap { FishWaterRanges.overlap($0, range) } ?? range
                goals[parameter] = ComparisonRange(min: common.lowerBound, max: common.upperBound)
            }
        }
    }
}

extension Tank {
    mutating func refreshFishGoals(using index: FishReferenceIndex?) {
        guard kind == .fresh else { return }
        if !animals.contains(where: \.contributesToFishPlan) {
            applyFishPlanGoals([:])
        } else if let index, !index.byID.isEmpty {
            applyFishPlanGoals(FishPlan(animals: animals, index: index).goals)
        }
    }
}

private struct FishPlanSummary: View {
    let goals: [Parameter: ComparisonRange]

    var body: some View {
        AquaGroup(title: "Metas da água") {
            ForEach(Parameter.fishPlanningParameters) { parameter in
                if parameter != Parameter.fishPlanningParameters.first { Divider() }
                metric(parameter, text: goals[parameter]?.label(unit: parameter.unit) ?? "Sem dados")
            }
        }
    }

    private func metric(_ parameter: Parameter, text: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(parameter.rawValue).foregroundStyle(AquaTheme.muted)
                Spacer(minLength: 12)
                Text(text).fontWeight(.semibold).fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(parameter.rawValue).foregroundStyle(AquaTheme.muted)
                Text(text).fontWeight(.semibold)
            }
        }
        .font(.subheadline).foregroundStyle(AquaTheme.ink)
        .accessibilityElement(children: .combine)
    }
}
