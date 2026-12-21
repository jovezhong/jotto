import Foundation
import Testing
@testable import Jotto

/// A recording kept as audio only (speech to text off): what happens to
/// its audio, and to it when it is transcribed later on its own.
struct RecordOnlyTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func recording(parts: Int = 2, recordOnly: Bool? = true) -> LocalRecording {
        var r = LocalRecording(id: "a", startedAt: start)
        r.recordOnly = recordOnly
        r.endedAt = start.addingTimeInterval(120)
        r.segmentCount = parts
        for i in 0..<parts {
            var part = LocalSegment(index: i, offset: Double(i) * 60, duration: 60)
            part.phrases = []
            r.segments[i] = part
        }
        r.polishedAt = start.addingTimeInterval(130)
        return r
    }

    private func phrase(_ text: String) -> Phrase { Phrase(start: 0, end: 1, text: text) }

    // MARK: Its audio is all it has

    @Test func audioOnlyKeepsItsAudioHoweverOld() {
        let r = recording()
        #expect(!LocalStore.mayPurgeAudio(r, before: .distantFuture))
    }

    @Test func anOrdinaryRecordingsAudioGoesAfterItsDays() {
        let r = recording(recordOnly: false)
        #expect(LocalStore.mayPurgeAudio(r, before: start.addingTimeInterval(86_400)))
        // Transcribed after the cutoff: not yet.
        #expect(!LocalStore.mayPurgeAudio(r, before: start))
    }

    @Test func oneNotYetTranscribedKeepsItsAudio() {
        var r = recording(recordOnly: false)
        r.polishedAt = nil
        #expect(!LocalStore.mayPurgeAudio(r, before: .distantFuture))
    }

    /// ⋯ → Transcribe takes the audio-only mark off so its parts are
    /// heard. Until that has given it text, its audio is still all it has.
    @Test func beingTranscribedLaterItStillKeepsItsAudio() {
        var r = recording()
        r.recordOnly = false
        r.keepsAudio = true
        #expect(!LocalStore.mayPurgeAudio(r, before: .distantFuture))
    }

    // MARK: Transcribed later

    @Test func withTextItIsAnOrdinaryRecording() {
        var r = recording()
        r.recordOnly = false
        r.keepsAudio = true
        r.segments[0]?.phrases = [phrase("Hello there.")]
        r.settleTranscribedLater()
        #expect(r.keepsAudio == nil)
        #expect(!r.isRecordOnly)
        #expect(LocalStore.mayPurgeAudio(r, before: .distantFuture))
    }

    /// Nobody spoke: it is audio only again, as it was, with its
    /// Transcribe still there and its audio still kept.
    @Test func withNothingSaidItIsAudioOnlyAgain() {
        var r = recording()
        r.recordOnly = false
        r.keepsAudio = true
        r.settleTranscribedLater()
        #expect(r.isRecordOnly)
        #expect(r.keepsAudio == nil)
        #expect(!LocalStore.mayPurgeAudio(r, before: .distantFuture))
    }

    /// The parts failed (no model, no network): no text, but not because
    /// nothing was said. It waits for "Try again" with its audio kept.
    @Test func withPartsThatFailedItWaitsWithItsAudio() {
        var r = recording()
        r.recordOnly = false
        r.keepsAudio = true
        r.segments[0]?.phrases = nil
        r.segments[0]?.failed = "The model isn't ready."
        r.settleTranscribedLater()
        #expect(r.keepsAudio == true)
        #expect(!r.isRecordOnly)
        #expect(!LocalStore.mayPurgeAudio(r, before: .distantFuture))
    }

    @Test func anOrdinaryRecordingIsLeftAlone() {
        var r = recording(recordOnly: false)
        r.settleTranscribedLater()
        #expect(r.recordOnly == false)
        #expect(r.keepsAudio == nil)
    }

    // MARK: Get Audio

    @Test func audioIsAllHereOnceEveryPartIs() {
        #expect(recording().audioIsAllHere)
    }

    @Test func notWhileItIsStillRecording() {
        var r = recording()
        r.endedAt = nil
        #expect(!r.audioIsAllHere)
    }

    @Test func notWhileAPartIsOnItsWay() {
        var r = recording()
        r.segments[1] = nil
        #expect(!r.audioIsAllHere)
    }

    /// A part lost on the watch never comes: what is here is all of it.
    @Test func aPartThatWillNeverComeDoesNotHoldItUp() {
        var r = recording()
        r.segments[1] = nil
        r.missing = 1
        #expect(r.audioIsAllHere)
    }

    // MARK: Saved and read back

    @Test func theMarksSurviveBeingSaved() throws {
        var r = recording()
        r.keepsAudio = true
        let back = try JSONDecoder().decode(LocalRecording.self, from: JSONEncoder().encode(r))
        #expect(back.recordOnly == true)
        #expect(back.keepsAudio == true)
    }

    /// One saved before either mark existed reads as an ordinary recording.
    @Test func oneSavedBeforeReadsAsOrdinary() throws {
        let saved = try JSONEncoder().encode(LocalRecording(id: "b", startedAt: start))
        var object = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        object["recordOnly"] = nil
        object["keepsAudio"] = nil
        let back = try JSONDecoder().decode(LocalRecording.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(back.recordOnly == nil)
        #expect(!back.isRecordOnly)
        #expect(back.keepsAudio == nil)
    }

    // MARK: Settings from the builds this came from

    /// Those builds kept "record only" as a speech model.
    @Test func recordOnlyAsASpeechModelBecomesOff() {
        let moved = AppConfig.sources(transcribeWith: nil, writeWith: nil, usedOwnKey: false, wasRecordOnly: true)
        #expect(moved.transcribe == .off)
        #expect(moved.write == .phone)
    }

    @Test func whatWasPickedSinceStillWins() {
        let moved = AppConfig.sources(transcribeWith: "phone", writeWith: nil, usedOwnKey: false, wasRecordOnly: true)
        #expect(moved.transcribe == .phone)
    }
}
