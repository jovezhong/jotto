import AVFoundation
import Foundation
import Security

/// "Your own API key": transcription, titles and formatting through a
/// service the person pays for, instead of the models on this iPhone.
/// There are two jobs, hearing the audio and writing (titles, tidying),
/// and each has its own service, key and model (`ModelSlot`): some
/// services only hear (ElevenLabs), some only write (DeepSeek), and
/// either job can stay on this iPhone while the other goes out.
/// OpenRouter by default (one key for both); any service with the OpenAI
/// API shape otherwise, at its address. From the App Store in China
/// mainland, Alibaba Cloud's Bailian and SiliconFlow take OpenRouter's
/// place, and only services that operate there are suggested
/// (`StoreRegion`). Keys live in the Keychain, and audio and text go
/// from the phone straight to the service.
enum Cloud {
    enum Service: String, CaseIterable, Identifiable {
        case openRouter, elevenLabs, bailian, siliconFlow, compatible
        var id: String { rawValue }
        var name: String {
            switch self {
            case .openRouter: "OpenRouter"
            case .elevenLabs: "ElevenLabs"
            case .bailian: String(localized: "Bailian")
            case .siliconFlow: String(localized: "SiliconFlow")
            case .compatible: String(localized: "Other service")
            }
        }
        /// "an OpenRouter key", "an ElevenLabs key", "a Bailian key".
        var article: String { "AEIOU".contains(name.first ?? " ") ? "an" : "a" }

        /// What it can do. ElevenLabs' speech-to-text only hears: it has
        /// no chat endpoint for titles and tidying.
        var hears: Bool { true }
        var writes: Bool { self != .elevenLabs }
        func does(_ slot: ModelSlot) -> Bool { slot == .transcribe ? hears : writes }
    }

    /// The services where this iPhone's App Store is: one with a key for
    /// everything (two in China mainland), one that only hears, and one
    /// at an address you enter.
    @MainActor static var services: [Service] {
        StoreRegion.shared.isChinaMainland ? [.bailian, .siliconFlow, .compatible] : [.openRouter, .elevenLabs, .compatible]
    }

    /// The ones that can do this job.
    @MainActor static func services(for slot: ModelSlot) -> [Service] {
        services.filter { $0.does(slot) }
    }

    /// The service picked for a job, or the store's own where the one
    /// picked isn't offered or can't do it.
    @MainActor static func service(for slot: ModelSlot) -> Service {
        let picked = slot == .transcribe ? config.cloudService : config.writeService
        let offered = services(for: slot)
        return offered.contains(picked) ? picked : offered[0]
    }

    @MainActor static func setService(_ service: Service, for slot: ModelSlot) {
        switch slot {
        case .transcribe: config.cloudService = service
        case .write: config.writeService = service
        }
        // "Other service" picked for the first time for this job, with
        // the other job already at an address: start from that one, key
        // and all, since it is most often the same service.
        if service == .compatible, key(for: slot) == nil {
            let other: ModelSlot = slot == .transcribe ? .write : .transcribe
            if self.service(for: other) == .compatible, let theirs = Keychain.read(account: account(.compatible, for: other)) {
                Keychain.save(theirs, account: account(.compatible, for: slot))
                setAddress(address(for: other), for: slot)
                config.keyRevision += 1
            }
        }
    }

    /// The address typed for a job's "Other service".
    @MainActor static func address(for slot: ModelSlot) -> String {
        slot == .transcribe ? config.cloudBaseURL : config.writeBaseURL
    }

    @MainActor static func setAddress(_ address: String, for slot: ModelSlot) {
        switch slot {
        case .transcribe: config.cloudBaseURL = address
        case .write: config.writeBaseURL = address
        }
    }

    /// Where a key is kept. One per service, so a service that does both
    /// jobs takes one key for both; "Other service" has one per job,
    /// since each job can be at another address.
    static func account(_ service: Service, for slot: ModelSlot) -> String {
        service == .compatible && slot == .write ? "compatible.write" : service.rawValue
    }

    /// Once the App Store is known: a service it doesn't offer gives way
    /// to one it does, and an address left as it came, for a service
    /// outside China mainland, is emptied there.
    @MainActor static func settle() {
        // The job goes back to this iPhone with it: the service that takes
        // its place was never picked, and a key for it may be here from
        // another time.
        if config.cloudService != service(for: .transcribe) {
            config.cloudService = service(for: .transcribe)
            if config.transcribeWith == .service { config.transcribeWith = .phone }
        }
        if config.writeService != service(for: .write) {
            config.writeService = service(for: .write)
            if config.writeWith == .service { config.writeWith = .phone }
        }
        guard StoreRegion.shared.isChinaMainland else { return }
        for slot in [ModelSlot.transcribe, .write]
        where provider(of: address(for: slot)).map(chinaProviders.contains) == false {
            setAddress("", for: slot)
        }
        // Nor a model of a service from elsewhere, picked or left as it came.
        if compatibleTranscribeModels.contains(where: { $0.id == config.compatibleTranscribeModel }) {
            config.compatibleTranscribeModel = ""
        }
        if compatibleWriteModels.contains(where: { $0.id == config.compatibleWriteModel }) {
            config.compatibleWriteModel = chinaCompatibleWriteModels[0].id
        }
    }

    /// What a model is picked for: hearing the audio, or writing titles
    /// and tidying the text.
    enum ModelSlot: Hashable { case transcribe, write }

    /// A model to suggest, as the service names it; any other can be
    /// typed in. `by` is the service it's on, for services you reach by
    /// address.
    struct Suggestion: Hashable {
        let id: String
        let name: String
        var by: String?
    }

