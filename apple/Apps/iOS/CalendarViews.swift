import SwiftUI
import UIKit

/// Settings → Calendar, laid out as Location is: the switch first, with
/// the state of the permission under it and the one thing to do about
/// it when there is one; then what it gives, and the facts about what
/// is read. The switch shows what actually happens: off while iOS
/// doesn't allow the calendar, though the choice is kept, so allowing
/// it again turns it back on.
struct CalendarPage: View {
    @Environment(\.dismiss) private var dismiss
    private var calendar: CalendarTitles { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: String(localized: "Calendar"), detail: String(localized: "Recordings take the name of the event they were made in.")) { dismiss() }

                VStack(spacing: 0) {
                    Toggle(isOn: Binding(
                        get: { calendar.isOn },
                        set: { on in
                            if on { Task { await calendar.turnOn() } } else { calendar.turnOff() }
                        }
                    )) {
                        Text("Name recordings from your calendar")
                            .font(.scaled(17, .semibold, relativeTo: .body))
                            .foregroundStyle(Color.jText)
                    }
                    .toggleStyle(JottoToggleStyle())
                    .padding(.horizontal, 16)
                    .frame(minHeight: 60)

                    if calendar.isOn || (calendar.isDenied && calendar.wants) {
                        Rectangle().fill(Color.jHairline).frame(height: 1).padding(.leading, 16)
                        Link(destination: Self.settings) {
                            CardRow(String(localized: "Allowed"), value: calendar.isAllowed ? String(localized: "Full access") : String(localized: "No"), accessory: .outside,
                                    warns: !calendar.isAllowed)
                        }
                        .buttonStyle(.plain)
                    }
                    if calendar.isDenied, calendar.wants {
                        callout
                    }
                }
                .card()
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .padding(.top, 24)
                .animation(.easeOut(duration: 0.2), value: calendar.isOn)
                .animation(.easeOut(duration: 0.2), value: calendar.isDenied)

                CardSectionTitle(String(localized: "What it does")).padding(.top, 28)
                VStack(alignment: .leading, spacing: 18) {
                    benefit(icon: "calendar",
                            title: String(localized: "Named for the event"),
                            text: String(localized: "A recording made during \u{201C}Design review\u{201D} is called that from the moment it starts."))
                    benefit(icon: "pencil",
                            title: String(localized: "Still yours to rename"),
                            text: String(localized: "The title jotto writes from the words stays a suggestion under the name."))
                }
                .padding(.horizontal, 4)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Your calendar")
                        .font(.scaled(13, .medium, relativeTo: .footnote))
                        .foregroundStyle(Color.jText2)
                    fact("clock", String(localized: "Read only around the time of a recording"))
                    // Not "textformat": that symbol is redrawn as a word in some languages.
                    fact("tag", String(localized: "Only the event's name is kept"))
                    fact("iphone", String(localized: "Read on this iPhone, and never changed"))
                    fact("calendar.badge.minus", String(localized: "All-day events and ones you declined are skipped"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.jWell, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .padding(.top, 28)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Why full access")
                        .font(.scaled(15, .semibold, relativeTo: .subheadline))
                        .foregroundStyle(Color.jText)
                        .accessibilityAddTraits(.isHeader)
                    Text("iOS offers two kinds of calendar access: adding events without seeing any, or full access. Reading an event's name needs the second. jotto never adds, changes or deletes an event.")
                        .font(.scaled(13, .regular, relativeTo: .footnote))
                        .lineSpacing(3)
                        .foregroundStyle(Color.jText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                .padding(.top, 24)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 48)
        }
        .statusBarCover()
        .background(Color.jBg)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: calendar.isOn)
        .onAppear { calendar.refresh() }
    }

    private static let settings = URL(string: UIApplication.openSettingsURLString)!

    /// The one thing to fix, and the button that goes there.
    private var callout: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(Color.jLive).frame(width: 7, height: 7).padding(.top, 6)
            VStack(alignment: .leading, spacing: 12) {
                Text("Calendar access is off for jotto in Settings, so recordings aren't named from it.")
                    .font(.scaled(14, .regular, relativeTo: .subheadline))
                    .lineSpacing(2)
                    .foregroundStyle(Color.jText)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: Self.settings) {
                    HStack(spacing: 5) {
                        Text("Open Settings")
                        Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold))
                    }
                    .font(.scaled(14, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.jBg)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Color.jText, in: Capsule())
                }
                .buttonStyle(PressStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.jLiveWash)
    }

    private func benefit(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.jText)
                .frame(width: 36, height: 36)
                .background(Color.jFill, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.scaled(16, .semibold, relativeTo: .callout))
                    .foregroundStyle(Color.jText)
                Text(text)
                    .font(.scaled(13, .regular, relativeTo: .footnote))
                    .foregroundStyle(Color.jText3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func fact(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.jText2)
                .frame(width: 18)
            Text(text)
                .font(.scaled(15, .regular, relativeTo: .subheadline))
                .foregroundStyle(Color.jText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
