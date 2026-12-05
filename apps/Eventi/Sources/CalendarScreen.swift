import SwiftUI
import EventiCore

enum CalendarMode: Hashable {
    case month, list
}

/// Monthly calendar (grid with category colors) or the month as a list.
struct CalendarScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @State private var month = MonthGrid.startOfMonth(Date())
    @State private var selectedDay: Date? = Calendar.eventi.startOfDay(for: Date())
    @State private var mode: CalendarMode = .month
    /// +1 when moving forward, −1 backward (slide direction).
    @State private var direction = 1

    var body: some View {
        let events = model.filteredEvents
        ScreenScroll {
            ConnectedButtonGroup(options: [(value: CalendarMode.month, title: "Mese", icon: "calendar"),
                                           (value: CalendarMode.list, title: "Lista", icon: "list.bullet")],
                                 selection: $mode)
            CategoryFilterBar()
            monthHeader
            if mode == .month {
                MonthGridView(month: month, events: events, selectedDay: $selectedDay)
                    .id(month)
                    .transition(.asymmetric(insertion: .move(edge: direction > 0 ? .trailing : .leading).combined(with: .opacity),
                                            removal: .opacity))
                    .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                        if abs(v.translation.width) > abs(v.translation.height) {
                            go(v.translation.width < 0 ? 1 : -1)
                        }
                    })
                dayList(events)
            } else {
                monthList(events)
            }
            Color.clear.frame(height: 90)
        }
        .navigationTitle("Calendario")
        .navigationDestination(for: EventRoute.self) { EventDetailView(eventID: $0.id) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Oggi") {
                    let today = MonthGrid.startOfMonth(model.now)
                    direction = today > month ? 1 : -1
                    withAnimation(.m3Spatial) {
                        month = today
                        selectedDay = Calendar.eventi.startOfDay(for: model.now)
                    }
                }
            }
        }
        .overlay(alignment: .bottomTrailing) { NewEventFAB(day: mode == .month ? selectedDay : nil) }
        .sensoryFeedback(.selection, trigger: selectedDay)
    }

    private var monthHeader: some View {
        HStack {
            Button { go(-1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 18, weight: .heavy))
                    .frame(width: 48, height: 48)
                    .background(MorphShape(.cookie6).fill(m3.secondaryContainer))
            }
            .buttonStyle(SquishStyle())
            .accessibilityLabel("Mese precedente")
            Spacer()
            Text(Format.monthYear(month).capitalized)
                .font(.m3HeadlineEmphasized)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .foregroundStyle(m3.onSurface)
                .contentTransition(.numericText())
            Spacer()
            Button { go(1) } label: {
                Image(systemName: "chevron.right").font(.system(size: 18, weight: .heavy))
                    .frame(width: 48, height: 48)
                    .background(MorphShape(.cookie6).fill(m3.secondaryContainer))
            }
            .buttonStyle(SquishStyle())
            .accessibilityLabel("Mese successivo")
        }
        .foregroundStyle(m3.onSecondaryContainer)
    }

    private func go(_ delta: Int) {
        direction = delta
        withAnimation(.m3Spatial) {
            month = MonthGrid.adding(months: delta, to: month)
            let cal = Calendar.eventi
            if let sel = selectedDay, !cal.isDate(sel, equalTo: month, toGranularity: .month) {
                selectedDay = cal.isDate(model.now, equalTo: month, toGranularity: .month) ? cal.startOfDay(for: model.now) : nil
            }
        }
    }

    @ViewBuilder
    private func dayList(_ events: [Event]) -> some View {
        if let day = selectedDay {
            let items = EventQuery.on(day, events)
            SectionTitle(Format.weekdayDayMonth(day).capitalized, trailing: items.isEmpty ? nil : Format.events(items.count))
            if items.isEmpty {
                Button { model.newEvent(day: day) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle.fill").font(.system(size: 20))
                        Text("Aggiungi un evento in questa data").font(.m3TitleSmall)
                        Spacer()
                    }
                    .foregroundStyle(m3.primary)
                    .padding(18)
                    .background(m3.primaryContainer.opacity(0.5), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                }
                .buttonStyle(SquishStyle())
            }
            EventGroup(events: items)
        } else {
            let items = EventQuery.inMonth(month, events)
            SectionTitle("Nel mese", trailing: Format.events(items.count))
            EventGroup(events: items)
        }
    }

    @ViewBuilder
    private func monthList(_ events: [Event]) -> some View {
        let items = EventQuery.inMonth(month, events)
        if items.isEmpty {
            EmptyStateView(icon: "calendar", title: "Mese libero", message: "Nessun evento in \(Format.monthYear(month)).")
        }
        EventGroup(events: items)
    }
}

/// 7-column month grid; each day shows up to three colored bars (one per event).
struct MonthGridView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let month: Date
    let events: [Event]
    @Binding var selectedDay: Date?

    var body: some View {
        let grid = MonthGrid(month: month)
        let cal = Calendar.eventi
        let monthEvents = EventQuery.inMonth(month, events)
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(MonthGrid.weekdaySymbols().enumerated()), id: \.offset) { i, s in
                    Text(s)
                        .font(.m3LabelMedium)
                        .foregroundStyle(i >= 5 ? m3.primary : m3.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(grid.weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 4) {
                    ForEach(week) { day in
                        DayCell(day: day,
                                events: day.inMonth ? EventQuery.on(day.date, monthEvents) : [],
                                isToday: cal.isDate(day.date, inSameDayAs: model.now),
                                isSelected: selectedDay.map { cal.isDate($0, inSameDayAs: day.date) } ?? false)
                            .onTapGesture {
                                guard day.inMonth else { return }
                                withAnimation(.m3Effects) {
                                    let d = cal.startOfDay(for: day.date)
                                    selectedDay = selectedDay == d ? nil : d
                                }
                            }
                    }
                }
            }
        }
        .padding(12)
        .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
    }
}

private struct DayCell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let day: MonthGrid.Day
    let events: [Event]
    let isToday: Bool
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 3) {
            Text("\(day.number)")
                .font(.system(size: 15, weight: isToday || isSelected ? .heavy : .medium, design: .rounded))
                .foregroundStyle(numberColor)
                .frame(width: 36, height: 36)
                .background {
                    // Today: cookie; selected: squircle that morphs into a cookie when also today.
                    if isToday || isSelected {
                        MorphShape(isToday ? .cookie9 : .squircle)
                            .fill(isToday ? m3.primary : m3.tertiaryContainer)
                            .scaleEffect(isSelected ? 1.08 : 1)
                    }
                }
                .animation(.m3Bouncy, value: isSelected)
            VStack(spacing: 2) {
                ForEach(events.prefix(3)) { e in
                    Capsule()
                        .fill(m3.tones(model.data.category(of: e).colorHex).accent)
                        .frame(height: 4)
                }
                if events.count > 3 {
                    Text("+\(events.count - 3)").font(.system(size: 8, weight: .bold)).foregroundStyle(m3.onSurfaceVariant)
                }
            }
            .padding(.horizontal, 5)
            .frame(height: 18, alignment: .top)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
        .background(isSelected ? m3.tertiaryContainer.opacity(0.3) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .opacity(day.inMonth ? 1 : 0.35)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Format.weekdayDayMonth(day.date)), \(events.isEmpty ? "nessun evento" : Format.events(events.count))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var numberColor: Color {
        if isToday { return m3.onPrimary }
        if isSelected { return m3.onTertiaryContainer }
        return m3.onSurface
    }
}
