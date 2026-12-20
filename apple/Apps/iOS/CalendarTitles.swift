import EventKit
import Foundation
import Observation
import UIKit

/// Which calendar event a recording belongs to, worked out from times
/// alone: no EventKit here, so it can be tested as it is.
enum CalendarMatch {
    struct Event: Equatable {
        var title: String
        var start: Date
        var end: Date
        var allDay = false
        /// Cancelled, or one you declined.
        var skipped = false
    }

    /// The event a recording was made in, or nil when none fits.
    ///
    /// Once it has ended: the event it shares the most time with, if
    /// that is at least half of the recording or half of the event (a
    /// ten-minute note inside an hour's meeting is that meeting; so is
    /// two hours of recording around a one-hour meeting). A tie goes to
    /// the one that starts nearest the recording's start, then to the
    /// shorter, which is the more particular.
    ///
    /// While it's still going (`end` nil): the event under way, or one
    /// about to begin, judged over the half hour ahead, so a recording
    /// started in the last minutes of one meeting takes the next one's
    /// name. It is asked again when the recording ends.
    static func pick(_ events: [Event], start: Date, end: Date?) -> Event? {
        let usable = events.filter {
            let length = $0.end.timeIntervalSince($0.start)
            return !$0.allDay && !$0.skipped && length > 0 && length < 12 * 3600
                && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        func shared(_ event: Event, until: Date) -> TimeInterval {
            max(0, min(event.end, until).timeIntervalSince(max(event.start, start)))
        }
        guard let end else {
            let ahead = start.addingTimeInterval(30 * 60)
            return usable
                .filter { $0.start <= start.addingTimeInterval(10 * 60) && shared($0, until: ahead) >= 2 * 60 }
                .max { a, b in
                    let (x, y) = (shared(a, until: ahead), shared(b, until: ahead))
                    return x != y ? x < y : a.start < b.start
                }
        }
        let length = end.timeIntervalSince(start)
        guard length > 0 else { return nil }
        return usable
            .filter {
                let together = shared($0, until: end)
                return together > 0 && together >= 0.5 * min(length, $0.end.timeIntervalSince($0.start))
            }
            .min { a, b in
                let (x, y) = (shared(a, until: end), shared(b, until: end))
                if x != y { return x > y }
                let (near, far) = (abs(a.start.timeIntervalSince(start)), abs(b.start.timeIntervalSince(start)))
                if near != far { return near < far }
                return a.end.timeIntervalSince(a.start) < b.end.timeIntervalSince(b.start)
            }
    }
}

/// Settings → Calendar: a recording made during an event on your
/// calendar takes that event's name (an in-person 1-on-1 is called what
/// the calendar calls it). Off until turned on; iOS asks for the
/// calendar then. Events are read on this iPhone, around the time of a
/// recording, and only the name is kept, with the recording.
@MainActor @Observable
final class CalendarTitles {
    static let shared = CalendarTitles()

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var observer: NSObjectProtocol?
    private(set) var status = EKEventStore.authorizationStatus(for: .event)

    private init() {
        // Allowed or turned off in Settings while jotto was out of sight.
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CalendarTitles.shared.refresh() }
        }
    }

    /// Turned on in jotto, whatever iOS says.
    var wants: Bool { AppConfig.shared.titlesFromCalendar }
    var isAllowed: Bool { status == .fullAccess }
    /// iOS doesn't let jotto read events, and won't ask again.
    var isDenied: Bool { status == .denied || status == .restricted || status == .writeOnly }
    /// What actually happens: turned on, and allowed.
    var isOn: Bool { wants && isAllowed }

    var label: String {
        if isDenied, wants { return String(localized: "Not allowed") }
        return isOn ? String(localized: "On") : String(localized: "Off")
    }

    func refresh() {
        status = EKEventStore.authorizationStatus(for: .event)
    }

    /// Turned on: iOS asks for the calendar the first time.
    func turnOn() async {
        AppConfig.shared.titlesFromCalendar = true
        if status == .notDetermined {
            _ = try? await store.requestFullAccessToEvents()
        }
        refresh()
        PhoneLog.shared.note("calendar_titles", "on allowed=\(isAllowed)")
    }

    func turnOff() {
        AppConfig.shared.titlesFromCalendar = false
    }

    /// The name of the event a recording was made in, if any.
    func title(from start: Date, to end: Date?) -> String? {
        guard isOn else { return nil }
        let until = end ?? start.addingTimeInterval(30 * 60)
        let found = store.events(matching: store.predicateForEvents(withStart: start, end: max(until, start.addingTimeInterval(60)), calendars: nil))
        let events = found.map { event in
            CalendarMatch.Event(
                title: event.title ?? "", start: event.startDate, end: event.endDate, allDay: event.isAllDay,
                skipped: event.status == .canceled
                    || event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined
            )
        }
        return CalendarMatch.pick(events, start: start, end: end)?.title.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
