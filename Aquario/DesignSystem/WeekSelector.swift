import SwiftUI

struct WeekSelector<Footer: View>: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selected: Date
    let tank: Tank
    @ViewBuilder var footer: () -> Footer

    @State private var isExpanded = false

    private let calendar = SundayWeek.calendar

    var body: some View {
        AquaCard(padding: 10) { calendarContent }
    }

    private var calendarContent: some View {
        VStack(spacing: 6) {
            navigationHeader
            calendarDays
            Divider()
            dateCaption
            controls
        }
    }

    private var navigationHeader: some View {
        HStack(spacing: 3) {
            periodArrow(-1)
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(selected, format: .dateTime.month(.wide).year())
                        .font(AquaTheme.title(.title2))
                        .multilineTextAlignment(.center)
                    expansionIcon
                }
                .foregroundStyle(AquaTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(selected.formatted(.dateTime.month(.wide).year().locale(locale)))
            .accessibilityValue(isExpanded ? "Mês expandido" : "Semana")
            .accessibilityHint(isExpanded ? "Mostra a semana da data selecionada" : "Mostra todos os dias do mês")
            .accessibilityIdentifier("calendar-month-title")
            periodArrow(1)
        }
    }

    private var expansionIcon: some View {
        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(AquaTheme.accent)
            .accessibilityHidden(true)
    }

    private func periodArrow(_ direction: Int) -> some View {
        let label: LocalizedStringKey = direction < 0
            ? (isExpanded ? "Mês anterior" : "Semana anterior")
            : (isExpanded ? "Próximo mês" : "Próxima semana")
        return Button(label, systemImage: direction < 0 ? "chevron.left" : "chevron.right") {
            let component: Calendar.Component = isExpanded ? .month : .day
            let offset = isExpanded ? direction : direction * 7
            if let date = calendar.date(byAdding: component, value: offset, to: selected) {
                selected = date
            }
        }
        .buttonStyle(CalendarArrowStyle())
    }

    private var calendarDays: some View {
        Group {
            if isExpanded {
                monthGrid
            } else {
                HStack(spacing: 3) {
                    ForEach(SundayWeek.days(containing: selected), id: \.self) { date in
                        dateTile(date, showsWeekday: true)
                    }
                }
                .accessibilityIdentifier("calendar-week-strip")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var monthGrid: some View {
        let layout = SundayWeek.monthLayout(containing: selected)
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 3), count: 7)
        return VStack(spacing: 3) {
            HStack(spacing: 3) {
                ForEach(SundayWeek.days(containing: selected), id: \.self) { date in
                    weekday(date, chosen: false)
                        .frame(maxWidth: .infinity, minHeight: 22)
                }
            }
            .accessibilityHidden(true)
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(0..<(layout.leadingBlanks + layout.days.count), id: \.self) { index in
                    if index < layout.leadingBlanks {
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    } else {
                        dateTile(layout.days[index - layout.leadingBlanks], showsWeekday: false)
                    }
                }
            }
        }
        .accessibilityIdentifier("calendar-month-grid")
    }

    private func dateTile(_ date: Date, showsWeekday: Bool) -> some View {
        let chosen = calendar.isDate(date, inSameDayAs: selected)
        let today = calendar.isDateInToday(date)
        let hasTPA = tank.hasCalendarWaterChange(on: date)
        let shape = RoundedRectangle(cornerRadius: 7)
        return Button {
            selected = date
        } label: {
            VStack(spacing: 3) {
                if showsWeekday { weekday(date, chosen: chosen) }
                Text(date, format: .dateTime.day())
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                Image(systemName: "drop.fill")
                    .font(.system(size: 8, weight: .semibold))
                    .frame(height: 10)
                    .opacity(hasTPA ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: showsWeekday ? 56 : 44)
            .foregroundStyle(chosen ? Color.white : AquaTheme.ink)
            .background(chosen ? Self.selectedFill : .clear, in: shape)
            .overlay {
                if chosen && colorScheme == .dark {
                    shape.strokeBorder(AquaTheme.accent.opacity(0.7), lineWidth: 1)
                } else if !chosen && today {
                    shape.strokeBorder(AquaTheme.accent, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(locale)))
        .accessibilityValue(hasTPA ? "Com TPA" : "")
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("calendar-day-\(calendar.component(.day, from: date))")
    }

    private static var selectedFill: Color { AquaTheme.adaptive(0x1C5C69, 0x17434D) }

    private func weekday(_ date: Date, chosen: Bool) -> some View {
        Text(date, format: .dateTime.weekday(.narrow))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(chosen ? .white : AquaTheme.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }

    private var dateCaption: some View {
        Text(selected, format: .dateTime.weekday(.wide).day().month(.abbreviated).year())
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 3)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("today-date")
    }

    private var controls: some View {
        HStack(spacing: 4) {
            footer()
            Spacer(minLength: 2)
            if !calendar.isDateInToday(selected) {
                Button("Hoje") { selected = .now }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AquaTheme.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Voltar para hoje")
            }
        }
        .padding(.horizontal, 3)
    }

}

private struct CalendarArrowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AquaTheme.accent)
            .frame(width: 44, height: 44)
            .background(AquaTheme.tint.opacity(configuration.isPressed ? 1 : 0.55), in: Circle().inset(by: 4))
            .contentShape(Rectangle())
    }
}

private extension Tank {
    func hasCalendarWaterChange(on day: Date) -> Bool {
        tasks.contains { $0.kind == .change && $0.occurrence(on: day) != nil } ||
            logs(on: day).contains { $0.kind == .change && !$0.skipped }
    }
}

private enum SundayWeek {
    static let calendar: Calendar = {
        var calendar = Calendar.current
        calendar.firstWeekday = 1
        return calendar
    }()

    static func days(containing date: Date) -> [Date] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }

    static func monthLayout(containing date: Date) -> (days: [Date], leadingBlanks: Int) {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let range = calendar.range(of: .day, in: .month, for: date) else { return ([], 0) }
        let days = (0..<range.count).compactMap { calendar.date(byAdding: .day, value: $0, to: month.start) }
        return (days, calendar.component(.weekday, from: month.start) - 1)
    }
}
