import Foundation
import Testing
@testable import Jotto

/// Times of day follow the iPhone's clock, 12-hour or 24-hour.
struct FormatTests {
    private let evening = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 20, minute: 30))!
    private let morning = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 8, minute: 30))!

    @Test func twelveHourClocksSayWhichHalfOfTheDay() {
        let us = Locale(identifier: "en_US")
        #expect(Jotto.Format.plainTime(evening, locale: us) == "8:30 PM")
        #expect(Jotto.Format.plainTime(morning, locale: us) == "8:30 AM")
        #expect(Jotto.Format.time(evening, locale: us) != Jotto.Format.time(morning, locale: us))
    }

    @Test func twentyFourHourClocksDoNot() {
        #expect(Jotto.Format.time(evening, locale: Locale(identifier: "en_GB")) == "20:30")
        #expect(Jotto.Format.time(evening, locale: Locale(identifier: "zh_CN")) == "20:30")
        // An American iPhone set to 24-hour time.
        #expect(Jotto.Format.time(evening, locale: Locale(identifier: "en_US@hours=h23")) == "20:30")
    }
}