    /// On OpenRouter.
    static let transcribeModels: [Suggestion] = [
        .init(id: "microsoft/mai-transcribe-2", name: "MAI-2"),
        .init(id: "elevenlabs/scribe-v2", name: "Scribe v2"),
        .init(id: "openai/gpt-transcribe", name: "GPT Transcribe"),
        .init(id: "google/gemini-3.5-transcribe", name: "Gemini 3.5 Transcribe"),
    ]
    static let writeModels: [Suggestion] = [
        .init(id: "anthropic/claude-haiku-5.5", name: "Claude Haiku 5.5"),
        .init(id: "anthropic/claude-sonnet-5.5", name: "Claude Sonnet 5.5"),
        .init(id: "openai/gpt-6-luna", name: "GPT-6 Luna"),
        .init(id: "google/gemini-4-hydrogen", name: "Gemini 4 Hydrogen"),
    ]
    static let defaultTranscribeModel = "microsoft/mai-transcribe-2"
    static let defaultWriteModel = "anthropic/claude-haiku-5.5"

    /// On services reached by address, under their own names: OpenAI's
    /// and Groq's (Groq's Whisper gives times for each stretch; OpenAI's
    /// GPT Transcribe gives the text, which is then spread over the speech).
    static let compatibleTranscribeModels: [Suggestion] = [
        .init(id: "gpt-transcribe", name: "GPT Transcribe", by: "OpenAI"),
        .init(id: "whisper-large-v3-turbo", name: "Whisper Large v3 Turbo", by: "Groq"),
        .init(id: "whisper-large-v3", name: "Whisper Large v3", by: "Groq"),
    ]
    static let compatibleWriteModels: [Suggestion] = [
        .init(id: "gpt-6-luna", name: "GPT-6 Luna", by: "OpenAI"),
        .init(id: "openai/gpt-oss-120b", name: "GPT-OSS 120B", by: "Groq"),
        .init(id: "openai/gpt-oss-20b", name: "GPT-OSS 20B", by: "Groq"),
    ]
    static let defaultCompatibleTranscribeModel = "gpt-transcribe"
    static let defaultCompatibleWriteModel = "gpt-6-luna"

    /// On SiliconFlow (China mainland), through the same transcription
    /// request as Whisper's. Tried in November 2026 on English and on
    /// Chinese with English words: Qwen3-ASR kept the punctuation and the
    /// English best; XingChen gives times; SenseVoice is the smallest.
    static let siliconFlowTranscribeModels: [Suggestion] = [
        .init(id: "Qwen/Qwen3-ASR-1.7B", name: "Qwen3-ASR 1.7B"),
        .init(id: "XingChenAGI/XingChenASR-V3.2", name: "XingChen ASR V3.2"),
        .init(id: "FunAudioLLM/SenseVoiceSmall", name: "SenseVoice Small"),
    ]
    static let siliconFlowWriteModels: [Suggestion] = [
        .init(id: "deepseek-ai/DeepSeek-V4-Flash", name: "DeepSeek V4 Flash"),
        .init(id: "deepseek-ai/DeepSeek-V4-Pro", name: "DeepSeek V4 Pro"),
        .init(id: "zai-org/GLM-5.3", name: "GLM-5.3"),
    ]
    /// On ElevenLabs: its speech-to-text endpoint, which only hears.
    /// Scribe v3 is the newer of the two, and the one this is set up for:
    /// it takes the language hints and the number format, and hears an
    /// accent or a mixed pair more readily than v2. Both tell speakers
    /// apart and give times for each word.
    static let elevenLabsTranscribeModels: [Suggestion] = [
        .init(id: "scribe_v3", name: "Scribe v3"),
        .init(id: "scribe_v2", name: "Scribe v2"),
    ]
    static let defaultElevenLabsTranscribeModel = "scribe_v3"
    /// The speech-to-text endpoint itself; the key goes in `xi-api-key`.
    static let elevenLabsBase = "https://api.elevenlabs.io/v1/speech-to-text"

    static let defaultSiliconFlowTranscribeModel = "Qwen/Qwen3-ASR-1.7B"
    static let defaultSiliconFlowWriteModel = "deepseek-ai/DeepSeek-V4-Flash"
    static let siliconFlowBase = "https://api.siliconflow.cn/v1"

    /// On Alibaba Cloud's Bailian (China mainland). Qwen3-ASR Flash is
    /// the full Qwen3-ASR, not the 0.6B that runs on this iPhone; it takes
    /// audio in a chat request rather than a transcription one, and gives
    /// text without times. Qwen Plus and Flash answer without thinking
    /// first unless asked to.
    static let bailianTranscribeModels: [Suggestion] = [
        .init(id: "qwen3-asr-flash", name: "Qwen3-ASR Flash"),
    ]
    static let bailianWriteModels: [Suggestion] = [
        .init(id: "qwen-plus", name: "Qwen Plus"),
        .init(id: "qwen-flash", name: "Qwen Flash"),
        .init(id: "deepseek-v4.1-flash", name: "DeepSeek V4.1 Flash"),
    ]
    static let defaultBailianTranscribeModel = "qwen3-asr-flash"
    static let defaultBailianWriteModel = "qwen-plus"
    /// The shared address, which takes a key from any workspace.
    static let bailianBase = "https://dashscope.aliyuncs.com/compatible-mode/v1"

    /// At an address, in China mainland: services that operate there.
    /// DeepSeek's and Alibaba Cloud's own write; neither takes audio in
    /// the transcription request, so transcription is typed in.
    static let chinaCompatibleWriteModels: [Suggestion] = [
        .init(id: "deepseek-chat", name: "DeepSeek Chat", by: "DeepSeek"),
        .init(id: "qwen-plus", name: "Qwen Plus", by: "Alibaba Cloud"),
    ]
    static let chinaProviders: Set<String> = ["DeepSeek", "Alibaba Cloud", String(localized: "SiliconFlow")]

