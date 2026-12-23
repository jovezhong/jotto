import AVFoundation
import Foundation
import Testing
@testable import Jotto

@MainActor
struct ExportTests {
    private let calendar = Calendar.current
    private func day(_ d: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: d, hour: hour, minute: minute))!
    }

    // MARK: Days

    @Test func daysJoinIntoRunsAcrossMonths() {
        let runs = ExportDays.runs([day(14), day(16), day(15), day(21), day(31), day(1, month: 11)])
        #expect(runs == [day(14)...day(16), day(21)...day(21), day(31)...day(1, month: 11)])
    }

    @Test func aRunCrossesTheClockChange() {
        // Both in 2026: the US on 1 November, Europe on 25 October.
        #expect(ExportDays.runs(ExportDays.days(from: day(20), to: day(5, month: 11))).count == 1)
        #expect(ExportDays.days(from: day(5, month: 11), to: day(20)).count == 17)
    }

    @Test func manyStretchesAreJustCounted() {
        #expect(ExportDays.label([day(1), day(3), day(5), day(7)]) == Jotto.Format.plural(4, .day))
        #expect(ExportDays.label([day(1), day(3)]).contains("3"))
    }

    @Test func aPointInTheCalendarIsADay() throws {
        let months = Month.all(since: nil, now: day(15))
        let last = try #require(months.last)
        let title: CGFloat = 40, row: CGFloat = 46, width: CGFloat = 350
        let top = months.dropLast().reduce(0) { $0 + title + CGFloat($1.weeks) * row }
        for (i, cell) in last.cells.enumerated() {
            let point = CGPoint(x: (CGFloat(i % 7) + 0.5) * 50, y: top + title + (CGFloat(i / 7) + 0.5) * row)
            let found = MonthsLayout.date(at: point, months: months, width: width, title: title, row: row)
            #expect(found == cell ?? (i < 7 ? last.days.first : last.days.last))
        }
    }

    // MARK: Names

    @Test func namesUseTheDayAndTimeItWasHere() {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        let evening = newYork.date(from: DateComponents(year: 2026, month: 11, day: 13, hour: 20, minute: 30))!
        #expect(TranscriptEntity.baseName(title: "Coffee: with/Priya", date: evening, calendar: newYork) == "2026-11-13 2030 Coffee  with Priya")
    }

    @Test func noTwoRecordingsShareAName() {
        var names = ExportNames()
        let a = names.next(title: "Standup", date: day(1, 9))
        let b = names.next(title: "standup", date: day(1, 9))
        #expect(a.hasSuffix("Standup"))
        #expect(b.hasSuffix("standup 2"))
    }

    // MARK: What counts

    private func recording(_ id: String, text: Bool, ended: Bool = true) -> LocalRecording {
        var r = LocalRecording(id: id, startedAt: day(14, 9))
        var part = LocalSegment(index: 0, offset: 0, duration: 2)
        part.phrases = text ? [Phrase(start: 0, end: 1, text: "The pilot runs six weeks.")] : []
        r.segments[0] = part
        r.segmentCount = 1
        if ended {
            r.endedAt = r.startedAt.addingTimeInterval(2)
            r.polishedAt = r.endedAt
        }
        return r
    }

    @Test func onlyFinishedRecordingsWithSomethingInThem() throws {
        #expect(ExportItem(recording("a", text: true, ended: false), audioSize: { _ in 9 }) == nil)
        #expect(ExportItem(recording("a", text: false), audioSize: { _ in 0 }) == nil)
        let gone = try #require(ExportItem(recording("a", text: true), audioSize: { _ in 0 }))
        #expect(gone.hasText && gone.audioBytes == 0)
        let audioOnly = try #require(ExportItem(recording("a", text: false), audioSize: { _ in 9 }))
        #expect(!audioOnly.hasText && audioOnly.audioBytes == 9)
        // Two seconds: never said to be more than what's kept, nor than what the m4a takes.
        #expect(audioOnly.exportBytes == 9)
        #expect(try #require(ExportItem(recording("a", text: false), audioSize: { _ in 12_000 })).exportBytes == 6_000)
    }

    // MARK: The zip

    @Test func theZipHoldsTheFolder() throws {
        let root = URL.temporaryDirectory.appending(path: "ExportTests-\(UUID().uuidString)")
        let folder = root.appending(path: "jotto 2026-10-14")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("Hello".utf8).write(to: folder.appending(path: "a.md"))
        let zip = try SharedFolder.compress(folder, to: root.appending(path: "a.zip"))
        let data = try Data(contentsOf: zip)
        #expect(data.prefix(2) == Data("PK".utf8))
        #expect(data.range(of: Data("jotto 2026-10-14/a.md".utf8)) != nil)
    }
}
