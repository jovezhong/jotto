import Foundation
import Testing
@testable import Jotto

/// Services by name and by address: which words get a space, whose
/// models are suggested where, and what writing starts from.
struct ServicesTests {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    // MARK: Spaces between words

    /// ElevenLabs lists the gaps: a space goes where it listed one, in
    /// any writing, not only between Latin letters.
    @Test func elevenLabsRussianKeepsItsSpaces() throws {
        let answer = data("""
        {"language_code":"rus","text":"Привет, как дела?",
         "words":[
          {"text":"Привет,","start":0.0,"end":0.4,"type":"word","speaker_id":"speaker_0"},
          {"text":" ","start":0.4,"end":0.5,"type":"spacing","speaker_id":"speaker_0"},
          {"text":"как","start":0.5,"end":0.7,"type":"word","speaker_id":"speaker_0"},
          {"text":" ","start":0.7,"end":0.8,"type":"spacing","speaker_id":"speaker_0"},
          {"text":"дела?","start":0.8,"end":1.2,"type":"word","speaker_id":"speaker_0"}
         ]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.phrases.map(\.text).joined(separator: " ") == "Привет, как дела?")
    }

    /// A full stop meeting a dollar sign: neither is a letter, and the
    /// gap the service listed is what puts the space there.
    @Test func elevenLabsSpaceWhereNoLetterMeetsOne() throws {
        let answer = data("""
        {"language_code":"eng","text":"I paid for it. $20 in all.",
         "words":[
          {"text":"I","start":0.0,"end":0.1,"type":"word"},{"text":" ","type":"spacing"},
          {"text":"paid","start":0.1,"end":0.3,"type":"word"},{"text":" ","type":"spacing"},
          {"text":"for","start":0.3,"end":0.4,"type":"word"},{"text":" ","type":"spacing"},
          {"text":"it,","start":0.4,"end":0.5,"type":"word"},{"text":" ","type":"spacing"},
          {"text":"$20","start":0.6,"end":0.9,"type":"word"},{"text":" ","type":"spacing"},
          {"text":"in","start":0.9,"end":1.0,"type":"word"},{"text":" ","type":"spacing"},
          {"text":"all.","start":1.0,"end":1.2,"type":"word"}
         ]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.phrases.map(\.text).joined(separator: " ") == "I paid for it, $20 in all.")
    }

    /// A laugh it tagged between two words is dropped, and the one gap
    /// around it still counts.
    @Test func elevenLabsAGapAroundATaggedSound() throws {
        let answer = data("""
        {"language_code":"eng","text":"Sure (laughs) fine.",
         "words":[
          {"text":"Sure","start":0.0,"end":0.3,"type":"word"},{"text":" ","type":"spacing"},
          {"text":"(laughs)","start":0.3,"end":0.8,"type":"audio_event"},{"text":" ","type":"spacing"},
          {"text":"fine.","start":0.8,"end":1.1,"type":"word"}
         ]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.phrases.map(\.text).joined(separator: " ") == "Sure fine.")
    }

    /// Words from a service that lists no gaps (the OpenAI shape, with
    /// speakers): spaced by the writing itself.
    @Test func wordsWithoutGapsAreSpacedByTheirWriting() throws {
        let answer = data("""
        {"language":"ko","text":"안녕하세요 반갑습니다",
         "words":[
          {"word":"안녕하세요","start":0.0,"end":0.5,"speaker":"A"},
          {"word":"반갑습니다","start":0.5,"end":1.0,"speaker":"A"}
         ]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.phrases.map(\.text).joined(separator: " ") == "안녕하세요 반갑습니다")
    }

    @Test func whereASpaceGoes() {
        // Writing that spaces its words.
        #expect(Cloud.spaced("t", "h"))
        #expect(Cloud.spaced("т", "к"))
        #expect(Cloud.spaced("요", "반"))
        #expect(Cloud.spaced("ς", "κ"))
        // Chinese, Japanese and Thai don't.
        #expect(!Cloud.spaced("们", "明"))
        #expect(!Cloud.spaced("す", "ね"))
        #expect(!Cloud.spaced("ม", "ก"))
        // An English word inside Chinese keeps its own.
        #expect(Cloud.spaced("会", "r"))
        #expect(Cloud.spaced("w", "一"))
        // A comma or a full stop sits against the word before it; a mark
        // that opens what follows does not.
        #expect(!Cloud.spaced("e", ","))
        #expect(!Cloud.spaced("们", "。"))
        #expect(Cloud.spaced(".", "¿"))
        #expect(Cloud.spaced("n", "¿"))
        // Nothing before, nothing after, or a space already there.
        #expect(!Cloud.spaced(nil, "a"))
        #expect(!Cloud.spaced("a", nil))
        #expect(!Cloud.spaced("a", " "))
    }

    // MARK: A named service, typed in as an address

    /// "gpt-transcribe" means nothing to ElevenLabs: at its address only
    /// its own models are suggested, and it can't write at all.
    @Test func elevenLabsByAddressHasItsOwnModels() {
        #expect(Cloud.named("ElevenLabs", .transcribe)?.map(\.id) == Cloud.elevenLabsTranscribeModels.map(\.id))
        #expect(Cloud.named("ElevenLabs", .write) == nil)
    }

    @Test func openRouterByAddressHasItsOwnModels() {
        #expect(Cloud.named("OpenRouter", .transcribe)?.first?.id == Cloud.defaultTranscribeModel)
        #expect(Cloud.named("OpenRouter", .write)?.isEmpty == false)
    }

    @Test func anyOtherAddressIsLeftToTheGeneralList() {
        #expect(Cloud.named("OpenAI", .transcribe) == nil)
        #expect(Cloud.named("Groq", .write) == nil)
    }

    /// A host that only ends the same way isn't that service.
    @Test func aLookalikeHostIsNotTheService() {
        #expect(Cloud.provider(of: "https://notopenrouter.ai/api/v1") == nil)
        #expect(Cloud.provider(of: "https://fakeelevenlabs.io/v1") == nil)
        #expect(Cloud.provider(of: "https://OpenRouter.ai/api/v1") == "OpenRouter")
        #expect(Cloud.provider(of: "https://api.eu.elevenlabs.io/v1") == "ElevenLabs")
        #expect(Cloud.provider(of: "not an address") == nil)
    }

    // MARK: What writing starts from

    /// Nothing saved for writing yet: the service that heard, and its address.
    @Test func writingStartsFromTheServiceThatHeard() {
        let w = AppConfig.writing(savedService: nil, savedAddress: nil, hearing: .compatible, at: "https://api.groq.com/openai/v1")
        #expect(w.service == .compatible)
        #expect(w.address == "https://api.groq.com/openai/v1")
    }

    /// Unless that one can't write.
    @Test func butNotFromOneThatOnlyHears() {
        let w = AppConfig.writing(savedService: nil, savedAddress: nil, hearing: .elevenLabs, at: "https://api.openai.com/v1")
        #expect(w.service == .openRouter)
    }

    /// Once saved it is writing's own: changing who hears doesn't move it.
    @Test func whatWasSavedForWritingStays() {
        let w = AppConfig.writing(savedService: "compatible", savedAddress: "https://api.openai.com/v1",
                                  hearing: .elevenLabs, at: "https://api.groq.com/openai/v1")
        #expect(w.service == .compatible)
        #expect(w.address == "https://api.openai.com/v1")
    }

    /// One switch sent both jobs to a service; where that service only
    /// hears, writing stays on this iPhone rather than going to another.
    @Test func ownKeyOnAServiceThatOnlyHearsLeavesWritingHere() {
        let moved = AppConfig.sources(transcribeWith: nil, writeWith: nil, usedOwnKey: true, serviceWrites: false)
        #expect(moved.transcribe == .service)
        #expect(moved.write == .phone)
    }

    // MARK: What a service said

    @Test func aBusyServiceIsWorthWaitingForWhateverItSends() throws {
        let failure = try #require(Cloud.failure(status: 503, body: data("<html>Service Unavailable</html>")))
        #expect(failure.isPassing)
        #expect(!failure.needsTheKey)
    }

    @Test func aForbiddenPageNeedsTheKey() throws {
        let failure = try #require(Cloud.failure(status: 403, body: data("<html>Forbidden</html>")))
        #expect(failure.needsTheKey)
    }

    @Test func anAddressThatIsNotThereIsNotWorthWaitingFor() throws {
        let failure = try #require(Cloud.failure(status: 404, body: data("Not Found")))
        #expect(!failure.isPassing)
        #expect(!failure.needsTheKey)
    }

    @Test func elevenLabsKeyThatIsTakenWorks() {
        #expect(Cloud.elevenLabsCheck(status: 200, body: data("{}")) == .works)
        #expect(Cloud.elevenLabsCheck(status: 403, body: data("{}")) == .turnedDown)
        #expect(Cloud.elevenLabsCheck(status: 404, body: data("{}")) == .unanswered)
    }
}
