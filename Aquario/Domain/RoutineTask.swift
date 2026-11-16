import Foundation

enum TaskKind: String, Codable, CaseIterable {
    case test = "Teste da água", feed = "Alimentação", change = "Troca de água", trim = "Poda", clean = "Limpeza", dose = "Dosagem", medication = "Medicação", other = "Outra"
}
enum RepeatRule: String, Codable, CaseIterable {
    case once = "Uma vez", daily = "Diariamente", weekly = "Semanalmente", biweekly = "A cada 2 semanas", triweekly = "A cada 3 semanas", fourWeeks = "A cada 4 semanas", monthly = "Mensalmente"
    func next(after date: Date) -> Date? {
        let calendar = Calendar.current
        switch self {
        case .once: return nil
        case .daily: return calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly: return calendar.date(byAdding: .day, value: 7, to: date)
        case .biweekly: return calendar.date(byAdding: .day, value: 14, to: date)
        case .triweekly: return calendar.date(byAdding: .day, value: 21, to: date)
        case .fourWeeks: return calendar.date(byAdding: .day, value: 28, to: date)
        case .monthly: return calendar.date(byAdding: .month, value: 1, to: date)
        }
    }
}
struct RoutineTask: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var kind: TaskKind = .other
    var due = Date()
    var anchor: Date?
    var rule: RepeatRule = .once
    var reminder = false
    var draft = false
    var finished = false
    var notes = ""
    var testParameters: [Parameter]?
    var medicationDose: String?
    var waterChangePercent: Double?

    var plannedQuantity: String? {
        switch kind {
        case .medication: medicationDose
        case .change: waterChangePercent.map { "\(decimal($0))%" }
        default: nil
        }
    }
    func occurrence(on date: Date) -> Date? {
        guard !draft, !finished, let interval = Calendar.current.dateInterval(of: .day, for: date) else { return nil }
        if interval.contains(due), due < interval.end { return due }
        guard due < interval.start else { return nil }
        var occurrence = due
        var next = nextDue
        for _ in 0..<3660 {
            if occurrence >= interval.end { return nil }
            if occurrence >= interval.start { return occurrence }
            guard let following = next, following > occurrence else { return nil }
            occurrence = following
            next = rule.next(after: occurrence)
        }
        return nil
    }

    var nextDue: Date? {
        var next = rule.next(after: anchor ?? due)
        guard anchor != nil else { return next }
        let calendar = Calendar.current
        // Keep the original cadence and merge occurrences covered by the postponement.
        while let date = next, calendar.compare(date, to: due, toGranularity: .day) != .orderedDescending {
            next = rule.next(after: date)
        }
        return next
    }

    mutating func advance() {
        if let next = nextDue { due = next; anchor = nil }
        else { finished = true }
    }
}
struct TaskSelection: Identifiable {
    let tankID: UUID
    let task: RoutineTask
    var id: UUID { task.id }
}

struct TaskLog: Codable, Identifiable {
    var id = UUID()
    var title: String
    var kind: TaskKind
    var date = Date()
    var skipped = false
    var quantity = ""
    var notes = ""
    var testID: UUID?
    var taskID: UUID?
    var scheduledFor: Date?
    var originalDue: Date?
    var scheduledDate: Date? { scheduledFor ?? originalDue }
}

extension Tank {
    func logs(on date: Date) -> [TaskLog] {
        logs.filter { log in
            log.scheduledDate.map { Calendar.current.isDate($0, inSameDayAs: date) } == true
        }
    }

    func progress(on date: Date) -> (completed: Int, total: Int) {
        let recorded = logs(on: date)
        let pending = tasks.filter { $0.occurrence(on: date) != nil }
        return (recorded.filter { !$0.skipped }.count, recorded.count + pending.count)
    }

    func taskBeforeCompletion(_ log: TaskLog) -> RoutineTask? {
        guard let taskID = log.taskID, let scheduled = log.scheduledFor,
              let current = tasks.first(where: { $0.id == taskID }), !current.draft,
              logs.last(where: { $0.taskID == taskID })?.id == log.id else { return nil }
        var previous = current
        previous.due = scheduled
        previous.anchor = log.originalDue == scheduled ? nil : log.originalDue
        previous.finished = false
        var advanced = previous
        advanced.advance()
        let legacyDue = previous.rule.next(after: previous.anchor ?? previous.due)
        let matches = current.due == advanced.due && current.anchor == advanced.anchor && current.finished == advanced.finished
        let matchesLegacy = current.anchor == nil && !current.finished && legacyDue == current.due
        return matches || matchesLegacy ? previous : nil
    }

    mutating func completeTask(_ expected: RoutineTask, log: TaskLog, test: WaterTest?) throws {
        guard let index = tasks.firstIndex(where: { $0.id == expected.id }),
              !tasks[index].draft, !tasks[index].finished,
              tasks[index].due == expected.due, tasks[index].anchor == expected.anchor,
              tasks[index].kind == expected.kind, tasks[index].rule == expected.rule,
              tasks[index].testParameters == expected.testParameters,
              tasks[index].medicationDose == expected.medicationDose,
              tasks[index].waterChangePercent == expected.waterChangePercent else { throw AppError.taskChanged }
        var recorded = log
        let task = tasks[index]
        if let test {
            guard task.kind == .test, !recorded.skipped, !test.readings.isEmpty,
                  (task.testParameters ?? []).filter({ parameters.contains($0) }).allSatisfy({ test.readings[$0] != nil }),
                  !tests.contains(where: { $0.id == test.id }) else { throw AppError.invalidTaskTest }
            tests.append(test)
            recorded.testID = test.id
        } else if task.kind == .test && !recorded.skipped {
            throw AppError.invalidTaskTest
        }
        recorded.title = task.title
        recorded.taskID = task.id
        recorded.scheduledFor = task.due
        recorded.originalDue = task.anchor ?? task.due
        logs.append(recorded)
        tasks[index].advance()
    }

    mutating func undoTaskCompletion(logID: UUID) throws {
        guard let logIndex = logs.firstIndex(where: { $0.id == logID }),
              let previous = taskBeforeCompletion(logs[logIndex]),
              let taskIndex = tasks.firstIndex(where: { $0.id == previous.id }) else { throw AppError.taskChanged }
        tasks[taskIndex] = previous
        logs.remove(at: logIndex)
    }
}
