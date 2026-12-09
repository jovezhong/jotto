import SwiftUI

/// Which ways of starting a recording the paired watch has, from the
/// model jotto on it reports (`Inbox.watchHardware`).
enum WatchWays: Equatable {
    /// An Action Button; double tap too from Ultra 2.
    case ultra(doubleTap: Bool)
    /// The side button and Digital Crown belong to watchOS; double tap from Series 9.
    case other(doubleTap: Bool)
    /// No word from the watch yet, or a watch newer than this list.
    case unknown

    private static let ultras: Set<String> = ["Watch6,18", "Watch7,5", "Watch7,12"]
    private static let firstUltra = "Watch6,18"

    static func of(_ hardware: String?) -> WatchWays {
        guard let hardware, hardware.hasPrefix("Watch"),
              let major = Int(hardware.dropFirst(5).prefix(while: \.isNumber)) else { return .unknown }
        if ultras.contains(hardware) { return .ultra(doubleTap: hardware != firstUltra) }
        switch major {
        case ...6: return .other(doubleTap: false)
        case 7: return .other(doubleTap: true)
        default: return .unknown
        }
    }

    /// The Settings row's value.
    var label: String {
        switch self {
        case .ultra: "Action Button"
        case .other(doubleTap: true): "Double tap"
        case .other(doubleTap: false): "Watch face"
        case .unknown: ""
        }
    }
}

/// Settings → Start recording: how to start one from the wrist on the
/// watch this iPhone is paired with. Nothing here can be set from the
/// iPhone (the Action Button is chosen on the watch), so it says how.
struct StartRecordingPage: View {
    @Environment(\.dismiss) private var dismiss
    private var inbox: Inbox = .shared

    private var ways: WatchWays { .of(inbox.watchHardware) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: "Start recording", detail: subtitle) { dismiss() }

                figure
                    .padding(.top, 24)

                HStack(spacing: 8) {
                    press("Before you record", "Starts") {
                        Circle().fill(Color.jLive).frame(width: 8, height: 8)
                    }
                    press("While recording", "Marks") {
                        GlyphView(glyph: .star, color: .jLive).frame(width: 13, height: 13)
                    }
                }
                .padding(.top, 12)

                ForEach(Array(sections.enumerated()), id: \.offset) { i, section in
                    if i > 0 { Rectangle().fill(Color.jHairline).frame(height: 1).padding(.top, 24) }
                    section.view
                        .padding(.top, i == 0 ? 28 : 20)
                }

