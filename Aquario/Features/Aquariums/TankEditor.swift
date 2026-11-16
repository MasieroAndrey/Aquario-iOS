import SwiftUI

struct TankEditor: View {
    @State private var tank: Tank
    let onSave: (Tank) throws -> Void
    @State private var photoLoading = false
    @State private var length: String
    @State private var width: String
    @State private var height: String

    init(tank: Tank, onSave: @escaping (Tank) throws -> Void) {
        self.onSave = onSave
        _tank = State(initialValue: tank)
        _length = State(initialValue: tank.dimensions.map { decimal($0.lengthCm) } ?? "")
        _width = State(initialValue: tank.dimensions.map { decimal($0.widthCm) } ?? "")
        _height = State(initialValue: tank.dimensions.map { decimal($0.heightCm) } ?? "")
    }

    private var dimensions: TankDimensions? {
        guard let length = length.numeric, let width = width.numeric, let height = height.numeric else { return nil }
        return TankDimensions(lengthCm: length, widthCm: width, heightCm: height)
    }

    private var keepsRegisteredVolume: Bool {
        tank.dimensions == nil && tank.gross > 0 && [length, width, height].allSatisfy { $0.trimmed.isEmpty }
    }

    private var valid: Bool {
        !photoLoading && !tank.name.trimmed.isEmpty && (dimensions?.grossLiters != nil || keepsRegisteredVolume)
    }

    var body: some View {
        EditorShell(title: "Ficha do aquário", valid: valid, save: {
            var updated = tank
            updated.name = tank.name.trimmed
            if let dimensions, let liters = dimensions.grossLiters {
                updated.dimensions = dimensions
                updated.gross = liters
                if let net = updated.net, net > liters { updated.net = nil }
            }
            try onSave(updated)
        }) {
            Text("* Campo obrigatório")
                .font(.footnote)
                .foregroundStyle(AquaTheme.muted)
            AquaGroup(title: "Identificação") {
                EditorField(title: "Nome *") {
                    TextField("Nome", text: $tank.name, prompt: Text("Digite o nome do aquário"))
                        .accessibilityHint("Campo obrigatório")
                }
                ChoiceField(title: "Tipo", selection: $tank.kind, options: TankKind.allCases)
                    .disabled(tank.gross > 0).accessibilityIdentifier("tank-kind")
                Divider()
                if tank.gross == 0 {
                    ChoiceField(title: "Fase inicial", selection: $tank.phase, options: Phase.allCases)
                } else {
                    DetailRow(title: "Fase", value: tank.phase.rawValue)
                }
            }
            AquaGroup(title: "Medidas internas (cm)", fill: AquaTheme.tint) {
                EditorFieldPair {
                    dimensionField("Comprimento", value: $length)
                    dimensionField("Largura", value: $width)
                    dimensionField("Altura", value: $height)
                }
                if let volume = dimensions?.grossLiters {
                    Divider()
                    DetailRow(title: "Volume bruto calculado", value: "\(decimal(volume)) L")
                } else if keepsRegisteredVolume {
                    DetailRow(title: "Volume bruto cadastrado", value: "\(decimal(tank.gross)) L")
                }
            }
            AquaGroup(title: "Montagem (opcional)") {
                if tank.gross == 0 && tank.kind == .fresh {
                    NavigationLink {
                        FishPlanner(tank: $tank)
                    } label: {
                        HStack(spacing: 10) {
                            AquaIcon(symbol: "fish")
                            DashboardTile(title: tank.animals.isEmpty ? "Escolher peixes" : "Revisar seleção",
                                          detail: tank.animals.isEmpty ? nil : "\(tank.animals.count) espécies")
                        }
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
                PhotoField(title: tank.coverPhoto == nil ? "Adicionar foto de capa" : "Trocar foto de capa",
                           data: $tank.coverPhoto, loading: $photoLoading, allowsCamera: true)
            }
        }
    }

    private func dimensionField(_ title: String, value: Binding<String>) -> some View {
        EditorField(title: keepsRegisteredVolume ? title : "\(title) *") {
            DecimalField(title: "\(title) (cm)", value: value, prompt: "cm")
                .accessibilityHint(keepsRegisteredVolume ? "Opcional ao manter o volume já cadastrado" : "Campo obrigatório")
        }
    }
}
