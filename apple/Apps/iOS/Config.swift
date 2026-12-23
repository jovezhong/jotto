import Foundation
import Observation

/// The app's settings, kept in UserDefaults.
@MainActor @Observable
final class AppConfig {
    static let shared = AppConfig()

    /// The languages people speak in the recordings (locale identifiers),
    /// one to three. With more than one, each recording is matched to one
    /// (`OnDeviceTranscriber.detect`). Empty only until the first launch
    /// fills it from the iPhone's languages and keyboards.
    var languages: [String] {
        didSet { UserDefaults.standard.set(languages, forKey: "transcriptionLocales") }
    }
    static let maxLanguages = 3

    /// First launch: the iPhone's languages and keyboards, as a start.
    func fillLanguagesIfNeeded() async {
        guard languages.isEmpty else { return }
        languages = await OnDeviceTranscriber.candidates().map(\.identifier)
    }
    /// Days to keep audio after a recording is transcribed; 0 keeps it forever.
    var keepAudioDays: Int {
        didSet { UserDefaults.standard.set(keepAudioDays, forKey: "keepAudioDays") }
    }
    /// Transcripts open on Original rather than Clean.
    var opensOriginal: Bool {
        didSet { UserDefaults.standard.set(opensOriginal, forKey: "opensOriginal") }
    }

    /// A recording made during an event on your calendar takes its name
    /// (`CalendarTitles`). Off until turned on in Settings → Calendar.
    var titlesFromCalendar: Bool {
        didSet { UserDefaults.standard.set(titlesFromCalendar, forKey: "titlesFromCalendar") }
    }

    /// How far a moment (the star) reaches before and after the tap, in seconds.
    var momentBefore: Int {
        didSet { UserDefaults.standard.set(momentBefore, forKey: "momentBefore") }
    }
    var momentAfter: Int {
        didSet { UserDefaults.standard.set(momentAfter, forKey: "momentAfter") }
    }

    /// A notice when a recording is ready, with its title and summary.
    var notifiesWhenReady: Bool {
        didSet { UserDefaults.standard.set(notifiesWhenReady, forKey: "notifiesWhenReady") }
    }

    /// Who does a job: a model on this iPhone, a service paid for with
    /// your own key, or nobody. Each of the two jobs (hearing the audio,
    /// and writing titles and tidying the text) has its own, so one can
    /// stay on this iPhone while the other goes to a service, or the two
    /// can go to two services: some only hear, some only write.
    enum Source: String { case phone, service, off }

    /// Who hears recordings. `off` is record only: the audio is kept,
    /// with no transcript.
    var transcribeWith: Source {
        didSet { UserDefaults.standard.set(transcribeWith.rawValue, forKey: "transcribeWith") }
    }
    /// Who writes titles and tidies the text. `off` skips auto-generated
    /// titles and model formatting: recordings keep the words as said.
    var writeWith: Source {
        didSet { UserDefaults.standard.set(writeWith.rawValue, forKey: "writeWith") }
    }

    /// Which model hears recordings on this iPhone: Apple's, built in, or
    /// Qwen3-ASR once it's downloaded (`SpeechPack`).
    enum SpeechModel: String { case apple, qwen }
    var speechModel: SpeechModel {
        didSet { UserDefaults.standard.set(speechModel.rawValue, forKey: "speechModel") }
    }
    /// Qwen3-ASR picked and on the phone.
    var usesQwen: Bool { speechModel == .qwen && SpeechPack.shared.isReady }
    /// Record only: no transcription, no title from text, just the audio.
    var isRecordOnly: Bool { transcribeWith == .off }
    /// Tidying and titles are off: skip auto-generated titles and model formatting.
    var isWritingOff: Bool { writeWith == .off }

    /// Bumped when a service's key is saved or removed. The Keychain
    /// can't be observed, and what Settings says about processing
    /// depends on whether there is a key, so reading this is how a
    /// view that shows it redraws once one is saved.
    var keyRevision = 0

