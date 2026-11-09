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

    func update(_ id: UUID, _ change: (inout Tank) -> Void) throws {
        guard var tank = tanks.first(where: { $0.id == id }) else { throw AppError.missingTank }
        change(&tank)
        try save(tank)
    }

    func complete(_ selection: TaskSelection, log: TaskLog) throws {
        try update(selection.tank.id) { tank in
            guard let index = tank.tasks.firstIndex(where: { $0.id == selection.task.id }),
                  !tank.tasks[index].finished, tank.tasks[index].due == selection.task.due,
                  tank.tasks[index].anchor == selection.task.anchor else { return }
            var recorded = log
            recorded.taskID = selection.task.id
            recorded.scheduledFor = selection.task.due
            recorded.originalDue = selection.task.anchor ?? selection.task.due
            tank.logs.append(recorded)
            tank.tasks[index].advance()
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
