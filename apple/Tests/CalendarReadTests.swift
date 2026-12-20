import EventKit
import Foundation
import Testing
@testable import Jotto

/// The one part of calendar titles that touches the calendar itself:
/// reading the event at a recording's time through EventKit. It needs a
/// calendar jotto may read, so it runs only when asked for, on a
/// simulator that has been allowed:
///
///     xcrun simctl privacy booted grant calendar com.neethanwu.jotto
///     TEST_RUNNER_JOTTO_CALENDAR_TEST=1 xcodebuild test …
///
/// It adds an event for the test and takes it away again
/// (`JOTTO_CALENDAR_KEEP` leaves it, to look at in the app).
@Suite(.enabled(if: ProcessInfo.processInfo.environment["JOTTO_CALENDAR_TEST"] != nil))
@MainActor
struct CalendarReadTests {
    @Test func readsTheEventARecordingWasMadeIn() throws {
        let store = EKEventStore()
        try #require(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let now = Date.now
        let event = EKEvent(eventStore: store)
        event.title = "Design review"
        event.startDate = now.addingTimeInterval(-10 * 60)
        event.endDate = now.addingTimeInterval(50 * 60)
        event.calendar = try #require(store.defaultCalendarForNewEvents)
        try store.save(event, span: .thisEvent, commit: true)
        defer {
            if ProcessInfo.processInfo.environment["JOTTO_CALENDAR_KEEP"] == nil {
                try? store.remove(event, span: .thisEvent, commit: true)
            }
        }

        let was = AppConfig.shared.titlesFromCalendar
        defer { AppConfig.shared.titlesFromCalendar = was }
        AppConfig.shared.titlesFromCalendar = true
        CalendarTitles.shared.refresh()
        #expect(CalendarTitles.shared.isOn)

        // Four minutes recorded during it; still going; and one from this morning.
        #expect(CalendarTitles.shared.title(from: now.addingTimeInterval(-240), to: now) == "Design review")
        #expect(CalendarTitles.shared.title(from: now.addingTimeInterval(-60), to: nil) == "Design review")
        #expect(CalendarTitles.shared.title(from: now.addingTimeInterval(-3 * 3600), to: now.addingTimeInterval(-2 * 3600)) == nil)

        // Turned off in jotto: nothing is read.
        AppConfig.shared.titlesFromCalendar = false
        #expect(CalendarTitles.shared.title(from: now.addingTimeInterval(-240), to: now) == nil)
    }
}