    /// The service that hears, when one does (its key is in the Keychain).
    var cloudService: Cloud.Service {
        didSet { UserDefaults.standard.set(cloudService.rawValue, forKey: "cloudService") }
    }
    /// The service that writes, when one does. It can be another one.
    var writeService: Cloud.Service {
        didSet { UserDefaults.standard.set(writeService.rawValue, forKey: "writeService") }
    }
    /// The address of a service with the OpenAI API shape, up to /v1,
    /// for hearing.
    var cloudBaseURL: String {
        didSet { UserDefaults.standard.set(cloudBaseURL, forKey: "cloudBaseURL") }
    }
    /// And for writing: "Other service" has an address and a key for each
    /// job, so one address can hear and another write.
    var writeBaseURL: String {
        didSet { UserDefaults.standard.set(writeBaseURL, forKey: "writeBaseURL") }
    }
    var transcribeModel: String {
        didSet { UserDefaults.standard.set(transcribeModel, forKey: "transcribeModel") }
    }
    /// For titles, summaries and formatting.
    var writeModel: String {
        didSet { UserDefaults.standard.set(writeModel, forKey: "writeModel") }
    }
    /// The same two on an OpenAI-compatible service, which names its
    /// models its own way; the ones above are OpenRouter's.
    var compatibleTranscribeModel: String {
        didSet { UserDefaults.standard.set(compatibleTranscribeModel, forKey: "compatibleTranscribeModel") }
    }
    var compatibleWriteModel: String {
        didSet { UserDefaults.standard.set(compatibleWriteModel, forKey: "compatibleWriteModel") }
    }
    /// The same two on SiliconFlow, offered from the App Store in China mainland.
    var siliconFlowTranscribeModel: String {
        didSet { UserDefaults.standard.set(siliconFlowTranscribeModel, forKey: "siliconFlowTranscribeModel") }
    }
    var siliconFlowWriteModel: String {
        didSet { UserDefaults.standard.set(siliconFlowWriteModel, forKey: "siliconFlowWriteModel") }
    }
    /// And on ElevenLabs, which only hears.
    var elevenLabsTranscribeModel: String {
        didSet { UserDefaults.standard.set(elevenLabsTranscribeModel, forKey: "elevenLabsTranscribeModel") }
    }
    /// And on Alibaba Cloud's Bailian, also from the App Store in China mainland.
    var bailianTranscribeModel: String {
        didSet { UserDefaults.standard.set(bailianTranscribeModel, forKey: "bailianTranscribeModel") }
    }
    var bailianWriteModel: String {
        didSet { UserDefaults.standard.set(bailianWriteModel, forKey: "bailianWriteModel") }
    }

