import SwiftUI

struct ProfileScreen: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(TankStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    @State private var confirmRemoval = false
    @State private var error: String?
    @State private var editingTank = false
    var body: some View {
        AquaPage {
            PageHeading(title: "Ficha do aquário") {
                Button("Editar ficha", systemImage: "pencil") { editingTank = true }
                    .buttonStyle(AquaIconButtonStyle())
            }
            AquaCard(padding: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Label(tank.kind.rawValue, systemImage: "water.waves")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(AquaTheme.accent)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 20) { volumeMetrics }
                        VStack(alignment: .leading, spacing: 12) { volumeMetrics }
                    }
                }
            }
            SectionHeading(title: "Fauna e inventário")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize >= .xxxLarge ? 1 : 2), spacing: 12) {
                NavigationLink {
                    FaunaScreen(tankID: tank.id)
                } label: {
                    DashboardTile(title: "Fauna", icon: "fish", detail: "\(tank.animals.count) grupos",
                                  color: AquaTheme.water, fill: AquaTheme.waterTint)
                }
                NavigationLink {
                    FeedingScreen(tankID: tank.id)
                } label: {
                    DashboardTile(title: "Alimentação", icon: "fork.knife", detail: "Rações e horários",
                                  color: AquaTheme.warning, fill: AquaTheme.warmTint)
                }
                ForEach(InventoryCategory.allCases, id: \.self) { category in
                    NavigationLink {
                        InventoryScreen(tankID: tank.id, category: category)
                    } label: {
                        DashboardTile(title: category.rawValue, icon: category.icon,
                                  detail: "\(tank.inventory.filter { category.includes($0.kind) }.count) itens",
                                  fill: category == .plants ? AquaTheme.tint : AquaTheme.surface)
                    }
                }
            }.buttonStyle(.plain)
            if tank.kind == .fresh {
                FishSuggestions(tank: tank)
            }
            Button("Remover aquário", systemImage: "trash", role: .destructive) {
                confirmRemoval = true
            }.font(.subheadline)
        }
        .confirmationDialog("Remover \(tank.name)?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Remover aquário", role: .destructive) {
                do {
                    try store.remove(tank.id)
                    dismiss()
                } catch {
                    self.error = error.localizedDescription
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Os testes, tarefas, fotos e demais registros deste aquário serão apagados.")
        }
        .errorAlert($error)
        .sheet(isPresented: $editingTank) {
            TankEditor(tank: tank) { try store.save($0) }
        }
    }

    @ViewBuilder private var volumeMetrics: some View {
        volumeMetric("Volume bruto", liters: tank.gross)
        if let net = tank.net { volumeMetric("Volume útil", liters: net) }
    }

    private func volumeMetric(_ title: String, liters: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(decimal(liters)) L").font(AquaTheme.title(.title)).monospacedDigit()
            Text(title).font(.caption.weight(.medium)).foregroundStyle(AquaTheme.muted)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(decimal(liters)) litros")
    }
}

struct FaunaScreen: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    @State private var animal: Animal?
    @State private var movement: MovementSelection?
    @State private var error: String?

    private struct MovementSelection: Identifiable {
        let animal: Animal
        var lot = Lot()
        var id: UUID { lot.id }
    }

    var body: some View {
        let tank = store.tanks.first { $0.id == tankID }
        List {
            Section {
                if tank?.kind == .fresh {
                    NavigationLink("Catálogo de peixes") { FishCatalog(tankID: tankID) }
                }
                Button("Cadastrar grupo", systemImage: "plus") { animal = Animal() }
            }
            Section("Grupos") {
                if tank?.animals.isEmpty == true {
                    Text("Nenhum grupo cadastrado.").foregroundStyle(.secondary)
                }
                ForEach(tank?.animals ?? []) { entry in
                    FaunaRow(animal: entry, edit: { animal = entry }, addLot: {
                        movement = MovementSelection(animal: entry)
                    }, editLot: { lot in
                        movement = MovementSelection(animal: entry, lot: lot)
                    }, remove: {
                        do { try store.update(tankID) { $0.animals.removeAll { $0.id == entry.id } } }
                        catch { self.error = error.localizedDescription }
                    })
                }
            }
        }
        .scrollContentBackground(.hidden).background(AquaTheme.background)
        .navigationTitle("Fauna")
        .sheet(item: $animal) { entry in
            AnimalEditor(animal: entry) { revised in
                try store.update(tankID) { current in
                    if let index = current.animals.firstIndex(where: { $0.id == revised.id }) { current.animals[index] = revised }
                    else { current.animals.append(revised) }
                }
            }
        }
        .sheet(item: $movement) { selection in
            LotEditor(animal: selection.animal, lot: selection.lot) { revised in
                try store.update(tankID) { current in
                    if let index = current.animals.firstIndex(where: { $0.id == revised.id }) { current.animals[index] = revised }
                }
            }
        }
        .errorAlert($error)
    }
}

