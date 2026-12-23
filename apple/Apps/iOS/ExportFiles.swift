import Foundation

/// Send → Export by date: which days, what is in them, and the files.
enum ExportDays {
    /// Days next to each other, joined into runs, in order.
    static func runs(_ days: Set<Date>, calendar: Calendar = .current) -> [ClosedRange<Date>] {
        var runs: [ClosedRange<Date>] = []
        for day in days.sorted() {
            if let last = runs.last, let next = calendar.date(byAdding: .day, value: 1, to: last.upperBound),
               calendar.isDate(next, inSameDayAs: day) {
                runs[runs.count - 1] = last.lowerBound...day
            } else {
                runs.append(day...day)
            }
        }
        return runs
    }

    /// "Oct 14 – 17, Oct 21": as the iPhone writes dates. Past three
    /// stretches it only says how many days.
    static func label(_ days: Set<Date>, calendar: Calendar = .current) -> String {
        let runs = runs(days, calendar: calendar)
        guard !runs.isEmpty else { return String(localized: "Pick dates") }
        guard runs.count <= 3 else { return Format.plural(days.count, .day) }
        return runs.map { run in
            run.lowerBound == run.upperBound
                ? Format.dayMonth(run.lowerBound)
                : (run.lowerBound..<run.upperBound).formatted(.interval.day().month(.abbreviated))
        }.joined(separator: String(localized: ", ", comment: "Between dates in a list: Oct 14 – 17, Oct 21"))
    }

    /// Every day from one to the other, whichever comes first.
    static func days(from a: Date, to b: Date, calendar: Calendar = .current) -> Set<Date> {
        let last = calendar.startOfDay(for: max(a, b))
        var day = calendar.startOfDay(for: min(a, b))
        var days: Set<Date> = []
        while day <= last {
            days.insert(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = calendar.startOfDay(for: next)
        }
        return days
    }
}

/// One recording as the export page counts it, before anything is made.
struct ExportItem: Identifiable, Sendable, Equatable {
    let id: String
    let startedAt: Date
    let hasText: Bool
    /// What its audio takes on this iPhone; 0 when it's gone.
    let audioBytes: Int64
    /// About what its m4a will take. Joining the parts encodes them again,
    /// at some 24 kbps for speech at 16 kHz, less than they were kept at.
    let exportBytes: Int64

    /// Finished recordings only: one still being recorded or written down
    /// would go out half done. Nil for one with nothing in it.
    nonisolated init?(_ r: LocalRecording, audioSize: (_ index: Int) -> Int64) {
        guard r.status == "ready" else { return nil }
        id = r.id
        startedAt = r.startedAt
        hasText = r.imported.map { !$0.isEmpty } ?? r.segments.values.contains { !($0.phrases ?? []).isEmpty }
        let parts = r.segments.map { (size: audioSize($0.key), seconds: $0.value.duration) }
        audioBytes = parts.reduce(0) { $0 + $1.size }
        exportBytes = parts.reduce(0) { $0 + min($1.size, Int64($1.seconds * 3_000)) }
        if !hasText, audioBytes == 0 { return nil }
    }

    /// Reads the size of every part, so not on the main thread.
    @concurrent nonisolated static func all(_ recordings: [LocalRecording]) async -> [ExportItem] {
        recordings.compactMap { r in
            ExportItem(r) { index in
                let values = try? AudioFiles.url(session: r.id, index: index).resourceValues(forKeys: [.fileSizeKey])
                return Int64(values?.fileSize ?? 0)
            }
        }
        .sorted { $0.startedAt < $1.startedAt }
    }
}

/// Names for the files of one export: a recording's transcript and audio
/// share one, and no two recordings do.
struct ExportNames {
    private var taken: Set<String> = []

    mutating func next(title: String, date: Date) -> String {
        let base = TranscriptEntity.baseName(title: title, date: date)
        var name = base, n = 2
        // The files land on disks that don't tell a from A.
        while !taken.insert(name.lowercased()).inserted {
            name = "\(base) \(n)"
            n += 1
        }
        return name
    }

    /// "jotto 2026-10-14 to 2026-10-28"
    static func folder(_ dates: [Date]) -> String {
        guard let first = dates.min(), let last = dates.max() else { return "jotto" }
        let a = TranscriptEntity.dayStamp(first), b = TranscriptEntity.dayStamp(last)
        return a == b ? "jotto \(a)" : "jotto \(a) to \(b)"
    }
}

/// Makes the files, one recording after another, in one folder.
@MainActor
enum ExportMaker {
    struct Made {
        let folder: URL
        let files: [URL]
        /// Files that couldn't be made.
        let failed: Int
    }

    private static let root = URL.temporaryDirectory.appending(path: "Export", directoryHint: .isDirectory)

    /// The last export's files, which the share sheet may still have
    /// been copying when it closed.
    static func clear() { try? FileManager.default.removeItem(at: root) }

    /// Throws only when cancelled, or when nothing can be written at all.
    static func make(_ items: [ExportItem], template: SendTemplate?, audio: Bool,
                     progress: (Int) -> Void) async throws -> Made {
        clear()
        let folder = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: ExportNames.folder(items.map(\.startedAt)), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var names = ExportNames()
        var files: [URL] = []
        var failed = 0, done = 0
        for item in items {
            try Task.checkCancellation()
            let wantsText = template != nil && item.hasText
            let wantsAudio = audio && item.audioBytes > 0
            guard wantsText || wantsAudio else { continue }
            guard let detail = try? await API.session(item.id) else {
                // Deleted while the export ran.
                let missed = (wantsText ? 1 : 0) + (wantsAudio ? 1 : 0)
                failed += missed
                done += missed
                progress(done)
                continue
            }
            let title = detail.title ?? Format.provisionalTitle(detail.startedAt)
            let name = names.next(title: title, date: detail.startedAt)
            if let template, wantsText {
                let url = folder.appending(path: "\(name).\(template.format == .markdown ? "md" : "txt")")
                do {
                    try Data(Composer.compose(detail, title: title, with: template).utf8).write(to: url)
                    files.append(url)
                } catch { failed += 1 }
                done += 1
                progress(done)
            }
            if wantsAudio {
                let url = folder.appending(path: "\(name).m4a")
                let parts = detail.segments.map { (index: $0.index, offset: $0.offset) }
                let place = template?.placeOn == true ? detail.places?.first : nil
                var made = await AudioExport.file(session: detail.id, parts: parts, named: title, place: place, to: url)
                try Task.checkCancellation()
                // The system stops one that's under way when jotto leaves
                // the screen: once more.
                if made == nil {
                    made = await AudioExport.file(session: detail.id, parts: parts, named: title, place: place, to: url)
                    try Task.checkCancellation()
                }
                if let made { files.append(made) } else { failed += 1 }
                done += 1
                progress(done)
            }
        }
        return Made(folder: folder, files: files, failed: failed)
    }
}
