import SwiftUI

struct TaskKindMark: View {
    let kind: TaskKind

    var body: some View {
        AquaIcon(symbol: kind.symbol)
    }
}

extension TaskKind {
    var editorKinds: [Self] {
        switch self {
        case .trim, .clean, .dose, .other: [.trim, .clean, .dose, .other]
        default: [self]
        }
    }

    var symbol: String {
        switch self {
        case .test: "testtube.2"
        case .feed: "fork.knife"
        case .change: "drop.fill"
        case .trim: "scissors"
        case .clean: "sparkles"
        case .dose: "syringe"
        case .medication: "pill"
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

enum CareCategory: String, CaseIterable, Identifiable {
    case feeding = "Alimentação"
    case testing = "Testes"
    case waterChange = "TPA"
    case medication = "Medicações"
    case other = "Outros"

    var id: Self { self }

    init(kind: TaskKind) {
        switch kind {
        case .feed: self = .feeding
        case .test: self = .testing
        case .change: self = .waterChange
        case .medication: self = .medication
        case .trim, .clean, .dose, .other: self = .other
        }
    }

    var addKind: TaskKind {
        switch self {
        case .feeding: .feed
        case .testing: .test
        case .waterChange: .change
        case .medication: .medication
        case .other: .other
        }
    }

    var addLabel: String {
        switch self {
        case .feeding: "Adicionar alimentação"
        case .testing: "Agendar teste da água"
        case .waterChange: "Adicionar TPA"
        case .medication: "Adicionar medicação"
        case .other: "Adicionar cuidado"
        }
    }

    var symbol: String {
        switch self {
        case .feeding: "fork.knife"
        case .testing: "testtube.2"
        case .waterChange: "drop.fill"
        case .medication: "pill"
        case .other: "wrench.and.screwdriver"
        }
    }
}

struct DayCareSection: Identifiable {
    struct Occurrence: Identifiable {
        let task: RoutineTask
        let date: Date

        struct ID: Hashable {
            let task: UUID
            let date: Date
        }

        var id: ID { ID(task: task.id, date: date) }
        var isActionable: Bool { !task.draft && date == task.due }
        var isOverdue: Bool { isActionable && date < Calendar.current.startOfDay(for: .now) }
    }

    let category: CareCategory
    let pending: [Occurrence]
    let logs: [TaskLog]

    var id: CareCategory { category }
    var count: Int { pending.count + logs.count }

    static func forDay(_ day: Date, in tank: Tank) -> [Self] {
        let pending = tank.tasks.compactMap { task -> Occurrence? in
            if task.draft && !task.finished && Calendar.current.isDate(task.due, inSameDayAs: day) {
                return Occurrence(task: task, date: task.due)
            }
            return task.occurrence(on: day).map { Occurrence(task: task, date: $0) }
        }.sorted { $0.date < $1.date }
        let logs = tank.logs(on: day).sorted { $0.date < $1.date }
        let pendingByCategory = Dictionary(grouping: pending) { CareCategory(kind: $0.task.kind) }
        let logsByCategory = Dictionary(grouping: logs) { CareCategory(kind: $0.kind) }

        return CareCategory.allCases.map { category in
            Self(category: category, pending: pendingByCategory[category] ?? [], logs: logsByCategory[category] ?? [])
        }
    }
}

struct CareSectionCard<Content: View>: View {
    let section: DayCareSection
    let add: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        AquaPanel {
            HStack(spacing: 11) {
                AquaIcon(symbol: section.category.symbol, fill: AquaTheme.surface)
                Text(section.category.rawValue)
                    .font(AquaTheme.title(.title3))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if section.count > 0 {
                    Text(section.count, format: .number)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(AquaTheme.surface, in: Capsule())
                        .foregroundStyle(AquaTheme.accent)
                        .accessibilityLabel(section.count == 1 ? "1 cuidado" : "\(section.count) cuidados")
                } else {
                    Text(section.category == .waterChange ? "Sem TPA no dia" : "Sem cuidados")
                        .font(.caption)
                        .foregroundStyle(AquaTheme.muted)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("care-empty-\(section.category.rawValue)")
                }
                Button(section.category.addLabel, systemImage: "plus", action: add)
                    .buttonStyle(AquaIconButtonStyle())
            }
        } content: {
            if section.count > 0 {
                VStack(alignment: .leading, spacing: 7, content: content)
                    .padding(12)
            }
        }
    }
}