private struct InventoryScreen: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    let category: InventoryCategory
    @State private var item: Item?
    @State private var removal: Item?
    @State private var confirmRemoval = false
    @State private var error: String?

    var body: some View {
        let items = store.tanks.first { $0.id == tankID }?.inventory.filter { category.includes($0.kind) } ?? []
        List {
            Button("Cadastrar item", systemImage: "plus") { item = Item(kind: category.defaultKind) }
            if items.isEmpty {
                Text("Nenhum item cadastrado.").foregroundStyle(.secondary)
            }
            ForEach(items) { entry in
                Button { item = entry } label: { InventoryRow(item: entry) }.buttonStyle(.plain)
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Remover", systemImage: "trash", role: .destructive) {
                            removal = entry
                            confirmRemoval = true
                        }
                    }
            }
        }
        .scrollContentBackground(.hidden).background(AquaTheme.background)
        .navigationTitle(category.rawValue)
        .sheet(item: $item) { entry in
            ItemEditor(item: entry) { revised in
                try store.update(tankID) { current in
                    if let index = current.inventory.firstIndex(where: { $0.id == revised.id }) { current.inventory[index] = revised }
                    else { current.inventory.append(revised) }
                }
            }
        }
        .alert("Remover item?", isPresented: $confirmRemoval, presenting: removal) { entry in
            Button("Remover", role: .destructive) {
                do { try store.update(tankID) { $0.inventory.removeAll { $0.id == entry.id } } }
                catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { entry in
            Text(entry.name)
        }
        .errorAlert($error)
    }
}

struct FaunaRow: View {
    var animal: Animal
    var edit: () -> Void
    var addLot: () -> Void
    var editLot: (Lot) -> Void
    var remove: () -> Void
    @State private var confirmRemoval = false
    var body: some View {
        DisclosureGroup {
            if !animal.notes.isEmpty { Text(animal.notes).foregroundStyle(.secondary) }
            Button("Registrar lote", systemImage: "plus", action: addLot)
            Button("Editar grupo", systemImage: "pencil", action: edit)
            Button("Remover grupo", systemImage: "trash", role: .destructive) { confirmRemoval = true }
            ForEach(animal.lots.sorted { $0.date > $1.date }) { lot in
                Button { editLot(lot) } label: {
                    SummaryTile(title: "\(lot.movement.rawValue) · \(lot.amount)", subtitle: shortDate(lot.date),
                                detail: lot.notes, icon: "list.bullet")
                }.buttonStyle(.plain)
            }
        } label: {
            SummaryTile(title: animal.name,
                        subtitle: animal.provisional ? "\(animal.kind.rawValue) · Identificação provisória" : animal.kind.rawValue,
                        detail: "\(animal.planned) planejados · \(animal.current) no aquário", icon: "fish")
        }
        .confirmationDialog("Remover \(animal.name)?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Remover", role: .destructive, action: remove)
            Button("Cancelar", role: .cancel) {}
        } message: { Text("O histórico deste grupo também será removido.") }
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
            TextField("Nome", text: $animal.name)
            ChoiceField(title: "Categoria", selection: $animal.kind, options: FaunaKind.allCases)
            TextField("Quantidade planejada", text: $planned).keyboardType(.numberPad)
            Toggle("Identificação provisória", isOn: $animal.provisional)
            NotesField(value: $animal.notes)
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
            ChoiceField(title: "Movimentação", selection: $lot.movement, options: Movement.allCases)
            DatePicker("Data e hora", selection: $lot.date, in: ...Date())
            TextField("Quantidade", text: $amount).keyboardType(.numberPad)
            NotesField(value: $lot.notes)
            if !candidate.validHistory {
                Label("Esta movimentação deixaria o histórico com quantidade negativa.", systemImage: "exclamationmark.circle")
            }
            if exceeds {
                Toggle("Confirmar quantidade acima do planejado", isOn: $confirmed)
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

struct ItemPhoto: View {
    var data: Data?
    var size: CGFloat
    var body: some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityLabel("Foto do item")
        }
    }
}

struct InventoryRow: View {
    var item: Item
    var body: some View {
        HStack(spacing: 12) {
            if item.photo != nil {
                ItemPhoto(data: item.photo, size: 52)
            } else {
                AquaIcon(symbol: item.kind == .plant ? "leaf" : "shippingbox")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.headline)
                Text(item.kind.rawValue).font(.subheadline).foregroundStyle(.secondary)
                if !item.notes.isEmpty {
                    Text(item.notes).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.accent)
        }.padding(.vertical, 5)
    }
}