                Rectangle().fill(Color.jHairline).frame(height: 1).padding(.top, 24)
                (Text("Also  ").font(.scaled(14, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.jText)
                    + Text(also).font(.scaled(14, .regular, relativeTo: .subheadline)).foregroundStyle(Color.jText2))
                    .padding(.top, 16)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 48)
        }
        .statusBarCover()
        .background(Color.jBg)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Copy

    private var subtitle: String {
        switch ways {
        case .ultra(doubleTap: true): "Your Apple Watch Ultra has two ways in. Use either one: they do the same thing."
        case .ultra(doubleTap: false): "Your Apple Watch Ultra starts jotto with its Action Button."
        case .other(doubleTap: true): "Your Apple Watch keeps its buttons for watchOS, so jotto starts with a double tap."
        case .other(doubleTap: false): "Your Apple Watch keeps its buttons for watchOS, so jotto starts from your watch face."
        case .unknown: "Start from your wrist, without looking for jotto first."
        }
    }

    private var also: String {
        switch ways {
        case .other(doubleTap: false): "the Smart Stack, or say “Record with jotto”."
        case .other(doubleTap: true): "the Smart Stack, or say “Record with jotto”."
        default: "jotto on your watch face or Smart Stack, or say “Record with jotto”."
        }
    }

    private struct Section { let view: AnyView }

    private var sections: [Section] {
        switch ways {
        case .ultra(doubleTap: true): [actionButton, doubleTap(after: true)]
        case .ultra(doubleTap: false): [actionButton, watchFace]
        case .other(doubleTap: true): [doubleTap(after: false), watchFace]
        case .other(doubleTap: false): [watchFace]
        case .unknown: [actionButton, doubleTap(after: false), watchFace]
        }
    }

    private var actionButton: Section {
        let tag = ways == .unknown ? "Apple Watch Ultra" : "Set once"
        return Section(view: AnyView(
            WaySection(title: "Action Button", tag: tag, tagIsAccent: ways != .unknown,
                       text: "Works from anywhere, even when jotto isn’t open. On your watch:",
                       steps: [Text("Open ") + Text("Settings › Action Button").fontWeight(.semibold),
                               Text("Tap ") + Text("Action").fontWeight(.semibold) + Text(", then ") + Text("jotto").fontWeight(.semibold),
                               Text("Choose ") + Text("Record or Mark").fontWeight(.semibold)])
        ))
    }

    private func doubleTap(after button: Bool) -> Section {
        let tag = ways == .unknown ? "Series 9 and later" : "Nothing to set"
        let text = button
            ? "Works while jotto is on screen: tap finger and thumb together twice. Handy right after the button opens it."
            : "Works while jotto is on screen: tap finger and thumb together twice."
        return Section(view: AnyView(WaySection(title: "Double tap", tag: tag, text: text)))
    }

    private var watchFace: Section {
        Section(view: AnyView(
            WaySection(title: "On your watch face", tag: "Set once", tagIsAccent: true,
                       text: ways == .other(doubleTap: false)
                           ? "One tap opens jotto ready to go. On your watch:"
                           : "One tap opens jotto ready to go, then double tap. On your watch:",
                       steps: [Text("Touch and hold the face, tap ") + Text("Edit").fontWeight(.semibold),
                               Text("Swipe to ") + Text("Complications").fontWeight(.semibold) + Text(", tap a spot"),
                               Text("Choose ") + Text("jotto").fontWeight(.semibold)])
        ))
    }

    // MARK: - Pieces

    /// The watch on the left; its ways in beside it.
    private var figure: some View {
        HStack(spacing: 2) {
            WatchDrawing(ultra: ways.isUltra || ways == .unknown)
                .frame(width: 150, height: 212)
            VStack(alignment: .leading, spacing: 22) {
                switch ways {
                case .ultra(let tap):
                    wayRow("Action Button", "Press") { RoundedRectangle(cornerRadius: 4).fill(Color.jLive).frame(width: 10, height: 30) }
                    if tap { wayRow("Double tap", "Pinch twice") { pinch } }
                case .other(let tap):
                    if tap {
                        wayRow("Double tap", "Pinch twice") { pinch }
                    } else {
                        wayRow("Watch face", "Tap jotto") { Circle().strokeBorder(Color.jText, lineWidth: 2).frame(width: 26, height: 26).overlay(Circle().fill(Color.jLive).frame(width: 9, height: 9)) }
                    }
                    wayRow("Buttons", "Kept by watchOS", muted: true) {
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3).fill(Color.jText5).frame(width: 8, height: 16)
                            RoundedRectangle(cornerRadius: 2.5).fill(Color.jText5).frame(width: 5, height: 24)
                        }
                    }
                case .unknown:
                    wayRow("Action Button", "Press") { RoundedRectangle(cornerRadius: 4).fill(Color.jLive).frame(width: 10, height: 30) }
                    wayRow("Double tap", "Pinch twice") { pinch }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .background(Color.jWell, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var pinch: some View {
        Image(systemName: "hand.pinch")
            .font(.system(size: 26, weight: .regular))
            .foregroundStyle(Color.jText)
    }

    private func wayRow<Icon: View>(_ title: String, _ detail: String, muted: Bool = false, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 10) {
            icon().frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.scaled(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(muted ? Color.jText4 : Color.jText)
                Text(detail)
                    .font(.scaled(13, .regular, relativeTo: .footnote))
                    .foregroundStyle(muted ? Color.jText4 : Color.jText3)
            }
        }
    }

    private func press<Icon: View>(_ when: String, _ does: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(when)
                .font(.metaSmall)
                .foregroundStyle(Color.jText3)
            HStack(spacing: 7) {
                icon()
                Text(does)
                    .font(.scaled(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.jText)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 16)
        .accessibilityElement(children: .combine)
    }
}

private extension WatchWays {
    var isUltra: Bool { if case .ultra = self { true } else { false } }
}

/// One way in: its name, a tag on the right, what it does, and numbered steps.
private struct WaySection: View {
    let title: String
    let tag: String
    var tagIsAccent = false
    let text: String
    var steps: [Text] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.scaled(20, .semibold, relativeTo: .title3))
                    .tracking(-0.2)
                    .foregroundStyle(Color.jText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(tag)
                    .font(.scaled(13, .medium, relativeTo: .footnote))
                    .foregroundStyle(tagIsAccent ? Color.jLive : Color.jText3)
            }
            Text(text)
                .font(.summary)
                .foregroundStyle(Color.jText2)
                .fixedSize(horizontal: false, vertical: true)
            if !steps.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                        let last = i == steps.count - 1
                        HStack(spacing: 12) {
                            Text("\(i + 1)")
                                .font(.scaled(13, .semibold, relativeTo: .footnote))
                                .foregroundStyle(last ? Color.white : Color.jText)
                                .frame(width: 24, height: 24)
                                .background(last ? Color.jLive : Color.jFill, in: Circle())
                            step
                                .font(.summary)
                                .foregroundStyle(Color.jText)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
    }
}

/// The watch from the front: an Ultra's flat case with its orange Action
/// Button on the left, or a rounder case with only the crown and side
/// button. Its band runs off the panel.
private struct WatchDrawing: View {
    let ultra: Bool

    var body: some View {
        Canvas { context, size in
            // Drawn on a 164 × 212 grid, scaled to fit.
            let k = min(size.width / 164, size.height / 212)
            context.scaleBy(x: k, y: k)
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: UIColor) {
                context.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous),
                             with: .color(Color(color)))
            }
            // The band steps back in dark, or it glares off the page.
            let band = UIColor { $0.userInterfaceStyle == .dark ? Ink.i800 : Ink.i200 }
            let metal = Ink.i300, button = Ink.i400
            if ultra {
                rect(53, -4, 58, 64, 0, band)
                rect(53, 152, 58, 64, 0, band)
                rect(130, 73, 10, 26, 4, UIColor(hex: 0xBDBBB8))
                rect(132, 78, 10, 16, 3, button)
                rect(130, 112, 5, 22, 2.5, button)
                rect(23, 104, 9, 34, 3.5, Orange.o500)
                rect(32, 50, 100, 112, 24, metal)
                rect(38, 56, 88, 100, 19, Ink.i950)
            } else {
                rect(55, -4, 54, 64, 0, band)
                rect(55, 152, 54, 64, 0, band)
                rect(126, 76, 9, 18, 3.5, button)
                rect(126, 106, 5, 28, 2.5, button)
                rect(35, 50, 94, 112, 30, metal)
                rect(40, 55, 84, 102, 25, Ink.i950)
            }
            context.fill(Path(ellipseIn: CGRect(x: 62, y: 86, width: 40, height: 40)), with: .color(Color(Orange.o500)))
        }
        .accessibilityHidden(true)
    }
}
