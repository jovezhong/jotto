import AVFoundation
import Foundation

/// One m4a of a whole recording, built from its parts: what the Send
/// drawer attaches and what the Get Audio shortcut hands on.
enum AudioExport {
    /// The file, in the temporary directory, named for the recording.
    /// Nil when none of its audio is on this iPhone any more.
    /// `place` is written into it as where it began. `to` puts it there
    /// instead, whatever its name.
    static func file(session id: String, parts: [(index: Int, offset: Double)], named name: String,
                     place: PlaceMark? = nil, to destination: URL? = nil) async -> URL? {
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        for part in parts.sorted(by: { $0.index < $1.index }) {
            guard let url = try? await API.audio(session: id, index: part.index) else { continue }
            let asset = AVURLAsset(url: url)
            guard let source = try? await asset.loadTracks(withMediaType: .audio).first,
                  let length = try? await asset.load(.duration) else { continue }
            try? track.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: source,
                                       at: CMTime(seconds: part.offset, preferredTimescale: 600))
        }
        guard composition.duration.seconds > 0,
              let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else { return nil }
        if let place {
            let item = AVMutableMetadataItem()
            item.identifier = .quickTimeMetadataLocationISO6709
            item.value = Places.iso6709(place) as NSString
            session.metadata = [item]
        }
        let out = destination ?? URL.temporaryDirectory.appending(path: "\(safe(name)).m4a")
        try? FileManager.default.removeItem(at: out)
        do {
            try await session.export(to: out, as: .m4a)
            return out
        } catch {
            return nil
        }
    }

    /// A name without the characters file systems trip on.
    static func safe(_ name: String) -> String {
        name.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|\n")).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
    }
}