struct ItemEditor: View {
    @State var item: Item
    var onSave: (Item) throws -> Void
    @State private var loading = false
    @State private var nominal = ""
    @State private var actual = ""
    @State private var hours = ""
    private var valid: Bool {
        guard !loading, !item.name.trimmed.isEmpty else { return false }
        switch item.kind {
        case .filter: return [nominal, actual].allSatisfy { $0.isEmpty || $0.numeric.map { $0 >= 0 } == true }
        case .light: return hours.isEmpty || hours.numeric.map { (0...24).contains($0) } == true
        default: return true
        }
    }
    var body: some View {
        EditorShell(title: "Item do inventário", valid: valid, save: {
            item.name = item.name.trimmed
            item.nominalFlow = item.kind == .filter ? nominal.numeric : nil
            item.actualFlow = item.kind == .filter ? actual.numeric : nil
            item.lightHours = item.kind == .light ? hours.numeric : nil
            try onSave(item)
        }) {
            TextField("Nome", text: $item.name)
            ChoiceField(title: "Categoria", selection: $item.kind, options: ItemKind.allCases)
            if item.kind == .filter {
                DecimalField(title: "Vazão nominal (L/h)", value: $nominal)
                DecimalField(title: "Vazão medida (L/h)", value: $actual)
            }
            if item.kind == .light { DecimalField(title: "Fotoperíodo (horas)", value: $hours) }
            NotesField(value: $item.notes)
            Section("Foto") {
                PhotoField(title: "Escolher foto", data: $item.photo, loading: $loading)
            }
        }
        .onAppear {
            nominal = item.nominalFlow.map(decimal) ?? ""
            actual = item.actualFlow.map(decimal) ?? ""
            hours = item.lightHours.map(decimal) ?? ""
        }
    }
}

enum InventoryCategory: String, CaseIterable {
    case plants = "Plantas", equipment = "Equipamentos", supplies = "Produtos e montagem"
    var defaultKind: ItemKind {
        switch self { case .plants: return .plant; case .equipment: return .equipment; case .supplies: return .product }
    }
    var icon: String {
        switch self { case .plants: return "leaf"; case .equipment: return "gearshape"; case .supplies: return "shippingbox" }
    }
    func includes(_ kind: ItemKind) -> Bool {
        switch self {
        case .plants: return kind == .plant
        case .equipment: return [.equipment, .filter, .light].contains(kind)
        case .supplies: return [.product, .setup].contains(kind)
        }
    }
}


private struct FishExample: Identifiable {
    let name: String
    let scientific: String
    let aliases: [String]
    let temperature: ClosedRange<Double>
    let ph: ClosedRange<Double>
    let kh: ClosedRange<Double>
    var id: String { name }
}

private let fishExamples: [FishExample] = [
    FishExample(name: "Acará-bandeira", scientific: "Pterophyllum scalare", aliases: ["escalar", "bandeira"], temperature: 24...30, ph: 6...7.5, kh: 1...5),
    FishExample(name: "Rodóstomo", scientific: "Hemigrammus bleheri", aliases: ["rodostomus"], temperature: 24...28, ph: 5.5...7, kh: 1...5),
    FishExample(name: "Ramirezi", scientific: "Mikrogeophagus ramirezi", aliases: ["ram"], temperature: 26...30, ph: 5...7, kh: 0...4)
]

