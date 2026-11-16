import SwiftUI

struct WeekSelector: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale
    @Binding var selected: Date
    let tank: Tank
    @State private var displayedMonth: Date?

    private var weekDates: [Date] {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: selected)?.start ?? selected
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        AquaPanel {
            navigator
        } content: {
            VStack(spacing: 12) {
                if let displayedMonth {
                    month(displayedMonth)
                } else {
                    week
                }
                Divider()
                selectedDate
            }
            .padding(12)
        }
        .onChange(of: selected) {
            if displayedMonth != nil { displayedMonth = monthStart(selected) }
        }
    }

    private var navigator: some View {
        HStack(spacing: 4) {
            Button {
                displayedMonth = displayedMonth == nil ? monthStart(selected) : nil
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(displayedMonth ?? selected, format: .dateTime.month(.wide).year())
                            .font(.headline)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    Text(displayedMonth == nil ? "Semana" : "Mês")
                        .font(.caption)
                        .foregroundStyle(AquaTheme.muted)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(AquaTheme.ink)
            .accessibilityLabel(displayedMonth == nil ? "Escolher data" : "Mostrar semana")
            .accessibilityValue((displayedMonth ?? selected).formatted(.dateTime.month(.wide).year()))

            Button(displayedMonth == nil ? "Semana anterior" : "Mês anterior", systemImage: "chevron.left") {
                move(-1)
            }
            .buttonStyle(AquaIconButtonStyle())

            Button(displayedMonth == nil ? "Próxima semana" : "Próximo mês", systemImage: "chevron.right") {
                move(1)
            }
            .buttonStyle(AquaIconButtonStyle())
        }
        .foregroundStyle(AquaTheme.accent)
    }

    @ViewBuilder private var week: some View {
        if typeSize >= .xxxLarge {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                dayButtons(weekDates, showsWeekday: true)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 2) { dayButtons(weekDates, showsWeekday: true) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
                    dayButtons(weekDates, showsWeekday: true)
                }
            }
        }
    }

    private func month(_ start: Date) -> some View {
        var calendar = Calendar.current
        let firstWeekday = calendar.firstWeekday
        calendar.locale = locale
        let leadingBlanks = (calendar.component(.weekday, from: start) - firstWeekday + 7) % 7
        let weekdays = calendar.veryShortStandaloneWeekdaySymbols
        let dayCount = calendar.range(of: .day, in: .month, for: start)?.count ?? 0
        let dates = (0..<dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }

        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 2), count: 7), spacing: 4) {
            ForEach(0..<7) { position in
                Text(weekdays[(firstWeekday - 1 + position) % 7])
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AquaTheme.muted)
                    .accessibilityHidden(true)
            }
            ForEach(0..<leadingBlanks) { _ in
                Color.clear.frame(height: 44).accessibilityHidden(true)
            }
            dayButtons(dates, showsWeekday: false)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier("calendar-month-grid")
    }

    private var selectedDate: some View {
        let isToday = Calendar.current.isDateInToday(selected)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(selected, format: .dateTime.weekday(.wide).day().month(.wide).year())
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today-date")
                HStack(spacing: 12) {
                    Label("Cuidados", systemImage: "circle.fill")
                    Label("Medições", systemImage: "testtube.2")
                }
                .font(.caption2)
                .foregroundStyle(AquaTheme.muted)
                .accessibilityHidden(true)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isToday {
                Button("Voltar para hoje") { selected = .now }
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
    }

    private func dayButtons(_ dates: [Date], showsWeekday: Bool) -> some View {
        let calendar = Calendar.current
        let daysWithReadings = Set(tank.tests.filter { !$0.readings.isEmpty }.map { calendar.startOfDay(for: $0.date) })
        return ForEach(dates, id: \.self) { day in
            let chosen = calendar.isDate(day, inSameDayAs: selected)
            let progress = tank.progress(on: day)
            let today = calendar.isDateInToday(day)
            let hasTPA = tank.tasks.contains { $0.kind == .change && $0.occurrence(on: day) != nil } ||
                tank.logs(on: day).contains { $0.kind == .change && !$0.skipped }
            let hasReading = daysWithReadings.contains(calendar.startOfDay(for: day))
            let taskSummary = progress.total == 0 ? "Sem tarefas" :
                "\(progress.completed) de \(progress.total) concluídas"

            Button { selected = day } label: {
                VStack(spacing: 7) {
                    if showsWeekday {
                        Text(day, format: .dateTime.weekday(.narrow))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AquaTheme.muted)
                    }
                    VStack(spacing: 4) {
                        Text(day, format: .dateTime.day())
                            .font(.system(.title3, design: .rounded).weight(.semibold))
                            .monospacedDigit()
                        HStack(spacing: 4) {
                            Image(systemName: hasTPA ? "drop.fill" : "circle.fill").opacity(progress.total > 0 ? 1 : 0)
                            Image(systemName: "testtube.2").opacity(hasReading ? 1 : 0)
                        }
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(chosen ? AquaTheme.actionInk : AquaTheme.accent)
                        .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(chosen ? AquaTheme.actionInk : AquaTheme.ink)
                    .background(chosen ? AquaTheme.accent : (today ? AquaTheme.tint : .clear),
                                in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
                }
                .frame(minWidth: showsWeekday ? 39 : 0, maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            .accessibilityValue(taskSummary + (hasTPA ? ", com TPA" : "") + (hasReading ? ", com medições da água" : ""))
            .accessibilityAddTraits(chosen ? .isSelected : [])
        }
    }

    private func monthStart(_ date: Date) -> Date {
        Calendar.current.dateInterval(of: .month, for: date)?.start ?? date
    }

    private func move(_ direction: Int) {
        let calendar = Calendar.current
        if let displayedMonth {
            self.displayedMonth = calendar.date(byAdding: .month, value: direction, to: displayedMonth)
        } else {
            selected = calendar.date(byAdding: .day, value: direction * 7, to: selected) ?? selected
        }
    }
}
