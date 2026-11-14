import SwiftUI
import UserNotifications

@MainActor enum ReminderScheduler {
    private static var generation = 0

    static func refresh(_ tanks: [Tank]) async {
        generation += 1
        let run = generation
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard run == generation, !Task.isCancelled else { return }
        let existing = await center.pendingNotificationRequests()
        guard run == generation, !Task.isCancelled else { return }
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else {
            center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier))
            return
        }
        let now = Date()
        let occurrences = tanks.flatMap { tank in
            tank.tasks.filter { $0.reminder && !$0.draft && !$0.finished }.flatMap { task in
                reminderDates(for: task, after: now).map { date in (tank, task, date) }
            }
        }.sorted { $0.2 < $1.2 }.prefix(64)

        let desired = Dictionary(uniqueKeysWithValues: occurrences.map { (tank, task, date) in
            let identifier = "\(tank.id.uuidString)-\(task.id.uuidString)-\(date.timeIntervalSinceReferenceDate)"
            let content = UNMutableNotificationContent()
            content.title = tank.name
            content.body = task.title
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
            return (identifier, UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        })
        center.removePendingNotificationRequests(withIdentifiers: existing.filter { desired[$0.identifier] == nil }.map(\.identifier))
        let installed = Dictionary(uniqueKeysWithValues: existing.map { ($0.identifier, $0) })
        for request in desired.values {
            guard run == generation, !Task.isCancelled else { return }
            if let prior = installed[request.identifier], prior.content.title == request.content.title,
               prior.content.body == request.content.body { continue }
            do { try await center.add(request) }
            catch { NSLog("Falha ao agendar lembrete do Aquario: %@", error.localizedDescription) }
        }
    }

    private static func reminderDates(for task: RoutineTask, after now: Date) -> [Date] {
        var dates: [Date] = []
        var cursor: Date? = task.due
        var next = task.nextDue
        for _ in 0..<3660 {
            guard dates.count < 64, let date = cursor else { break }
            if date > now { dates.append(date) }
            cursor = next
            next = next.flatMap { task.rule.next(after: $0) }
        }
        return dates
    }
}

