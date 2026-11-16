import SwiftUI

struct AquariumList: View {
    @Environment(TankStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [UUID] = []
    @State private var create = false
    @State private var createdTankID: UUID?
    @State private var settings = false
    @State private var error: String?
    @State private var pendingRemoval: Tank?
    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.tanks.isEmpty {
                    AquaPage {
                        AquariumPhoto(kind: .fresh, photo: nil)
                            .frame(height: 188)
                            .clipShape(.rect(cornerRadius: AquaTheme.coverRadius))
                        SectionHeading(title: "Seu primeiro aquário",
                                       detail: "Acompanhe as medições da água, a fauna e os cuidados da rotina.")
                        Button("Começar com modelo plantado de 250 L", systemImage: "leaf") {
                            let tank = Tank.template()
                            do { try store.save(tank); path.append(tank.id) }
                            catch { self.error = error.localizedDescription }
                        }
                        .buttonStyle(AquaActionStyle(prominent: false))
                    }
                } else {
                    aquariums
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
            .navigationDestination(for: UUID.self) { id in
                TankDestination(id: id, switchTank: { path = [$0] })
            }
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
        .alert("Remover aquário?", isPresented: Binding(
            get: { pendingRemoval != nil },
            set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { tank in
            Button("Remover", role: .destructive) {
                do { try store.remove(tank.id) }
                catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { tank in
            Text("O aquário \(tank.name) e seus registros serão apagados.")
        }
        .errorAlert($error)
    }

    private var aquariums: some View {
        let grouped = Dictionary(grouping: store.tanks) { $0.waterStatus.needsAttention }
        return List {
            if let attention = grouped[true] {
                tankSection("Atenção na água", tanks: attention)
            }
            if let remaining = grouped[false] {
                tankSection(grouped[true] == nil ? nil : "Outros aquários", tanks: remaining)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(AquaTheme.background)
        .foregroundStyle(AquaTheme.ink)
        .tint(AquaTheme.accent)
    }

    private func tankSection(_ title: String?, tanks: [Tank]) -> some View {
        Section {
            ForEach(tanks) { tank in
                Button { path.append(tank.id) } label: { TankCard(tank: tank) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("aquarium-\(tank.name)")
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                    .listRowSeparator(.hidden)
                    .listRowBackground(AquaTheme.background)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Remover", systemImage: "trash") { pendingRemoval = tank }
                            .tint(AquaTheme.warning)
                    }
            }
        } header: {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AquaTheme.muted)
                    .textCase(nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                    .background(AquaTheme.background)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }
}

struct TankCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let tank: Tank

    var body: some View {
        let status = tank.waterStatus
        let shape = RoundedRectangle(cornerRadius: AquaTheme.coverRadius)
        Group {
            if let coverPhoto = tank.coverPhoto {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 56)
                    details(status, onPhoto: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 160, alignment: .bottomLeading)
                .background {
                    AquariumPhoto(kind: tank.kind, photo: coverPhoto)
                        .overlay {
                            LinearGradient(
                                stops: [
                                    .init(color: .black.opacity(typeSize.isAccessibilitySize ? 0.56 : 0.06), location: 0),
                                    .init(color: .black.opacity(0.70), location: 0.47),
                                    .init(color: .black.opacity(0.94), location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                }
            } else {
                details(status, onPhoto: false)
                    .padding(16)
                    .background(AquaTheme.surface, in: shape)
                    .overlay { shape.strokeBorder(AquaTheme.border).allowsHitTesting(false) }
            }
        }
        .clipShape(shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    private func details(_ status: Tank.WaterStatus, onPhoto: Bool) -> some View {
        let subtitle = onPhoto ? AquaTheme.onPhotoMuted : AquaTheme.muted
        let warning = onPhoto ? AquaTheme.onPhotoWarning : AquaTheme.warning
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(tank.name)
                        .font(AquaTheme.title(onPhoto ? .title2 : .title3))
                        .tracking(-0.45)
                    Text("\(tank.kind.rawValue) · \(decimal(tank.gross)) L")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(subtitle)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(subtitle)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(onPhoto ? AquaTheme.onPhoto : AquaTheme.ink)
            Label(statusLabel(status), systemImage: status.symbol)
                .font(.caption.weight(status.needsAttention ? .semibold : .medium))
                .foregroundStyle(status.needsAttention ? warning : subtitle)
        }
    }

    private func statusLabel(_ status: Tank.WaterStatus) -> String {
        switch status {
        case .outside(let parameter): "\(parameter.rawValue) fora da meta"
        case .overdue(let parameter): "\(parameter.rawValue) · medição vencida"
        case .missing(let parameter):
            tank.latestTest(for: parameter) == nil ? "\(parameter.rawValue) sem leitura" : "\(parameter.rawValue) · leitura inconclusiva"
        case .healthy, .unconfigured: status.title
        }
    }
}
