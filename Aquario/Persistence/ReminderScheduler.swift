import Foundation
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