struct RoutineScreen: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    @State private var day = Date()
    @State private var filter = AgendaFilter.today
    @State private var editor: TaskSelection?
    @State private var test: TaskSelection?
    @State private var completion: TaskSelection?
    @State private var postponing: TaskSelection?
    @State private var skipping: TaskSelection?
    @State private var error: String?
    @State private var showDrafts = false

    @State private var removing: RoutineTask?
    @State private var showRemoval = false
    @State private var showSkip = false
    @State private var recordedTest: WaterTest?

    private var tasks: [RoutineTask] {
        tank.tasks.filter { !$0.finished && !$0.draft }.sorted { $0.due < $1.due }
    }

    var body: some View {
        AquaPage {
            PageHeading(title: "Manutenção") { newTaskMenu }
            agendaFilters

            switch filter {
            case .today:
                daySchedule
            case .next:
                let upcoming = tasks.filter { $0.due >= Calendar.current.startOfDay(for: Date()) }
                if upcoming.isEmpty {
                    EmptyCard(title: "Sem tarefas programadas", icon: "calendar", detail: "Adicione um cuidado pelo botão +.")
                }
                ForEach(upcoming) { task in taskCard(task) }
            case .history:
                if tank.logs.isEmpty && tank.diary.isEmpty {
                    EmptyCard(title: "Sem registros", icon: "clock.arrow.circlepath", detail: "As tarefas registradas e as anotações do diário aparecem aqui.")
                }
                ForEach(tank.logs.sorted { $0.date > $1.date }) { log in logCard(log) }
                if !tank.diary.isEmpty { SectionHeading(title: "Diário") }
                ForEach(tank.diary.sorted { $0.day > $1.day }) { entry in
                    DiaryCard(tank: tank, date: entry.date, historyDay: entry.day)
                }
            }

            if filter != .history { drafts }
        }
        .sheet(item: $editor) { selection in
            TaskEditor(task: selection.task, parameters: tank.parameters) { task in try persist(task) }
        }
        .sheet(item: $test) { WaterTestEditor(tank: tank, task: $0.task) }
        .sheet(item: $recordedTest) { WaterTestEditor(tank: tank, test: $0) }
        .sheet(item: $completion) { selection in
            TaskCompletionEditor(task: selection.task, tankName: tank.name) { log in try store.complete(selection, log: log) }
        }
        .sheet(item: $postponing) { selection in
            PostponeEditor(task: selection.task) { task in try persist(task) }
        }
        .confirmationDialog("Pular esta ocorrência?", isPresented: $showSkip, titleVisibility: .visible, presenting: skipping) { selection in
            Button("Pular ocorrência", role: .destructive) {
                do { try store.complete(selection, log: TaskLog(title: selection.task.title, kind: selection.task.kind, skipped: true)) }
                catch { self.error = error.localizedDescription }
            }
        }
        .alert("Remover tarefa?", isPresented: $showRemoval, presenting: removing) { task in
            Button("Remover", role: .destructive) {
                do { try store.update(tank.id) { $0.tasks.removeAll { $0.id == task.id } } }
                catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { task in
            Text("A programação de \(task.title) será removida. Os registros anteriores ficam no histórico.")
        }
        .errorAlert($error)
    }

    private var agendaFilters: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { filterOptions }
            VStack(spacing: 4) { filterOptions }
        }
        .padding(4)
        .background(AquaTheme.tint, in: RoundedRectangle(cornerRadius: 17))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Período")
    }

    @ViewBuilder private var filterOptions: some View {
        ForEach(AgendaFilter.allCases, id: \.self) { option in
            let selected = option == filter
            Button { filter = option } label: {
                Text(option.rawValue)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(selected ? AquaTheme.onAccent : AquaTheme.accent)
                    .background(selected ? AquaTheme.accent : .clear, in: RoundedRectangle(cornerRadius: 13))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private var daySchedule: some View {
        let progress = tank.progress(on: day)
        let pending = tasks.compactMap { task in
            task.occurrence(on: day).map { (task: task, date: $0) }
        }.sorted { $0.date < $1.date }
        let logs = tank.logs(on: day)
        let overdue = tasks.filter { $0.due < Calendar.current.startOfDay(for: Date()) }
        return VStack(alignment: .leading, spacing: 16) {
            WeekSelector(selected: $day, tank: tank)
            if progress.total > 0 {
                DailyProgressCard(completed: progress.completed, total: progress.total)
            }
            SectionHeading(title: Calendar.current.isDateInToday(day) ? "Tarefas de hoje" : "Tarefas do dia",
                           detail: day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            if pending.isEmpty && logs.isEmpty {
                EmptyCard(title: "Dia livre", icon: "checkmark.circle", detail: "Nenhuma tarefa para esta data.")
            }
            ForEach(pending, id: \.task.id) { entry in
                if entry.task.due == entry.date { taskCard(entry.task) }
                else {
                    AquaCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            SummaryTile(title: entry.task.title, subtitle: shortDate(entry.date),
                                        detail: "Ocorrência prevista · há uma anterior pendente", icon: entry.task.kind.symbol)
                            Button("Ver ocorrência pendente") { day = entry.task.due }
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: 44)
                        }
                    }
                }
            }
            ForEach(logs) { log in logCard(log) }
            if Calendar.current.isDateInToday(day), !overdue.isEmpty {
                SectionHeading(title: "Atrasadas")
                ForEach(overdue) { task in taskCard(task) }
            }
            DiaryCard(tank: tank, date: day)
        }
    }

    private var newTaskMenu: some View {
        Menu {
            Button("TPA", systemImage: "drop.fill") { newTask(kind: .change, title: "TPA") }
            Button("Alimentação", systemImage: "fish") { newTask(kind: .feed) }
            Button("Teste de água", systemImage: "testtube.2") { newTask(kind: .test, title: "Teste de água") }
            Button("Outra tarefa", systemImage: "calendar") { newTask(kind: .other) }
        } label: {
            Image(systemName: "plus").font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .foregroundStyle(AquaTheme.onAccent)
                .background(AquaTheme.accent, in: Circle())
        }.accessibilityLabel("Nova tarefa").accessibilityIdentifier("new-task")
    }

    @ViewBuilder private var drafts: some View {
        let entries = tank.tasks.filter { $0.draft && !$0.finished }
        if !entries.isEmpty {
            AquaCard(padding: 16) {
                DisclosureGroup("Rascunhos (\(entries.count))", isExpanded: $showDrafts) {
                    ForEach(entries) { task in
                        Button {
                            editor = TaskSelection(tankID: tank.id, task: task)
                        } label: {
                            SummaryTile(title: task.title, subtitle: task.kind.rawValue, detail: "", icon: task.kind.symbol)
                        }.buttonStyle(.plain)
                            .contextMenu {
                                Button("Remover tarefa", systemImage: "trash", role: .destructive) { confirmRemoval(task) }
                            }
                    }
                }
            }
        }
    }

    private func newTask(kind: TaskKind, title: String = "") {
        let calendar = Calendar.current
        let time = calendar.dateComponents([.hour, .minute], from: .now)
        let due = calendar.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day) ?? day
        let task = RoutineTask(title: title, kind: kind, due: due, rule: kind == .other ? .once : .weekly,
                               testParameters: kind == .test ? [] : nil)
        editor = TaskSelection(tankID: tank.id, task: task)
    }

    private func confirmRemoval(_ task: RoutineTask) {
        removing = task
        showRemoval = true
    }

    private func persist(_ task: RoutineTask) throws {
        try store.update(tank.id) { tank in
            if let index = tank.tasks.firstIndex(where: { $0.id == task.id }) { tank.tasks[index] = task }
            else { tank.tasks.append(task) }
        }
    }

    private func taskCard(_ task: RoutineTask) -> some View {
        let selection = TaskSelection(tankID: tank.id, task: task)
        return AquaCard(padding: 12) {
            TaskRow(task: task, edit: { editor = selection },
                    complete: { complete(selection) }, postpone: { postponing = selection },
                    skip: { skipping = selection; showSkip = true }, remove: { confirmRemoval(task) })
        }
    }

    private func logCard(_ log: TaskLog) -> some View {
        AquaCard(padding: 14) {
            HStack {
                TaskLogRow(log: log)
                if let test = tank.tests.first(where: { $0.id == log.testID }) {
                    Button("Abrir teste de \(log.title)", systemImage: "testtube.2") { recordedTest = test }
                        .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                }
                if tank.taskBeforeCompletion(log) != nil {
                    Button {
                        do { try store.undoCompletion(tank.id, logID: log.id) }
                        catch { self.error = error.localizedDescription }
                    } label: {
                        Image(systemName: "arrow.uturn.backward").frame(minWidth: 44, minHeight: 44)
                    }.accessibilityLabel(log.skipped ? "Reabrir \(log.title)" : "Desmarcar \(log.title)")
                }
            }
        }
    }

    private func complete(_ selection: TaskSelection) {
        let task = selection.task
        if task.kind == .test { test = selection }
        else if [.feed, .trim].contains(task.kind) && task.notes.isEmpty {
            do { try store.complete(selection, log: TaskLog(title: task.title, kind: task.kind)) }
            catch { self.error = error.localizedDescription }
        } else { completion = selection }
    }
}

