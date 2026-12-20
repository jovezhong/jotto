import Foundation
import Testing
@testable import Jotto

/// Which event a recording takes its name from (Settings → Calendar).
struct CalendarMatchTests {
    /// Ten o'clock on some morning; times below are minutes from it.
    private let ten = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ minutes: Double) -> Date { ten.addingTimeInterval(minutes * 60) }
    private func event(_ title: String, _ from: Double, _ to: Double, allDay: Bool = false, skipped: Bool = false) -> CalendarMatch.Event {
        .init(title: title, start: at(from), end: at(to), allDay: allDay, skipped: skipped)
    }
    private func pick(_ events: [CalendarMatch.Event], _ from: Double, _ to: Double?) -> String? {
        CalendarMatch.pick(events, start: at(from), end: to.map(at))?.title
    }

    // MARK: Once it has ended

    @Test func aRecordingOfTheMeetingIsThatMeeting() {
        #expect(pick([event("1:1 with Sam", 0, 30)], 2, 31) == "1:1 with Sam")
    }

    @Test func aShortNoteInsideAMeetingIsThatMeeting() {
        #expect(pick([event("Design review", 0, 60)], 20, 23) == "Design review")
    }

    @Test func aLongRecordingAroundAMeetingIsThatMeeting() {
        #expect(pick([event("Standup", 30, 45)], 0, 120) == "Standup")
    }

    @Test func nothingOnTheCalendarIsNoName() {
        #expect(pick([], 0, 30) == nil)
        #expect(pick([event("Lunch", 120, 180)], 0, 30) == nil)
    }

    /// The last two minutes of one meeting don't name half an hour of recording.
    @Test func aBrushWithAMeetingIsNotEnough() {
        #expect(pick([event("Earlier meeting", -58, 2)], 0, 30) == nil)
    }

    @Test func theMeetingItSharesMostWithWins() {
        let events = [event("Earlier", -30, 10), event("Later", 10, 40)]
        #expect(pick(events, 5, 40) == "Later")
    }

    /// Inside two at once: the one that starts when the recording does.
    @Test func aMeetingInsideABlockWins() {
        let events = [event("Focus block", -60, 120), event("1:1 with Sam", 0, 30)]
        #expect(pick(events, 0, 30) == "1:1 with Sam")
    }

    @Test func allDayAndDeclinedAndCancelledAreSkipped() {
        #expect(pick([event("Company offsite", -600, 840, allDay: true)], 0, 30) == nil)
        #expect(pick([event("Declined sync", 0, 30, skipped: true)], 0, 30) == nil)
        #expect(pick([event("Out of office", -60, 14 * 60)], 0, 30) == nil)
        #expect(pick([event("   ", 0, 30)], 0, 30) == nil)
    }

    @Test func skippedOnesDoNotHideTheRealOne() {
        let events = [event("Declined sync", 0, 30, skipped: true), event("Coffee with Priya", 0, 45)]
        #expect(pick(events, 0, 30) == "Coffee with Priya")
    }

    // MARK: While it's still going

    @Test func theMeetingUnderWayNamesIt() {
        #expect(pick([event("Design review", -5, 55)], 0, nil) == "Design review")
    }

    /// Started a few minutes early.
    @Test func theMeetingAboutToStartNamesIt() {
        #expect(pick([event("User interview", 5, 65)], 0, nil) == "User interview")
    }

    /// Started in the last minutes of one meeting: the next one.
    @Test func theNextMeetingBeatsTheOneEnding() {
        let events = [event("Ending", -55, 5), event("Starting", 5, 35)]
        #expect(pick(events, 0, nil) == "Starting")
    }

    @Test func aMeetingLaterTodayDoesNot() {
        #expect(pick([event("Later", 20, 50)], 0, nil) == nil)
    }

    @Test func aMeetingJustOverDoesNot() {
        #expect(pick([event("Over", -60, 1)], 0, nil) == nil)
    }
}
