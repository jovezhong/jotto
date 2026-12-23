import Foundation
import Testing
@testable import Jotto

/// Who does which job: hearing and writing are picked apart, since some
/// services only hear and some only write.
struct JobsTests {
    @Test func elevenLabsOnlyHears() {
        #expect(Cloud.Service.elevenLabs.hears)
        #expect(!Cloud.Service.elevenLabs.writes)
        #expect(Cloud.Service.elevenLabs.does(.transcribe))
        #expect(!Cloud.Service.elevenLabs.does(.write))
    }

    @Test func theOthersDoBoth() {
        for service in Cloud.Service.allCases where service != .elevenLabs {
            #expect(service.does(.transcribe) && service.does(.write), "\(service)")
        }
    }

    /// A named service takes one key for both jobs; "Other service" has
    /// an address for each job, so a key for each.
    @Test func keysAreSharedExceptAtAnAddress() {
        #expect(Cloud.account(.openRouter, for: .transcribe) == Cloud.account(.openRouter, for: .write))
        #expect(Cloud.account(.bailian, for: .transcribe) == Cloud.account(.bailian, for: .write))
        #expect(Cloud.account(.compatible, for: .transcribe) != Cloud.account(.compatible, for: .write))
        // Where keys saved before 1.2 already are.
        #expect(Cloud.account(.openRouter, for: .transcribe) == "openRouter")
        #expect(Cloud.account(.compatible, for: .transcribe) == "compatible")
    }

    // MARK: Settings saved before 1.2, when one switch sent both jobs out

    @Test func ownKeyBeforeMeansBothJobsOnTheService() {
        let moved = AppConfig.sources(transcribeWith: nil, writeWith: nil, usedOwnKey: true)
        #expect(moved.transcribe == .service)
        #expect(moved.write == .service)
    }

    @Test func onThisIPhoneBeforeStaysOnThisIPhone() {
        let moved = AppConfig.sources(transcribeWith: nil, writeWith: nil, usedOwnKey: false)
        #expect(moved.transcribe == .phone)
        #expect(moved.write == .phone)
    }

    @Test func whatWasPickedSinceWins() {
        let moved = AppConfig.sources(transcribeWith: "off", writeWith: "service", usedOwnKey: false)
        #expect(moved.transcribe == .off)
        #expect(moved.write == .service)
    }

    /// Writing can be turned off (`None`), while a value this version doesn't
    /// know falls back to what the old switch said.
    @Test func writingCanBeOffAndUnknownFallsBack() {
        #expect(AppConfig.sources(transcribeWith: "phone", writeWith: "off", usedOwnKey: true).write == .off)
        #expect(AppConfig.sources(transcribeWith: "service", writeWith: "off", usedOwnKey: false).write == .off)
        #expect(AppConfig.sources(transcribeWith: "elsewhere", writeWith: nil, usedOwnKey: true).transcribe == .service)
        #expect(AppConfig.sources(transcribeWith: "phone", writeWith: "elsewhere", usedOwnKey: true).write == .service)
    }

    /// With Tidying and titles set to None, neither on-device Apple Intelligence
    /// nor a cloud service runs formatting or auto-generated titles.
    @Test func writingOffSkipsPhoneAndCloud() {
        #expect(!AppConfig.writesOnPhone(writeWith: .off, cloudWrites: false, onDeviceAvailable: true))
        #expect(!AppConfig.willWrite(writeWith: .off, cloudWrites: false, onDeviceAvailable: true))
        #expect(!AppConfig.willWrite(writeWith: .off, cloudWrites: true, onDeviceAvailable: true))

        #expect(AppConfig.writesOnPhone(writeWith: .phone, cloudWrites: false, onDeviceAvailable: true))
        #expect(AppConfig.willWrite(writeWith: .phone, cloudWrites: false, onDeviceAvailable: true))
        #expect(!AppConfig.writesOnPhone(writeWith: .phone, cloudWrites: false, onDeviceAvailable: false))
        #expect(!AppConfig.willWrite(writeWith: .phone, cloudWrites: false, onDeviceAvailable: false))

        #expect(!AppConfig.writesOnPhone(writeWith: .service, cloudWrites: true, onDeviceAvailable: true))
        #expect(AppConfig.willWrite(writeWith: .service, cloudWrites: true, onDeviceAvailable: false))
        // Service picked without a working key yet: falls back to this iPhone while available.
        #expect(AppConfig.writesOnPhone(writeWith: .service, cloudWrites: false, onDeviceAvailable: true))
        #expect(AppConfig.willWrite(writeWith: .service, cloudWrites: false, onDeviceAvailable: true))
    }

    // MARK: Addresses

    @Test func knownServicesAreToldByHost() {
        #expect(Cloud.provider(of: "https://api.openai.com/v1") == "OpenAI")
        #expect(Cloud.provider(of: " https://api.groq.com/openai/v1 ") == "Groq")
        #expect(Cloud.provider(of: "https://api.deepseek.com/v1") == "DeepSeek")
        #expect(Cloud.provider(of: "https://api.eu.residency.elevenlabs.io/v1") == "ElevenLabs")
        #expect(Cloud.provider(of: "https://notopenai.com/v1") == nil)
        #expect(Cloud.provider(of: "not an address") == nil)
    }

    /// From the App Store in China mainland, services from elsewhere aren't used.
    @Test func servicesFromOutsideChinaMainland() {
        #expect(Cloud.isAbroad("https://api.openai.com/v1"))
        #expect(Cloud.isAbroad("https://api.elevenlabs.io/v1"))
        #expect(!Cloud.isAbroad("https://api.deepseek.com/v1"))
        #expect(!Cloud.isAbroad("https://api.siliconflow.cn/v1"))
        #expect(Cloud.isAbroad("https://api.siliconflow.com/v1"))
    }

