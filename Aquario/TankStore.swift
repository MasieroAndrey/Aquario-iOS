import Foundation
import Observation
import SwiftData

@MainActor @Observable final class TankStore {
    let remindersEnabled: Bool
    private let container: ModelContainer
    private let context: ModelContext
    private(set) var tanks: [Tank]

    init(configuration: ModelConfiguration = ModelConfiguration(cloudKitDatabase: .none), remindersEnabled: Bool = true) throws {
        self.remindersEnabled = remindersEnabled
        container = try ModelContainer(for: StoredTank.self, configurations: configuration)
        context = container.mainContext
        context.autosaveEnabled = false
        tanks = try context.fetch(FetchDescriptor<StoredTank>()).map {
            try JSONDecoder().decode(Tank.self, from: $0.payload)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func save(_ tank: Tank) throws {
        let payload = try JSONEncoder().encode(tank)
        do {
            if let row = try context.fetch(FetchDescriptor<StoredTank>()).first(where: { $0.id == tank.id }) {
                row.payload = payload
            } else {
                context.insert(StoredTank(id: tank.id, payload: payload))
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        tanks.removeAll { $0.id == tank.id }
        tanks.append(tank)
        tanks.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        refreshReminders()
    }

    func update(_ id: UUID, _ change: (inout Tank) throws -> Void) throws {
        guard var tank = tanks.first(where: { $0.id == id }) else { throw AppError.missingTank }
        try change(&tank)
        try save(tank)
    }

    func complete(_ selection: TaskSelection, log: TaskLog, test: WaterTest? = nil) throws {
        try update(selection.tankID) { tank in
            guard let index = tank.tasks.firstIndex(where: { $0.id == selection.task.id }),
                  !tank.tasks[index].draft, !tank.tasks[index].finished,
                  tank.tasks[index].due == selection.task.due, tank.tasks[index].anchor == selection.task.anchor,
                  tank.tasks[index].kind == selection.task.kind, tank.tasks[index].rule == selection.task.rule,
                  tank.tasks[index].testParameters == selection.task.testParameters else { throw AppError.taskChanged }
            var recorded = log
            let task = tank.tasks[index]
            if let test {
                guard task.kind == .test, !recorded.skipped, !test.readings.isEmpty,
                      (task.testParameters ?? []).filter({ tank.parameters.contains($0) }).allSatisfy({ test.readings[$0] != nil }),
                      !tank.tests.contains(where: { $0.id == test.id }) else { throw AppError.invalidTaskTest }
                tank.tests.append(test)
                recorded.testID = test.id
            } else if task.kind == .test && !recorded.skipped {
                throw AppError.invalidTaskTest
            }
            recorded.title = task.title
            recorded.taskID = task.id
            recorded.scheduledFor = task.due
            recorded.originalDue = task.anchor ?? task.due
            tank.logs.append(recorded)
            tank.tasks[index].advance()
        }
    }

    func undoCompletion(_ tankID: UUID, logID: UUID) throws {
        try update(tankID) { tank in
            guard let logIndex = tank.logs.firstIndex(where: { $0.id == logID }),
                  let previous = tank.taskBeforeCompletion(tank.logs[logIndex]),
                  let taskIndex = tank.tasks.firstIndex(where: { $0.id == previous.id }) else { throw AppError.taskChanged }
            tank.tasks[taskIndex] = previous
            tank.logs.remove(at: logIndex)
        }
    }

    func remove(_ id: UUID) throws {
        guard let row = try context.fetch(FetchDescriptor<StoredTank>()).first(where: { $0.id == id }) else {
            throw AppError.missingTank
        }
        do {
            context.delete(row)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        tanks.removeAll { $0.id == id }
        refreshReminders()
    }

    func restore(_ backup: Backup) throws {
        try backup.validate()
        let rows = try backup.tanks.map { (id: $0.id, payload: try JSONEncoder().encode($0)) }
        do {
            let existing = try context.fetch(FetchDescriptor<StoredTank>())
            let incoming = Set(rows.map(\.id))
            for row in existing where !incoming.contains(row.id) { context.delete(row) }
            let byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
            for row in rows {
                if let current = byID[row.id] { current.payload = row.payload }
                else { context.insert(StoredTank(id: row.id, payload: row.payload)) }
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        tanks = backup.tanks.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        refreshReminders()
    }

    private var reminderRefresh: Task<Void, Never>?
    func refreshReminders() {
        guard remindersEnabled else { return }
        reminderRefresh?.cancel()
        let snapshot = tanks
        reminderRefresh = Task { await ReminderScheduler.refresh(snapshot) }
    }
}
