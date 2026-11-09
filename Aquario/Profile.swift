import SwiftUI
import PhotosUI

struct ProfileScreen: View {
    @Environment(TankStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    @State private var confirmRemoval = false
    @State private var error: String?
    @State private var editingTank = false
    @State private var animal: Animal?
    @State private var item: Item?
    @State private var lotAnimal: Animal?
    @State private var lot: Lot?
    var body: some View {
        List {
            Section("Aquário") {
                DetailRow(title: "Tipo", value: tank.kind.rawValue)
                DetailRow(title: "Volume bruto", value: "\(decimal(tank.gross)) L")
                DetailRow(title: "Volume real", value: tank.net.map { "\(decimal($0)) L" } ?? "A medir")
                Button("Editar ficha", systemImage: "pencil") { editingTank = true }
            }
            Section {
                Button("Remover aquário", systemImage: "trash", role: .destructive) {
                    confirmRemoval = true
                }
            }
            Section("Coleções") {
                NavigationLink {
                    List {
                    Section("Fauna") {
                Button("Cadastrar grupo", systemImage: "plus") { animal = Animal() }
                ForEach(tank.animals) { entry in
                    FaunaRow(animal: entry, edit: { animal = entry }, addLot: {
                        lot = nil
                        lotAnimal = entry
                    }, editLot: { existing in
                        lot = existing
                        lotAnimal = entry
                    })
                }
            }
                    }.navigationTitle("Fauna")
                } label: { SummaryTile(title: "Fauna", subtitle: "\(tank.animals.count) grupos", detail: "Planejamento e introduções", icon: "fish") }
                ForEach(InventoryCategory.allCases, id: \.self) { category in
                    NavigationLink {
                        List {
                            Button("Cadastrar item", systemImage: "plus") { item = Item(kind: category.defaultKind) }
                            ForEach(tank.inventory.filter { category.includes($0.kind) }) { entry in
                                Button { item = entry } label: { InventoryRow(item: entry) }.buttonStyle(.plain)
                            }
                        }.navigationTitle(category.rawValue)
                    } label: {
                        SummaryTile(title: category.rawValue, subtitle: "\(tank.inventory.filter { category.includes($0.kind) }.count) itens",
                                    detail: "", icon: category.icon)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden).background(AquaTheme.background)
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
        .sheet(item: $animal) { entry in
            AnimalEditor(animal: entry) { revised in
                try store.update(tank.id) { current in
                    if let index = current.animals.firstIndex(where: { $0.id == revised.id }) { current.animals[index] = revised }
                    else { current.animals.append(revised) }
                }
            }
        }
        .sheet(item: $lotAnimal) { entry in
            LotEditor(animal: entry, lot: lot ?? Lot()) { revised in
                try store.update(tank.id) { current in
                    if let index = current.animals.firstIndex(where: { $0.id == revised.id }) { current.animals[index] = revised }
                }
            }
        }
        .sheet(item: $item) { entry in
            ItemEditor(item: entry) { revised in
                try store.update(tank.id) { current in
                    if let index = current.inventory.firstIndex(where: { $0.id == revised.id }) { current.inventory[index] = revised }
                    else { current.inventory.append(revised) }
                }
            }
        }
    }
}

struct FaunaRow: View {
    var animal: Animal
    var edit: () -> Void
    var addLot: () -> Void
    var editLot: (Lot) -> Void
    var body: some View {
        DisclosureGroup {
            if !animal.notes.isEmpty { Text(animal.notes).foregroundStyle(.secondary) }
            Button("Registrar lote", systemImage: "plus", action: addLot)
            Button("Editar grupo", systemImage: "pencil", action: edit)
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
            ItemPhoto(data: item.photo, size: 52)
            SummaryTile(title: item.name, subtitle: item.kind.rawValue, detail: item.notes, icon: "shippingbox")
        }
    }
}

struct ItemEditor: View {
    @State var item: Item
    var onSave: (Item) throws -> Void
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var photoError: String?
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
                ItemPhoto(data: item.photo, size: 120)
                PhotosPicker(selection: $photo, matching: .images) { Label("Escolher foto", systemImage: "photo") }
                if loading { ProgressView("Carregando foto") }
                if let photoError { Text(photoError).foregroundStyle(.secondary) }
                if item.photo != nil {
                    Button("Remover foto", role: .destructive) { item.photo = nil; photo = nil }
                }
            }
        }
        .onAppear {
            nominal = item.nominalFlow.map(decimal) ?? ""
            actual = item.actualFlow.map(decimal) ?? ""
            hours = item.lightHours.map(decimal) ?? ""
        }
        .task(id: photo) {
            guard let photo else { loading = false; return }
            loading = true
            photoError = nil
            do {
                guard let data = try await photo.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    throw AppError.invalidPhoto
                }
                let ratio = min(1, 1200 / max(image.size.width, image.size.height))
                let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let reduced = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
                guard let jpeg = reduced.jpegData(compressionQuality: 0.8) else { throw AppError.invalidPhoto }
                if !Task.isCancelled { item.photo = jpeg }
            } catch { if !Task.isCancelled { photoError = error.localizedDescription } }
            if !Task.isCancelled { loading = false }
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
