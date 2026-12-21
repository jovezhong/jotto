import Foundation
import Testing
@testable import Jotto

/// How a service's answers are read: transcriptions into phrases, and
/// errors into what to do about them. The bodies are as the services
/// document them (ElevenLabs' as of December 2026).
struct CloudAnswerTests {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    // MARK: Transcriptions

    @Test func elevenLabsWordsBecomePhrasesBySpeaker() throws {
        let answer = data("""
        {"language_code":"eng","language_probability":0.98,"text":"Hello there. Hi, how are you?",
         "words":[
          {"text":"Hello","start":0.1,"end":0.4,"type":"word","speaker_id":"speaker_0","logprob":-0.1},
          {"text":" ","start":0.4,"end":0.5,"type":"spacing","speaker_id":"speaker_0","logprob":0},
          {"text":"there.","start":0.5,"end":0.9,"type":"word","speaker_id":"speaker_0","logprob":-0.1},
          {"text":"(laughs)","start":0.9,"end":1.2,"type":"audio_event","speaker_id":"speaker_0","logprob":0},
          {"text":"Hi,","start":1.4,"end":1.6,"type":"word","speaker_id":"speaker_1","logprob":-0.1},
          {"text":" ","start":1.6,"end":1.7,"type":"spacing","speaker_id":"speaker_1","logprob":0},
          {"text":"how","start":1.7,"end":1.9,"type":"word","speaker_id":"speaker_1","logprob":-0.1},
          {"text":" ","start":1.9,"end":2.0,"type":"spacing","speaker_id":"speaker_1","logprob":0},
          {"text":"are","start":2.0,"end":2.1,"type":"word","speaker_id":"speaker_1","logprob":-0.1},
          {"text":" ","start":2.1,"end":2.2,"type":"spacing","speaker_id":"speaker_1","logprob":0},
          {"text":"you?","start":2.2,"end":2.5,"type":"word","speaker_id":"speaker_1","logprob":-0.1}
         ]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.language == "en")
        #expect(read.phrases.map(\.speaker) == ["0", "1"])
        #expect(read.phrases.map(\.text) == ["Hello there.", "Hi, how are you?"])
        #expect(read.phrases[0].start == 0.1)
        #expect(read.phrases[1].end == 2.5)
    }

    /// Two letters or three, as its examples and its schema disagree.
    @Test func elevenLabsLanguageInTwoLettersIsKept() throws {
        let answer = data(#"{"language_code":"en","text":"Yes.","words":[{"text":"Yes.","start":0,"end":0.3,"type":"word","speaker_id":"speaker_0"}]}"#)
        #expect(try #require(Cloud.read(answer, duration: 5)).language == "en")
    }

    /// Chinese comes without the gaps between words, and joins without spaces;
    /// an English word in it keeps its own.
    @Test func elevenLabsChineseJoinsWithoutSpaces() throws {
        let answer = data("""
        {"language_code":"zho","text":"我们明天开会 review 一下。",
         "words":[
          {"text":"我们","start":0.0,"end":0.3,"type":"word","speaker_id":"speaker_0"},
          {"text":"明天","start":0.3,"end":0.6,"type":"word","speaker_id":"speaker_0"},
          {"text":"开会","start":0.6,"end":0.9,"type":"word","speaker_id":"speaker_0"},
          {"text":"review","start":0.9,"end":1.3,"type":"word","speaker_id":"speaker_0"},
          {"text":"一下。","start":1.3,"end":1.6,"type":"word","speaker_id":"speaker_0"}
         ]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.language == "zh")
        #expect(read.phrases.map(\.text).joined() == "我们明天开会 review 一下。")
    }

    /// A word can come without a time or a speaker: the answer is still read.
    @Test func elevenLabsWordsWithoutTimesAreStillRead() throws {
        let answer = data("""
        {"language_code":"en","text":"One two three.",
         "words":[
          {"text":"One","start":1.0,"end":1.2,"type":"word","speaker_id":null},
          {"text":"two","start":null,"end":null,"type":"word","speaker_id":null},
          {"text":"three.","start":1.6,"end":1.9,"type":"word","speaker_id":null}
         ]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.phrases.map(\.text).joined(separator: " ") == "One two three.")
        #expect(read.phrases.allSatisfy { $0.speaker == nil })
        #expect(read.phrases.first?.start == 1.0)
        #expect(read.phrases.last?.end == 1.9)
        // In order, none running backwards.
        #expect(read.phrases.allSatisfy { $0.end >= $0.start })
    }

    /// The OpenAI shape with times for each stretch (Whisper).
    @Test func segmentsBecomePhrases() throws {
        let answer = data("""
        {"text":"First part. Second part.","language":"english",
         "segments":[{"id":0,"start":0.0,"end":2.5,"text":" First part."},{"id":1,"start":2.5,"end":5.0,"text":" Second part."},{"id":2,"start":5.0,"end":5.5,"text":"  "}]}
        """)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.language == "english")
        #expect(read.phrases == [Phrase(start: 0, end: 2.5, text: "First part."), Phrase(start: 2.5, end: 5, text: "Second part.")])
    }

    /// Segments that say who spoke are used as they are, speakers and all.
    @Test func segmentSpeakersAreKept() throws {
        let answer = data(#"{"text":"A. B.","segments":[{"start":0,"end":1,"text":"A.","speaker":0},{"start":1,"end":2,"text":"B.","speaker":"speaker_1"}]}"#)
        let read = try #require(Cloud.read(answer, duration: 60))
        #expect(read.phrases.map(\.speaker) == ["0", "1"])
    }

    /// Just the text: one phrase over the whole part.
    @Test func bareTextIsOnePhrase() throws {
        let read = try #require(Cloud.read(data(#"{"text":"  All of it.  "}"#), duration: 42))
        #expect(read.phrases == [Phrase(start: 0, end: 42, text: "All of it.")])
        #expect(read.language == nil)
    }

    @Test func silenceIsNoPhrases() throws {
        #expect(try #require(Cloud.read(data(#"{"text":""}"#), duration: 42)).phrases.isEmpty)
    }

    @Test func somethingElseIsNotAnAnswer() {
        #expect(Cloud.read(data(#"{"detail":"nope"}"#), duration: 42) == nil)
        #expect(Cloud.read(data(""), duration: 42) == nil)
    }

    // MARK: Errors

    @Test func successIsNoFailure() {
        #expect(Cloud.failure(status: 200, body: data("{}")) == nil)
    }

    /// ElevenLabs answers a key it doesn't know with 400, not 401.
    @Test func unknownElevenLabsKeyNeedsTheKey() throws {
        let body = data(#"{"detail":{"type":"authentication_error","code":"invalid_api_key","message":"API key is invalid.","status":"invalid_api_key","param":"api_key"}}"#)
        let failure = try #require(Cloud.failure(status: 400, body: body))
        guard case .rejected = failure else { Issue.record("\(failure)"); return }
        #expect(failure.needsTheKey)
    }

    /// A real key that may not transcribe: something to fix, said plainly.
    @Test func keyWithoutPermissionNeedsTheKey() throws {
        let body = data(#"{"detail":{"status":"missing_permissions","message":"The API key you used is missing the permission speech_to_text to execute this operation."}}"#)
        let failure = try #require(Cloud.failure(status: 401, body: body))
        guard case let .rejected(why) = failure else { Issue.record("\(failure)"); return }
        #expect(why?.contains("isn't allowed") == true)
        #expect(failure.needsTheKey)
    }

    @Test func openAIShapedRejectionSaysWhy() throws {
        let failure = try #require(Cloud.failure(status: 401, body: data(#"{"error":{"message":"Incorrect API key provided"}}"#)))
        guard case let .rejected(why) = failure else { Issue.record("\(failure)"); return }
        #expect(why == "Incorrect API key provided")
    }

    @Test func busyIsWorthWaitingFor() throws {
        let body = data(#"{"detail":{"status":"concurrent_limit_exceeded","message":"Too many concurrent requests."}}"#)
        let failure = try #require(Cloud.failure(status: 429, body: body))
        guard case .unreachable = failure else { Issue.record("\(failure)"); return }
        #expect(failure.isPassing)
        #expect(!failure.needsTheKey)
    }

    /// A request it couldn't read comes back as a list, one line a field.
    @Test func malformedRequestSaysWhichField() throws {
        let body = data(#"{"detail":[{"type":"literal_error","loc":["body","numbers_format"],"msg":"Input should be 'digits' or 'words'"}]}"#)
        let failure = try #require(Cloud.failure(status: 422, body: body))
        guard case let .refused(why) = failure else { Issue.record("\(failure)"); return }
        #expect(why == "Input should be 'digits' or 'words'")
        #expect(!failure.isPassing)
    }

    @Test func outOfCreditIsNotAKeyProblem() throws {
        let body = data(#"{"detail":{"status":"insufficient_credits","message":"You have no credits left."}}"#)
        let failure = try #require(Cloud.failure(status: 402, body: body))
        guard case let .refused(why) = failure else { Issue.record("\(failure)"); return }
        #expect(why == "You have no credits left.")
    }

    // MARK: Trying an ElevenLabs key (a request with no audio in it)

    @Test func keyThatGetsAsFarAsTheMissingAudioWorks() {
        let missingFile = data(#"{"detail":[{"type":"missing","loc":["body","file"],"msg":"Field required"}]}"#)
        #expect(Cloud.elevenLabsCheck(status: 422, body: missingFile) == .works)
        #expect(Cloud.elevenLabsCheck(status: 400, body: data(#"{"detail":{"status":"invalid_audio","message":"No audio."}}"#)) == .works)
    }

    @Test func unknownKeyIsTurnedDown() {
        #expect(Cloud.elevenLabsCheck(status: 400, body: data(#"{"detail":{"status":"invalid_api_key","code":"invalid_api_key"}}"#)) == .turnedDown)
        #expect(Cloud.elevenLabsCheck(status: 401, body: data(#"{"detail":{"code":"unauthorized","status":"invalid_api_key"}}"#)) == .turnedDown)
        #expect(Cloud.elevenLabsCheck(status: 401, body: data(#"{"detail":{"status":"needs_authorization"}}"#)) == .turnedDown)
    }

    @Test func keyWithoutSpeechToTextLacksPermission() {
        let body = data(#"{"detail":{"status":"missing_permissions","message":"The API key you used is missing the permission speech_to_text to execute this operation."}}"#)
        #expect(Cloud.elevenLabsCheck(status: 401, body: body) == .lacksPermission)
    }

    @Test func busyServiceSaysNothingAboutTheKey() {
        #expect(Cloud.elevenLabsCheck(status: 429, body: data("{}")) == .unanswered)
        #expect(Cloud.elevenLabsCheck(status: 503, body: data("")) == .unanswered)
    }
}