private struct FishCatalog: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    @State private var search = ""
    private var results: [FishExample] {
        guard !search.trimmed.isEmpty else { return fishExamples }
        return fishExamples.filter { fish in
            ([fish.name, fish.scientific] + fish.aliases).contains {
                $0.localizedStandardContains(search.trimmed)
            }
        }
    }
    var body: some View {
        List {
            Section {
                Text("Catálogo de exemplo. Confira as faixas antes de usá-las.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Peixes") {
                ForEach(results) { fish in
                    NavigationLink {
                        FishDetails(fish: fish, tankID: tankID)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(fish.name).font(.headline)
                            Text(fish.scientific).font(.subheadline.italic()).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }
                }
                if results.isEmpty {
                    Text("Nenhuma espécie encontrada. Você pode cadastrar um grupo com outro nome.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .searchable(text: $search, prompt: "Nome popular ou científico")
        .navigationTitle("Espécies")
    }
}

private struct FishDetails: View {
    @Environment(TankStore.self) private var store
    let fish: FishExample
    let tankID: UUID
    @State private var error: String?
    private var added: Bool {
        store.tanks.first(where: { $0.id == tankID })?.animals.contains(where: { $0.name == fish.name }) == true
    }
    var body: some View {
        AquaPage {
            VStack(alignment: .leading, spacing: 6) {
                Text(fish.name).font(.largeTitle.bold())
                Text(fish.scientific).font(.title3.italic()).foregroundStyle(.secondary)
            }
            AquaCard {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading(title: "Parâmetros de exemplo")
                    DetailRow(title: "Temperatura", value: "\(decimal(fish.temperature.lowerBound))–\(decimal(fish.temperature.upperBound)) °C")
                    DetailRow(title: "pH", value: "\(decimal(fish.ph.lowerBound))–\(decimal(fish.ph.upperBound))")
                    DetailRow(title: "KH", value: "\(decimal(fish.kh.lowerBound))–\(decimal(fish.kh.upperBound)) °dKH")
                    Text("Valores ilustrativos. Confirme os parâmetros para a espécie.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Button(added ? "Adicionado ao aquário" : "Adicionar ao aquário", systemImage: added ? "checkmark" : "plus") {
                do {
                    try store.update(tankID) { tank in
                        if !tank.animals.contains(where: { $0.name == fish.name }) {
                            tank.animals.append(Animal(name: fish.name))
                        }
                    }
                } catch { self.error = error.localizedDescription }
            }.buttonStyle(.borderedProminent).disabled(added)
            Text("Depois, registre a quantidade na ficha de fauna.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .navigationTitle("Espécie").navigationBarTitleDisplayMode(.inline)
        .errorAlert($error)
    }
}

private struct FishSuggestions: View {
    let tank: Tank
    private var selected: [FishExample] {
        fishExamples.filter { fish in tank.animals.contains { $0.name == fish.name } }
    }
    var body: some View {
        if !selected.isEmpty {
            AquaCard {
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeading(title: "Faixas em comum", detail: "Exemplo baseado nos peixes do catálogo")
                    range("Temperatura", values: selected.map(\.temperature), unit: "°C")
                    range("pH", values: selected.map(\.ph), unit: "")
                    range("KH", values: selected.map(\.kh), unit: "°dKH")
                    Text("Faixas ilustrativas. Confirme os valores para cada espécie.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
    private func range(_ title: String, values: [ClosedRange<Double>], unit: String) -> some View {
        let lower = values.map(\.lowerBound).max() ?? 0
        let upper = values.map(\.upperBound).min() ?? 0
        return DetailRow(title: title, value: lower <= upper ? "\(decimal(lower))–\(decimal(upper)) \(unit)" : "Sem faixa em comum")
    }
}

private struct FeedingScreen: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    @State private var editing: RoutineTask?
    @State private var removal: RoutineTask?
    @State private var confirmRemoval = false
    @State private var error: String?
    var body: some View {
        let tank = store.tanks.first { $0.id == tankID }
        let tasks = tank?.tasks.filter { $0.kind == .feed }.sorted { $0.due < $1.due } ?? []
        List {
            Button("Adicionar ração e horário", systemImage: "plus") {
                editing = RoutineTask(kind: .feed, rule: .weekly)
            }
            if tasks.isEmpty { Text("Nenhuma alimentação cadastrada.").foregroundStyle(.secondary) }
            ForEach(tasks) { task in
                Button {
                    editing = task
                } label: {
                    SummaryTile(title: task.title, subtitle: shortDate(task.due),
                                detail: task.draft ? "Rascunho" : (task.finished ? "Concluída" : task.rule.rawValue), icon: "fork.knife")
                }.buttonStyle(.plain)
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Remover", systemImage: "trash", role: .destructive) {
                            removal = task
                            confirmRemoval = true
                        }
                    }
            }
        }
        .scrollContentBackground(.hidden).background(AquaTheme.background)
        .navigationTitle("Alimentação")
        .sheet(item: $editing) { task in
            TaskEditor(task: task, parameters: tank?.parameters ?? Parameter.allCases, kinds: [.feed]) { updated in
                try store.update(tankID) { tank in
                    if let index = tank.tasks.firstIndex(where: { $0.id == updated.id }) { tank.tasks[index] = updated }
                    else { tank.tasks.append(updated) }
                }
            }
        }
        .alert("Remover horário de alimentação?", isPresented: $confirmRemoval, presenting: removal) { task in
            Button("Remover", role: .destructive) {
                do { try store.update(tankID) { $0.tasks.removeAll { $0.id == task.id } } }
                catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { task in
            Text(task.title)
        }
        .errorAlert($error)
    }
}
