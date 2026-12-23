import SwiftUI

/// Month calendar for jumping far back, opened by tapping the day's name.
/// Dots mark days with recordings; only days after today are muted.
struct DayPicker: View {
    @Binding var selection: Date
    let marked: Set<Date>
    let earliest: Date?
    @Environment(\.closeDrawer) private var closeDrawer

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pick a day")
                    .font(.sheetTitle)
                    .foregroundStyle(Color.jText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                CircleIconButton(glyph: .close, label: String(localized: "Close"), fill: .jSheetFill) { closeDrawer?() }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            MonthsList(months: Month.all(since: earliest)) { date in
                let selected = Calendar.current.isDate(date, inSameDayAs: selection)
                Button {
                    selection = date
                    closeDrawer?()
                } label: {
                    DayNumber(date: date, filled: selected, marked: marked.contains(date))
                }
                .buttonStyle(.plain)
                .dayAccessibility(date, selected: selected, marked: marked.contains(date))
            }
        }
        // A drawer like Send's, a little shorter than the screen so the
        // day it was opened from still shows above it.
        .containerRelativeFrame(.vertical) { length, _ in (length * 0.78).rounded() }
    }
}

/// The same calendar for as many days as you like: tap one to add it or
/// take it off, drag sideways across several, or take a whole month.
struct DatesPicker: View {
    /// What's picked here, kept only with the button at the bottom:
    /// closing the drawer any other way leaves the dates as they were.
    @State private var selection: Set<Date>
    let marked: Set<Date>
    let earliest: Date?
    /// How many recordings are on the days picked.
    let recordings: (Set<Date>) -> Int
    let done: (Set<Date>) -> Void
    @Environment(\.closeDrawer) private var closeDrawer
    @Environment(\.drawerBottomInset) private var bottomInset
    /// The day a drag began on, what was picked before it, and whether it
    /// adds or takes off.
    @State private var drag: (from: Date, before: Set<Date>, adds: Bool)?

    init(_ picked: Set<Date>, marked: Set<Date>, earliest: Date?, recordings: @escaping (Set<Date>) -> Int,
         done: @escaping (Set<Date>) -> Void) {
        _selection = State(initialValue: picked)
        self.marked = marked
        self.earliest = earliest
        self.recordings = recordings
        self.done = done
    }

