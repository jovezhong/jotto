import Foundation
import Testing

/// The String Catalogs, read as files: every string has its Chinese,
/// with the same values in the same places, and nothing in a shortcut
/// names an Apple product (App Store Connect turns those down, ITMS-90626).
/// `apple/check-localization.py` checks the built app; this needs no build.
struct CatalogTests {
    private static let apps = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Apps")

    private func catalog(_ path: String) throws -> [String: [String: Any]] {
        let data = try Data(contentsOf: Self.apps.appending(path: path))
        let file = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(file["strings"] as? [String: [String: Any]])
    }

    /// Every text a language has for a string: one, or one per plural form.
    private func texts(_ entry: [String: Any], _ language: String) -> [String] {
        guard let localization = (entry["localizations"] as? [String: Any])?[language] as? [String: Any] else { return [] }
        if let unit = localization["stringUnit"] as? [String: Any], let value = unit["value"] as? String { return [value] }
        if let set = localization["stringSet"] as? [String: Any], let values = set["values"] as? [String] { return values }
        let plural = ((localization["variations"] as? [String: Any])?["plural"] as? [String: Any]) ?? [:]
        return plural.values.compactMap { (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String }
    }

    private func states(_ entry: [String: Any], _ language: String) -> [String] {
        guard let localization = (entry["localizations"] as? [String: Any])?[language] as? [String: Any] else { return [] }
        if let unit = localization["stringUnit"] as? [String: Any] { return [unit["state"] as? String ?? ""] }
        if let set = localization["stringSet"] as? [String: Any] { return [set["state"] as? String ?? ""] }
        let plural = ((localization["variations"] as? [String: Any])?["plural"] as? [String: Any]) ?? [:]
        return plural.values.map { (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["state"] as? String ?? "" }
    }

    /// The values a text takes, by place: "%2$@ of %1$lld" is [lld, @],
    /// and so is "%lld of %@" the other way round, [lld, @]. A translation
    /// that moves a value has to say which one it means (`%2$@`), or a
    /// number is read where a word was sent.
    static func values(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: #"%(?:(\d+)\$)?[-+0#]*\d*(?:\.\d+)?((?:ll|l|h)?[@dfsu])"#)
        let whole = text as NSString
        var byPlace: [Int: String] = [:]
        var next = 1
        for match in pattern.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            let numbered = match.range(at: 1).location != NSNotFound ? Int(whole.substring(with: match.range(at: 1))) : nil
            let place = numbered ?? next
            if numbered == nil { next += 1 }
            byPlace[place] = whole.substring(with: match.range(at: 2))
        }
        return byPlace.keys.sorted().map { byPlace[$0] ?? "" }
    }

    @Test func valuesAreReadByPlace() {
        #expect(Self.values("%lld of %@") == ["lld", "@"])
        #expect(Self.values("%2$@ 共 %1$lld") == ["lld", "@"])
        #expect(Self.values("%@ 共 %lld") == ["@", "lld"])
        #expect(Self.values("100%") == [])
    }

    @Test func everyStringHasItsChinese() throws {
        // All of it was read, not an empty file passing for want of anything to check.
        #expect(try catalog("Localization/Localizable.xcstrings").count > 600)
        for (key, entry) in try catalog("Localization/Localizable.xcstrings") where entry["shouldTranslate"] as? Bool != false {
            let chinese = texts(entry, "zh-Hans")
            #expect(!chinese.isEmpty && chinese.allSatisfy { !$0.isEmpty }, "No Chinese for: \(key)")
            #expect(states(entry, "zh-Hans").allSatisfy { $0 == "translated" }, "Not marked translated: \(key)")
        }
    }

    @Test func chineseTakesTheSameValuesInTheSamePlaces() throws {
        for (key, entry) in try catalog("Localization/Localizable.xcstrings") where entry["shouldTranslate"] as? Bool != false {
            // A string kept under a name ("speech.off") says its English beside it.
            let english = texts(entry, "en").first ?? key
            for chinese in texts(entry, "zh-Hans") {
                #expect(Self.values(chinese) == Self.values(english), "Values differ in: \(key)")
                #expect(chinese.components(separatedBy: "**").count == english.components(separatedBy: "**").count,
                        "Emphasis differs in: \(key)")
            }
        }
    }

    @Test func englishPluralsHaveEveryForm() throws {
        for (key, entry) in try catalog("Localization/Localizable.xcstrings") {
            guard let english = (entry["localizations"] as? [String: Any])?["en"] as? [String: Any],
                  let plural = (english["variations"] as? [String: Any])?["plural"] as? [String: Any] else { continue }
            #expect(plural["one"] != nil && plural["other"] != nil, "Plural forms missing in: \(key)")
        }
    }

    @Test func shortcutPhrasesNameTheAppAndNoAppleProduct() throws {
        let banned = ["iPhone", "iPad", "Apple Watch", "Siri", "MacBook", "苹果"]
        for file in ["iOS/AppShortcuts.xcstrings", "Watch/AppShortcuts.xcstrings"] {
            let phrases = try catalog(file)
            #expect(!phrases.isEmpty)
            for (key, entry) in phrases {
                for language in ["en", "zh-Hans"] {
                    let said = texts(entry, language)
                    #expect(!said.isEmpty, "\(file): no \(language) for \(key)")
                    for phrase in said {
                        #expect(phrase.contains("${applicationName}"), "\(file): \(phrase)")
                        #expect(!banned.contains { phrase.localizedCaseInsensitiveContains($0) }, "\(file): \(phrase)")
                    }
                }
            }
        }
    }

    /// What the system shows when it asks for the microphone, the
    /// calendar and the rest: said in Chinese too.
    @Test func permissionPromptsHaveTheirChinese() throws {
        for file in ["iOS/InfoPlist.xcstrings", "Watch/InfoPlist.xcstrings"] {
            for (key, entry) in try catalog(file) where entry["shouldTranslate"] as? Bool != false {
                #expect(!texts(entry, "zh-Hans").isEmpty, "\(file): no Chinese for \(key)")
            }
        }
    }
}