    private init() {
        let defaults = UserDefaults.standard
        speechModel = defaults.string(forKey: "speechModel").flatMap(SpeechModel.init(rawValue:)) ?? .apple
        let service = defaults.string(forKey: "cloudService").flatMap(Cloud.Service.init(rawValue:)) ?? .openRouter
        let address = defaults.string(forKey: "cloudBaseURL") ?? "https://api.openai.com/v1"
        cloudService = service
        cloudBaseURL = address
        // Before 1.2 one switch, "Your own key", sent both jobs to one
        // service: each job now says for itself, starting from that.
        let moved = Self.sources(transcribeWith: defaults.string(forKey: "transcribeWith"),
                                 writeWith: defaults.string(forKey: "writeWith"),
                                 usedOwnKey: defaults.bool(forKey: "usesOwnKey"),
                                 serviceWrites: service.writes,
                                 wasRecordOnly: defaults.string(forKey: "speechModel") == "recordOnly")
        transcribeWith = moved.transcribe
        writeWith = moved.write
        let writing = Self.writing(savedService: defaults.string(forKey: "writeService"),
                                   savedAddress: defaults.string(forKey: "writeBaseURL"), hearing: service, at: address)
        writeService = writing.service
        writeBaseURL = writing.address
        // Saved the first time, so they are writing's own from then on:
        // worked out again at every launch, they followed the hearing
        // service whenever that was changed.
        if defaults.string(forKey: "writeService") == nil { defaults.set(writing.service.rawValue, forKey: "writeService") }
        if defaults.string(forKey: "writeBaseURL") == nil { defaults.set(writing.address, forKey: "writeBaseURL") }
        if defaults.string(forKey: "transcribeWith") == nil {
            defaults.set(moved.transcribe.rawValue, forKey: "transcribeWith")
            defaults.set(moved.write.rawValue, forKey: "writeWith")
            // "Other service" kept one key for both jobs; writing gets its copy.
            if moved.write == .service, service == .compatible,
               let key = Keychain.read(account: Cloud.account(.compatible, for: .transcribe)) {
                Keychain.save(key, account: Cloud.account(.compatible, for: .write))
            }
        }
        transcribeModel = defaults.string(forKey: "transcribeModel") ?? Cloud.defaultTranscribeModel
        writeModel = defaults.string(forKey: "writeModel") ?? Cloud.defaultWriteModel
        compatibleTranscribeModel = defaults.string(forKey: "compatibleTranscribeModel") ?? Cloud.defaultCompatibleTranscribeModel
        compatibleWriteModel = defaults.string(forKey: "compatibleWriteModel") ?? Cloud.defaultCompatibleWriteModel
        siliconFlowTranscribeModel = defaults.string(forKey: "siliconFlowTranscribeModel") ?? Cloud.defaultSiliconFlowTranscribeModel
        siliconFlowWriteModel = defaults.string(forKey: "siliconFlowWriteModel") ?? Cloud.defaultSiliconFlowWriteModel
        elevenLabsTranscribeModel = defaults.string(forKey: "elevenLabsTranscribeModel") ?? Cloud.defaultElevenLabsTranscribeModel
        bailianTranscribeModel = defaults.string(forKey: "bailianTranscribeModel") ?? Cloud.defaultBailianTranscribeModel
        bailianWriteModel = defaults.string(forKey: "bailianWriteModel") ?? Cloud.defaultBailianWriteModel
        // Before 2026-11-11 there was one language, or Automatic (none).
        languages = defaults.stringArray(forKey: "transcriptionLocales")
            ?? defaults.string(forKey: "transcriptionLocale").map { [$0] } ?? []
        keepAudioDays = defaults.object(forKey: "keepAudioDays") as? Int ?? 30
        opensOriginal = defaults.bool(forKey: "opensOriginal")
        notifiesWhenReady = defaults.object(forKey: "notifiesWhenReady") as? Bool ?? true
        titlesFromCalendar = defaults.bool(forKey: "titlesFromCalendar")
        momentBefore = defaults.object(forKey: "momentBefore") as? Int ?? Highlight.defaultReach
        momentAfter = defaults.object(forKey: "momentAfter") as? Int ?? Highlight.defaultReach
    }

    /// Who does each job, from what was saved: the two answers when
    /// they're there, else what the one switch before 1.2 meant.
    nonisolated static func sources(transcribeWith: String?, writeWith: String?, usedOwnKey: Bool,
                                    serviceWrites: Bool = true, wasRecordOnly: Bool = false)
        -> (transcribe: Source, write: Source) {
        let fallback: Source = usedOwnKey ? .service : .phone
        // Builds of the two requests this came from (never in the App
        // Store) kept "record only" as a speech model, and sent both jobs
        // to a service that can only hear.
        let transcribe = transcribeWith.flatMap(Source.init(rawValue:)) ?? (wasRecordOnly ? .off : fallback)
        let write = writeWith.flatMap(Source.init(rawValue:)) ?? (serviceWrites ? fallback : .phone)
        return (transcribe, write)
    }

    /// Whether tidying and titles run on this iPhone: not turned off, not
    /// handled by a working service, and with Apple Intelligence available.
    nonisolated static func writesOnPhone(writeWith: Source, cloudWrites: Bool, onDeviceAvailable: Bool) -> Bool {
        writeWith != .off && !cloudWrites && onDeviceAvailable
    }

    /// Whether tidying and titles will run at all, on this iPhone or a service.
    nonisolated static func willWrite(writeWith: Source, cloudWrites: Bool, onDeviceAvailable: Bool) -> Bool {
        writeWith != .off && (cloudWrites || onDeviceAvailable)
    }

    /// The service and address that write, when none was ever saved: the
    /// ones that heard, where that service can write too.
    nonisolated static func writing(savedService: String?, savedAddress: String?, hearing: Cloud.Service, at address: String)
        -> (service: Cloud.Service, address: String) {
        (savedService.flatMap(Cloud.Service.init(rawValue:)) ?? (hearing.writes ? hearing : .openRouter), savedAddress ?? address)
    }
}