struct TaskRow: View {
    var task: RoutineTask
    var edit: () -> Void
    var complete: () -> Void
    var postpone: () -> Void
    var skip: () -> Void
    var remove: () -> Void
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                description.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                actions
            }
            VStack(alignment: .leading, spacing: 4) {
                description
                actions.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var description: some View {
        HStack(alignment: .top, spacing: 10) {
            if task.kind == .change {
                AquaIcon(symbol: task.kind.symbol, color: AquaTheme.water, fill: AquaTheme.waterTint)
            } else {
                AquaIcon(symbol: task.kind.symbol)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(task.title).font(.subheadline.weight(.semibold))
                Text("\(shortDate(task.due)) · \(task.rule.rawValue)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 0) {
            Button(action: complete) {
                Image(systemName: "circle").font(.title2).frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("Concluir \(task.title)")
            Menu {
                Button("Concluir", systemImage: "checkmark", action: complete)
                Button("Adiar", systemImage: "clock", action: postpone)
                Button("Editar", systemImage: "pencil", action: edit)
                Button("Pular", systemImage: "forward.end", action: skip)
                Button("Remover tarefa", systemImage: "trash", role: .destructive, action: remove)
            } label: {
                Label("Ações de \(task.title)", systemImage: "ellipsis")
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            }
        }
    }
}

extension TaskKind {
    var symbol: String {
        switch self {
        case .test: "testtube.2"
        case .feed: "fish"
        case .change: "drop.fill"
        case .trim: "scissors"
        case .clean: "sparkles"
        case .dose: "syringe"
        case .other: "calendar"
        }
    }
}

struct TaskLogRow: View {
    var log: TaskLog
    var body: some View {
        SummaryTile(title: log.title,
                    subtitle: [shortDate(log.date), log.skipped ? "Pulada" : "Concluída"].joined(separator: " · "),
                    detail: [log.quantity, log.notes].filter { !$0.isEmpty }.joined(separator: " · "),
                    icon: log.skipped ? "forward.end" : "checkmark.circle")
    }
}

struct TaskEditor: View {
    @Environment(TankStore.self) private var store
    @State var task: RoutineTask
    var parameters: [Parameter] = Parameter.allCases
    var kinds = TaskKind.allCases
    var onSave: (RoutineTask) throws -> Void
    @State private var notificationMessage: String?
    private var valid: Bool {
        !task.title.trimmed.isEmpty && (task.kind != .test || task.draft || task.testParameters?.isEmpty != true)
    }
    var body: some View {
        EditorShell(title: "Tarefa", valid: valid, save: {
            task.title = task.title.trimmed
            if task.kind != .test { task.testParameters = nil }
            try onSave(task)
        }) {
            Section("Tarefa") {
                TextField(task.kind == .feed ? "Nome da ração" : "Nome", text: $task.title)
                if kinds.count > 1 {
                    ChoiceField(title: "Tipo", selection: $task.kind, options: kinds)
                }
                if task.finished {
                    Button("Reativar tarefa", systemImage: "arrow.clockwise") {
                        task.finished = false
                        task.due = .now
                        task.anchor = nil
                    }
                }
            }
            Section("Programação") {
                DatePicker("Agendada para", selection: Binding(get: { task.due }, set: { task.due = $0; task.anchor = nil }))
                ChoiceField(title: "Repetir", selection: $task.rule, options: RepeatRule.allCases).accessibilityIdentifier("task-repeat")
            }.disabled(task.finished)
            if task.kind == .test {
                Section {
                    ForEach(parameters, id: \.self) { parameter in
                        Toggle(parameter.rawValue, isOn: Binding(
                            get: { selectedParameters.contains(parameter) },
                            set: { selected in
                                var values = Set(selectedParameters)
                                if selected { values.insert(parameter) } else { values.remove(parameter) }
                                task.testParameters = parameters.filter { values.contains($0) }
                            }
                        ))
                    }
                } header: {
                    Text("Testes programados")
                } footer: {
                    Text("Selecione ao menos um parâmetro para agendar o teste.")
                }
            }
            Toggle("Manter como rascunho", isOn: $task.draft)
            Toggle("Lembrete no iPhone", isOn: $task.reminder)
                .onChange(of: task.reminder) { _, enabled in
                    guard enabled, store.remindersEnabled else { return }
                    Task {
                        do {
                            let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                            notificationMessage = allowed ? nil : "As notificações estão desativadas. Você pode ativá-las nos Ajustes do iPhone."
                            store.refreshReminders()
                        } catch { notificationMessage = error.localizedDescription }
                    }
                }
            if let notificationMessage { Text(notificationMessage).font(.footnote).foregroundStyle(.secondary) }
            NotesField(value: $task.notes)
        }
        .onChange(of: task.rule) { _, _ in task.anchor = nil }
        .onAppear {
            if task.kind == .test && !task.draft && task.testParameters?.isEmpty == true,
               store.tanks.contains(where: { tank in tank.tasks.contains { $0.id == task.id } }) {
                task.testParameters = nil
            }
        }
    }

    private var selectedParameters: [Parameter] { task.testParameters ?? parameters }
}

struct TaskCompletionEditor: View {
    var task: RoutineTask
    var tankName: String
    var onSave: (TaskLog) throws -> Void
    @State private var quantity = ""
    @State private var notes = ""
    @State private var date = Date()
    var body: some View {
        EditorShell(title: "Concluir tarefa", valid: true, save: {
            try onSave(TaskLog(title: task.title, kind: task.kind, date: date,
                               quantity: quantity.trimmed, notes: notes.trimmed))
        }) {
            DetailRow(title: task.title, value: tankName)
            DatePicker("Realizada em", selection: $date, in: ...Date())
            TextField("Quantidade e unidade, opcional", text: $quantity)
            NotesField(value: $notes)
        }
    }
}

struct PostponeEditor: View {
    var task: RoutineTask
    var onSave: (RoutineTask) throws -> Void
    @State private var date = Date().addingTimeInterval(3600)
    var body: some View {
        EditorShell(title: "Adiar ocorrência", valid: date > task.due && date > Date(), save: {
            var changed = task
            changed.anchor = changed.anchor ?? changed.due
            changed.due = date
            try onSave(changed)
        }) {
            DatePicker("Nova data e hora", selection: $date)
            Text("O horário das próximas ocorrências segue a programação original.").font(.footnote)
        }
        .onAppear { date = max(task.due, Date()).addingTimeInterval(3600) }
    }
}

enum AgendaFilter: String, CaseIterable { case today = "Hoje", next = "Próximas", history = "Histórico" }
