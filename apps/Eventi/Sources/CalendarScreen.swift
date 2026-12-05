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
            StampSegment(options: [(value: CalendarMode.month, title: "Mese"), (value: CalendarMode.list, title: "Lista")],
                         selection: $mode)
                .padding(.top, 6)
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
        .overlay(alignment: .bottomTrailing) { StampFAB(day: mode == .month ? selectedDay : nil) }
        .sensoryFeedback(.selection, trigger: selectedDay)
    }

    private var monthHeader: some View {
        HStack {
            Button { go(-1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .black))
                    .foregroundStyle(Color.paper)
                    .frame(width: 44, height: 44)
                    .background(Color.ink, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(SquishStyle())
            .accessibilityLabel("Mese precedente")
            Spacer()
            Text(Format.monthYear(month).uppercased())
                .font(.bib(36))
                .foregroundStyle(Color.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .contentTransition(.numericText())
            Spacer()
            Button { go(1) } label: {
                Image(systemName: "chevron.right").font(.system(size: 17, weight: .black))
                    .foregroundStyle(Color.paper)
                    .frame(width: 44, height: 44)
                    .background(Color.ink, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(SquishStyle())
            .accessibilityLabel("Mese successivo")
        }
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
                        Image(systemName: "plus").font(.system(size: 16, weight: .black))
                        Text("AGGIUNGI IN QUESTA DATA").font(.tag(12)).tracking(1.4)
                        Spacer()
                    }
                    .foregroundStyle(Color.ink)
                    .padding(18)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ink, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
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
                        .foregroundStyle(i >= 5 ? Color.ink : Color.inkSoft)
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
        .background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                .font(.system(size: 16, weight: isToday || isSelected ? .black : .semibold).width(.condensed))
                .foregroundStyle(numberColor)
                .frame(width: 34, height: 34)
                .background {
                    // Today: ink block; selected: ink outline.
                    if isToday {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.ink)
                    } else if isSelected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.ink, lineWidth: 2)
                    }
                }
                .animation(.snappy, value: isSelected)
            VStack(spacing: 2) {
                ForEach(events.prefix(3)) { e in
                    Rectangle()
                        .fill(Color.category(model.data.category(of: e).colorHex))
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
        .background(isSelected ? Color.ink.opacity(0.06) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .opacity(day.inMonth ? 1 : 0.35)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Format.weekdayDayMonth(day.date)), \(events.isEmpty ? "nessun evento" : Format.events(events.count))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var numberColor: Color {
        if isToday { return Color.paper }
        return Color.ink
    }
}
