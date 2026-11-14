import SwiftUI
import SwiftData
import UniformTypeIdentifiers

@main struct AquarioApp: App {
    private let startup = Result {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return try TankStore(configuration: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none),
                                 remindersEnabled: false)
        }
        #endif
        return try TankStore()
    }
    @AppStorage("appearance") private var appearance = Appearance.system
    var body: some Scene {
        WindowGroup {
            switch startup {
            case .success(let store):
                AquariumList().environment(store)
                    .tint(AquaTheme.accent)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
                    .preferredColorScheme(appearance.scheme)
            case .failure(let error):
                ContentUnavailableView("Não foi possível abrir os registros", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text(error.localizedDescription))
            }
        }
    }
}

enum Appearance: String, CaseIterable {
    case system = "Sistema", light = "Claro", dark = "Escuro"
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw AppError.invalidBackup }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct AquariumList: View {
    @Environment(TankStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [UUID] = []
    @State private var create = false
    @State private var createdTankID: UUID?
    @State private var settings = false
    @State private var error: String?
    var body: some View {
        NavigationStack(path: $path) {
            AquaPage {
                if store.tanks.isEmpty {
                    AquariumCover(tank: Tank(name: "Seu primeiro aquário"), height: 244, showsTankDetails: false)
                    Text("Acompanhe a água, a fauna e a rotina do seu aquário.")
                        .font(.subheadline).foregroundStyle(AquaTheme.muted)
                    PrimaryAction(title: "Cadastrar primeiro aquário", icon: "plus") { create = true }
                    Button("Usar modelo plantado de 250 L", systemImage: "leaf") {
                        let tank = Tank.template()
                        do { try store.save(tank); path.append(tank.id) } catch { self.error = error.localizedDescription }
                    }
                } else {
                    ForEach(store.tanks) { tank in
                        NavigationLink(value: tank.id) { TankCard(tank: tank) }
                            .buttonStyle(.plain).accessibilityIdentifier("aquarium-\(tank.name)")
                    }
                }
            }
            .navigationTitle("Meus aquários")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(AquaTheme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Ajustes", systemImage: "gearshape") { settings = true }.labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cadastrar aquário", systemImage: "plus") { create = true }.labelStyle(.iconOnly)
                }
            }
            .navigationDestination(for: UUID.self) { TankDestination(id: $0) }
        }
        .sheet(isPresented: $create, onDismiss: {
            guard let id = createdTankID else { return }
            createdTankID = nil
            path.append(id)
        }) {
            TankEditor(tank: Tank()) { tank in
                try store.save(tank)
                createdTankID = tank.id
            }
        }
        .sheet(isPresented: $settings) { SettingsScreen() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { store.refreshReminders() }
        }
        .errorAlert($error)
    }
}

