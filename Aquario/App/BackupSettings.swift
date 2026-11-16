import SwiftUI
import UniformTypeIdentifiers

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
            AquaPage {
                AquaGroup(title: "Tela") {
                    ChoiceField(title: "Aparência", selection: $appearance, options: Appearance.allCases)
                }
                AquaGroup(title: "Backup", spacing: 0) {
                    Button("Exportar backup", systemImage: "square.and.arrow.up") {
                        do {
                            document = BackupDocument(data: try JSONEncoder().encode(Backup(tanks: store.tanks)))
                            exporting = true
                        } catch { self.error = error.localizedDescription }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    Divider()
                    Button("Restaurar backup", systemImage: "square.and.arrow.down") { importing = true }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            .tint(AquaTheme.accent)
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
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
