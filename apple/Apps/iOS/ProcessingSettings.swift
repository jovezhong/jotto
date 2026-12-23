import Speech
import SwiftUI

/// How recordings turn into text, one card for each of the two jobs:
/// hearing the audio, and writing (tidying and titles). Each card's
/// first row says who does the job: this iPhone, a service paid for
/// with your own API key, or nobody (record only for hearing; none for
/// writing). The two are picked apart, since some services only hear and
/// some only write. Keys stay in the Keychain.
struct ProcessingView: View {
    typealias Slot = Cloud.ModelSlot

    @Environment(\.dismiss) private var dismiss
    @Bindable private var config: AppConfig = .shared
    /// Keys as typed, by where each is kept (`Cloud.account`): two jobs
    /// on one service share one key.
    @State private var drafts: [String: String] = [:]
    @State private var checks: [String: KeyCheck] = [:]
    @FocusState private var keyFocus: Slot?
    @FocusState private var addressFocus: Slot?
    @FocusState private var modelFocus: Slot?
    @State private var editingKey: Slot?
    @State private var confirmingRemove = false
    /// Languages was opened from here: this page goes out of sight, but
    /// nobody has left it (`leave`).
    @State private var goingDeeper = false
    /// The row open in place, showing its choices: who does a job, or
    /// which model. One at a time.
    @State private var open: Open?
    enum Open: Hashable { case source(Slot), model(Slot) }
    /// The row that opens once the other one has folded away.
    @State private var next: Open?
    /// Another model, typed into a row's last line.
    @State private var typed: [Slot: String] = [:]
    /// Each row's choices, open, measured.
    @State private var choicesHeight: [Open: CGFloat] = [:]
    /// Room kept at the bottom of the page while one row folds and the
    /// other opens, so a page scrolled to its end isn't pulled down by
    /// the fold and then pushed back up.
    @State private var reserve: CGFloat = 0

    enum KeyCheck { case unknown, checking, works, fails, lacksPermission, unanswered }

    /// From the App Store in China mainland, only services that operate there.
    private var region: StoreRegion { .shared }
    private var pack: SpeechPack { .shared }

    private func source(_ slot: Slot) -> AppConfig.Source {
        slot == .transcribe ? config.transcribeWith : config.writeWith
    }

    private func account(_ slot: Slot) -> String {
        Cloud.account(Cloud.service(for: slot), for: slot)
    }