    /// ElevenLabs typed as an address: its own endpoint on that host,
    /// whatever path was typed.
    @Test func elevenLabsEndpointOnATypedHost() {
        #expect(Cloud.elevenLabsEndpoint(URL(string: "https://api.eu.residency.elevenlabs.io/v1"))?.absoluteString
                == "https://api.eu.residency.elevenlabs.io/v1/speech-to-text")
        #expect(Cloud.elevenLabsEndpoint(URL(string: "https://api.elevenlabs.io"))?.absoluteString == Cloud.elevenLabsBase)
        #expect(Cloud.elevenLabsEndpoint(nil) == nil)
    }

    // MARK: Record only

    private func recording() -> LocalRecording {
        LocalRecording(id: "a", startedAt: Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func aRecordingTakesItsModeOnce() {
        var r = recording()
        r.settleMode(recordOnly: true)
        #expect(r.isRecordOnly)
        // Transcription turned on while it goes on: still audio only.
        r.settleMode(recordOnly: false)
        #expect(r.isRecordOnly)
    }

    /// The stop arrives first, the start never did: settled then, rather
    /// than left neither one thing nor the other.
    @Test func settledByWhateverComesFirst() {
        var r = recording()
        #expect(r.recordOnly == nil)
        r.settleMode(recordOnly: false)
        #expect(r.recordOnly == false)
    }

    /// One already under way, saved by a version that didn't say: its
    /// parts are transcribed as they would have been.
    @Test func oneAlreadyUnderWayIsLeftAlone() {
        var r = recording()
        r.segments[0] = LocalSegment(index: 0, offset: 0, duration: 60)
        r.settleMode(recordOnly: true)
        #expect(r.recordOnly == nil)
        #expect(!r.isRecordOnly)
    }

    // MARK: Unformatted recordings & tabs

    @Test func transcriptTabsHideFormattedWhenOff() {
        #expect(TranscriptView.availableTabs(isRecordOnly: false, hidesFormatted: true, hasHighlights: false) == [.original])
        #expect(TranscriptView.availableTabs(isRecordOnly: false, hidesFormatted: true, hasHighlights: true) == [.original, .highlights])
        #expect(TranscriptView.availableTabs(isRecordOnly: false, hidesFormatted: false, hasHighlights: false) == [.clean, .original])
        #expect(TranscriptView.availableTabs(isRecordOnly: false, hidesFormatted: false, hasHighlights: true) == [.clean, .original, .highlights])
        #expect(TranscriptView.availableTabs(isRecordOnly: true, hidesFormatted: true, hasHighlights: true) == [.clean])

        #expect(TranscriptView.initialTab(opensOriginal: false, hidesFormatted: true) == .original)
        #expect(TranscriptView.initialTab(opensOriginal: true, hidesFormatted: true) == .original)
        #expect(TranscriptView.initialTab(opensOriginal: false, hidesFormatted: false) == .clean)
        #expect(TranscriptView.initialTab(opensOriginal: true, hidesFormatted: false) == .original)
        #expect(TranscriptView.initialTab(opensOriginal: true, hidesFormatted: true, isRecordOnly: true) == .clean)
    }

    @Test func unformattedRecordingsCannotSendFormattedTemplates() {
        let (clean, original, todos, notes) = (SendTemplates.builtIn[0], SendTemplates.builtIn[1], SendTemplates.builtIn[2], SendTemplates.builtIn[3])
        #expect(!clean.isAvailable(hidesFormatted: true))
        #expect(!todos.isAvailable(hidesFormatted: true))
        #expect(original.isAvailable(hidesFormatted: true))
        #expect(notes.isAvailable(hidesFormatted: true))
        for t in [clean, original, todos, notes] { #expect(t.isAvailable(hidesFormatted: false)) }
    }

    /// Location is followed only while there's work for it, so an idle
    /// jotto leaves no location arrow in the status bar.
    @Test func placesAreFollowedOnlyWhileThereIsWork() {
        #expect(PlaceTracker.shouldFollow(isOn: true, hasLiveWork: true, gaveUp: false))
        #expect(!PlaceTracker.shouldFollow(isOn: true, hasLiveWork: false, gaveUp: false))
        #expect(!PlaceTracker.shouldFollow(isOn: true, hasLiveWork: true, gaveUp: true))
        #expect(!PlaceTracker.shouldFollow(isOn: false, hasLiveWork: true, gaveUp: false))
    }

    @Test func unformattedFlagDefaultsFalseAndSurvivesCodable() throws {
        var r = recording()
        #expect(r.unformatted == nil)
        #expect(!r.isUnformatted)
        r.unformatted = true
        let decoded = try JSONDecoder().decode(LocalRecording.self, from: JSONEncoder().encode(r))
        #expect(decoded.unformatted == true)
        #expect(decoded.isUnformatted)
    }

    @Test @MainActor func trimmerPreservesUnformattedState() {
        var r = recording()
        r.endedAt = r.startedAt.addingTimeInterval(20)
        r.segmentCount = 1
        r.unformatted = true
        r.polishedAt = r.endedAt
        r.tidiedAt = r.endedAt
        r.segments[0] = LocalSegment(
            index: 0, offset: 0, duration: 20,
            phrases: [Phrase(start: 0, end: 5, text: "um hello there")]
        )
        let (cut, _) = Trimmer.cut(r, from: 0, to: 10, id: "trimmed", skipWriting: false)
        #expect(cut.isUnformatted)
        #expect(cut.clean.isEmpty)
        #expect(cut.tidy == nil)
        #expect(cut.tidiedAt != nil)
    }
}
