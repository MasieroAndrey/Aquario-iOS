import SwiftUI

enum TankTab: CaseIterable, Hashable {
    case today, profile

    var title: String {
        switch self {
        case .today: "Início"
        case .profile: "Aquário"
        }
    }

    var icon: String {
        switch self {
        case .today: "house"
        case .profile: "fish"
        }
    }
}

struct TankDestination: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(TankStore.self) private var store
    let id: UUID
    let switchTank: (UUID) -> Void
    @State private var tab: TankTab
    @State private var waterTest: WaterTest?
    @State private var selectedDay = Date()
    @State private var taskEditor: TaskSelection?
    @State private var aquariumAddition: AquariumAddition?
    @State private var fishIndex: FishReferenceIndex?

    private enum AquariumAddition: Hashable, Identifiable {
        case fish, animal, feeding, inventory(InventoryCategory)

        var id: Self { self }
    }

    init(id: UUID, switchTank: @escaping (UUID) -> Void, initialTab: TankTab = .today) {
        self.id = id
        self.switchTank = switchTank
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        if let tank = store.tanks.first(where: { $0.id == id }) {
            VStack(spacing: 0) {
                header(tank)
                    .fixedSize(horizontal: false, vertical: true)
                ZStack {
                    tabContent(.today) {
                        TodayScreen(tank: tank, day: $selectedDay)
                    }
                    tabContent(.profile) { ProfileScreen(tank: tank) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                tabStrip
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(AquaTheme.background)
            .tint(AquaTheme.accent)
            .sheet(item: $waterTest) { WaterTestEditor(tank: tank, test: $0) }
            .sheet(item: $taskEditor) { selection in
                TaskEditor(task: selection.task, parameters: tank.parameters,
                           kinds: selection.task.kind.editorKinds) { task in
                    try store.saveTask(task, in: selection.tankID)
                }
            }
            .sheet(item: $aquariumAddition) { addition in
                aquariumEditor(addition, tank: tank)
            }
        } else {
            ContentUnavailableView("Aquário indisponível", systemImage: "water.waves")
        }
    }

    private func tabContent<Content: View>(_ option: TankTab, @ViewBuilder content: () -> Content) -> some View {
        let isActive = tab == option
        return content()
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
    }

    private func header(_ tank: Tank) -> some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(store.tanks) { option in
                    Button {
                        if option.id != id { switchTank(option.id) }
                    } label: {
                        if option.id == id {
                            Label(option.name, systemImage: "checkmark")
                        } else {
                            Text(option.name)
                        }
                    }
                }
                Divider()
                Button("Meus aquários", systemImage: "list.bullet") { dismiss() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "fish")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AquaTheme.accent)
                        .accessibilityHidden(true)
                    Text(tank.name).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AquaTheme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(AquaTheme.tint, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
                .contentShape(RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
            }
            .accessibilityLabel("Aquário atual: \(tank.name)")
            .accessibilityIdentifier("tank-switcher")
            Spacer(minLength: 0)
            headerActions(tank)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(AquaTheme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(AquaTheme.border).frame(height: 1) }
    }

    @ViewBuilder
    private func headerActions(_ tank: Tank) -> some View {
        switch tab {
        case .today:
            Menu {
                Button("Registrar teste da água", systemImage: "testtube.2") {
                    waterTest = WaterTest(date: min(dateOnSelectedDay, .now))
                }
                .disabled(Calendar.current.startOfDay(for: selectedDay) > .now)
                Divider()
                ForEach(CareCategory.allCases) { category in
                    Button(category.addLabel, systemImage: category.symbol) {
                        taskEditor = newTask(tankID: tank.id, kind: category.addKind)
                    }
                }
            } label: {
                addIcon
            }
            .accessibilityLabel("Adicionar registro")
            .accessibilityIdentifier("home-add")
        case .profile:
            Menu {
                if tank.kind == .fresh {
                    Button("Adicionar peixe", systemImage: "fish") { aquariumAddition = .fish }
                }
                Button(tank.kind == .fresh ? "Adicionar outra fauna" : "Adicionar fauna", systemImage: "fish") {
                    aquariumAddition = .animal
                }
                Button("Adicionar alimentação", systemImage: "fork.knife") { aquariumAddition = .feeding }
                Menu("Adicionar item", systemImage: "shippingbox") {
                    ForEach(InventoryCategory.allCases, id: \.self) { category in
                        Button(category.rawValue, systemImage: category.icon) { aquariumAddition = .inventory(category) }
                    }
                }
            } label: {
                addIcon
            }
            .accessibilityLabel("Adicionar ao aquário")
        }
    }

    private var addIcon: some View {
        Image(systemName: "plus")
            .font(.body.weight(.semibold))
            .foregroundStyle(AquaTheme.primaryInk)
            .frame(width: 44, height: 44)
            .background(AquaTheme.primaryFill, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
    }

    @ViewBuilder
    private func aquariumEditor(_ addition: AquariumAddition, tank: Tank) -> some View {
        switch addition {
        case .fish:
            TankFishCatalog(currentTank: { store.tanks.first { $0.id == tank.id } ?? tank }) { updated in
                guard store.tanks.contains(where: { $0.id == tank.id }) else { throw AppError.missingTank }
                try store.save(updated)
            }
        case .animal:
            if tank.kind == .fresh, fishIndex == nil {
                ProgressView("Carregando catálogo…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task { fishIndex = await FishReferenceIndex.bundled.value }
            } else {
                AnimalEditor(animal: Animal()) { animal in
                    try store.update(tank.id) { current in
                        current.animals.append(animal)
                        current.refreshFishGoals(using: fishIndex)
                    }
                }
            }
        case .feeding:
            TaskEditor(task: RoutineTask(kind: .feed, rule: .weekly), parameters: tank.parameters, kinds: [.feed]) { task in
                try store.update(tank.id) { $0.tasks.append(task) }
            }
        case .inventory(let category):
            ItemEditor(item: Item(kind: category.defaultKind)) { item in
                try store.update(tank.id) { $0.inventory.append(item) }
            }
        }
    }

    private var dateOnSelectedDay: Date {
        let calendar = Calendar.current
        let now = Date()
        if calendar.isDate(selectedDay, inSameDayAs: now) { return now }
        let time = calendar.dateComponents([.hour, .minute], from: now)
        return calendar.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0,
                             of: selectedDay) ?? selectedDay
    }

    private func newTask(tankID: UUID, kind: TaskKind) -> TaskSelection {
        let title = switch kind {
        case .change: "TPA"
        case .test: "Teste de água"
        default: ""
        }
        let task = RoutineTask(title: title, kind: kind, due: dateOnSelectedDay, rule: kind == .other || kind == .medication ? .once : .weekly,
                               testParameters: kind == .test ? [] : nil)
        return TaskSelection(tankID: tankID, task: task)
    }

    private var tabStrip: some View {
        HStack(spacing: 2) {
            ForEach(TankTab.allCases, id: \.self) { option in
                let selected = tab == option
                Button { tab = option } label: {
                    VStack(spacing: 3) {
                        Image(systemName: option.icon)
                            .font(.body.weight(selected ? .semibold : .regular))
                            .frame(minWidth: 48, minHeight: 28)
                        Text(option.title)
                            .font(.caption2.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .padding(.vertical, 4)
                    .foregroundStyle(selected ? AquaTheme.accent : AquaTheme.muted)
                    .background(selected ? AquaTheme.tint : .clear, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("tank-tab-\(option.title)")
            }
        }
        .padding(7)
        .background(AquaTheme.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(AquaTheme.border).frame(height: 1) }
    }
}