    /// Nothing to send this job's work with: no key, or one the service
    /// turned down. Until there is, the job stays on this iPhone.
    private func keyMissing(_ slot: Slot) -> Bool {
        let key = (drafts[account(slot)] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let check = checks[account(slot)] ?? .unknown
        return key.isEmpty || check == .fails || (check == .lacksPermission && slot == .transcribe) || Cloud.addressBlocked(slot)
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: String(localized: "Processing"),
                           detail: config.isRecordOnly
                               ? String(localized: "Recordings keep their audio, without a transcript.")
                               : String(localized: "How your recordings turn into text.")) { dismiss() }

                job(.transcribe).padding(.top, 24)
                job(.write).padding(.top, 20)

                // What a key would add, while neither job uses one.
                if source(.transcribe) == .phone, source(.write) == .phone {
                    OwnKeyExtras()
                        .padding(.top, 28)
                        .transition(.opacity)
                }
                keyLinks
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 48 + reserve)
            .animation(.easeOut(duration: 0.2), value: config.transcribeWith)
            .animation(.easeOut(duration: 0.2), value: config.writeWith)
            .animation(.easeOut(duration: 0.2), value: config.cloudService)
            .animation(.easeOut(duration: 0.2), value: config.writeService)
            .keyboardFriendly()
        }
        // A row opened low on the page: its choices come up into view,
        // no further than needed.
        .onChange(of: open) { _, now in
            // Not when changing from one row to the other: the page holds
            // still for that (see `reserve`).
            guard let now, reserve == 0 else { return }
            let slot: Slot = switch now { case let .source(slot), let .model(slot): slot }
            Task {
                // Once it has unfolded, so the page doesn't move with it.
                try? await Task.sleep(for: .milliseconds(280))
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(Self.end(slot)) }
            }
        }
        }
        .scrollDismissesKeyboard(.immediately)
        .statusBarCover()
        .background(Color.jBg)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: ModelPick.value(.transcribe))
        .sensoryFeedback(.selection, trigger: ModelPick.value(.write))
        .sensoryFeedback(.selection, trigger: picked)
        // The same centred alert as deleting a recording.
        .alert("Remove \(SpeechPack.name)?", isPresented: $confirmingRemove) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { SpeechPack.shared.remove() }
        } message: {
            Text("Frees \(SpeechPack.sizeLabel). New recordings go back to Apple's model; you can download it again any time.")
        }
        .onAppear {
            goingDeeper = false
            Cloud.settle()
            loadKeys()
        }
        .onDisappear(perform: leave)
        .onChange(of: region.isChinaMainland) {
            Cloud.settle()
            loadKeys()
        }
    }

    /// Everything picked, as one value: a tick is felt when any of it changes.
    private var picked: String {
        "\(config.transcribeWith.rawValue) \(config.writeWith.rawValue) \(config.cloudService.rawValue) \(config.writeService.rawValue) \(config.speechModel.rawValue)"
    }

    /// Typed, then left without pressing return: keep it all the same.
    /// A job given to a service with nothing that works to use it with
    /// goes back to this iPhone, which always does, rather than
    /// recordings waiting.
    private func leave() {
        saveKeys()
        useTypedModel()
        // On to Languages, and back here after: nothing is being left.
        guard !goingDeeper else { return }
        for slot in [Slot.transcribe, .write] where Cloud.picked(slot) && keyMissing(slot) {
            switch slot {
            case .transcribe: config.transcribeWith = .phone
            case .write: config.writeWith = .phone
            }
        }
        Pipeline.shared.languageChanged()
    }

    // MARK: A job

    /// One job's card: who does it, then what that needs (languages for
    /// Apple's model; a key and a model for a service), and under the
    /// card where the audio or the text goes.
    @ViewBuilder
    private func job(_ slot: Slot) -> some View {
        // Nothing to tidy when nothing is transcribed.
        let idle = slot == .write && config.isRecordOnly
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                if idle {
                    HStack(spacing: 6) {
                        RowIcon("text.alignleft").padding(.trailing, 6).opacity(0.45)
                        Text(ModelPick.title(slot)).font(.reading).foregroundStyle(Color.jText4)
                        Spacer(minLength: 8)
                        Text("Off")
                            .font(.scaled(15, .medium, relativeTo: .subheadline))
                            .foregroundStyle(Color.jText4)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 56)
                    .accessibilityElement(children: .combine)
                } else {
                    ExpandRow(title: ModelPick.title(slot), icon: slot == .transcribe ? "waveform" : "text.alignleft",
                              value: sourceValue(slot), open: openBinding(.source(slot))) {
                        VStack(spacing: 0) {
                            if slot == .transcribe { speechChoices } else { writeChoices }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { choicesHeight[.source(slot)] = $0 }
                    }
                    if slot == .transcribe, source(slot) == .phone { packStatus }
                    switch source(slot) {
                    case .phone:
                        // Only Apple's model needs telling, so the row is here only with it.
                        if slot == .transcribe, !config.usesQwen {
                            hairline
                            languagesRow
                        }
                    case .service:
                        if Cloud.service(for: slot) == .compatible {
                            hairline
                            addressRow(slot)
                        }
                        hairline
                        keyRow(slot)
                        hairline
                        modelRow(slot)
                    case .off:
                        EmptyView()
                    }
                }
            }
            .card()
            .animation(.easeOut(duration: 0.2), value: config.usesQwen)
            .animation(.easeOut(duration: 0.2), value: pack.state)

            notes(slot, idle: idle)
            Color.clear.frame(height: 0).id(Self.end(slot))
        }
        .animation(.easeOut(duration: 0.2), value: keyMissing(slot))
    }

    private static func end(_ slot: Slot) -> String { slot == .transcribe ? "speech-end" : "writing-end" }

    /// Rows under a card's first one start where its name does, after the icon.
    private static let inset: CGFloat = 56

    private var hairline: some View {
        Rectangle().fill(Color.jHairline).frame(height: 1).padding(.leading, Self.inset)
    }

    /// Who does the job now, in its row.
    private func sourceValue(_ slot: Slot) -> String {
        switch source(slot) {
        case .off: return slot == .transcribe ? String(localized: "Off") : String(localized: "None")
        case .service: return Cloud.service(for: slot).name
        case .phone:
            guard slot == .transcribe else { return Editor.isAvailable ? "Apple" : String(localized: "Not on this iPhone") }
            switch pack.state {
            case .downloading, .preparing: return SpeechPack.name
            default: return config.usesQwen ? SpeechPack.name : "Apple"
            }
        }
    }

    // MARK: Who does it

    /// Speech to text: Apple's model or Qwen3-ASR on this iPhone (the
    /// second downloaded the first time it's picked; design 13h), a
    /// service, or off.
    @ViewBuilder
    private var speechChoices: some View {
        let source = source(.transcribe)
        ChoiceLine(name: "Apple", detail: String(localized: "On this iPhone · built in"),
                   selected: source == .phone && !config.usesQwen, first: true, underIcon: true) { pickPhone(.apple) }
        ChoiceLine(name: SpeechPack.name,
                   detail: pack.isReady ? String(localized: "On this iPhone · many languages, even mixed")
                       : String(localized: "On this iPhone · many languages · \(SpeechPack.sizeLabel)"),
                   selected: source == .phone && config.usesQwen, underIcon: true) { pickPhone(.qwen) } trailing: {
            switch pack.state {
            case .absent, .failed:
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.jText3)
                    .accessibilityHidden(true)
            case .downloading:
                circle(label: String(localized: "Stop downloading"), action: pack.cancel) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                }
            case .preparing:
                ProgressView().controlSize(.small)
            case .ready:
                circle(label: String(localized: "Remove \(SpeechPack.name)"), action: { confirmingRemove = true }) {
                    GlyphView(glyph: .trash, color: .jText2).frame(width: 15, height: 15)
                }
            }
        }
        ForEach(Cloud.services(for: .transcribe)) { service in
            ChoiceLine(name: service.name, detail: Self.detail(service, for: .transcribe),
                       selected: source == .service && Cloud.service(for: .transcribe) == service,
                       underIcon: true) { pick(service, for: .transcribe) }
        }
        ChoiceLine(name: String(localized: "speech.off", defaultValue: "Off"), detail: String(localized: "Record only · keeps the audio, no transcript"),
                   selected: source == .off, underIcon: true) {
            setSource(.off, for: .transcribe)
            foldSoon(.source(.transcribe))
        }
    }

    /// Tidying and titles: Apple's model on this iPhone, where it has
    /// one, a service that writes, or none.
    @ViewBuilder
    private var writeChoices: some View {
        let source = source(.write)
        ChoiceLine(name: "Apple",
                   detail: Editor.isAvailable ? String(localized: "On this iPhone · built in") : String(localized: "Not on this iPhone · it needs Apple Intelligence"),
                   selected: source == .phone, first: true, underIcon: true) {
            setSource(.phone, for: .write)
            foldSoon(.source(.write))
        }
        ForEach(Cloud.services(for: .write)) { service in
            ChoiceLine(name: service.name, detail: Self.detail(service, for: .write),
                       selected: source == .service && Cloud.service(for: .write) == service,
                       underIcon: true) { pick(service, for: .write) }
        }
        ChoiceLine(name: String(localized: "None"),
                   detail: String(localized: "Skip auto-generated titles and content formatting"),
                   selected: source == .off, underIcon: true) {
            setSource(.off, for: .write)
            foldSoon(.source(.write))
        }
    }

    /// Under each service's name, in a job's open list.
    static func detail(_ service: Cloud.Service, for slot: Slot) -> String {
        switch (service, slot) {
        case (.openRouter, .transcribe): String(localized: "Your own key · one key for both jobs")
        case (.openRouter, .write): String(localized: "Your own key · many models to choose from")
        case (.elevenLabs, _): String(localized: "Your own key · tells speakers apart")
        case (.bailian, _): String(localized: "Your own key · Alibaba Cloud")
        case (.siliconFlow, .transcribe): String(localized: "Your own key · one key for both jobs")
        case (.siliconFlow, .write): String(localized: "Your own key · many models to choose from")
        case (.compatible, _) where StoreRegion.shared.isChinaMainland: String(localized: "Your own key · another service in China mainland")
        case (.compatible, _): String(localized: "Your own key · any service built like OpenAI's")
        }
    }

    private func setSource(_ source: AppConfig.Source, for slot: Slot) {
        saveKeys()
        switch slot {
        case .transcribe: config.transcribeWith = source
        case .write: config.writeWith = source
        }
        // Parts waiting for a model can go now, the other way.
        Pipeline.shared.languageChanged()
    }

    private func pickPhone(_ model: AppConfig.SpeechModel) {
        if model == .qwen, !pack.isReady {
            // Apple's model hears until it's here; it takes over then
            // (`SpeechPack`). The list stays open: its progress, its stop
            // and its bin are on its line.
            setSource(.phone, for: .transcribe)
            pack.download()
            return
        }
        if config.speechModel != model { config.speechModel = model }
        setSource(.phone, for: .transcribe)
        foldSoon(.source(.transcribe))
    }

    private func pick(_ service: Cloud.Service, for slot: Slot) {
        saveKeys()
        Cloud.setService(service, for: slot)
        // Before anything is saved again: "Other service" may have come
        // with the other job's key, and what was typed here earlier
        // (nothing) would be saved over it.
        loadKey(slot)
        setSource(.service, for: slot)
        foldSoon(.source(slot))
    }

    /// A beat to see the check move, then fold away.
    private func foldSoon(_ row: Open) {
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            if open == row {
                withAnimation(Self.fold) {
                    open = nil
                    reserve = 0
                }
            }
        }
    }

    private func circle(label: String, action: @escaping () -> Void, @ViewBuilder _ glyph: () -> some View) -> some View {
        Button(action: action) {
            glyph()
                .foregroundStyle(Color.jText2)
                .frame(width: 30, height: 30)
                .background(Color.jFill, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        // Laid out as the 30-pt circle, touched as 44 pt.
        .padding(-7)
    }

    // MARK: On this iPhone

    /// Qwen3-ASR on its way: how far, how long to go, and what to do
    /// meanwhile, under the row whether its list is open or not.
    @ViewBuilder
    private var packStatus: some View {
        if let line = packLine {
            VStack(alignment: .leading, spacing: 7) {
                if case let .downloading(fraction) = pack.state {
                    ProgressBar(fraction: fraction)
                }
                Text(line)
                    .font(.scaled(13, .regular, relativeTo: .footnote).monospacedDigit())
                    .foregroundStyle(packWarns ? Color.jLive : Color.jText3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Self.inset)
            .padding(.trailing, 16)
            .padding(.top, -6)
            .padding(.bottom, 14)
            .transition(.opacity)
        }
    }

    private var packWarns: Bool {
        if case .failed = pack.state { return true }
        return pack.stalled
    }

    /// Keep jotto open for the App Store, which loses a download sent to
    /// the background; Hugging Face carries on with jotto closed.
    private var packLine: String? {
        switch pack.state {
        case .absent, .ready: return nil
        case .preparing: return String(localized: "Getting it ready…")
        case let .failed(why): return why
        case let .downloading(fraction):
            if pack.stalled {
                return pack.fromApple
                    ? String(localized: "Waiting for the network. Keep jotto open.")
                    : String(localized: "Can't reach the download server yet. It keeps trying; Apple's model works meanwhile.")
            }
            var parts = ["\(Int(fraction * 100))%"]
            if let left = pack.secondsLeft { parts.append(Self.timeLeft(left)) }
            if pack.fromApple {
                parts.append(pack.startedOver ? String(localized: "started over · keep jotto open") : String(localized: "keep jotto open"))
            }
            return parts.joined(separator: " · ")
        }
    }

    static func timeLeft(_ seconds: Double) -> String {
        if seconds < 60 { return String(localized: "under a minute left") }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 90 { return String(localized: "about \(minutes) min left") }
        return String(localized: "about \(Int((seconds / 3600).rounded())) h left")
    }

    private var languagesRow: some View {
        NavigationLink(value: Route.language) {
            HStack(spacing: 6) {
                Text("Languages").font(.reading).foregroundStyle(Color.jText)
                Spacer(minLength: 8)
                Text(config.languages.count == 1
                     ? LanguageView.name(config.languages[0])
                     : config.languages.map(LanguageView.shortName).joined(separator: ", "))
                    .font(.scaled(15, .medium, relativeTo: .subheadline))
                    .foregroundStyle(Color.jText2)
                    .lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.jText4)
            }
            .padding(.leading, Self.inset)
            .padding(.trailing, 16)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { goingDeeper = true })
    }

    // MARK: A service

    private func addressBinding(_ slot: Slot) -> Binding<String> {
        Binding(get: { Cloud.address(for: slot) }, set: { Cloud.setAddress($0, for: slot) })
    }

    /// Other service: where it is, up to /v1.
    private func addressRow(_ slot: Slot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Address")
                .font(.scaled(13, .regular, relativeTo: .footnote))
                .foregroundStyle(Color.jText3)
            HStack(spacing: 4) {
                TextField(region.isChinaMainland ? "https://api.deepseek.com/v1" : "https://api.openai.com/v1",
                          text: addressBinding(slot))
                    .font(.system(size: 15, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .focused($addressFocus, equals: slot)
                    .onSubmit {
                        Cloud.matchModelToAddress(slot)
                        Task { await runCheck(slot) }
                    }
                ClearButton(text: addressBinding(slot), label: String(localized: "Clear address")) { addressFocus = slot }
            }
        }
        .padding(.leading, Self.inset)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .animation(.easeOut(duration: 0.15), value: Cloud.address(for: slot).isEmpty)
        .onChange(of: addressFocus) { was, now in
            // Left without pressing return: the key is tried at the
            // address as it now stands.
            if was == slot, now != slot {
                Cloud.matchModelToAddress(slot)
                Task { await runCheck(slot) }
            }
        }
    }

    private func draft(_ slot: Slot) -> Binding<String> {
        Binding(get: { drafts[account(slot)] ?? "" }, set: { drafts[account(slot)] = $0 })
    }

    private func keyRow(_ slot: Slot) -> some View {
        let key = drafts[account(slot)] ?? ""
        let editing = editingKey == slot
        return HStack(spacing: 10) {
            Text("API key").font(.reading).foregroundStyle(Color.jText)
                .layoutPriority(1)
            Spacer(minLength: 8)
            if editing || key.isEmpty {
                SecureField("Paste your key", text: draft(slot))
                    .font(.system(size: 15, design: .monospaced))
                    .multilineTextAlignment(.trailing)
                    // A key, not a password: no offer to save it as one.
                    .textContentType(.oneTimeCode)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($keyFocus, equals: slot)
                    .onSubmit { keyFocus = nil }
                ClearButton(text: draft(slot), visible: keyFocus == slot, label: String(localized: "Clear key")) { keyFocus = slot }
            } else {
                checkMark(checks[account(slot)] ?? .unknown)
                // Saved: just enough of it to recognise. Tap to change it.
                Text(Self.masked(key))
                    .font(.system(size: 15, design: .monospaced))
                    .foregroundStyle(Color.jText2)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
        }
        .padding(.leading, Self.inset)
        .padding(.trailing, editing && !key.isEmpty ? 10 : 16)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .onTapGesture {
            editingKey = slot
            keyFocus = slot
        }
        .onChange(of: keyFocus) { was, now in
            if now == slot {
                editingKey = slot
            } else if was == slot {
                if editingKey == slot { editingKey = nil }
                saveKeys()
            }
        }
    }

    @ViewBuilder
    private func checkMark(_ check: KeyCheck) -> some View {
        switch check {
        case .unknown: EmptyView()
        case .checking: ProgressView().controlSize(.small)
        case .works:
            HStack(spacing: 4) {
                Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
                Text("Works")
            }
            .font(.scaled(13, .semibold, relativeTo: .footnote))
            .foregroundStyle(Color.jText)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(Color.jFill, in: Capsule())
        case .fails, .lacksPermission:
            Text("Didn't work")
                .font(.scaled(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Color.jLive)
        case .unanswered:
            Text("Couldn't check")
                .font(.scaled(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Color.jText3)
        }
    }

    // MARK: Under a card

    /// Under a job's card: what picking this means, then, with a
    /// service, where the audio or the text goes, before and after its
    /// key works.
    @ViewBuilder
    private func notes(_ slot: Slot, idle: Bool) -> some View {
        let service = Cloud.service(for: slot)
        VStack(alignment: .leading, spacing: 6) {
            if idle {
                note(String(localized: "Nothing to tidy without a transcript."))
            } else {
                switch source(slot) {
                case .off:
                    note(slot == .transcribe
                         ? String(localized: "Record only. To get a transcript of one recording later, open it and choose Transcribe.")
                         : String(localized: "Skips auto-generated titles and content formatting. Recordings keep the words as said, without waiting for a model."))
                case .phone:
                    note(slot == .transcribe ? String(localized: "Free. The audio stays on this iPhone.") : tidyNote)
                case .service:
                    if Cloud.addressBlocked(slot) {
                        note(String(localized: "This service doesn't operate in China mainland. Here, jotto works with services that do, like Bailian, SiliconFlow or DeepSeek."), warns: true)
                    } else if checks[account(slot)] == .lacksPermission, slot == .transcribe {
                        note(String(localized: "This key isn't allowed to transcribe. At \(service.name), turn on Speech to Text for the key, or make a new one with it on."), warns: true)
                    } else if service == .compatible, keyMissing(slot) {
                        note(region.isChinaMainland
                             ? String(localized: "Another service in China mainland that takes the same requests, like DeepSeek. The address and the key both come from that service.")
                             : String(localized: "For services built to the same standard as OpenAI's, like Groq, Together or OpenAI itself. The address and the key both come from that service."))
                    }
                    if open == .model(slot) || next == .model(slot) {
                        note(service == .openRouter
                             ? String(localized: "Any other model goes in as OpenRouter names it, like provider/model. Return to use it.")
                             : String(localized: "Any other model goes in as your service names it. Return to use it."))
                            .transition(.opacity)
                    }
                    // Said either way: where this goes with the key, before and after it works.
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.jText4)
                        note(goes(slot))
                    }
                }
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 4)
    }

    private func note(_ text: String, warns: Bool = false) -> some View {
        Text(text)
            .font(.scaled(13, .regular, relativeTo: .footnote))
            .foregroundStyle(warns ? Color.jLive : Color.jText3)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Where a job's work goes with a service picked.
    private func goes(_ slot: Slot) -> String {
        switch (slot, keyMissing(slot)) {
        case (.transcribe, true): String(localized: "Until a key works, recordings are transcribed on this iPhone.")
        case (.write, true): String(localized: "Until a key works, tidying and titles stay on this iPhone.")
        case (.transcribe, false): String(localized: "Audio goes from this iPhone straight to \(Cloud.sendsTo(.transcribe)). You pay them, not jotto.")
        case (.write, false): String(localized: "The transcript goes from this iPhone straight to \(Cloud.sendsTo(.write)). You pay them, not jotto.")
        }
    }

    private var tidyNote: String {
        Editor.isAvailable
            ? String(localized: "Tidying takes out fillers and gives each recording a title.")
            : String(localized: "Without Apple Intelligence, recordings keep the words as said, without a title. A service can do both.")
    }

    /// Where each service in use hands out keys: one line for each.
    @ViewBuilder
    private var keyLinks: some View {
        let services = [Slot.transcribe, .write]
            .filter { Cloud.picked($0) && !(($0 == .write) && config.isRecordOnly) }
            .map { Cloud.service(for: $0) }
        let unique = services.enumerated().filter { services.firstIndex(of: $0.element) == $0.offset }.map(\.element)
        VStack(alignment: .leading, spacing: 14) {
            ForEach(unique) { service in
                if let page = Self.keyPage(service) {
                    Link(destination: page) {
                        HStack(spacing: 6) {
                            // Each service by name: "Get an OpenRouter key", "Get a Bailian key".
                            if service.article == "an" {
                                Text("Get an \(service.name) key, and what it costs")
                            } else {
                                Text("Get a \(service.name) key, and what it costs")
                            }
                            Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold))
                        }
                        .font(.scaled(15, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Color.jText)
                    }
                }
            }
        }
        .padding(.top, 24)
        .padding(.horizontal, 4)
    }

    /// Where a service hands out keys.
    static func keyPage(_ service: Cloud.Service) -> URL? {
        switch service {
        case .openRouter: URL(string: "https://openrouter.ai/keys")
        case .elevenLabs: URL(string: "https://elevenlabs.io/app/developers/api-keys")
        case .bailian: URL(string: "https://bailian.console.aliyun.com/?tab=model#/api-key")
        case .siliconFlow: URL(string: "https://cloud.siliconflow.cn/account/ak")
        case .compatible: nil
        }
    }

    // MARK: Rows that open

    private func openBinding(_ row: Open) -> Binding<Bool> {
        Binding(get: { open == row }, set: { _ in toggle(row) })
    }

    /// A model, picked in place (design 13f): tap the row and its
    /// choices open under it, with a last line to type any other. The
    /// pick stays in the row while you choose.
    private func modelRow(_ slot: Slot) -> some View {
        let isOpen = open == .model(slot)
        return VStack(spacing: 0) {
            Button { toggle(.model(slot)) } label: {
                HStack(spacing: 6) {
                    Text("Model")
                        .font(.reading)
                        .foregroundStyle(Color.jText)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Spacer(minLength: 6)
                    Text(Cloud.displayName(ModelPick.value(slot), in: ModelPick.choices(slot)))
                        .font(.scaled(15, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Color.jText2)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.jText4)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .padding(.leading, Self.inset)
                .padding(.trailing, 16)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(ModelPick.title(slot)) model"))
            .accessibilityHint(isOpen ? String(localized: "Hides the models") : String(localized: "Shows the models to choose from"))

            // Always there, folded to nothing when closed: it opens and
            // closes as a fold (cut off at its bottom edge) rather than
            // fading in place while the row under it slides over.
            ModelChoices(slot: slot, typed: typedBinding(slot), focus: $modelFocus) { id in
                ModelPick.set(id, for: slot)
                typed[slot] = ""
                modelFocus = nil
                foldSoon(.model(slot))
            } submit: {
                useTypedModel()
                withAnimation(Self.fold) {
                    open = nil
                    reserve = 0
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { choicesHeight[.model(slot)] = $0 }
            .frame(height: isOpen ? nil : 0, alignment: .top)
            .clipped()
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
        }
    }

    private static let fold = Animation.smooth(duration: 0.26)

    private func typedBinding(_ slot: Slot) -> Binding<String> {
        Binding(get: { typed[slot] ?? "" }, set: { typed[slot] = $0 })
    }

    /// Open a row, or close it. With another row open, that one folds
    /// away first and this one opens after: one closing, then one
    /// opening, rather than both at once with the rows sliding past.
    private func toggle(_ row: Open) {
        useTypedModel()
        modelFocus = nil
        if open == row {
            withAnimation(Self.fold) {
                open = nil
                reserve = 0
            }
            return
        }
        if case let .model(slot) = row {
            typed[slot] = ModelPick.isListed(ModelPick.value(slot), for: slot) ? "" : ModelPick.value(slot)
        }
        guard let current = open else {
            reserve = 0
            withAnimation(Self.fold) { open = row }
            return
        }
        next = row
        reserve = choicesHeight[current] ?? 0
        withAnimation(Self.fold) { open = nil }
        Task {
            try? await Task.sleep(for: .milliseconds(230))
            guard next == row else { return }
            // In one transaction: withAnimation first applies changes made
            // outside it, which for a moment left neither row open nor
            // waiting, and the footnote under the card went and came back.
            withAnimation(Self.fold) {
                open = row
                next = nil
            }
            try? await Task.sleep(for: .milliseconds(300))
            // Keep the page as long as it was: if the new choices are
            // shorter, the difference stays as room at the bottom, so a
            // page at its end doesn't settle down by a row afterwards.
            let kept = max(0, reserve - (choicesHeight[row] ?? 0))
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { reserve = kept }
        }
    }

    /// The typed model, if there is one and it isn't already in use.
    private func useTypedModel() {
        guard case let .model(slot) = open else { return }
        let model = (typed[slot] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty, model != ModelPick.value(slot) else { return }
        ModelPick.set(model, for: slot)
    }

    // MARK: Keys

    static func masked(_ key: String) -> String {
        guard key.count > 12 else { return String(repeating: "•", count: key.count) }
        let head = key.prefix(key.hasPrefix("sk-or-v1-") ? 9 : 3)
        return head + "••••••••" + key.suffix(4)
    }

    private func loadKeys() {
        loadKey(.transcribe)
        if account(.write) != account(.transcribe) { loadKey(.write) }
    }

    /// The saved key of the service a job uses, tried once it's shown.
    private func loadKey(_ slot: Slot) {
        let account = account(slot)
        let saved = Keychain.read(account: account) ?? ""
        guard drafts[account] != saved || checks[account] == nil else { return }
        drafts[account] = saved
        checks[account] = .unknown
        if !saved.isEmpty { Task { await runCheck(slot) } }
    }

    private func saveKeys() {
        var changed = false
        for slot in [Slot.transcribe, .write] {
            let account = account(slot)
            guard let draft = drafts[account] else { continue }
            let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            if key != draft { drafts[account] = key }
            guard key != (Keychain.read(account: account) ?? "") else { continue }
            Keychain.save(key, account: account)
            changed = true
            Task { await runCheck(slot) }
        }
        guard changed else { return }
        config.keyRevision += 1
        Pipeline.shared.languageChanged()
    }

    private func runCheck(_ slot: Slot) async {
        let account = account(slot)
        let key = drafts[account] ?? ""
        guard !key.isEmpty, !Cloud.addressBlocked(slot) else { checks[account] = .unknown; return }
        checks[account] = .checking
        let service = Cloud.service(for: slot), base = Cloud.address(for: slot)
        let result = await Cloud.check(key: key, service: service, base: base)
        // Changed while it was asked (the key, the service or the
        // address): that one is being asked about now.
        guard drafts[account] == key, self.account(slot) == account,
              Cloud.service(for: slot) == service, Cloud.address(for: slot) == base else { return }
        checks[account] = switch result {
        case .works: .works
        case .turnedDown: .fails
        case .lacksPermission: .lacksPermission
        case .unanswered: .unanswered
        }
    }
}

extension Cloud {
    /// Who gets a job's work with your own key: the service picked, or
    /// the one at the address.
    @MainActor static func sendsTo(_ slot: ModelSlot) -> String {
        let service = service(for: slot)
        if service != .compatible { return service.name }
        return URL(string: address(for: slot).trimmingCharacters(in: .whitespaces))?.host() ?? String(localized: "the service at that address")
    }
}

/// A row that opens its choices in place, under it, as the model rows
/// do (design 13f): its name, what's picked, and a chevron that turns.
/// The choices fold open and shut at their bottom edge.
struct ExpandRow<Choices: View>: View {
    let title: String
    var icon: String? = nil
    let value: String
    @Binding var open: Bool
    @ViewBuilder var choices: Choices

    static var fold: Animation { .smooth(duration: 0.26) }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(Self.fold) { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    if let icon { RowIcon(icon).padding(.trailing, 6) }
                    Text(title).font(.reading).foregroundStyle(Color.jText)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Spacer(minLength: 8)
                    Text(value)
                        .font(.scaled(15, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Color.jText2)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.jText4)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? String(localized: "Hides the choices") : String(localized: "Shows the choices"))

            VStack(spacing: 0) { choices }
                .padding(.bottom, 2)
                .frame(height: open ? nil : 0, alignment: .top)
                .clipped()
                .allowsHitTesting(open)
                .accessibilityHidden(!open)
        }
    }
}

/// One choice under an open row: the check, its name and a line about
/// it, and anything it carries at the end (a size, a bin).
struct ChoiceLine<Trailing: View>: View {
    let name: String
    var detail: String?
    let selected: Bool
    var first = false
    /// Under a row with an icon: the check sits in the icon's column, so
    /// the names line up with the row's.
    var underIcon = false
    let action: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            if !first {
                // Hairlines start where the names do.
                Rectangle().fill(Color.jHairline).frame(height: 1).padding(.leading, underIcon ? 56 : 48).padding(.trailing, 16)
            }
            HStack(spacing: 12) {
                Button(action: action) {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.jText)
                            .opacity(selected ? 1 : 0)
                            .frame(width: underIcon ? 28 : 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name)
                                .font(.scaled(16, .regular, relativeTo: .body))
                                .foregroundStyle(Color.jText)
                            if let detail {
                                Text(detail)
                                    .font(.scaled(12, .regular, relativeTo: .caption1))
                                    .foregroundStyle(Color.jText3)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                trailing
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(minHeight: 54)
        }
    }
}

extension ChoiceLine where Trailing == EmptyView {
    init(name: String, detail: String? = nil, selected: Bool, first: Bool = false, underIcon: Bool = false,
         action: @escaping () -> Void) {
        self.init(name: name, detail: detail, selected: selected, first: first, underIcon: underIcon, action: action) { EmptyView() }
    }
}

/// With both jobs on this iPhone: what your own key would add, said once.
private struct OwnKeyExtras: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("With your own key you'd also get")
                .font(.scaled(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Color.jText2)
            if StoreRegion.shared.isChinaMainland {
                item("character.bubble", String(localized: "Mixed languages, heard better"))
            } else {
                item("person.2", String(localized: "Who said what"))
            }
            item("square.stack.3d.up", String(localized: "Larger models, run by the service"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.jWell, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func item(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.jText2)
                .frame(width: 18)
            Text(text)
                .font(.scaled(15, .regular, relativeTo: .subheadline))
                .foregroundStyle(Color.jText)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ProgressBar: View {
    let fraction: Double
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(Color.jHairline)
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.jLive).frame(width: max(4, geo.size.width * fraction))
                }
        }
        .frame(height: 4)
        .animation(.linear(duration: 0.2), value: fraction)
    }
}

/// The models you can pick for transcription and for writing (titles,
/// summaries, formatting), and how to set them.
@MainActor
enum ModelPick {
    static func title(_ slot: Cloud.ModelSlot) -> String {
        slot == .transcribe ? String(localized: "Speech to text") : String(localized: "Tidying and titles")
    }

    /// For the service in use: OpenRouter's names, or the service at the
    /// address's own.
    static func choices(_ slot: Cloud.ModelSlot) -> [Cloud.Suggestion] {
        Cloud.suggestions(slot)
    }

    static func value(_ slot: Cloud.ModelSlot) -> String {
        Cloud.model(for: slot)
    }

    static func set(_ model: String, for slot: Cloud.ModelSlot) {
        Cloud.setModel(model, for: slot)
    }

    static func isListed(_ model: String, for slot: Cloud.ModelSlot) -> Bool {
        choices(slot).contains { $0.id == model }
    }
}

/// Under an open model row: the suggested models, each with its full
/// name, a check on the one in use, then a line to type any other.
private struct ModelChoices: View {
    let slot: Cloud.ModelSlot
    @Binding var typed: String
    var focus: FocusState<Cloud.ModelSlot?>.Binding
    let pick: (String) -> Void
    let submit: () -> Void
    @Bindable private var config: AppConfig = .shared

    private var value: String { ModelPick.value(slot) }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(ModelPick.choices(slot).enumerated()), id: \.element.id) { i, choice in
                if i > 0 { line }
                Button { pick(choice.id) } label: {
                    HStack(spacing: 12) {
                        check(choice.id == value)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 0) {
                                Text(choice.name).foregroundStyle(Color.jText)
                                // Which service it's on, at an address.
                                if let by = choice.by {
                                    let provider = by == "Alibaba Cloud" ? String(localized: "Alibaba Cloud") : by
                                    Text(" · \(provider)").foregroundStyle(Color.jText3)
                                }
                            }
                            .font(.scaled(16, .regular, relativeTo: .body))
                            Text(choice.id)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Color.jText3)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice.id == value ? .isSelected : [])
            }
            line
            HStack(spacing: 12) {
                check(!typed.isEmpty && typed == value && !ModelPick.isListed(value, for: slot))
                TextField(Cloud.service(for: slot) == .openRouter ? String(localized: "Another, like provider/model") : String(localized: "Another model"),
                          text: $typed)
                    .font(.system(size: 15, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused(focus, equals: slot)
                    .onSubmit(submit)
                ClearButton(text: $typed, label: String(localized: "Clear model")) { focus.wrappedValue = slot }
            }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .frame(height: 54)
            .animation(.easeOut(duration: 0.15), value: typed.isEmpty)
        }
        .padding(.bottom, 2)
    }

    /// Hairlines start where the names do: under the row's name, after
    /// its card's icon.
    private var line: some View {
        Rectangle().fill(Color.jHairline).frame(height: 1).padding(.leading, 56).padding(.trailing, 16)
    }

    private func check(_ on: Bool) -> some View {
        Image(systemName: "checkmark")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(Color.jText)
            .opacity(on ? 1 : 0)
            .frame(width: 28)
    }
}

/// A large pick-one option, one of two side by side: an icon and the
/// check on top, then its name and a sentence on what it means.
struct ChoiceCard: View {
    let title: String
    let detail: String
    let icon: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(Color.jText)
                    Spacer()
                    ZStack {
                        Circle().strokeBorder(Color.jText5, lineWidth: 1.5).opacity(selected ? 0 : 1)
                        Circle().fill(Color.jText).opacity(selected ? 1 : 0)
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(Color.jBg)
                            .opacity(selected ? 1 : 0)
                    }
                    .frame(width: 20, height: 20)
                }
                .frame(height: 22)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.scaled(16, .semibold, relativeTo: .callout))
                        .foregroundStyle(Color.jText)
                    Text(detail)
                        .font(.scaled(13, .regular, relativeTo: .footnote))
                        .foregroundStyle(Color.jText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Color.jBg, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? Color.jText : Color.jHairline, lineWidth: selected ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .animation(.easeOut(duration: 0.2), value: selected)
    }
}

/// The languages people speak in the recordings, one to three. Picked
/// ones sit on top; picking one starts its download right away, with
/// progress. With more than one, each recording is matched to one.
struct LanguageView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var config: AppConfig = .shared
    @State private var all: [Locale] = []
    @State private var loaded = false
    @State private var limitNote = false
    private var models: SpeechModels { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: String(localized: "Languages"), detail: String(localized: "The languages people speak in your recordings. With more than one, jotto listens to the start of each recording and picks.")) { dismiss() }

                label(String(localized: "Listening for · \(config.languages.count) of \(AppConfig.maxLanguages)"))
                    .padding(.top, 28)
                SettingsGroup {
                    ForEach(config.languages, id: \.self) { id in
                        row(id, picked: true)
                    }
                }
                if config.languages.count > 1 {
                    // Apple's models hear one language per recording; for
                    // switching back and forth, Qwen3-ASR is the one.
                    HStack(alignment: .center, spacing: 12) {
                        Text("Switch languages within one recording? \(SpeechPack.name) hears them mixed.")
                            .font(.scaled(13, .regular, relativeTo: .footnote))
                            .foregroundStyle(Color.jText2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            useQwen()
                        } label: {
                            Text(SpeechPack.shared.isReady ? String(localized: "Use it") : String(localized: "Get it · \(SpeechPack.sizeLabel)"))
                                .font(.scaled(14, .semibold, relativeTo: .subheadline))
                                .foregroundStyle(Color.jText)
                                .padding(.horizontal, 13)
                                .frame(height: 32)
                                .background(Color.jFill, in: Capsule())
                        }
                        .buttonStyle(PressStyle())
                    }
                    .padding(14)
                    .background(Color.jWell, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .padding(.top, 12)
                }
                if limitNote {
                    Text("Up to three. Remove one first.")
                        .font(.metaSmall)
                        .foregroundStyle(Color.jText3)
                        .padding(.top, 8)
                        .transition(.opacity)
                }

                label(String(localized: "All languages")).padding(.top, 28)
                SettingsGroup {
                    ForEach(all.filter { !config.languages.contains($0.identifier) }, id: \.identifier) { locale in
                        row(locale.identifier, picked: false)
                    }
                }

                if loaded && all.isEmpty {
                    Text("On-device transcription isn't available on this iPhone.")
                        .font(.summary)
                        .foregroundStyle(Color.jText3)
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 48)
        }
        .statusBarCover()
        .background(Color.jBg)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: config.languages)
        .animation(.easeOut(duration: 0.2), value: config.languages)
        .animation(.easeOut(duration: 0.2), value: limitNote)
        .task {
            await config.fillLanguagesIfNeeded()
            // Picked but not usable yet (one iOS has for dictation isn't
            // jotto's until asked for): ask now, while jotto is in front.
            await models.ensure(config.languages)
            let supported = await SpeechTranscriber.supportedLocales
            all = supported.sorted { Self.name($0.identifier).localizedStandardCompare(Self.name($1.identifier)) == .orderedAscending }
            loaded = true
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.scaled(13, .semibold, relativeTo: .footnote))
            .foregroundStyle(Color.jText2)
            .padding(.bottom, 2)
    }

    private func row(_ id: String, picked: Bool) -> some View {
        Button { toggle(id) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.name(id)).font(.reading).foregroundStyle(Color.jText)
                    status(id, picked: picked)
                }
                Spacer()
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.jText)
                    .opacity(picked ? 1 : 0)
            }
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    @ViewBuilder
    private func status(_ id: String, picked: Bool) -> some View {
        let here = Locale.current.localizedString(forIdentifier: id)
        let other = here == Self.name(id) ? nil : here
        if let progress = models.progress[id] {
            HStack(spacing: 8) {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(Color.jText)
                    .frame(width: 72)
                Text("Downloading · \(Int(progress * 100))%")
                    .monospacedDigit()
            }
            .font(.metaSmall)
            .foregroundStyle(Color.jText3)
        } else {
            let state: String? = models.isInstalled(id) ? String(localized: "Downloaded")
                : models.failed.contains(id) ? String(localized: "Couldn't download. Tap to try again")
                : picked ? String(localized: "Downloads with jotto open") : nil
            let text = [other, state].compactMap { $0 }.joined(separator: " · ")
            if !text.isEmpty {
                Text(text).font(.metaSmall).foregroundStyle(Color.jText3)
            }
        }
    }

    /// Qwen3-ASR from here: picked, downloaded first if it isn't here yet
    /// (its progress shows on Processing, where this goes back to).
    private func useQwen() {
        config.speechModel = .qwen
        config.transcribeWith = .phone
        if SpeechPack.shared.isReady {
            Pipeline.shared.languageChanged()
        } else {
            SpeechPack.shared.download()
        }
        dismiss()
    }

    private func toggle(_ id: String) {
        if config.languages.contains(id), models.failed.contains(id) {
            Task { await models.ensure([id]) }
            return
        }
        if let i = config.languages.firstIndex(of: id) {
            // At least one stays.
            guard config.languages.count > 1 else { return }
            config.languages.remove(at: i)
            models.release(id)
        } else {
            guard config.languages.count < AppConfig.maxLanguages else {
                limitNote = true
                return
            }
            limitNote = false
            config.languages.append(id)
            Task { await models.ensure([id]) }
        }
        Pipeline.shared.languageChanged()
    }

    /// The language in its own words: "中文（中国大陆）", "English (US)".
    static func name(_ id: String) -> String {
        Locale(identifier: id).localizedString(forIdentifier: id) ?? id
    }

    /// Just the language, in its own words: "中文", "English".
    static func shortName(_ id: String) -> String {
        if id == LocalRecording.mixed { return String(localized: "Mixed languages") }
        let locale = Locale(identifier: id)
        return locale.language.languageCode.flatMap { locale.localizedString(forLanguageCode: $0.identifier) } ?? name(id)
    }
}