struct TankCard: View {
    var tank: Tank
    var body: some View {
        let status = tank.waterStatus
        AquaCard(padding: 0, radius: 28) {
            VStack(alignment: .leading, spacing: 0) {
                AquariumCover(tank: tank, height: 212)
                HStack(spacing: 10) {
                    AquaIcon(symbol: status.symbol, color: status.color, fill: status.color.opacity(0.12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(status.title).font(.subheadline.weight(.semibold))
                        Text(status.detail).font(.caption).foregroundStyle(AquaTheme.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.subheadline.weight(.semibold))
                        .foregroundStyle(AquaTheme.accent).accessibilityHidden(true)
                }.padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SettingsScreen: View {
    @Environment(TankStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = Appearance.system
    @State private var exporting = false
    @State private var importing = false
    @State private var pending: Backup?
    @State private var confirm = false
    @State private var document: BackupDocument?
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                ChoiceField(title: "Aparência", selection: $appearance, options: Appearance.allCases)
                Section("Backup") {
                    Button("Exportar backup", systemImage: "square.and.arrow.up") {
                        do {
                            document = BackupDocument(data: try JSONEncoder().encode(Backup(tanks: store.tanks)))
                            exporting = true
                        } catch { self.error = error.localizedDescription }
                    }
                    Button("Restaurar backup", systemImage: "square.and.arrow.down") { importing = true }
                }
            }
            .navigationTitle("Ajustes")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Aquario-backup") {
            if case .failure(let failure) = $0 { error = failure.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let backup = try JSONDecoder().decode(Backup.self, from: Data(contentsOf: url))
                try backup.validate()
                pending = backup
                confirm = true
            } catch {
                if (error as? CocoaError)?.code == .userCancelled { return }
                self.error = "O arquivo não pôde ser lido como backup do Aquario."
            }
        }
        .confirmationDialog("Substituir os registros atuais pelo backup?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Restaurar \(pending?.tanks.count ?? 0) aquários", role: .destructive) {
                guard let pending else { return }
                do { try store.restore(pending); self.pending = nil } catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) { pending = nil }
        }
        .errorAlert($error)
    }
}

struct TankEditor: View {
    @State var tank: Tank
    var onSave: (Tank) throws -> Void
    @State private var gross = ""
    @State private var net = ""
    @State private var photoLoading = false
    @State private var length = ""
    @State private var width = ""
    @State private var height = ""
    private var suggestedVolume: Double? {
        guard let length = length.numeric, let width = width.numeric, let height = height.numeric,
              length > 0, width > 0, height > 0 else { return nil }
        let volume = length * width * height / 1000
        return volume.isFinite ? volume : nil
    }
    private var valid: Bool {
        guard !photoLoading, !tank.name.trimmed.isEmpty, let gross = gross.numeric, gross > 0 else { return false }
        return net.trimmed.isEmpty || net.numeric.map { $0 > 0 && $0 <= gross } == true
    }
    var body: some View {
        EditorShell(title: "Ficha do aquário", valid: valid, save: {
            guard let volume = gross.numeric else { return }
            tank.name = tank.name.trimmed
            tank.gross = volume
            tank.net = net.numeric
            try onSave(tank)
        }) {
            Section("Aquário") {
                TextField("Nome", text: $tank.name)
                ChoiceField(title: "Tipo", selection: $tank.kind, options: TankKind.allCases)
                    .disabled(tank.gross > 0).accessibilityIdentifier("tank-kind")
                if tank.gross == 0 {
                    ChoiceField(title: "Fase inicial", selection: $tank.phase, options: Phase.allCases)
                } else {
                    DetailRow(title: "Fase", value: tank.phase.rawValue)
                }
            }
            Section {
                DecimalField(title: "Volume bruto (L)", value: $gross)
                DecimalField(title: "Volume útil (L), opcional", value: $net)
            } header: {
                Text("Volume")
            } footer: {
                if let useful = net.numeric, let total = gross.numeric, useful > total {
                    Text("O volume útil deve ser menor ou igual ao volume bruto.")
                }
            }
            Section {
                DecimalField(title: "Comprimento (cm)", value: $length)
                DecimalField(title: "Largura (cm)", value: $width)
                DecimalField(title: "Altura (cm)", value: $height)
                if let volume = suggestedVolume {
                    LabeledContent("Volume calculado", value: "\(decimal(volume)) L")
                    Text("Estimativa com desconto de 12%: \(decimal(volume * 0.88)) L.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Usar volume calculado") { gross = decimal(volume) }
                }
            } header: {
                Text("Medidas opcionais")
            } footer: {
                Text("Informe as três medidas internas para sugerir a litragem.")
            }
            Section("Foto de capa") {
                PhotoField(title: "Escolher capa", data: $tank.coverPhoto, loading: $photoLoading, allowsCamera: true)
            }
        }
        .onAppear {
            gross = tank.gross > 0 ? decimal(tank.gross) : ""
            net = tank.net.map(decimal) ?? ""
        }
    }
}

enum TankTab: Hashable { case today, water, routine, profile }
struct TankDestination: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(TankStore.self) private var store
    let id: UUID
    @State private var tab: TankTab = .today
    var body: some View {
        if let tank = store.tanks.first(where: { $0.id == id }) {
            TabView(selection: $tab) {
                TodayScreen(tank: tank, openWater: { tab = .water }, openAgenda: { tab = .routine })
                    .tabItem { Label("Hoje", systemImage: "house.fill") }.tag(TankTab.today)
                WaterScreen(tank: tank)
                    .tabItem { Label("Água", systemImage: "drop.fill") }.tag(TankTab.water)
                RoutineScreen(tank: tank)
                    .tabItem { Label("Agenda", systemImage: "calendar") }.tag(TankTab.routine)
                ProfileScreen(tank: tank)
                    .tabItem { Label("Ficha", systemImage: "list.bullet.rectangle.fill") }.tag(TankTab.profile)
            }
            .tint(AquaTheme.accent)
            .toolbarBackground(AquaTheme.background, for: .navigationBar)
            .navigationTitle(tab == .today ? "" : tank.name).navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Meus aquários", systemImage: "chevron.left") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        } else { ContentUnavailableView("Aquário indisponível", systemImage: "water.waves") }
    }
}