    /// The known service an address belongs to, by its host.
    static func provider(of base: String) -> String? {
        guard let host = URL(string: base.trimmingCharacters(in: .whitespacesAndNewlines))?.host()?.lowercased() else { return nil }
        func on(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }
        if on("openai.com") { return "OpenAI" }
        if on("groq.com") { return "Groq" }
        if on("deepseek.com") { return "DeepSeek" }
        if on("aliyuncs.com") { return "Alibaba Cloud" }
        if on("siliconflow.cn") { return String(localized: "SiliconFlow") }
        if on("openrouter.ai") { return "OpenRouter" }
        if on("elevenlabs.io") { return "ElevenLabs" }
        return nil
    }

    /// Services from outside China mainland, by their hosts: from the App
    /// Store there, an address at one of them isn't used.
    static func isAbroad(_ base: String) -> Bool {
        guard let host = URL(string: base.trimmingCharacters(in: .whitespacesAndNewlines))?.host()?.lowercased() else { return false }
        let abroad = ["openai.com", "openrouter.ai", "anthropic.com", "googleapis.com", "groq.com", "together.xyz",
                      "together.ai", "mistral.ai", "x.ai", "deepinfra.com", "fireworks.ai", "elevenlabs.io",
                      "azure.com", "siliconflow.com"]
        return abroad.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// The address entered for a job can't be used where this iPhone's App Store is.
    @MainActor static func addressBlocked(_ slot: ModelSlot) -> Bool {
        service(for: slot) == .compatible && StoreRegion.shared.isChinaMainland && isAbroad(address(for: slot))
    }

    /// What to suggest for the service a job uses; at an address we
    /// know, that service's own models first.
    @MainActor static func suggestions(_ slot: ModelSlot) -> [Suggestion] {
        switch service(for: slot) {
        case .openRouter: return slot == .transcribe ? transcribeModels : writeModels
        case .elevenLabs: return slot == .transcribe ? elevenLabsTranscribeModels : []
        case .bailian: return slot == .transcribe ? bailianTranscribeModels : bailianWriteModels
        case .siliconFlow: return slot == .transcribe ? siliconFlowTranscribeModels : siliconFlowWriteModels
        case .compatible: break
        }
        let all = compatibleSuggestions(slot)
        guard let here = provider(of: address(for: slot)) else { return all }
        if let named = named(here, slot) { return named }
        return all.filter { $0.by == here } + all.filter { $0.by != here }
    }

    /// A service jotto also offers by name, typed in as an address: it
    /// names its models its own way, so only its own are suggested.
    static func named(_ provider: String, _ slot: ModelSlot) -> [Suggestion]? {
        switch provider {
        case "ElevenLabs": slot == .transcribe ? elevenLabsTranscribeModels : nil
        case "OpenRouter": slot == .transcribe ? transcribeModels : writeModels
        default: nil
        }
    }

    /// The model in use for each job, on the service that job uses.
    @MainActor static func model(for slot: ModelSlot) -> String {
        switch (service(for: slot), slot) {
        case (.openRouter, .transcribe): config.transcribeModel
        case (.openRouter, .write): config.writeModel
        case (.elevenLabs, .transcribe): config.elevenLabsTranscribeModel
        // Its endpoint only hears: it is never picked for writing.
        case (.elevenLabs, .write): ""
        case (.bailian, .transcribe): config.bailianTranscribeModel
        case (.bailian, .write): config.bailianWriteModel
        case (.siliconFlow, .transcribe): config.siliconFlowTranscribeModel
        case (.siliconFlow, .write): config.siliconFlowWriteModel
        case (.compatible, .transcribe): config.compatibleTranscribeModel
        case (.compatible, .write): config.compatibleWriteModel
        }
    }
    @MainActor static var transcribeModel: String { model(for: .transcribe) }
    @MainActor static var writeModel: String { model(for: .write) }

    @MainActor static func setModel(_ model: String, for slot: ModelSlot) {
        switch (service(for: slot), slot) {
        case (.openRouter, .transcribe): config.transcribeModel = model
        case (.openRouter, .write): config.writeModel = model
        case (.elevenLabs, .transcribe): config.elevenLabsTranscribeModel = model
        case (.elevenLabs, .write): break
        case (.bailian, .transcribe): config.bailianTranscribeModel = model
        case (.bailian, .write): config.bailianWriteModel = model
        case (.siliconFlow, .transcribe): config.siliconFlowTranscribeModel = model
        case (.siliconFlow, .write): config.siliconFlowWriteModel = model
        case (.compatible, .transcribe): config.compatibleTranscribeModel = model
        case (.compatible, .write): config.compatibleWriteModel = model
        }
    }

    /// At an address: OpenAI's and Groq's, or in China mainland only
    /// services that operate there.
    @MainActor private static func compatibleSuggestions(_ slot: ModelSlot) -> [Suggestion] {
        if StoreRegion.shared.isChinaMainland { return slot == .transcribe ? [] : chinaCompatibleWriteModels }
        return slot == .transcribe ? compatibleTranscribeModels : compatibleWriteModels
    }

    /// A job's address now points at a service we know, and the model
    /// picked is one of another known service's: switch to this one's own.
    @MainActor static func matchModelToAddress(_ slot: ModelSlot) {
        guard service(for: slot) == .compatible, let here = provider(of: address(for: slot)) else { return }
        let all = compatibleSuggestions(slot)
        if let named = named(here, slot) {
            // "gpt-transcribe" means nothing to ElevenLabs or OpenRouter:
            // one left from another service gives way to this one's first.
            if let first = named.first, !named.contains(where: { $0.id == model(for: slot) }),
               model(for: slot).isEmpty || all.contains(where: { $0.id == model(for: slot) }) {
                setModel(first.id, for: slot)
            }
            return
        }
        if let picked = all.first(where: { $0.id == model(for: slot) }), picked.by != here,
           let own = all.first(where: { $0.by == here }) {
            setModel(own.id, for: slot)
        }
    }

    /// Models whose service won't take m4a; their audio goes as WAV.
    private static let wavOnly: Set<String> = ["microsoft/mai-transcribe-2", "meta/muse-voice-transcribe-1.0"]

    static func displayName(_ model: String, in list: [Suggestion]) -> String {
        if model.isEmpty { return String(localized: "Not set") }
        return list.first { $0.id == model }?.name ?? model.split(separator: "/").last.map(String.init) ?? model
    }

    // MARK: Settings

    @MainActor static var config: AppConfig { .shared }

    /// A job is set to a service, whether or not it has a key that works yet.
    @MainActor static func picked(_ slot: ModelSlot) -> Bool {
        (slot == .transcribe ? config.transcribeWith : config.writeWith) == .service
    }

    /// A job goes to its service: picked, with a key to use, at an
    /// address that can be used here.
    @MainActor static func uses(_ slot: ModelSlot) -> Bool {
        picked(slot) && key(for: slot) != nil && !addressBlocked(slot)
    }

    /// Recordings are heard by a service.
    @MainActor static var hears: Bool { uses(.transcribe) }
    /// Titles and tidying are written by a service. Not with speech to
    /// text off: Settings says nothing is tidied then, so a recording
    /// transcribed on its own (its ⋯ menu) stays on this iPhone for both.
    @MainActor static var writes: Bool { uses(.write) && !config.isRecordOnly }
    /// There is something to write titles and tidy with, a service or
    /// Apple's model, and it hasn't been turned off.
    @MainActor static var canWrite: Bool { config.writeWith != .off && (writes || Editor.isAvailable) }

    @MainActor static func key(for slot: ModelSlot) -> String? {
        // Read so views that show where audio goes redraw when one is
        // saved: the Keychain itself can't be observed.
        _ = config.keyRevision
        return Keychain.read(account: account(service(for: slot), for: slot))
    }

    @MainActor static func baseURL(for slot: ModelSlot) -> URL? {
        switch service(for: slot) {
        case .openRouter: URL(string: "https://openrouter.ai/api/v1")
        case .elevenLabs: URL(string: elevenLabsBase)
        case .bailian: URL(string: bailianBase)
        case .siliconFlow: URL(string: siliconFlowBase)
        case .compatible:
            URL(string: address(for: slot).trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        }
    }

    enum Failure: LocalizedError {
        case noKey, badAddress, rejected(String?), unreachable(String), refused(String), unreadable
        var errorDescription: String? {
            switch self {
            case .noKey: String(localized: "No API key yet. Add one in Settings → Processing.")
            case .badAddress: String(localized: "The service address doesn't look right. Check it in Settings → Processing.")
            // In the service's own words when it gave any ("Invalid API
            // key"), and short either way: the Days row gives it one line.
            case let .rejected(why):
                String(localized: "\(why?.isEmpty == false ? why! : String(localized: "API key didn't work")) · Settings → Processing")
            case let .unreachable(why): String(localized: "Couldn't reach the transcription service. \(why)")
            case let .refused(why): why
            case .unreadable: String(localized: "The service's answer couldn't be read.")
            }
        }

        /// Waiting won't clear this: only the person can, by putting in a
        /// key or an address that works. The parts that were waiting go on
        /// as soon as it's fixed, without asking again.
        var needsTheKey: Bool {
            switch self {
            case .rejected, .noKey, .badAddress: true
            case .unreachable, .refused, .unreadable: false
            }
        }

        /// Worth trying again later (network, busy), rather than giving up on the part.
        var isPassing: Bool {
            switch self {
            case .unreachable, .rejected, .noKey, .badAddress: true
            case .refused, .unreadable: false
            }
        }
    }

    // MARK: Requests

    private struct Endpoint {
        let base: URL
        let key: String
        let service: Service
        /// OpenRouter, picked or at its address under Other service: its
        /// requests take audio as JSON, and a reasoning setting of its own.
        var isOpenRouter: Bool { service == .openRouter || Cloud.provider(of: base.absoluteString) == "OpenRouter" }
        /// Alibaba Cloud's, picked or at its address: Qwen3-ASR there hears
        /// audio sent in a chat request, and models that can think are told not to.
        var isBailian: Bool { service == .bailian || Cloud.provider(of: base.absoluteString) == "Alibaba Cloud" }
        /// ElevenLabs, picked or at its address: its own endpoint, its own
        /// `xi-api-key` header, and a form rather than the OpenAI shape.
        var isElevenLabs: Bool { service == .elevenLabs || Cloud.provider(of: base.absoluteString) == "ElevenLabs" }
    }

    /// Where a job's requests go, and with which key.
    @MainActor private static func endpoint(for slot: ModelSlot) throws -> Endpoint {
        guard let key = key(for: slot) else { throw Failure.noKey }
        guard let base = baseURL(for: slot), !addressBlocked(slot) else { throw Failure.badAddress }
        return Endpoint(base: base, key: key, service: service(for: slot))
    }

    private static func send(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 120
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw Failure.unreachable(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if let failure = failure(status: status, body: data) { throw failure }
        return data
    }

    /// What an answer's status and body mean, or nil when it went through.
    /// The status alone doesn't say: ElevenLabs answers a key it doesn't
    /// know with 400, and a real key that may not use speech to text with
    /// 401, so its own word for the problem is read first.
    static func failure(status: Int, body: Data) -> Failure? {
        if (200..<300).contains(status) { return nil }
        switch problem(body) {
        case "invalid_api_key", "needs_authorization", "unauthorized":
            return .rejected(nil)
        case "missing_permissions", "insufficient_permissions":
            return .rejected(String(localized: "This key isn't allowed to do this. Turn it on for the key at the service"))
        default: break
        }
        switch status {
        case 401, 403: return .rejected(said(body))
        case 408, 429, 500...599: return .unreachable(String(localized: "It answered \(status); jotto will try again."))
        default: return .refused(said(body) ?? String(localized: "The service answered \(status)."))
        }
    }

    /// The service's own name for what went wrong, where it gives one:
    /// ElevenLabs puts it in "detail" as `code` (`status`, before that).
    static func problem(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let detail = object["detail"] as? [String: Any] else { return nil }
        // `status` first: it's the narrower of the two for a key
        // ("invalid_api_key" where `code` can say just "unauthorized").
        return (detail["status"] as? String) ?? (detail["code"] as? String)
    }

    /// What the service said went wrong, for services that say: the
    /// OpenAI shape puts it in "error", ElevenLabs in "detail" (a list,
    /// one line for each field, when the request itself was malformed).
    static func said(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = object["error"] as? [String: Any], let why = error["message"] as? String { return why }
        if let error = object["error"] as? String { return error }
        if let detail = object["detail"] as? [String: Any], let why = detail["message"] as? String { return why }
        if let detail = object["detail"] as? String { return detail }
        if let details = object["detail"] as? [[String: Any]], let why = details.first?["msg"] as? String { return why }
        return nil
    }

    private static func authorized(_ url: URL, _ endpoint: Endpoint) -> URLRequest {
        var request = URLRequest(url: url)
        // ElevenLabs takes its key in a header of its own, not a bearer token.
        if endpoint.isElevenLabs {
            request.setValue(endpoint.key, forHTTPHeaderField: "xi-api-key")
        } else {
            request.setValue("Bearer \(endpoint.key)", forHTTPHeaderField: "Authorization")
        }
        if endpoint.isOpenRouter {
            request.setValue("jotto", forHTTPHeaderField: "X-Title")
        }
        return request
    }

    /// What trying a key said: it works, the service turned it down (or
    /// the address can't be one), it's a real key that isn't allowed to
    /// do this job, or the service couldn't be asked.
    enum Check: Equatable { case works, turnedDown, lacksPermission, unanswered }

    /// Whether the key and address work: a cheap request that needs both.
    static func check(key: String, service: Service, base: String) async -> Check {
        // ElevenLabs, picked or at its address: asked its own way.
        if service == .elevenLabs { return await checkElevenLabs(key: key, at: URL(string: elevenLabsBase)!) }
        if service == .compatible, provider(of: base) == "ElevenLabs", let url = elevenLabsEndpoint(URL(string: base)) {
            return await checkElevenLabs(key: key, at: url)
        }
        let address = switch service {
        case .openRouter: "https://openrouter.ai/api/v1/key"
        case .elevenLabs: elevenLabsBase
        case .bailian: bailianBase + "/models"
        case .siliconFlow: siliconFlowBase + "/models"
        // OpenRouter's list of models is open to anyone: its key check instead.
        case .compatible: base.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            + (provider(of: base) == "OpenRouter" ? "/key" : "/models")
        }
        guard let url = URL(string: address), url.scheme?.hasPrefix("http") == true, url.host() != nil else { return .turnedDown }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 20
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return .unanswered }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return .works
        case 401, 403: return .turnedDown
        // Some services have no list of models to ask for: say nothing.
        default: return .unanswered
        }
    }

    /// An ElevenLabs key, tried on the request it will be used for, with
    /// no audio in it: that costs nothing, and unlike asking for the
    /// account it says whether this key may transcribe. (Keys there are
    /// made with a list of what they may do, and one made for speech to
    /// text alone can't read the account, though it works.)
    private static func checkElevenLabs(key: String, at url: URL) async -> Check {
        let boundary = "jotto-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = "--\(boundary)\r\nContent-Disposition: form-data; name=\"model_id\"\r\n\r\n\(defaultElevenLabsTranscribeModel)\r\n--\(boundary)--\r\n".data(using: .utf8)
        request.timeoutInterval = 20
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return .unanswered }
        return elevenLabsCheck(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: data)
    }

    /// What ElevenLabs' answer to a request with a key and no audio says
    /// about the key. It checks the key before the audio, so a key it
    /// takes gets as far as being told the audio is missing.
    static func elevenLabsCheck(status: Int, body: Data) -> Check {
        switch problem(body) {
        case "invalid_api_key", "needs_authorization", "unauthorized": return .turnedDown
        case "missing_permissions", "insufficient_permissions": return .lacksPermission
        default: break
        }
        switch status {
        case 401, 403: return .turnedDown
        case 200..<300, 400, 422: return .works
        default: return .unanswered
        }
    }

    /// ElevenLabs' speech-to-text endpoint on the host of an address
    /// typed under Other service (its regions have hosts of their own).
    static func elevenLabsEndpoint(_ base: URL?) -> URL? {
        guard let host = base?.host() else { return nil }
        return URL(string: "https://\(host)/v1/speech-to-text")
    }

    // MARK: Transcription

    struct Transcription: Decodable {
        struct Segment: Decodable {
            let start: Double
            let end: Double
            let text: String
            let speaker: Label?
        }
        struct Word: Decodable {
            let word: String
            /// Nil where the service gave no time for it.
            let start: Double?
            let end: Double?
            let speaker: Label?
            /// "word", "spacing" or "audio_event" from ElevenLabs; others say nothing.
            let type: String?

            private enum CodingKeys: String, CodingKey {
                case word, text, start, end, speaker, speakerID = "speaker_id", type
            }

            /// ElevenLabs calls a word's own text `text`, and its speaker
            /// `speaker_id`; the OpenAI shape says `word` and `speaker`.
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                if let said = try c.decodeIfPresent(String.self, forKey: .word) {
                    word = said
                } else {
                    word = try c.decode(String.self, forKey: .text)
                }
                start = try c.decodeIfPresent(Double.self, forKey: .start)
                end = try c.decodeIfPresent(Double.self, forKey: .end)
                if let who = try c.decodeIfPresent(Label.self, forKey: .speaker) {
                    speaker = who
                } else {
                    speaker = try c.decodeIfPresent(Label.self, forKey: .speakerID)
                }
                type = try c.decodeIfPresent(String.self, forKey: .type)
            }
        }
        /// Speakers come as numbers from some services and strings from others.
        struct Label: Decodable {
            let value: String
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let n = try? c.decode(Int.self) { value = String(n) }
                // "speaker_0" from ElevenLabs, "0" from some others.
                else { value = try c.decode(String.self).replacingOccurrences(of: "speaker_", with: "") }
            }
        }
        let text: String
        let language: String?
        let segments: [Segment]?
        let words: [Word]?

