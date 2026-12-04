import EvaCore
import SwiftUI

/// How much of the calendar is on screen.
enum CalendarMode: String, CaseIterable, Identifiable {
    case day, threeDays, week, month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: "Day"
        case .threeDays: "3 Days"
        case .week: "Week"
        case .month: "Month"
        }
    }

    /// Days shown side by side in the time grid.
    var dayCount: Int {
        switch self {
        case .day: 1
        case .threeDays: 3
        case .week, .month: 7
        }
    }
}

/// Eva's calendar: a day, three days or a week on an hour grid, or a month with the selected
/// day's events. Add events by clicking a free time, or ask Eva.
struct CalendarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var mode = CalendarMode(rawValue: UserDefaults.standard.string(forKey: "calendarMode") ?? "") ?? .week
    /// The selected day; the time grid starts here (or at the start of its week).
    @Local private var selected = Calendar.current.startOfDay(for: Date())
    @Local private var events: [CalendarEvent] = []
    @Local private var adding: NewEvent?
    @Local private var inspecting: CalendarEvent?

    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(palette.border).frame(height: 1)
            if mode == .month {
                HStack(alignment: .top, spacing: 0) {
                    monthGrid
                        .padding(.horizontal, 24)
                        .padding(.top, 18)
                        .frame(width: 440, alignment: .topLeading)
                    Rectangle().fill(palette.border).frame(width: 1)
                    dayAgenda
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else {
                TimeGrid(days: visibleDays, events: events, onAdd: { adding = NewEvent(start: $0) }, onOpen: { inspecting = $0 })
            }
        }
        .background(ChatBackdrop())
        .onAppear(perform: reload)
        .onChange(of: selected) { reload() }
        .onChange(of: mode) {
            UserDefaults.standard.set(mode.rawValue, forKey: "calendarMode")
            reload()
        }
        .onChange(of: model.organizerRevision) { reload() }
        .sheet(item: $adding) { request in
            ThemedRoot { EventEditor(day: calendar.startOfDay(for: request.start), at: request.time ? request.start : nil) { event in
                save(event)
            } }
            .environment(model)
        }
        .sheet(item: $inspecting) { event in
            ThemedRoot {
                VStack(alignment: .trailing, spacing: 12) {
                    EventRow(event: event, onRetry: retry) {
                        delete(event)
                        inspecting = nil
                    }
                    Button("Done") { inspecting = nil }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
                .padding(20)
                .frame(width: 420)
                .background(palette.background)
            }
            .environment(model)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Calendar").font(EvaFont.ui(22, .bold)).foregroundStyle(palette.text)
                Text(rangeTitle).font(EvaFont.ui(13)).foregroundStyle(palette.textSecondary)
            }
            Spacer(minLength: 12)
            Picker("View", selection: $mode) {
                ForEach(CalendarMode.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 280)
            HStack(spacing: 2) {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(IconButtonStyle())
                Button("Today") { selected = calendar.startOfDay(for: Date()) }.buttonStyle(ChipButtonStyle())
                Button { shift(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(IconButtonStyle())
            }
            Button { adding = NewEvent(start: defaultStart) } label: { Label("Add event", systemImage: "plus") }
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.leading, 28)
        .padding(.trailing, 20)
        .padding(.top, 44)
        .padding(.bottom, 14)
    }

    private var rangeTitle: String {
        switch mode {
        case .month:
            return selected.formatted(.dateTime.month(.wide).year())
        case .day:
            return selected.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        default:
            let days = visibleDays
            guard let first = days.first, let last = days.last else { return "" }
            return "\(first.formatted(.dateTime.day().month(.abbreviated))) – \(last.formatted(.dateTime.day().month(.abbreviated).year()))"
        }
    }

    /// The days on the time grid: the selected day, the three from it, or its week.
    private var visibleDays: [Date] {
        let start = mode == .week ? (calendar.dateInterval(of: .weekOfYear, for: selected)?.start ?? selected) : selected
        return (0..<mode.dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private func shift(_ direction: Int) {
        let unit: Calendar.Component = mode == .month ? .month : .day
        let amount = mode == .month ? direction : direction * mode.dayCount
        selected = calendar.date(byAdding: unit, value: amount, to: selected) ?? selected
    }

    /// A new event on the selected day, at the next full hour when that day is today.
    private var defaultStart: Date {
        let hour = calendar.isDateInToday(selected) ? min(calendar.component(.hour, from: Date()) + 1, 22) : 9
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: selected) ?? selected
    }

    // MARK: Month

    private var month: Date { calendar.dateInterval(of: .month, for: selected)?.start ?? selected }

    private var monthGrid: some View {
        VStack(spacing: 10) {
            let symbols = calendar.veryShortStandaloneWeekdaySymbols
            let first = calendar.firstWeekday - 1
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    Text(symbols[(index + first) % 7])
                        .font(EvaFont.ui(11, .medium))
                        .foregroundStyle(palette.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(monthDays, id: \.self) { day in
                    dayCell(day)
                }
            }
        }
        .padding(14)
        .card(radius: 16, fill: palette.surface.opacity(0.8))
    }

    private func dayCell(_ day: Date) -> some View {
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        let isSelected = calendar.isDate(day, inSameDayAs: selected)
        let isToday = calendar.isDateInToday(day)
        let count = events.filter { overlaps($0, day) }.count
        return Button { selected = day } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(EvaFont.ui(13, isToday || isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? palette.onAccent : isToday ? palette.cyan : inMonth ? palette.text : palette.textTertiary.opacity(0.6))
                HStack(spacing: 2) {
                    ForEach(0..<min(count, 3), id: \.self) { _ in
                        Circle().fill(isSelected ? palette.onAccent : palette.cyan).frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(isSelected ? palette.accent : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Six weeks starting on the week that holds the first of the month.
    private var monthDays: [Date] {
        let weekday = calendar.component(.weekday, from: month)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        let start = calendar.date(byAdding: .day, value: -offset, to: month) ?? month
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private var dayAgenda: some View {
        let today = events.filter { overlaps($0, selected) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selected.formatted(.dateTime.weekday(.wide))).font(EvaFont.ui(13)).foregroundStyle(palette.textTertiary)
                    Text(selected.formatted(.dateTime.day().month(.wide))).font(EvaFont.ui(22, .bold)).foregroundStyle(palette.text)
                }
                if today.isEmpty {
                    EmptyHint(symbol: "calendar", text: "Nothing planned.")
                }
                ForEach(today) { event in
                    EventRow(event: event, onRetry: retry) {
                        delete(event)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 18)
            .padding(.bottom, 30)
        }
    }

    private func overlaps(_ event: CalendarEvent, _ day: Date) -> Bool {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return event.start < end && event.end > start
    }

    private func reload() {
        let days = mode == .month ? monthDays : visibleDays
        let start = days.first ?? selected
        let end = calendar.date(byAdding: .day, value: 1, to: days.last ?? selected) ?? selected
        Task {
            if let found = try? await model.agent.events(from: start, to: end) { events = found }
        }
    }

    private func save(_ event: CalendarEvent) {
        events.removeAll { $0.id == event.id }
        events.append(event)
        Task {
            try? await model.agent.save(event)
            reload()
        }
    }

    private func delete(_ event: CalendarEvent) {
        events.removeAll { $0.id == event.id }
        Task {
            try? await model.agent.deleteEvent(event.id)
            reload()
        }
    }

    /// Lets Eva take it again.
    private func retry(_ event: CalendarEvent) {
        var event = event
        event.evaState = .waiting
        event.result = ""
        save(event)
    }
}

/// A new event to add, from a click on a free time or the Add button.
private struct NewEvent: Identifiable {
    let id = UUID()
    let start: Date
    var time = true
}

// MARK: - Time grid

/// Days side by side on an hour scale: all-day events on top, timed events as blocks, and a
/// line at the current time. Click a free slot to add an event there.
private struct TimeGrid: View {
    @Environment(\.palette) private var palette
    let days: [Date]
    let events: [CalendarEvent]
    let onAdd: (Date) -> Void
    let onOpen: (CalendarEvent) -> Void

    private let calendar = Calendar.current
    private let hourHeight: CGFloat = 52
    private let gutter: CGFloat = 56

    var body: some View {
        VStack(spacing: 0) {
            dayHeaders
            allDayRow
            Rectangle().fill(palette.border).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        hourLabels
                        ForEach(days, id: \.self) { day in
                            dayColumn(day)
                        }
                    }
                    .frame(height: hourHeight * 24)
                    .padding(.trailing, 12)
                }
                .onAppear { proxy.scrollTo(firstHour, anchor: .top) }
                .onChange(of: days) { proxy.scrollTo(firstHour, anchor: .top) }
            }
        }
    }

    /// Opens near the current time when today is shown, otherwise at the start of the working day.
    private var firstHour: Int {
        guard days.contains(where: calendar.isDateInToday) else { return 8 }
        return max(0, min(calendar.component(.hour, from: Date()) - 2, 16))
    }

    private var dayHeaders: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: gutter, height: 1)
            ForEach(days, id: \.self) { day in
                let today = calendar.isDateInToday(day)
                HStack(spacing: 6) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(EvaFont.mono(10.5, .medium))
                        .foregroundStyle(today ? palette.cyan : palette.textTertiary)
                    Text("\(calendar.component(.day, from: day))")
                        .font(EvaFont.ui(15, today ? .bold : .medium))
                        .foregroundStyle(today ? palette.onAccent : palette.text)
                        .frame(minWidth: 26, minHeight: 26)
                        .background(today ? palette.accent : .clear, in: Circle())
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
        }
        .padding(.trailing, 12)
    }

    private var allDayRow: some View {
        let allDay = events.filter(\.allDay)
        return HStack(alignment: .top, spacing: 0) {
            Text("all day")
                .font(EvaFont.ui(10.5))
                .foregroundStyle(palette.textTertiary)
                .frame(width: gutter, alignment: .trailing)
                .padding(.trailing, 6)
            ForEach(days, id: \.self) { day in
                VStack(spacing: 3) {
                    ForEach(allDay.filter { overlaps($0, day) }) { event in
                        Button { onOpen(event) } label: {
                            Text(event.title)
                                .font(EvaFont.ui(11.5, .medium))
                                .foregroundStyle(palette.text)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.attention.opacity(0.25), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .top)
            }
        }
        .padding(.trailing, 12)
        .padding(.bottom, 6)
    }

    private var hourLabels: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(hour == 0 ? "" : String(format: "%02d:00", hour))
                    .font(EvaFont.mono(10, .regular))
                    .foregroundStyle(palette.textTertiary)
                    .frame(width: gutter - 8, height: hourHeight, alignment: .topTrailing)
                    .offset(y: -6)
                    .padding(.trailing, 8)
                    .id(hour)
            }
        }
        .frame(width: gutter)
    }

    private func dayColumn(_ day: Date) -> some View {
        let timed = events.filter { !$0.allDay && overlaps($0, day) }.sorted { $0.start < $1.start }
        let lanes = Self.lanes(timed)
        return GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { _ in
                        Rectangle().fill(palette.border.opacity(0.6)).frame(height: 1)
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: hourHeight * 24)
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        let minutes = Int(location.y / hourHeight * 60) / 30 * 30
                        if let start = calendar.date(byAdding: .minute, value: minutes, to: calendar.startOfDay(for: day)) { onAdd(start) }
                    }
                ForEach(timed) { event in
                    let place = lanes[event.id] ?? (lane: 0, count: 1)
                    let width = (geometry.size.width - 4) / CGFloat(place.count)
                    eventBlock(event, day: day)
                        .frame(width: max(width - 2, 10), height: height(event, day: day))
                        .offset(x: 2 + CGFloat(place.lane) * width, y: offset(event.start, day: day))
                }
                if calendar.isDateInToday(day) {
                    let now = offset(Date(), day: day)
                    HStack(spacing: 0) {
                        Circle().fill(palette.danger).frame(width: 7, height: 7)
                        Rectangle().fill(palette.danger).frame(height: 1.5)
                    }
                    .offset(x: -3, y: now - 3.5)
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hourHeight * 24)
        .overlay(alignment: .leading) { Rectangle().fill(palette.border).frame(width: 1) }
    }

    private func eventBlock(_ event: CalendarEvent, day: Date) -> some View {
        let tint = event.evaState == .done ? palette.success : event.evaState == .forYou ? palette.attention : palette.cyan
        return Button { onOpen(event) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(EvaFont.ui(11.5, .semibold))
                    .foregroundStyle(palette.text)
                    .lineLimit(2)
                Text("\(event.start.formatted(date: .omitted, time: .shortened))\(event.location.isEmpty ? "" : " · " + event.location)")
                    .font(EvaFont.ui(10.5))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tint.opacity(0.22), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 1.5).fill(tint).frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(event.title)
    }

    /// Where a time sits in the day's column; times on other days clamp to its top or bottom.
    private func offset(_ date: Date, day: Date) -> CGFloat {
        let start = calendar.startOfDay(for: day)
        let minutes = min(max(date.timeIntervalSince(start) / 60, 0), 24 * 60)
        return CGFloat(minutes) / 60 * hourHeight
    }

    private func height(_ event: CalendarEvent, day: Date) -> CGFloat {
        max(offset(event.end, day: day) - offset(event.start, day: day), 22)
    }

    private func overlaps(_ event: CalendarEvent, _ day: Date) -> Bool {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return event.start < end && event.end > start
    }

    /// Events that overlap sit side by side: each gets the first lane free at its start, and
    /// shares the width only with the events it overlaps (its group), not the whole day.
    /// `events` must be sorted by start.
    static func lanes(_ events: [CalendarEvent]) -> [String: (lane: Int, count: Int)] {
        var result: [String: (lane: Int, count: Int)] = [:]
        var group: [(id: String, lane: Int)] = []
        var ends: [Date] = []
        var groupEnd = Date.distantPast
        func closeGroup() {
            for member in group { result[member.id] = (member.lane, max(1, ends.count)) }
            group = []
            ends = []
        }
        for event in events {
            if event.start >= groupEnd { closeGroup() }
            if let free = ends.firstIndex(where: { $0 <= event.start }) {
                ends[free] = event.end
                group.append((event.id, free))
            } else {
                ends.append(event.end)
                group.append((event.id, ends.count - 1))
            }
            groupEnd = max(groupEnd, event.end)
        }
        closeGroup()
        return result
    }
}

private struct EventRow: View {
    @Environment(\.palette) private var palette
    let event: CalendarEvent
    let onRetry: (CalendarEvent) -> Void
    let onDelete: () -> Void
    @Local private var hovering = false
    @Local private var showResult = false

    /// What Eva did, or will do, with this event.
    @ViewBuilder
    private var evaLine: some View {
        switch event.evaState {
        case .waiting where event.start > Date():
            label("clock", "Eva will take it when it starts", palette.textTertiary)
        case .working:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Eva is on it…").font(EvaFont.ui(12)).foregroundStyle(palette.cyan)
            }
        case .done where !event.result.isEmpty:
            VStack(alignment: .leading, spacing: 4) {
                Button { showResult.toggle() } label: {
                    label("sparkles", showResult ? "Done by Eva" : "Done by Eva · see what she did", palette.success)
                }
                .buttonStyle(.plain)
                if showResult {
                    MarkdownText(text: event.result, size: 13)
                        .padding(10)
                        .background(palette.recessed, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        case .forYou:
            label("bell.fill", "Reminded you: \(event.result)", palette.attention)
        case .failed:
            HStack(spacing: 8) {
                label("exclamationmark.triangle", "Eva couldn't do it: \(event.result)", palette.warning)
                Button("Try again") { onRetry(event) }.buttonStyle(ChipButtonStyle())
            }
        default:
            EmptyView()
        }
    }

    private func label(_ symbol: String, _ text: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(EvaFont.ui(12))
            .foregroundStyle(color)
            .lineLimit(2)
            .padding(.top, 2)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(palette.cyan).frame(width: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(EvaFont.ui(14, .semibold)).foregroundStyle(palette.text)
                Text(event.allDay ? "All day" : "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))")
                    .font(EvaFont.ui(12))
                    .foregroundStyle(palette.textSecondary)
                if !event.location.isEmpty {
                    Label(event.location, systemImage: "mappin").font(EvaFont.ui(12)).foregroundStyle(palette.textTertiary)
                }
                if !event.notes.isEmpty {
                    Text(event.notes).font(EvaFont.ui(12)).foregroundStyle(palette.textTertiary)
                }
                evaLine
            }
            Spacer()
            if hovering {
                Button(action: onDelete) { Image(systemName: "trash").font(.system(size: 11.5)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.textTertiary)
                    .help("Delete")
            }
        }
        .padding(12)
        .card(radius: 12, fill: palette.surface.opacity(0.8))
        .onHover { hovering = $0 }
    }
}

/// A new event on a day.
private struct EventEditor: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let day: Date
    /// The time clicked on the grid, if any.
    var at: Date? = nil
    let onSave: (CalendarEvent) -> Void
    @Local private var title = ""
    @Local private var allDay = false
    @Local private var start = Date()
    @Local private var end = Date()
    @Local private var location = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New event").font(EvaFont.ui(18, .bold)).foregroundStyle(palette.text)
            TextField("Title", text: $title)
                .textFieldStyle(.roundedBorder)
            Toggle("All day", isOn: $allDay)
            if !allDay {
                DatePicker("Starts", selection: $start)
                DatePicker("Ends", selection: $end, in: start...)
            }
            TextField("Location (optional)", text: $location)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Add") {
                    let calendar = Calendar.current
                    let event = allDay
                        ? CalendarEvent(title: title, start: calendar.startOfDay(for: day), allDay: true, location: location)
                        : CalendarEvent(title: title, start: start, end: max(end, start.addingTimeInterval(900)), location: location)
                    onSave(event)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 400)
        .background(palette.background)
        .onAppear {
            let calendar = Calendar.current
            let hour = calendar.isDateInToday(day) ? min(calendar.component(.hour, from: Date()) + 1, 22) : 9
            start = at ?? calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
            end = start.addingTimeInterval(3600)
        }
    }
}
