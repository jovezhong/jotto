"""Check an unsigned Jotto Debug build and run its formatters on macOS."""
import json
import plistlib
import re
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent
build = Path(sys.argv[1]) / "Build"
# A build for a phone or for the simulator, whichever is there.
phone = next((app for kind in ("iphoneos", "iphonesimulator")
              if (app := build / f"Products/Debug-{kind}/Jotto.app").exists()), None)
assert phone, f"No Debug build of Jotto under {build}/Products."
watch = phone / "Watch/JottoWatch.app"


def strings(bundle, table, lang="zh-Hans"):
    return plistlib.loads((bundle / f"{lang}.lproj/{table}.strings").read_bytes())


def check_bundles():
    for bundle in (phone, watch, phone / "PlugIns/JottoLiveActivity.appex",
                   watch / "PlugIns/JottoWatchWidgets.appex"):
        assert strings(bundle, "Localizable")["recording.inProgress"] == "正在录音", bundle
        assert strings(bundle, "Localizable", "en")["recording.inProgress"] == "Recording", bundle

    for bundle in (phone, watch):
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
        usage = {k: v for k, v in info.items() if k.endswith("UsageDescription")}
        assert usage == strings(bundle, "InfoPlist", "en"), bundle
        translated = strings(bundle, "InfoPlist")
        assert translated.keys() == usage.keys() and "麦克风" in translated["NSMicrophoneUsageDescription"]
        phrases = strings(bundle, "AppShortcuts")
        assert phrases and phrases.keys() == strings(bundle, "AppShortcuts", "en").keys()
        assert all("${applicationName}" in phrase for phrase in phrases.values())


def placeholders(text):
    """The values a text takes, by place: a translation that moves one has
    to say which it means (%2$@), or a number is read where a word was sent."""
    by_place, following = {}, 1
    for number, kind in re.findall(r"%(?:([0-9]+)\$)?[-+0#]*[0-9]*(?:\.[0-9]+)?((?:ll|l|h)?[@dfsu])", text):
        place = int(number) if number else following
        if not number:
            following += 1
        by_place[place] = kind
    return [by_place[place] for place in sorted(by_place)] + sorted(re.findall(r"\$\{[^}]+\}", text))


def texts(localization):
    """One text, or one per plural form."""
    if "stringUnit" in localization:
        return [localization["stringUnit"]]
    return [form["stringUnit"] for form in localization["variations"]["plural"].values()]


def check_extraction():
    catalog = json.loads((root / "Apps/Localization/Localizable.xcstrings").read_text())["strings"]
    extracted = set()
    for path in (build / "Intermediates.noindex/Jotto.build").glob("Debug-*/*/Objects-normal/*/*.stringsdata"):
        rows = json.loads(path.read_text())["tables"].get("Localizable", [])
        extracted.update(row["key"] for row in rows)
    assert extracted, "No strings extracted. Build Jotto with SWIFT_EMIT_LOC_STRINGS enabled."
    missing = sorted(extracted - catalog.keys())
    assert not missing, f"{len(missing)} strings in the code are not in the catalog: {missing}"
    unused = sorted(catalog.keys() - extracted)
    assert not unused, f"{len(unused)} strings in the catalog are not in the code any more: {unused}"
    for key in sorted(extracted):
        entry = catalog[key]
        if entry.get("shouldTranslate", True):
            english = entry["localizations"].get("en")
            source = texts(english)[0]["value"] if english else key
            for unit in texts(entry["localizations"]["zh-Hans"]):
                assert unit["state"] == "translated" and unit["value"], key
                assert placeholders(source) == placeholders(unit["value"]), key


def check_formatting(contents):
    resources = contents / "Resources"
    resources.mkdir(parents=True)
    binary = contents / "MacOS/Probe"
    binary.parent.mkdir()
    (contents / "Info.plist").write_bytes(plistlib.dumps({
        "CFBundleIdentifier": "org.example.JottoLocalizationProbe",
        "CFBundleExecutable": binary.name, "CFBundleDevelopmentRegion": "en",
    }))
    for lang in ("en", "zh-Hans"):
        folder = f"{lang}.lproj"
        (resources / folder).symlink_to((phone / folder).resolve())
    source = contents / "main.swift"
    source.write_text('''
import Foundation
print(String(localized: "Today"))
print(Format.length(4320))
print(Format.plural(1, .recording))
print(Format.plural(2, .recording))
print(Format.plural(0, .match))
''')
    subprocess.run(["xcrun", "swiftc", root / "Apps/iOS/Format.swift", source, "-o", binary], check=True)
    english = ["Today", "1 h 12 min", "1 recording", "2 recordings", "0 matches"]
    chinese = ["今天", "1 小时 12 分钟", "1 条录音", "2 条录音", "0 个匹配项"]
    for lang, expected in (("en", english), ("zh-Hans", chinese), ("fr", english)):
        actual = subprocess.check_output([binary, "-AppleLanguages", f"({lang})"], text=True)
        assert actual.splitlines() == expected, (lang, actual)
        print(lang, *actual.splitlines(), sep=" | ")


check_bundles()
check_extraction()
with tempfile.TemporaryDirectory() as directory:
    check_formatting(Path(directory) / "Probe.app/Contents")