        /// ElevenLabs names the language it heard `language_code`, in two
        /// letters or three ("en", "eng"); the OpenAI shape names it
        /// `language`. Three letters become the two the rest of jotto uses.
        var heard: String? {
            if let language { return language }
            guard let code = languageCode, !code.isEmpty else { return nil }
            return Locale.LanguageCode(code).identifier(.alpha2) ?? code
        }
        let languageCode: String?

        enum CodingKeys: String, CodingKey {
            case text, language, segments, words
            case languageCode = "language_code"
        }
    }

    /// One part's audio, as phrases with times (and speakers, where the
    /// model tells them apart).
    @MainActor static func transcribe(_ url: URL, duration: Double) async throws -> (phrases: [Phrase], language: String?) {
        let endpoint = try endpoint(for: .transcribe)
        let model = transcribeModel
        let address = endpoint.base.appending(path: "audio/transcriptions")
        let data: Data
        if endpoint.isBailian, model.lowercased().contains("asr") {
            let t = try await transcribeInChat(url, model: model, endpoint: endpoint)
            return (try await spread(phrases(t, duration: duration), url: url), t.heard)
        } else if endpoint.isElevenLabs {
            let t = try await transcribeOnElevenLabs(url, model: model, endpoint: endpoint)
            return (phrases(t, duration: duration), t.heard)
        } else if endpoint.isOpenRouter {
            let wav = wavOnly.contains(model)
            let audio = try await Task.detached { try wav ? Self.wav(from: url) : Data(contentsOf: url) }.value
            let base: [String: Any] = ["model": model, "input_audio": ["data": audio.base64EncodedString(), "format": wav ? "wav" : "m4a"]]
            // Not every model takes every option; fewer on each 400.
            let attempts: [[String: Any]] = [
                base.merging(["response_format": "verbose_json", "timestamp_granularities": ["segment"],
                              "provider": ["options": ["azure": ["diarization": ["enabled": true]],
                                                       "elevenlabs": ["diarize": true],
                                                       "assemblyai": ["speaker_labels": true],
                                                       "deepgram": ["diarize": true],
                                                       "mistral": ["diarize": true]]]]) { $1 },
                base.merging(["response_format": "verbose_json"]) { $1 },
                base.merging(["response_format": "json"]) { $1 },
            ]
            var last: Error = Failure.unreadable
            var answer: Data?
            for body in attempts {
                var request = authorized(address, endpoint)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONSerialization.data(withJSONObject: body)
                do {
                    answer = try await send(request)
                    break
                } catch let Failure.refused(why) {
                    last = Failure.refused(why)
                }
            }
            guard let answer else { throw last }
            data = answer
        } else {
            let audio = try await Task.detached { try Data(contentsOf: url) }.value
            // Times for each stretch where the model gives them (Whisper);
            // fewer options on each 400, down to the bare text.
            let attempts: [[(String, String)]] = [
                [("response_format", "verbose_json"), ("timestamp_granularities[]", "segment")],
                [("response_format", "verbose_json")],
                [("response_format", "json")],
            ]
            var last: Error = Failure.unreadable
            var answer: Data?
            for options in attempts {
                let boundary = "jotto-\(UUID().uuidString)"
                var request = authorized(address, endpoint)
                request.httpMethod = "POST"
                request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
                var body = Data()
                for (name, value) in [("model", model)] + options {
                    body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
                }
                body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"part.m4a\"\r\nContent-Type: audio/mp4\r\n\r\n".data(using: .utf8)!)
                body.append(audio)
                body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
                request.httpBody = body
                do {
                    let got = try await send(request)
                    // Some answer an option they don't take with nothing
                    // at all (Qwen3-ASR on SiliconFlow, to verbose_json).
                    guard (try? JSONDecoder().decode(Transcription.self, from: got)) != nil else {
                        last = Failure.unreadable
                        continue
                    }
                    answer = got
                    break
                } catch let Failure.refused(why) {
                    last = Failure.refused(why)
                }
            }
            guard let answer else { throw last }
            data = answer
        }
        guard let t = try? JSONDecoder().decode(Transcription.self, from: data) else { throw Failure.unreadable }
        let out = phrases(t, duration: duration)
        let timed = !(t.segments?.isEmpty ?? true) || !(t.words?.isEmpty ?? true)
        return (timed ? out : try await spread(out, url: url), t.heard)
    }

    // MARK: ElevenLabs

    /// One part to ElevenLabs' speech-to-text endpoint: a form with the
    /// audio and the model, the key in `xi-api-key`. Set up for hearing a
    /// conversation rather than dictation: speakers told apart, numbers as
    /// figures, the sounds between words left out, the words timed.
    private static func transcribeOnElevenLabs(_ url: URL, model: String, endpoint: Endpoint) async throws -> Transcription {
        let audio = try await Task.detached { try Data(contentsOf: url) }.value
        let boundary = "jotto-\(UUID().uuidString)"
        // What a conversation wants, and what both models take: a time for
        // every word, each speaker told apart, and the sounds between words
        // (a laugh, a cough) left out rather than read back as words.
        // Fillers stay, as they would by default: the audio is transcribed,
        // not tidied, and the tidy-up is a separate step.
        let shared: [(String, String)] = [
            ("model_id", model),
            ("timestamps_granularity", "word"),
            ("diarize", "true"),
            ("tag_audio_events", "false"),
        ]
        // Scribe v3 alone takes the numbers setting; it is sent to no
        // other model, so nothing is ever asked twice.
        let fields = model == "scribe_v3" ? shared + [("numbers_format", "digits")] : shared
        // Its own endpoint, whatever was typed as the address under Other service.
        let address = endpoint.service == .elevenLabs ? endpoint.base : (elevenLabsEndpoint(endpoint.base) ?? endpoint.base)
        var request = authorized(address, endpoint)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        for (name, value) in fields {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"part.m4a\"\r\nContent-Type: audio/mp4\r\n\r\n".data(using: .utf8)!)
        body.append(audio)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body
        let got = try await send(request)
        guard let t = try? JSONDecoder().decode(Transcription.self, from: got) else { throw Failure.unreadable }
        return t
    }

    /// Text without times, as one phrase: spread over the speech in the
    /// audio, as with Qwen3-ASR on this iPhone, so playback still follows
    /// it sentence by sentence.
    private static func spread(_ phrases: [Phrase], url: URL) async throws -> [Phrase] {
        guard !phrases.isEmpty else { return phrases }
        let text = phrases.map(\.text).joined(separator: " ")
        let spread = try? await Task.detached(operation: { () throws -> [Phrase] in
            let samples = try QwenTranscriber.load(url)
            let energy = QwenASR.frameEnergy(samples, hop: QwenASR.sampleRate / 100)
            return QwenTranscriber.timed(text, energy: energy, offset: 0)
        }).value
        return spread?.isEmpty == false ? spread! : phrases
    }

    /// Qwen3-ASR on Bailian: the audio as WAV in a chat request, the text
    /// in the reply, and the language it heard beside it.
    private static func transcribeInChat(_ url: URL, model: String, endpoint: Endpoint) async throws -> Transcription {
        let audio = try await Task.detached { try Self.wav16k(from: url) }.value
        let encoded = audio.base64EncodedString()
        // Bailian takes up to 10 MB: about four minutes; parts are about one.
        guard encoded.utf8.count < 10_000_000 else { throw Failure.refused(String(localized: "This part is too long for Qwen3-ASR Flash.")) }
        let body: [String: Any] = [
            "model": model,
            "messages": [["role": "user", "content": [
                ["type": "input_audio", "input_audio": ["data": "data:audio/wav;base64," + encoded]],
            ]]],
            "stream": false,
            // Numbers, dates and amounts written as figures, as other services do.
            "asr_options": ["enable_itn": true],
        ]
        var request = authorized(endpoint.base.appending(path: "chat/completions"), endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(request)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = (object["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any],
              let text = message["content"] as? String else { throw Failure.unreadable }
        let language = (message["annotations"] as? [[String: Any]])?.lazy.compactMap { $0["language"] as? String }.first
        return Transcription(text: text, language: language, segments: nil, words: nil, languageCode: nil)
    }

    /// Whether a space goes between two words, by the characters that
    /// meet: yes in writing that spaces its words (Latin, Cyrillic,
    /// Greek, Hangul, Arabic, Devanagari…), no inside Chinese, Japanese
    /// or Thai, and yes where either meets a Latin letter or a digit.
    static func spaced(_ before: Character?, _ after: Character?) -> Bool {
        guard let before, let after, !before.isWhitespace, !after.isWhitespace else { return false }
        let latin = { (c: Character) in c.isASCII && (c.isLetter || c.isNumber) }
        // A full stop or a comma sits against the word before it.
        if after.isPunctuation, !"¿¡([{\"'“‘«#@".contains(after) { return false }
        if latin(before) || latin(after) { return true }
        return !unspaced(before) && !unspaced(after)
    }

    /// Chinese, Japanese, Thai, Lao, Khmer and Burmese, and the
    /// punctuation and full-width forms that go with them.
    private static func unspaced(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return (0x0E00...0x0EFF).contains(v) || (0x1000...0x109F).contains(v) || (0x1780...0x17FF).contains(v)
            || (0x2E80...0x30FF).contains(v) || (0x3400...0x4DBF).contains(v) || (0x4E00...0x9FFF).contains(v)
            || (0xF900...0xFAFF).contains(v) || (0xFF00...0xFFEF).contains(v) || (0x20000...0x3FFFF).contains(v)
    }

    /// A transcription answer, read: its phrases and the language heard,
    /// or nil when it isn't one.
    static func read(_ answer: Data, duration: Double) -> (phrases: [Phrase], language: String?)? {
        guard let t = try? JSONDecoder().decode(Transcription.self, from: answer) else { return nil }
        return (phrases(t, duration: duration), t.heard)
    }

    /// From the words when they carry the speakers and the segments
    /// don't, or when there are no segments (ElevenLabs), else the
    /// segments, else the whole text as one phrase.
    static func phrases(_ t: Transcription, duration: Double) -> [Phrase] {
        // ElevenLabs lists the gap after each word as a word of its own,
        // and any laugh it tagged as one: only the said parts are kept,
        // and the gaps say where a space goes.
        let said = t.words?.filter { $0.type == nil || $0.type == "word" }
        let listsGaps = t.words?.contains { $0.type == "spacing" } == true
        var gapBefore: Set<Int> = []
        if listsGaps {
            var count = 0, gap = false
            for w in t.words ?? [] {
                if w.type == "spacing" { gap = true } else if w.type == nil || w.type == "word" {
                    if gap { gapBefore.insert(count) }
                    gap = false
                    count += 1
                }
            }
        }
        let segments = t.segments ?? []
        if let words = said, !words.isEmpty, !segments.contains(where: { $0.speaker != nil }),
           words.contains(where: { $0.speaker != nil }) || segments.isEmpty {
            var out: [Phrase] = []
            var run: [Mixer.Token] = []
            var speaker: String?
            var previous = ""
            // A word without a time takes the end of the one before it.
            var clock = 0.0
            func flush() {
                out += Sentences.phrases(run).map { Phrase(start: $0.start, end: $0.end, text: $0.text, speaker: speaker) }
                run = []
            }
            for (i, w) in words.enumerated() {
                if w.speaker?.value != speaker, !run.isEmpty { flush() }
                speaker = w.speaker?.value
                // A space where the service listed a gap; where it lists
                // none at all, wherever the writing has one (`spaced`).
                let space = listsGaps ? gapBefore.contains(i) : spaced(previous.last, w.word.first)
                let text = !previous.isEmpty && space && !w.word.hasPrefix(" ") ? " " + w.word : w.word
                previous = w.word
                let start = w.start ?? clock
                clock = max(start, w.end ?? start)
                run.append(Mixer.Token(text: text, start: start, end: clock, confidence: 1))
            }
            flush()
            return out
        }
        if let segments = t.segments, !segments.isEmpty {
            return segments.compactMap { s in
                let text = s.text.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : Phrase(start: s.start, end: max(s.start, s.end), text: text, speaker: s.speaker?.value)
            }
        }
        let text = t.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? [] : [Phrase(start: 0, end: duration, text: text)]
    }

    /// 16 kHz mono 16-bit WAV, made from the samples rather than the file's
    /// own format, so it's that size whatever the part was recorded at.
    private static func wav16k(from url: URL) throws -> Data {
        let samples = try QwenTranscriber.load(url)
        var data = Data(capacity: 44 + samples.count * 2)
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let rate = UInt32(QwenASR.sampleRate), bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(bytes)
        for s in samples { put(Int16(max(-1, min(1, s)) * Float(Int16.max))) }
        return data
    }

    /// 16 kHz mono 16-bit WAV, for models that won't take AAC (≈1.9 MB a minute).
    private static func wav(from url: URL) throws -> Data {
        let source = try AVAudioFile(forReading: url)
        let out = URL.temporaryDirectory.appending(path: "jotto-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: out) }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: source.processingFormat.sampleRate,
            AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
        ]
        let target = try AVAudioFile(forWriting: out, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = source.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384) else { throw Failure.unreadable }
        while source.framePosition < source.length {
            try source.read(into: buffer)
            if buffer.frameLength == 0 { break }
            try target.write(from: buffer)
        }
        // The WAV header gets its lengths only when the file is closed:
        // read before, it says there's no audio, and MAI-2 hears nothing.
        target.close()
        return try Data(contentsOf: out)
    }

    // MARK: Writing

    /// Models that think before they answer, by name.
    static func thinks(_ model: String) -> Bool {
        let name = model.split(separator: "/").last.map(String.init)?.lowercased() ?? model
        return ["gpt-5", "gpt-6", "o1", "o3", "o4", "gpt-oss", "gemini-3", "gemini-4"].contains { name.hasPrefix($0) }
    }

    /// One chat completion; the reply's text.
    @MainActor static func chat(system: String, user: String, json: Bool = false) async throws -> String {
        let endpoint = try endpoint(for: .write)
        var request = authorized(endpoint.base.appending(path: "chat/completions"), endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "model": writeModel,
            "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
        ]
        if endpoint.isBailian {
            // Qwen3.5 and later think first unless told not to.
            body["enable_thinking"] = false
            body["temperature"] = 0.2
        } else if thinks(writeModel) {
            // A title or a tidied paragraph needs little thought, and
            // OpenAI's thinking models turn down any temperature but their own.
            if endpoint.isOpenRouter {
                body["reasoning"] = ["effort": "low"]
            } else {
                body["reasoning_effort"] = "low"
            }
        } else {
            body["temperature"] = 0.2
        }
        if json { body["response_format"] = ["type": "json_object"] }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        do {
            data = try await send(request)
        } catch Failure.refused where json {
            // Some models turn down JSON mode (GLM on SiliconFlow): the
            // prompt asks for JSON anyway, so ask again without it.
            body["response_format"] = nil
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            data = try await send(request)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else { throw Failure.unreadable }
        return content
    }

    /// Title, three other titles and a summary, as the on-device `Describer` gives them.
    @MainActor static func describe(_ paragraphs: [String]) async throws -> (title: String, suggestions: [String], summary: String) {
        let system = """
        You name and summarize recordings for jotto, an app that records conversations on a watch or phone. \
        Write in the language the transcript is mostly in; if it mixes Chinese and English, write in Chinese and keep English terms as said. \
        Only use what is in the transcript; never invent names or facts. Say what happened, not "the speakers discuss". \
        Reply with JSON only: {"title": "2–6 words, like a calendar entry, sentence case, no quotes or period", \
        "suggestions": ["three other titles from different angles"], "summary": "one or two plain sentences, under 200 characters"}
        """
        let reply = try await chat(system: system, user: Describer.prompt(paragraphs, limit: 24_000), json: true)
        let trimmed = reply.drop { $0 != "{" }.reversed().drop { $0 != "}" }.reversed()
        guard let data = String(trimmed).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = object["title"] as? String else { throw Failure.unreadable }
        let clean = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”「」『』.。")) }
        let suggestions = ((object["suggestions"] as? [String]) ?? []).map(clean).filter { !$0.isEmpty && $0 != clean(title) }
        let summary = String(((object["summary"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(240))
        return (clean(title), Array(suggestions.prefix(3)), summary)
    }
}

/// The API key, one per service, kept on this device only.
enum Keychain {
    private static let service = "com.neethanwu.jotto.apikey"

    static func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: account, kSecReturnData as String: true,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }

    static func save(_ key: String?, account: String) {
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(match as CFDictionary)
        guard let key, !key.isEmpty else { return }
        var add = match
        add[kSecValueData as String] = Data(key.utf8)
        // Readable in the background after the first unlock, for the pipeline.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
