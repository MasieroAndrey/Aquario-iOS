import SwiftUI

struct TodayScreen: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    @Binding var day: Date
    let addCare: (TaskKind) -> Void
    @State private var selectedParameter: Parameter?
    @State private var confirmCycle = false
    @State private var error: String?

    var body: some View {
        let care = DayCareSection.forDay(day, in: tank)
        AquaPage {
            Text("Início")
                .font(AquaTheme.title(.largeTitle))
                .tracking(-0.6)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("today-title")
            WeekSelector(selected: $day, tank: tank)
            DailyChecklist(tank: tank, sections: care.filter { $0.category == .waterChange }, addCare: addCare)
            WaterSnapshot(tank: tank, day: day) { selectedParameter = $0 }
            SectionHeading(title: "Cuidados do dia")
            DailyChecklist(tank: tank, sections: care.filter { $0.category != .waterChange }, addCare: addCare)
            if tank.phase != .active { phasePanel }
        }
        .sheet(item: $selectedParameter) { parameter in
            ParameterDetail(tank: tank, parameter: parameter, day: day)
        }
        .confirmationDialog("Concluir a ciclagem?", isPresented: $confirmCycle, titleVisibility: .visible) {
            Button("Concluir ciclagem") {
                change {
                    $0.cycle = .done
                    $0.cycleCompleted = .now
                    $0.phase = .active
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Confirme depois de revisar suas leituras de verificação. Ajuste as metas e os intervalos da nova fase na aba Aquário.")
        }
        .errorAlert($error)
    }

    private var phasePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            AquariumPhoto(kind: tank.kind, photo: tank.coverPhoto)
                .frame(height: 128)
            VStack(alignment: .leading, spacing: 11) {
                Text(tank.phase.rawValue)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AquaTheme.muted)
                if tank.phase == .setup {
                    Text("Prepare o aquário").font(AquaTheme.title(.title2))
                    PrimaryAction(title: "Iniciar ciclagem", icon: "play.fill") {
                        change {
                            $0.phase = .cycling
                            $0.cycle = .start
                        }
                    }
                    NavigationLink {
                        FaunaScreen(tankID: tank.id)
                    } label: {
                        Label("Planejar fauna", systemImage: "fish").frame(minHeight: 44)
                    }
                    .foregroundStyle(AquaTheme.accent)
                } else if tank.phase == .cycling {
                    Text(tank.cycle == .start ? "Acompanhe a ciclagem" : "Registre os resultados")
                        .font(AquaTheme.title(.title2))
                    cycleAction
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .foregroundStyle(AquaTheme.ink)
        .background(AquaTheme.surface)
        .clipShape(.rect(cornerRadius: AquaTheme.cardRadius))
        .overlay { RoundedRectangle(cornerRadius: AquaTheme.cardRadius).strokeBorder(AquaTheme.border).allowsHitTesting(false) }
    }

    @ViewBuilder private var cycleAction: some View {
        switch tank.cycle {
        case .start:
            PrimaryAction(title: "Começar acompanhamento", icon: "arrow.right") {
                change { $0.cycle = .monitor }
            }
        case .monitor:
            Button("Iniciar teste de verificação") { change { $0.cycle = .verify } }
                .foregroundStyle(AquaTheme.accent)
                .frame(minHeight: 44)
        case .verify:
            Text("Adicione a dosagem em Outros e use o + no topo para registrar as leituras.")
                .font(.subheadline)
                .foregroundStyle(AquaTheme.muted)
            Button("Confirmar conclusão") { confirmCycle = true }
                .foregroundStyle(AquaTheme.accent)
                .frame(minHeight: 44)
            Button("Voltar ao acompanhamento") { change { $0.cycle = .monitor } }
                .foregroundStyle(AquaTheme.accent)
                .frame(minHeight: 44)
        case .done:
            EmptyView()
        }
    }

    private func change(_ action: (inout Tank) -> Void) {
        do { try store.update(tank.id, action) } catch { self.error = error.localizedDescription }
    }
}
