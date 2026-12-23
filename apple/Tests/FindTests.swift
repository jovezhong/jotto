import Foundation
import Testing
@testable import Jotto

struct FindTests {
    private let said: [(id: Int, start: Double, text: String)] = [
        (0, 0, "I wanted to walk you through the pilot."),
        (1, 12, "How long are we running it for?"),
        (2, 20, "The Pilot runs six weeks. After the pilot, we decide."),
        (3, 41, "Résumé first, then coffee. 我们下周再看试点的数据。"),
    ]

    @Test func everyPlaceItWasSaidWhateverTheCase() {
        let found = TranscriptFind.matches("pilot", in: said)
        #expect(found.map(\.paragraph) == [0, 2, 2])
        for m in found {
            let text = said.first { $0.id == m.paragraph }!.text as NSString
            #expect(text.substring(with: m.range).lowercased() == "pilot")
        }
    }

    @Test func accentsDontMatterAndTheRangeIsTheWordsOwn() throws {
        let m = try #require(TranscriptFind.matches("resume", in: said).first)
        #expect((said[3].text as NSString).substring(with: m.range) == "Résumé")
    }

    @Test func aSpaceAfterTheWordIsNotPartOfIt() {
        #expect(TranscriptFind.matches(" pilot ", in: said).count == 3)
        #expect(TranscriptFind.matches("six weeks", in: said).count == 1)
    }

    @Test func oneLetterIsTooLittleButOneCharacterIsNot() {
        #expect(TranscriptFind.matches("p", in: said).isEmpty)
        #expect(TranscriptFind.matches("  ", in: said).isEmpty)
        #expect(TranscriptFind.matches("周", in: said).count == 1)
    }

    @Test func matchesDontOverlap() {
        #expect(TranscriptFind.matches("aa", in: [(0, 0, "aaaa")]).count == 2)
    }

    @Test func emojiBeforeItDontShiftIt() throws {
        let text = "👩‍👩‍👧 the pilot"
        let m = try #require(TranscriptFind.matches("pilot", in: [(0, 0, text)]).first)
        #expect((text as NSString).substring(with: m.range) == "pilot")
    }

    @Test func startsFromWhereYouWereReadingAndRoundToTheTop() {
        let found = TranscriptFind.matches("pilot", in: said)
        #expect(TranscriptFind.first(in: found, keeping: nil, from: 0) == 0)
        #expect(TranscriptFind.first(in: found, keeping: nil, from: 12) == 1)
        #expect(TranscriptFind.first(in: found, keeping: nil, from: 40) == 0)
        #expect(TranscriptFind.first(in: [], keeping: nil, from: 0) == nil)
        // More text came in, or the other tab: the same one if it's there.
        #expect(TranscriptFind.first(in: found, keeping: found[2], from: 0) == 2)
    }

    @Test func stepsRoundBothEnds() {
        #expect(TranscriptFind.step(2, by: 1, of: 3) == 0)
        #expect(TranscriptFind.step(0, by: -1, of: 3) == 2)
        #expect(TranscriptFind.step(nil, by: 1, of: 0) == nil)
    }
}
