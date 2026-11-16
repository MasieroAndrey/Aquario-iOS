import SwiftUI

struct ProfileScreen: View {
    @Environment(TankStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let tank: Tank
    @State private var editingTank = false
    @State private var showingGoals = false
    @State private var confirmRemoval = false
    @State private var error: String?
    var body: some View {
        AquaPage {
            PageHeading(title: "Aquário")
            aquariumOverview
            AquaGroup(title: "Manejo", spacing: 0) {
                VStack(spacing: 0) {
                    NavigationLink {
                        FaunaScreen(tankID: tank.id)
                    } label: {
                        profileRow("Fauna", icon: "fish", detail: faunaDetail)
                    }
                    .accessibilityIdentifier("open-fauna")
                    Divider()
                    NavigationLink {
                        CareScheduleScreen(tankID: tank.id, kind: .feed)
                    } label: {
                        profileRow("Alimentação", icon: "fork.knife", detail: feedingDetail)
                    }
                    Divider()
                    NavigationLink {
                        CareScheduleScreen(tankID: tank.id, kind: .change)
                    } label: {
                        profileRow("Programação de TPA", icon: "drop.fill", detail: "Dias, frequência e percentual da troca")
                    }
                    .accessibilityIdentifier("open-tpa-schedule")
                    Divider()
                    Button { showingGoals = true } label: {
                        profileRow("Metas e intervalos", icon: "slider.horizontal.3", detail: "Faixas da água e frequência de medição")
                    }
                    .accessibilityIdentifier("aquarium-water-goals")
                }
                .buttonStyle(.plain)
            }
            AquaGroup(title: "Montagem", spacing: 0) {
                NavigationLink {
                    inventory
                } label: {
                    profileRow("Inventário", icon: "shippingbox", detail: inventoryDetail)
                }
                .buttonStyle(.plain)
            }

            Menu {
                Button("Editar ficha", systemImage: "pencil") { editingTank = true }
                Button("Remover aquário", systemImage: "trash", role: .destructive) { confirmRemoval = true }
            } label: {
                Label("Gerenciar aquário", systemImage: "ellipsis.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .foregroundStyle(AquaTheme.accent)
            }
        }
        .sheet(isPresented: $editingTank) {
            TankEditor(tank: tank) { try store.save($0) }
        }
        .sheet(isPresented: $showingGoals) { GoalScreen(tank: tank) }
        .confirmationDialog("Remover \(tank.name)?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Remover aquário", role: .destructive) {
                do {
                    try store.remove(tank.id)
                    dismiss()
                } catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Os testes, tarefas, fotos e demais registros deste aquário serão apagados.")
        }
        .errorAlert($error)
    }

    private var aquariumOverview: some View {
        AquaCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                AquariumPhoto(kind: tank.kind, photo: tank.coverPhoto)
                    .frame(height: 132)
                    .clipShape(.rect(topLeadingRadius: 14, topTrailingRadius: 14))

                VStack(alignment: .leading, spacing: 12) {
                    Text(tank.name)
                        .font(AquaTheme.title(.title2))
                        .accessibilityAddTraits(.isHeader)
                    Label("\(tank.kind.rawValue) · \(tank.phase.rawValue)", systemImage: "water.waves")
                        .font(.subheadline)
                        .foregroundStyle(AquaTheme.accent)
                    Divider()
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) { volumeMetrics }
                            .fixedSize(horizontal: true, vertical: false)
                        VStack(alignment: .leading, spacing: 12) { volumeMetrics }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
        }
    }

    @ViewBuilder private var volumeMetrics: some View {
        volumeMetric("Volume bruto", liters: tank.gross)
        if let net = tank.net { volumeMetric("Volume útil", liters: net) }
    }

    private func volumeMetric(_ title: String, liters: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(decimal(liters)) L").font(AquaTheme.title(.title2)).monospacedDigit()
            Text(title).font(.caption.weight(.medium)).foregroundStyle(AquaTheme.muted)
        }
        .padding(.trailing, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(decimal(liters)) litros")
    }

    private var faunaDetail: String {
        guard !tank.animals.isEmpty else { return "Escolher espécies e quantidades" }
        let fish = tank.animals.filter { $0.kind == .fish }.reduce(0) { $0 + $1.current }
        let groups = tank.animals.count
        return "\(fish) \(fish == 1 ? "peixe" : "peixes") no aquário · \(groups) \(groups == 1 ? "grupo" : "grupos") de fauna"
    }

    private var feedingDetail: String {
        let scheduled = tank.tasks.filter { $0.kind == .feed && !$0.finished && !$0.draft }.count
        guard scheduled > 0 else { return "Rações e horários" }
        return scheduled == 1 ? "1 alimentação agendada" : "\(scheduled) alimentações agendadas"
    }

    private var inventoryDetail: String {
        switch tank.inventory.count {
        case 0: "Plantas, equipamentos e produtos"
        case 1: "1 item cadastrado"
        case let count: "\(count) itens cadastrados"
        }
    }

    private var inventory: some View {
        AquaPage {
            AquaCard(padding: 14) {
                VStack(spacing: 0) {
                    ForEach(InventoryCategory.allCases, id: \.self) { category in
                        if category != InventoryCategory.allCases.first { Divider() }
                        NavigationLink {
                            InventoryScreen(tankID: tank.id, category: category)
                        } label: {
                            profileRow(
                                category.rawValue, icon: category.icon,
                                detail: "\(tank.inventory.filter { category.includes($0.kind) }.count) itens"
                            )
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Inventário")
        .toolbar(.visible, for: .navigationBar)
    }

    private func profileRow(_ title: String, icon: String, detail: String) -> some View {
        HStack(spacing: 12) {
            AquaIcon(symbol: icon)
            DashboardTile(title: title, detail: detail)
        }
        .contentShape(Rectangle())
    }
}