    var body: some View {
        let months = Month.all(since: earliest)
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pick dates")
                        .font(.sheetTitle)
                        .foregroundStyle(Color.jText)
                        .accessibilityAddTraits(.isHeader)
                    Text("Tap a day, or drag across several.")
                        .font(.meta)
                        .foregroundStyle(Color.jText3)
                }
                Spacer()
                if !selection.isEmpty {
                    Button { selection = [] } label: {
                        Text("Clear")
                            .font(.label)
                            .foregroundStyle(Color.jText2)
                            .frame(minHeight: 40)
                            .padding(.horizontal, 10)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear all days")
                    .transition(.opacity)
                }
                CircleIconButton(glyph: .close, label: String(localized: "Close"), fill: .jSheetFill) { closeDrawer?() }
            }
            .animation(.easeOut(duration: 0.15), value: selection.isEmpty)
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            MonthsList(months: months, footer: 72, trailing: monthButton, dragged: dragged) { date in
                day(date)
            }
        }
        .overlay(alignment: .bottom) { doneButton }
        .containerRelativeFrame(.vertical) { length, _ in (length * 0.78).rounded() }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func day(_ date: Date) -> some View {
        let calendar = Calendar.current
        let on = selection.contains(date)
        let column = (calendar.component(.weekday, from: date) - calendar.firstWeekday + 7) % 7
        func picked(_ offset: Int) -> Bool {
            on && calendar.date(byAdding: .day, value: offset, to: date).map(selection.contains) == true
        }
        let before = picked(-1), after = picked(1)
        return Button {
            if on { selection.remove(date) } else { selection.insert(date) }
        } label: {
            // The first and last of a stretch are filled, joined by a band.
            DayNumber(date: date, filled: on && !(before && after), marked: marked.contains(date), strong: on)
                .background {
                    HStack(spacing: 0) {
                        Color.jSheetFill.opacity(before ? 1 : 0)
                            .clipShape(UnevenRoundedRectangle(topLeadingRadius: column == 0 ? 21 : 0, bottomLeadingRadius: column == 0 ? 21 : 0))
                        Color.jSheetFill.opacity(after ? 1 : 0)
                            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: column == 6 ? 21 : 0, topTrailingRadius: column == 6 ? 21 : 0))
                    }
                    .frame(height: 42)
                }
        }
        .buttonStyle(.plain)
        .dayAccessibility(date, selected: on, marked: marked.contains(date))
    }

    private func monthButton(_ month: Month) -> some View {
        let days = Set(month.days.filter { $0 <= .now })
        let all = days.isSubset(of: selection)
        return Button {
            if all { selection.subtract(days) } else { selection.formUnion(days) }
        } label: {
            Text(all ? String(localized: "Clear month") : String(localized: "Select month"))
                .font(.scaled(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Color.jText2)
                .contentShape(.rect.inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(all ? String(localized: "Clear \(month.name)") : String(localized: "Select \(month.name)"))
    }

    /// The days between where the drag began and the finger. Starting on
    /// a day already picked takes days off instead, as in Photos.
    private func dragged(_ date: Date?) {
        guard let date = date.map({ min($0, Calendar.current.startOfDay(for: .now)) }) else {
            drag = nil
            return
        }
        let start = drag ?? (from: date, before: selection, adds: !selection.contains(date))
        if drag == nil { drag = start }
        let days = ExportDays.days(from: start.from, to: date)
        let next = start.adds ? start.before.union(days) : start.before.subtracting(days)
        if next != selection { selection = next }
    }

    private var doneButton: some View {
        let count = recordings(selection)
        return Button {
            done(selection)
            closeDrawer?()
        } label: {
            Text(selection.isEmpty ? String(localized: "No days picked")
                 : "\(Format.plural(selection.count, .day)) · \(Format.plural(count, .recording))")
                .font(.label)
                .foregroundStyle(selection.isEmpty ? Color.jText3 : Color.jBg)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(selection.isEmpty ? Color.jSheetFill : Color.jText, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(selection.isEmpty)
        .accessibilityHint("Uses these days")
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 12)
        .background {
            LinearGradient(stops: [.init(color: .jSheet.opacity(0), location: 0), .init(color: .jSheet, location: 0.3)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -bottomInset)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - The calendar both are made of

struct Month: Identifiable {
    let id: Date
    let name: String
    /// Leading blanks then the days, in rows of seven.
    let cells: [Date?]

    var days: [Date] { cells.compactMap { $0 } }
    var weeks: Int { cells.count / 7 }

    /// From the first recording (at least six months back) to this month,
    /// newest last.
    static func all(since earliest: Date?, now: Date = .now) -> [Month] {
        let calendar = Calendar.current
        guard let thisMonth = calendar.dateInterval(of: .month, for: now)?.start else { return [] }
        let floor = calendar.date(byAdding: .month, value: -5, to: thisMonth) ?? thisMonth
        let first = earliest.flatMap { calendar.dateInterval(of: .month, for: $0)?.start }.map { min($0, floor) } ?? floor
        let showsYear = calendar.component(.year, from: first) != calendar.component(.year, from: now)

        var result: [Month] = []
        var start = first
        while start <= thisMonth {
            let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
            let lead = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
            var cells: [Date?] = Array(repeating: nil, count: lead)
            cells += (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
            while cells.count % 7 != 0 { cells.append(nil) }
            let name = showsYear
                ? start.formatted(.dateTime.month(.wide).year())
                : start.formatted(.dateTime.month(.wide))
            result.append(Month(id: start, name: name, cells: cells))
            guard let next = calendar.date(byAdding: .month, value: 1, to: start) else { break }
            start = next
        }
        return result
    }
}

/// Weekday letters over the months, which open at the newest.
struct MonthsList<Trailing: View, Day: View>: View {
    let months: [Month]
    /// Room for a button over the end of the list.
    var footer: CGFloat = 0
    /// Beside a month's name.
    let trailing: (Month) -> Trailing
    /// A finger moving sideways over the days: the day under it, then nil.
    var dragged: ((Date?) -> Void)?
    @ViewBuilder let day: (Date) -> Day

    @Environment(\.drawerBottomInset) private var bottomInset
    /// A month name's height, and the list's, measured.
    @State private var titleHeight: CGFloat = 0
    @State private var viewport: CGFloat = 0
    @State private var width: CGFloat = 0

    private let row: CGFloat = 46
    private let fade: CGFloat = 14

    /// Room under the last week: enough to clear the home indicator, plus
    /// whatever brings a whole week or a month's name to the top edge
    /// when the list opens at the bottom, so nothing starts cut in half.
    private var restPadding: CGFloat {
        let base = 24 + bottomInset + footer
        guard titleHeight > 0, viewport > 0 else { return base }
        var tops: [CGFloat] = []
        var y: CGFloat = 0
        for month in months {
            tops.append(y)
            y += titleHeight
            for _ in 0..<month.weeks {
                tops.append(y)
                y += row
            }
        }
        // A little below the edge, clear of the fade: the room above a
        // week's numbers shows only empty sheet.
        let gap: CGFloat = 10
        let offset = y + base - viewport
        guard offset > 0, let next = tops.first(where: { $0 - gap >= offset - 0.5 }) else { return base }
        return base + (next - gap - offset)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(weekdayLetters.enumerated()), id: \.offset) { _, letter in
                    Text(letter).font(.weekday).foregroundStyle(Color.jText4).frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .accessibilityHidden(true)

            ScrollView {
                // Not lazy: a few hundred cells, and lazy stacks leave gaps
                // when the scroll view starts at the bottom.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(months) { month in
                        HStack(alignment: .firstTextBaseline) {
                            Text(month.name)
                                .font(.label)
                                .foregroundStyle(Color.jText)
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 8)
                            trailing(month)
                        }
                        .padding(.horizontal, 6)
                        .padding(.top, 16)
                        .padding(.bottom, 6)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
                        ForEach(0..<month.weeks, id: \.self) { week in
                            HStack(spacing: 0) {
                                ForEach(0..<7, id: \.self) { column in
                                    if let date = month.cells[week * 7 + column] {
                                        day(date)
                                    } else {
                                        Color.clear.frame(maxWidth: .infinity).frame(height: row)
                                    }
                                }
                            }
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .gesture(SidewaysDrag(enabled: dragged != nil) { point in dragged?(point.flatMap(date(at:))) })
                .padding(.horizontal, 16)
                .padding(.bottom, restPadding)
            }
            .defaultScrollAnchor(.bottom)
            .scrollIndicators(.hidden)
            // Runs on under the home indicator, with the room for it kept
            // in the list itself. A list that stopped at the safe area took
            // the indicator's inset in as the drawer slid up through it,
            // kept it once open, and dropped it at the first pull: the
            // months jumped down by that much.
            .ignoresSafeArea(edges: .bottom)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewport = $0 }
            // Months scrolled up fade out under the weekday letters
            // instead of being cut off at a rule.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: fade)
                    Color.black
                }
            }
        }
    }

    private func date(at point: CGPoint) -> Date? {
        MonthsLayout.date(at: point, months: months, width: width, title: titleHeight, row: row)
    }

    private var weekdayLetters: [String] {
        let calendar = Calendar.current
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}

extension MonthsList where Trailing == EmptyView {
    init(months: [Month], @ViewBuilder day: @escaping (Date) -> Day) {
        self.init(months: months, trailing: { _ in EmptyView() }, day: day)
    }
}

/// Which day is at a point in the list. A month's name counts as its first
/// week, and the blanks around a month as the day nearest them.
enum MonthsLayout {
    static func date(at point: CGPoint, months: [Month], width: CGFloat, title: CGFloat, row: CGFloat) -> Date? {
        guard width > 0, row > 0 else { return nil }
        let column = min(6, max(0, Int(point.x / (width / 7))))
        var top: CGFloat = 0
        for (i, month) in months.enumerated() {
            let height = title + CGFloat(month.weeks) * row
            if point.y < top + height || i == months.count - 1 {
                let week = min(month.weeks - 1, max(0, Int((point.y - top - title) / row)))
                if let date = month.cells[week * 7 + column] { return date }
                return week == 0 ? month.days.first : month.days.last
            }
            top += height
        }
        return nil
    }
}

/// A pan that only starts sideways, so up and down still scrolls the list
/// it's in: the list waits for this to say no, which it does at once.
private struct SidewaysDrag: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let moved: (CGPoint?) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.isEnabled = enabled
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began:
            // From the day it began on, a few points back.
            let now = context.converter.localLocation
            let by = pan.translation(in: pan.view)
            moved(CGPoint(x: now.x - by.x, y: now.y - by.y))
            moved(now)
        case .changed: moved(context.converter.localLocation)
        default: moved(nil)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let by = pan.translation(in: pan.view)
            return abs(by.x) > abs(by.y)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}

/// A day's number, a dot under it when there are recordings, filled in
/// when it's picked.
private struct DayNumber: View {
    let date: Date
    let filled: Bool
    let marked: Bool
    /// Picked, whether it's filled or inside a stretch.
    var strong = false

    var body: some View {
        let isToday = Calendar.current.isDateInToday(date)
        // Every day you can pick looks the same; the dot says which have
        // recordings. Only days still to come are faint.
        let muted = date > .now
        VStack(spacing: 2) {
            let number = Calendar.current.component(.day, from: date).formatted()
            Text(number)
                .font(.system(size: 16, weight: filled || strong ? .semibold : .medium))
                .foregroundStyle(filled ? Color.jBg : muted ? Color.jText5 : Color.jText)
                .offset(x: OpticalCentre.nudge(number))
            Circle()
                .fill(filled && isToday ? Color.jLive : filled ? Color.jBg : Color.jText)
                .frame(width: 4, height: 4)
                .opacity(marked || (filled && isToday) ? 1 : 0)
        }
        .frame(width: 42, height: 42)
        .background {
            if filled { Circle().fill(Color.jText) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .contentShape(Rectangle())
    }
}

private extension View {
    func dayAccessibility(_ date: Date, selected: Bool, marked: Bool) -> some View {
        disabled(date > .now)
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityValue(marked ? String(localized: "Has recordings") : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The last few searches, newest first.
enum RecentSearches {
    private static let key = "recentSearches"

    static var all: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func add(_ query: String) {
        guard query.count >= 2 else { return }
        let list = [query] + all.filter { $0.caseInsensitiveCompare(query) != .orderedSame }
        UserDefaults.standard.set(Array(list.prefix(5)), forKey: key)
    }
}
