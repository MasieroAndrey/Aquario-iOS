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
        var dates = task.due > now ? [task.due] : []
        var cursor = task.anchor ?? task.due
        // Catch up from older schedules without queuing past notifications.
        for _ in 0..<3660 {
            guard dates.count < 64, let next = task.rule.next(after: cursor) else { break }
            cursor = next
            if next > max(now, task.due) { dates.append(next) }
        }
        return dates
    }
}

struct TaskSelection: Identifiable {
    let tank: Tank
    let task: RoutineTask
    var id: String { "\(tank.id.uuidString)-\(task.id.uuidString)" }
}

struct RoutineScreen: View {
    @Environment(TankStore.self) private var store
    let tank: Tank
    @State private var all = false
    @State private var day = Date()
    @State private var filter = AgendaFilter.today
    @State private var editor: TaskSelection?
    @State private var test: TaskSelection?
    @State private var completion: TaskSelection?
    @State private var postponing: TaskSelection?
    @State private var skipping: TaskSelection?
    @State private var error: String?

    private var visible: [Tank] { all ? store.tanks : [tank] }
    private var tasks: [TaskSelection] {
        visible.flatMap { aquarium in
            aquarium.tasks.filter { !$0.finished }.map { TaskSelection(tank: aquarium, task: $0) }
        }.sorted { $0.task.due < $1.task.due }
    }
    var body: some View {
        AquaPage {
            SectionHeading(title: "Um cuidado de cada vez", detail: tank.name)
            Toggle("Todos os aquários", isOn: $all)
            Picker("Período", selection: $filter) {
                ForEach(AgendaFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            if filter == .today {
                WeekSelector(selected: $day)
                let progress = visible.map { $0.progress(on: day) }
                DailyProgressCard(completed: progress.reduce(0) { $0 + $1.completed }, total: progress.reduce(0) { $0 + $1.total })
                let today = tasks.filter {
                    $0.task.occurrence(on: day) != nil
                }
                ForEach(today) { selection in
                    if let occurrence = selection.task.occurrence(on: day),
                       Calendar.current.isDate(occurrence, inSameDayAs: selection.task.anchor ?? selection.task.due) {
                        taskCard(selection)
                    } else {
                        AquaCard(padding: 16) {
                            SummaryTile(title: selection.task.title,
                                        subtitle: all ? selection.tank.name : selection.task.kind.rawValue,
                                        detail: "Próxima ocorrência programada", icon: "calendar")
                        }
                    }
                }
                let completed = visible.flatMap { aquarium in
                    aquarium.logs.filter { log in
                        guard let date = log.originalDue ?? log.scheduledFor else { return false }
                        return Calendar.current.isDate(date, inSameDayAs: day)
                    }.map { (aquarium.name, $0) }
                }
                ForEach(completed, id: \.1.id) { name, log in
                    AquaCard { TaskLogRow(log: log, tankName: all ? name : nil) }
                }
                let old = tasks.filter {
                    !$0.task.draft && $0.task.due < Calendar.current.startOfDay(for: Date()) &&
                    !Calendar.current.isDate($0.task.anchor ?? $0.task.due, inSameDayAs: day)
                }
                if !old.isEmpty {
                    SectionHeading(title: "Atrasadas")
                    ForEach(old) { selection in taskCard(selection) }
                }
                ForEach(visible) { aquarium in
                    if all { Text(aquarium.name).font(.headline) }
                    DiaryCard(tank: aquarium, date: day)
                }
            } else if filter == .next {
                ForEach(tasks.filter { !$0.task.draft }) { selection in taskCard(selection) }
            } else {
                let logs = visible.flatMap { aquarium in aquarium.logs.map { (aquarium.name, $0) } }.sorted { $0.1.date > $1.1.date }
                if logs.isEmpty { Text("Seu histórico começa com o primeiro cuidado.").foregroundStyle(.secondary) }
                ForEach(logs, id: \.1.id) { name, log in
                    AquaCard { TaskLogRow(log: log, tankName: all ? name : nil) }
                }
                ForEach(visible) { aquarium in
                    ForEach(aquarium.diary.sorted { $0.day > $1.day }) { entry in
                        if all { Text(aquarium.name).font(.headline) }
                        DiaryCard(tank: aquarium, date: entry.date)
                    }
                }
            }
            PrimaryAction(title: "Nova tarefa", icon: "plus") {
                editor = TaskSelection(tank: tank, task: RoutineTask())
            }
            if all { Text("Novas tarefas serão criadas em \(tank.name).").font(.footnote).foregroundStyle(.secondary) }
            let drafts = tasks.filter { $0.task.draft }
            if !drafts.isEmpty {
                SectionHeading(title: "Rascunhos", detail: "Ative quando fizerem parte da sua rotina.")
                ForEach(drafts) { selection in
                    Button { editor = selection } label: {
                        AquaCard { SummaryTile(title: selection.task.title, subtitle: selection.tank.name, detail: "Editar e ativar", icon: "doc") }
                    }.buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $editor) { selection in
            TaskEditor(task: selection.task) { task in try persist(task, in: selection.tank.id) }
        }
        .sheet(item: $test) { WaterTestEditor(tank: $0.tank, task: $0.task) }
        .sheet(item: $completion) { selection in
            TaskCompletionEditor(selection: selection) { log in try finish(selection, log: log) }
        }
        .sheet(item: $postponing) { selection in
            PostponeEditor(task: selection.task) { task in try persist(task, in: selection.tank.id) }
        }
        .confirmationDialog("Pular esta ocorrência?", isPresented: Binding(
            get: { skipping != nil }, set: { if !$0 { skipping = nil } }
        ), titleVisibility: .visible) {
            Button("Pular ocorrência", role: .destructive) {
                guard let selection = skipping else { return }
                do { try finish(selection, log: TaskLog(title: selection.task.title, kind: selection.task.kind, skipped: true)) }
                catch { self.error = error.localizedDescription }
                skipping = nil
            }
            Button("Cancelar", role: .cancel) { skipping = nil }
        }
        .errorAlert($error)
    }

    private func complete(_ selection: TaskSelection) {
        if selection.task.kind == .test { test = selection }
        else if [.feed, .trim].contains(selection.task.kind) && selection.task.notes.isEmpty {
            do { try finish(selection, log: TaskLog(title: selection.task.title, kind: selection.task.kind)) }
            catch { self.error = error.localizedDescription }
        } else { completion = selection }
    }
    private func persist(_ task: RoutineTask, in id: UUID) throws {
        try store.update(id) { tank in
            tank.tasks.removeAll { $0.id == task.id }
            tank.tasks.append(task)
        }
    }
    private func finish(_ selection: TaskSelection, log: TaskLog) throws {
        try store.complete(selection, log: log)
    }

    private func taskCard(_ selection: TaskSelection) -> some View {
        AquaCard(padding: 16) {
            TaskRow(selection: selection, showTank: all, edit: { editor = selection },
                    complete: { complete(selection) }, postpone: { postponing = selection }, skip: { skipping = selection })
        }
    }

}

struct TaskRow: View {
    var selection: TaskSelection
    var showTank: Bool
    var edit: () -> Void
    var complete: () -> Void
    var postpone: () -> Void
    var skip: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button(action: complete) {
                Image(systemName: "circle").font(.title2).frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("Concluir \(selection.task.title)")
            SummaryTile(title: selection.task.title,
                        subtitle: showTank ? selection.tank.name : selection.task.kind.rawValue,
                        detail: "\(shortDate(selection.task.due)) · \(selection.task.rule.rawValue)", icon: "calendar")
            Menu {
                Button("Concluir", systemImage: "checkmark", action: complete)
                Button("Adiar", systemImage: "clock", action: postpone)
                Button("Editar", systemImage: "pencil", action: edit)
                Button("Pular", systemImage: "forward.end", role: .destructive, action: skip)
            } label: { Label("Ações de \(selection.task.title)", systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
        }
    }
}

struct TaskLogRow: View {
    var log: TaskLog
    var tankName: String?
    var body: some View {
        SummaryTile(title: log.title,
                    subtitle: [tankName, shortDate(log.date), log.skipped ? "Pulada" : "Concluída"].compactMap { $0 }.joined(separator: " · "),
                    detail: [log.quantity, log.notes].filter { !$0.isEmpty }.joined(separator: " · "),
                    icon: log.skipped ? "forward.end" : "checkmark.circle")
    }
}

struct TaskEditor: View {
    @Environment(TankStore.self) private var store
    @State var task: RoutineTask
    var onSave: (RoutineTask) throws -> Void
    @State private var notificationMessage: String?
    var body: some View {
        EditorShell(title: "Tarefa", valid: !task.title.trimmed.isEmpty, save: {
            task.title = task.title.trimmed
            try onSave(task)
        }) {
            TextField("Nome", text: $task.title)
            ChoiceField(title: "Tipo", selection: $task.kind, options: TaskKind.allCases)
            DatePicker("Agendada para", selection: Binding(get: { task.due }, set: { task.due = $0; task.anchor = nil }))
            ChoiceField(title: "Repetir", selection: $task.rule, options: RepeatRule.allCases).accessibilityIdentifier("task-repeat")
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
    }
}

struct TaskCompletionEditor: View {
    var selection: TaskSelection
    var onSave: (TaskLog) throws -> Void
    @State private var quantity = ""
    @State private var notes = ""
    @State private var date = Date()
    var body: some View {
        EditorShell(title: "Concluir tarefa", valid: true, save: {
            try onSave(TaskLog(title: selection.task.title, kind: selection.task.kind, date: date,
                               quantity: quantity.trimmed, notes: notes.trimmed))
        }) {
            DetailRow(title: selection.task.title, value: selection.tank.name)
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
