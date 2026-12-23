import SwiftUI
import UIKit

/// Send → Export by date: pick days, say what to take, and get a file for
/// every recording in them.
struct ExportPage: View {
    @Environment(\.dismiss) private var dismiss
    private var library: Library { .shared }
    private var templates: SendTemplates { .shared }

    /// Every finished recording. Nil until they've been counted.
    @State private var items: [ExportItem]?
    @State private var days = Self.thisWeek
    @AppStorage("export.transcripts") private var transcripts = true
    @AppStorage("export.audio") private var audio = true
    @AppStorage("export.template") private var templateID = ""
    @State private var picking = false
    @State private var progress: Int?
    /// How many files this export makes, whatever is recorded meanwhile.
    @State private var total = 0
    @State private var work: Task<Void, Never>?
    @State private var made: ReadyExport?
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: String(localized: "Export by date"), detail: String(localized: "A file for each recording, named by its date and title.")) { dismiss() }

                VStack(alignment: .leading, spacing: 0) {
                    dates.padding(.top, 28)
                    CardSectionTitle(String(localized: "What to export")).padding(.top, 28)
                    what
                    if let note {
                        Text(note)
                            .font(.scaled(13, .regular, relativeTo: .footnote))
                            .foregroundStyle(Color.jText3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                            .padding(.top, 10)
                    }
                }
                .disabled(progress != nil)
                .opacity(progress == nil ? 1 : 0.4)
                .animation(.easeOut(duration: 0.2), value: progress == nil)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .statusBarCover()
        .background(Color.jBg)
        .toolbar(.hidden, for: .navigationBar)
        .drawer(isPresented: $picking) {
            DatesPicker(selection: $days, marked: marked, earliest: items?.first?.startedAt) { picked(in: $0).count }
        }
        .sheet(item: $made) { export in
            ActivityView(items: export.shareItems).presentationDetents([.medium, .large])
        }
        // Again whenever a recording comes, goes or is finished.
        .task(id: LocalStore.shared.recordings.values.filter { $0.status == "ready" }.count) {
            items = await ExportItem.all(Array(LocalStore.shared.recordings.values))
        }
        .onDisappear { work?.cancel() }
    }

    // MARK: Which days

    private static var today: Date { Calendar.current.startOfDay(for: .now) }
    private static func soFar(_ unit: Calendar.Component) -> Set<Date> {
        let start = Calendar.current.dateInterval(of: unit, for: .now)?.start ?? today
        return ExportDays.days(from: start, to: today)
    }
    private static var thisWeek: Set<Date> { soFar(.weekOfYear) }

    private var everything: Set<Date> { ExportDays.days(from: items?.first?.startedAt ?? Self.today, to: Self.today) }
    private var marked: Set<Date> { Set((items ?? []).map { Calendar.current.startOfDay(for: $0.startedAt) }) }

    private func picked(in days: Set<Date>) -> [ExportItem] {
        (items ?? []).filter { days.contains(Calendar.current.startOfDay(for: $0.startedAt)) }
    }

    private var dates: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { picking = true } label: {
                HStack(spacing: 6) {
                    Text("Dates").font(.reading).foregroundStyle(Color.jText)
                    Spacer(minLength: 12)
                    ViewThatFits(in: .horizontal) {
                        Text(ExportDays.label(days)).lineLimit(1)
                        Text(Format.plural(days.count, .day)).lineLimit(1)
                    }
                    .font(.scaled(15, .medium, relativeTo: .subheadline))
                    .foregroundStyle(Color.jText2)
                    chevron("chevron.right")
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
                .card()
            }
            .buttonStyle(.plain)

            FlowLayout(spacing: 8) {
                quick(String(localized: "This week"), Self.thisWeek)
                quick(String(localized: "This month"), Self.soFar(.month))
                quick(String(localized: "Everything"), everything)
            }
        }
    }

    private func quick(_ label: String, _ range: Set<Date>) -> some View {
        let on = days == range
        return Button { days = range } label: {
            Text(label)
                .font(.summary)
                .foregroundStyle(on ? Color.jBg : Color.jText)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(on ? Color.jText : Color.jFill, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: What

    private var template: SendTemplate {
        templates.all.first { $0.id.uuidString == templateID }
            ?? templates.all.first { $0.content == .clean && $0.instruction.isEmpty } ?? templates.preferred
    }

    private var what: some View {
        let picked = picked(in: days)
        let texts = picked.filter(\.hasText).count
        let sounds = picked.filter { $0.audioBytes > 0 }
        let size = sounds.reduce(0) { $0 + $1.exportBytes }
        return CardGroup {
            Toggle(isOn: $transcripts) {
                row(String(localized: "Transcripts"), template.format == .markdown
                    ? String(localized: "\(texts) Markdown files") : String(localized: "\(texts) text files"))
            }
            .toggleStyle(JottoToggleStyle())
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if transcripts {
                Menu {
                    Picker("Template", selection: Binding(get: { template.id.uuidString }, set: { templateID = $0 })) {
                        ForEach(templates.all) { Text($0.displayName).tag($0.id.uuidString) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("Template").font(.reading).foregroundStyle(Color.jText)
                        Spacer(minLength: 12)
                        Text(template.displayName)
                            .font(.scaled(15, .medium, relativeTo: .subheadline))
                            .foregroundStyle(Color.jText2)
                            .lineLimit(1)
                        chevron("chevron.down")
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Toggle(isOn: $audio) {
                row(String(localized: "Audio"), sounds.isEmpty
                    ? String(localized: "\(0) m4a files")
                    : String(localized: "\(String(localized: "\(sounds.count) m4a files")), about \(size.formatted(.byteCount(style: .file)))"))
            }
            .toggleStyle(JottoToggleStyle())
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private func row(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.reading).foregroundStyle(Color.jText)
            Text(detail)
                .font(.scaled(13, .regular, relativeTo: .footnote))
                .foregroundStyle(Color.jText3)
                .contentTransition(.numericText())
        }
    }

    private func chevron(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 12, weight: .bold)).foregroundStyle(Color.jText4)
    }

    /// Why there are fewer files than recordings.
    private var note: String? {
        guard audio else { return nil }
        let gone = picked(in: days).filter { $0.audioBytes == 0 }.count
        guard gone > 0 else { return nil }
        return String(localized: "\(gone) recordings no longer have their audio. Settings → Keep audio says how long it stays.")
    }

    // MARK: Going

    private var count: Int {
        picked(in: days).reduce(0) { $0 + (transcripts && $1.hasText ? 1 : 0) + (audio && $1.audioBytes > 0 ? 1 : 0) }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            if let progress {
                VStack(spacing: 10) {
                    HStack {
                        Text("Getting the files ready").font(.scaled(15, .medium, relativeTo: .subheadline)).foregroundStyle(Color.jText)
                        Spacer()
                        Text("\(progress) of \(total)").font(.summary.monospacedDigit()).foregroundStyle(Color.jText3)
                    }
                    GeometryReader { geo in
                        Capsule().fill(Color.jFill)
                            .overlay(alignment: .leading) {
                                Capsule().fill(Color.jText).frame(width: geo.size.width * CGFloat(progress) / CGFloat(max(total, 1)))
                            }
                    }
                    .frame(height: 4)
                    .animation(.easeOut(duration: 0.2), value: progress)
                    .accessibilityHidden(true)
                }
            } else if let problem {
                Text(problem)
                    .font(.scaled(13, .regular, relativeTo: .footnote))
                    .foregroundStyle(Color.jText2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            Button {
                if progress != nil { work?.cancel() } else { start() }
            } label: {
                Text(buttonLabel)
                    .font(.label)
                    .foregroundStyle(progress == nil ? Color.jBg : Color.jText)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(progress == nil ? Color.jText : Color.jFill, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(progress == nil && count == 0)
            .opacity(progress == nil && count == 0 ? 0.4 : 1)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color.jBg)
    }

    private var buttonLabel: String {
        if progress != nil { return String(localized: "Cancel") }
        guard items != nil else { return String(localized: "Counting") }
        if picked(in: days).isEmpty { return String(localized: "No recordings on these days") }
        return count == 0 ? String(localized: "Nothing to export") : String(localized: "Export \(count) files…")
    }

    private func start() {
        let items = picked(in: days)
        let size = audio ? items.reduce(0) { $0 + $1.audioBytes } : 0
        problem = nil
        let free = try? URL.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
        // Twice: the files, and the zip some apps get them in.
        if let free, free < size * 2 {
            problem = String(localized: "Not enough room on this iPhone. Pick fewer days, or leave the audio out.")
            return
        }
        let chosen = transcripts ? template : nil
        let withAudio = audio
        total = count
        progress = 0
        // A long one shouldn't end because the screen went to sleep.
        UIApplication.shared.isIdleTimerDisabled = true
        work = Task {
            defer {
                progress = nil
                UIApplication.shared.isIdleTimerDisabled = false
            }
            do {
                let out = try await ExportMaker.make(items, template: chosen, audio: withAudio) { progress = $0 }
                if out.failed > 0 {
                    problem = out.files.isEmpty
                        ? String(localized: "The files couldn't be made. Keep jotto open and try again.")
                        : String(localized: "\(out.failed) files couldn't be made. Keep jotto open and try again for all of them.")
                }
                guard !out.files.isEmpty else { return }
                if let chosen { templates.recordUse(chosen.id) }
                made = ReadyExport(folder: out.folder, files: out.files)
            } catch {
                ExportMaker.clear()
                if !(error is CancellationError) { problem = error.localizedDescription }
            }
        }
    }
}

/// What the share sheet gets.
struct ReadyExport: Identifiable {
    let folder: URL
    let files: [URL]
    var id: URL { folder }

    var shareItems: [Any] { files.count == 1 ? files : [SharedFolder(folder)] }
}

/// The folder itself where folders are welcome (Save to Files, AirDrop),
/// and a zip of it everywhere else: Mail and Messages take no folders.
/// The zip is made only when asked for, off the main thread.
final class SharedFolder: UIActivityItemProvider, @unchecked Sendable {
    private let folder: URL
    private let zip: URL

    init(_ folder: URL) {
        self.folder = folder
        zip = folder.deletingLastPathComponent().appending(path: folder.lastPathComponent + ".zip")
        // Something has to be there for the sheet to know its kind.
        if !FileManager.default.fileExists(atPath: zip.path) {
            FileManager.default.createFile(atPath: zip.path, contents: nil)
        }
        super.init(placeholderItem: zip)
    }

    override var item: Any {
        if let type = activityType, SharedText.wantsFile(type) { return folder }
        return (try? Self.compress(folder, to: zip)) ?? folder
    }

    /// The system zips a folder read this way.
    static func compress(_ folder: URL, to zip: URL) throws -> URL {
        var trouble: NSError?
        var result: Result<Void, Error> = .success(())
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &trouble) { made in
            result = Result {
                try? FileManager.default.removeItem(at: zip)
                try FileManager.default.copyItem(at: made, to: zip)
            }
        }
        if let trouble { throw trouble }
        try result.get()
        return zip
    }
}
