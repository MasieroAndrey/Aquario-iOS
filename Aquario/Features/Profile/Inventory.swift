import SwiftUI

struct InventoryScreen: View {
    @Environment(TankStore.self) private var store
    let tankID: UUID
    let category: InventoryCategory
    @State private var item: Item?
    @State private var removal: Item?
    @State private var confirmRemoval = false
    @State private var error: String?

    var body: some View {
        let items = store.tanks.first { $0.id == tankID }?.inventory.filter { category.includes($0.kind) } ?? []
        Group {
            if items.isEmpty {
                AquaPage { emptyInventory }
            } else {
                List {
                    ForEach(items) { entry in
                        Button { item = entry } label: {
                            AquaCard(padding: 14, radius: AquaTheme.cardRadius) {
                                InventoryRow(item: entry, category: category)
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: AquaTheme.cardRadius)
                                    .strokeBorder(AquaTheme.border)
                                    .allowsHitTesting(false)
                            }
                            .contentShape(RoundedRectangle(cornerRadius: AquaTheme.cardRadius))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Abre a edição do item")
                        .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Remover", systemImage: "trash", role: .destructive) {
                                removal = entry
                                confirmRemoval = true
                            }
                        }
                        .accessibilityAction(named: Text("Remover")) {
                            removal = entry
                            confirmRemoval = true
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(AquaTheme.background)
            }
        }
        .foregroundStyle(AquaTheme.ink)
        .navigationTitle(category.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(category.addTitle, systemImage: "plus", action: addItem)
                    .labelStyle(.iconOnly)
            }
        }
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

    private var emptyInventory: some View {
        AquaCard(padding: 22, fill: AquaTheme.tint, radius: 24) {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: category.icon)
                    .font(.system(.title, weight: .semibold))
                    .foregroundStyle(AquaTheme.accent)
                    .frame(width: 58, height: 58)
                    .background(AquaTheme.surface, in: RoundedRectangle(cornerRadius: AquaTheme.cardRadius))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Text(category.emptyTitle)
                        .font(AquaTheme.title(.title2))
                        .accessibilityAddTraits(.isHeader)
                    Text(category.emptyDetail)
                        .font(.subheadline)
                        .foregroundStyle(AquaTheme.muted)
                }
                .fixedSize(horizontal: false, vertical: true)

            }
        }
    }

    private func addItem() {
        item = Item(kind: category.defaultKind)
    }
}

private struct InventoryRow: View {
    let item: Item
    let category: InventoryCategory

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.headline)
                if category != .plants {
                    Text(item.kind.rawValue)
                        .font(.subheadline)
                        .foregroundStyle(AquaTheme.accent)
                }
                if let specification {
                    Text(specification).font(.caption).foregroundStyle(AquaTheme.muted)
                }
                if !item.notes.trimmed.isEmpty {
                    Text(item.notes).font(.caption).foregroundStyle(AquaTheme.muted).lineLimit(2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AquaTheme.muted)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let data = item.photo, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(.rect(cornerRadius: AquaTheme.controlRadius))
                .accessibilityHidden(true)
        } else {
            Image(systemName: category.icon)
                .font(.title3)
                .foregroundStyle(AquaTheme.accent)
                .frame(width: 52, height: 52)
                .background(AquaTheme.tint, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
                .accessibilityHidden(true)
        }
    }

    private var specification: String? {
        switch item.kind {
        case .filter:
            if let flow = item.actualFlow { return "\(decimal(flow)) L/h medidos" }
            if let flow = item.nominalFlow { return "\(decimal(flow)) L/h nominais" }
            return nil
        case .light:
            return item.lightHours.map { "\(decimal($0)) h de fotoperíodo" }
        default:
            return nil
        }
    }
}

struct ItemEditor: View {
    @State private var item: Item
    let onSave: (Item) throws -> Void
    @State private var loading = false
    @State private var nominal: String
    @State private var actual: String
    @State private var hours: String

    init(item: Item, onSave: @escaping (Item) throws -> Void) {
        self.onSave = onSave
        _item = State(initialValue: item)
        _nominal = State(initialValue: item.nominalFlow.map(decimal) ?? "")
        _actual = State(initialValue: item.actualFlow.map(decimal) ?? "")
        _hours = State(initialValue: item.lightHours.map(decimal) ?? "")
    }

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
            AquaGroup(title: "Identificação") {
                EditorField(title: "Nome") {
                    TextField("Nome", text: $item.name, prompt: Text("Digite o nome do item"))
                }
                ChoiceField(title: "Categoria", selection: $item.kind, options: ItemKind.allCases)
            }
            if item.kind == .filter {
                AquaGroup(title: "Filtragem", fill: AquaTheme.tint) {
                    EditorFieldPair {
                        EditorField(title: "Vazão nominal · L/h") {
                            DecimalField(title: "Vazão nominal (L/h)", value: $nominal, prompt: "Opcional")
                        }
                        EditorField(title: "Vazão medida · L/h") {
                            DecimalField(title: "Vazão medida (L/h)", value: $actual, prompt: "Opcional")
                        }
                    }
                }
            }
            if item.kind == .light {
                AquaGroup(title: "Iluminação", fill: AquaTheme.tint) {
                    EditorField(title: "Fotoperíodo · horas") { DecimalField(title: "Fotoperíodo (horas)", value: $hours) }
                }
            }
            AquaGroup(title: "Foto e observações") {
                PhotoField(title: item.photo == nil ? "Adicionar foto" : "Trocar foto", data: $item.photo, loading: $loading)
                    .frame(minHeight: 44, alignment: .leading)
                Divider()
                EditorField(title: "Observações") { NotesField(value: $item.notes) }
            }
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
    var addTitle: String {
        switch self {
        case .plants: "Adicionar planta"
        case .equipment: "Adicionar equipamento"
        case .supplies: "Adicionar produto ou material"
        }
    }

    var emptyTitle: String {
        switch self {
        case .plants: "Nenhuma planta cadastrada"
        case .equipment: "Nenhum equipamento cadastrado"
        case .supplies: "Nenhum produto ou material cadastrado"
        }
    }

    var emptyDetail: String {
        switch self {
        case .plants: "Registre as espécies do aquário com fotos e anotações."
        case .equipment: "Cadastre filtros, luminárias e outros equipamentos. Você pode anotar a vazão e o fotoperíodo."
        case .supplies: "Registre o substrato, os itens de montagem e os produtos que você usa no aquário."
        }
    }

    func includes(_ kind: ItemKind) -> Bool {
        switch self {
        case .plants: return kind == .plant
        case .equipment: return [.equipment, .filter, .light].contains(kind)
        case .supplies: return [.product, .setup].contains(kind)
        }
    }
}
