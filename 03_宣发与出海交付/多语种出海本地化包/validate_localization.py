#!/usr/bin/env python3
"""Read-only audit of the eight-language release assets (Python 3.9+)."""
import argparse
from collections import Counter
from contextlib import redirect_stdout
import csv
import io
import json
import math
from pathlib import Path
import re
import sys
import unicodedata

PACK = Path(__file__).resolve().parent
SOURCE = "03_海外提交英文与中英双语UI文案包.json"
LOCALES = "en zh_CN ja ko es fr de pt_BR".split()
MENU = dict(zip(LOCALES, ("ui.english", "ui.chinese", "ui.japanese", "ui.korean",
                          "ui.spanish", "ui.french", "ui.german", "ui.portuguese_brazil")))
ENDONYMS = dict(zip(LOCALES, ("English", "简体中文", "日本語", "한국어", "Español",
                              "Français", "Deutsch", "Português (Brasil)")))
INLINE = """
web.ui.start web.sound web.art web.boxes web.atlas.shortcut web.ending.act_times
web.ending.relic_time web.atlas.paths web.atlas.uncharted web.atlas.restored
web.atlas.unrestored web.atlas.traits web.room.preview web.hud.hit web.relic.open
web.hud.no_abilities web.hud.orange_count web.relic.restore web.relic.cell
web.relic.flow web.relic.docked web.controls.notes
""".split()
# Only these source strings are intentionally identical to English in these locales.
COGNATES = {
    "altar.name": ("Altar", {"es", "de", "pt_BR"}),
    "web.room.systole.name": ("Systole", {"fr", "de"}),
    "web.phrase.atlas_m": ("Atlas M", {"es", "fr", "de", "pt_BR"}),
    "web.atlas.shortcut": ("Atlas M", {"es", "fr", "de", "pt_BR"}),
    "web.phrase.rectangle": ("Rectangle", {"fr"}),
    "web.phrase.terrain": ("Terrain", {"fr"}),
    "web.phrase.orange": ("Orange", {"fr", "de"}),
    "slice.lang": ("EN / 中文", {"zh_CN"}),
    "slice.language_hud": ("EN/ZH", {"zh_CN"}),
    **{MENU[code]: (name, set(LOCALES)) for code, name in ENDONYMS.items()},
}
# Tokens retain multiplicity. Anonymous printf arguments also retain their order.
FORMAT = re.compile(r"\{[A-Za-z_]\w*(?::[^{}]+)?\}|%%|%(?:\d+\$)?[-+#0 ]*\d*(?:\.\d+)?[sdifuxXocgeEG]")
MARKER = re.compile(r"\b(?:TODO|TBD|FIXME|(?i:PLACEHOLDER|UNTRANSLATED|TRANSLATE_ME))\b|待翻[译譯]|未翻[译譯]|要翻訳|번역 필요|�|^\s*[-?…]+\s*$")
SHARED_KANJI = {
    **{f"slice.act{i}": f"第{n}幕" for i, n in enumerate("一二三四五六", 1)},
    "web.phrase.terrain": "地形", "web.phrase.exit": "出口",
}
LATIN = {"en", "es", "fr", "de", "pt_BR"}
CJK = re.compile(r"[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]")
FIELDS = {"title", "short_description", "about_this_game", "key_features", "trailer_hooks", "itch_tagline"}


def require(condition, detail):
    if not condition:
        raise ValueError(detail)


def unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate JSON key {key}")
        result[key] = value
    return result


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_pairs)


def same_keys(actual, expected, where):
    a, b = set(actual), set(expected)
    require(a == b, f"{where}: missing {sorted(b-a)}, unexpected {sorted(a-b)}")


def check_text(value, where):
    require(isinstance(value, str) and value.strip(), f"{where}: empty/non-text")
    require(not MARKER.search(value), f"{where}: untranslated marker")
    require(not any(ord(c) < 32 and c != "\n" for c in value), f"{where}: control character")


def signature(value):
    tokens = FORMAT.findall(value)
    remainder = FORMAT.sub("", value)
    require(not re.search(r"[{}]|%(?:\d+\$)?[a-zA-Z]", remainder), f"invalid format: {value}")
    sequential = [t for t in tokens if t.startswith("%") and t != "%%" and "$" not in t]
    return Counter(tokens), sequential


def check_row(key, row):
    same_keys(row, LOCALES, key)
    for locale, value in row.items():
        where = f"{key}/{locale}"
        check_text(value, where)
        require(value != key, f"{where}: key used as translation")
        require(signature(value) == signature(row["en"]), f"{where}: placeholder mismatch")
        allowed, languages = COGNATES.get(key, (None, set()))
        intentional = value == allowed and locale in languages
        if locale != "en":
            require(value != row["en"] or intentional, f"{where}: English copy")
        if locale not in {"en", "zh_CN"}:
            shared_kanji = locale == "ja" and value == SHARED_KANJI.get(key)
            require(value != row["zh_CN"] or intentional or shared_kanji, f"{where}: Chinese copy")
        if locale in LATIN and key not in MENU.values() and (key, value) != ("slice.lang", "EN / 中文"):
            require(not CJK.search(value), f"{where}: unexpected CJK text")


def read_csv(path):
    raw = path.read_bytes()
    require(not raw.startswith(b"\xef\xbb\xbf"), "CSV starts with BOM")
    require(not re.search(rb"(?<!\r)\n|\r(?!\n)", raw), "CSV requires CRLF")
    # Python's strict CSV reader accepts a stray quote inside an unquoted field.
    field = rb'(?:"(?:[^"]|"")*"|[^",\r\n]*)'
    record = re.compile(field + rb'(?:,' + field + rb')*(?:\r\n|\Z)')
    pos = 0
    while pos < len(raw):
        match = record.match(raw, pos)
        require(match and match.end() > pos, f"invalid CSV quoting at byte {pos}")
        pos = match.end()
    reader = csv.reader(io.StringIO(raw.decode("utf-8"), newline=""), strict=True)
    require(next(reader, []) == ["keys", *LOCALES], "incorrect CSV header")
    result = {}
    for record in reader:
        require(len(record) == 9, f"CSV record at line {reader.line_num}: expected 9 fields")
        key = record[0]
        require(key and key not in result, f"blank or duplicate CSV key {key}")
        result[key] = dict(zip(LOCALES, record[1:]))
    return result


def compare_source(key, row, source):
    for locale in ("en", "zh_CN"):
        expected = source[locale]
        if key == "slice.stats":
            expected = expected.replace("   ·   ", " · ")
        require(row[locale] == expected, f"{key}/{locale}: differs from source")


def audit_catalog(repo):
    godot = read_json(repo / "Godot4_鲸魂曲原型工程/assets/data" / SOURCE)
    source = godot["strings"]
    base = read_json(repo / "技术验证_Godot与数值标定" / SOURCE)["strings"]
    original = read_json(repo / "鲸体关卡工坊/js/requiem-copy.json")
    campaign = read_json(repo / "鲸体关卡工坊/samples/whale-requiem-full.whaleforge.json")
    native = read_csv(PACK / "godot/whale_requiem_translations.csv")
    web = read_json(PACK / "web/i18n_8lang.json")
    strings, index = web["strings"], web["phrase_keys"]
    require(web["locales"] == LOCALES and web["default_locale"] == "en", "web locale metadata")
    require(web["language_names"] == ENDONYMS, "language menu endonyms")
    for locale, name in web["language_names"].items():
        require(native[MENU[locale]] == dict.fromkeys(LOCALES, name), f"language menu: {locale}")
    compare_source("input.fire", native["input.fire"], godot["integration"]["bindings"]["fire"])
    same_keys(native, set(source) | set(MENU.values()) | {"input.fire"}, "Godot source vs CSV")
    same_keys(index, original["phrases"], "web source vs phrase index")
    require(len(set(index.values())) == len(index), "multiple phrases refer to one key")
    same_keys(strings, set(native) | set(INLINE) | set(index.values()), "web catalog")
    for key, row in strings.items():
        check_row(key, row)
    for key, row in native.items():
        if key in source:
            compare_source(key, row, source[key])
        require(row == strings[key], f"{key}: CSV/Web mismatch")
    for baseline in (base, original["strings"]):
        for key, row in baseline.items():
            target = "web.ui.start" if key == "ui.start" else key
            compare_source(target, strings[target], row)
    for phrase, key in index.items():
        compare_source(key, strings[key], {"en": original["phrases"][phrase], "zh_CN": phrase})
    for room in campaign["rooms"]:
        for field in ("name", "hint"):
            if room[field]:
                key = f"web.room.{room['id']}.{field}"
                require(index.get(room[field]) == key, f"room lookup: {key}")
    print(f"Godot {len(native)} keys ({len(source)} source, {sum(k.startswith('slice.') for k in native)} slice); "
          f"Web {len(strings)} keys ({len(index)} source phrases, {len(INLINE)} additional keys); "
          f"{len(campaign['rooms'])} room titles. All {len(LOCALES)} locales agree with source coverage.")
    return native


def check_bbcode(value, where):
    stack = []
    tags = re.findall(r"\[([^\[\]]+)\]", value)
    require(not re.search(r"[\[\]]", re.sub(r"\[[^\[\]]+\]", "", value)), f"{where}: malformed brackets")
    for tag in tags:
        if tag == "*":
            require(stack == ["list"], f"{where}: item outside list")
        elif tag.startswith("/"):
            require(stack and stack.pop() == tag[1:], f"{where}: unmatched [/{tag[1:]}]")
        else:
            require(tag in {"h2", "list"} and not stack, f"{where}: unexpected [{tag}]")
            stack.append(tag)
    require(not stack and {"h2", "list", "*"} <= set(tags), f"{where}: missing or unclosed BBCode")


def audit_store():
    store = read_json(PACK / "steam_store/steam_store_8lang.json")
    markdown = (PACK / "steam_store/Steam_Store_Copy_8_Languages.md").read_text(encoding="utf-8")
    same_keys(store, LOCALES, "Steam locales")
    sections = re.split(r"^## [^\n]+ · (\w+)\n", markdown, flags=re.M)
    same_keys(sections[1::2], LOCALES, "Steam Markdown locales")
    localized_md = dict(zip(sections[1::2], sections[2::2]))
    for locale, entry in store.items():
        same_keys(entry, FIELDS, f"Steam/{locale}")
        for field, value in entry.items():
            count = {"trailer_hooks": 3, "key_features": 5}.get(field)
            if count:
                require(isinstance(value, list) and len(value) == count and len(set(value)) == count,
                        f"{locale}/{field}: expected {count} distinct strings")
            for line in value if count else [value]:
                where = f"Steam/{locale}/{field}"
                check_text(line, where)
                require(line in localized_md[locale], f"{where}: Markdown/JSON mismatch")
                require("{" not in line and "}" not in line, f"{where}: unresolved template")
                if locale != "en":
                    originals = store["en"][field]
                    require(line not in (originals if count else [originals]), f"{where}: English copy")
        require(entry["title"].startswith("Whale Requiem") and entry["title"] != "Whale Requiem",
                f"{locale}: brand/subtitle")
        for field, limit in (("short_description", 300), ("itch_tagline", 120)):
            value = entry[field]
            require(len(value) <= limit and not re.search(r"[\n\[\]<>]", value), f"{locale}/{field}: length or markup")
        detail = entry["about_this_game"]
        check_bbcode(detail, locale)
        require(re.findall(r"^\[\*\](.+)$", detail, re.M) == entry["key_features"], f"{locale}: feature list mismatch")
        print(f"{locale:5} Steam {len(entry['short_description']):3}/300   itch {len(entry['itch_tagline']):3}/120")
    require("Cute hippo. Haunted whale. No words." in store["en"]["trailer_hooks"], "missing English trailer hook")


# (available content pixels, font pixels). Button budgets exclude 3 px at each edge.
def width_cases(rows):
    cases = {}
    for key in rows:
        if key.startswith("ui.") and key not in {"ui.since_altar", "ui.save_failed", "ui.load_failed"}:
            cases[key] = (112, 10)
        if key.startswith("ability.") or key.startswith("hud."):
            cases[key] = (110, 10)
        if key.startswith("controls."):
            cases[key] = (125, 10)
        if re.fullmatch(r"slice\.act[1-6]", key):
            cases[key] = (38, 10)
        if re.fullmatch(r"slice\.room[1-6]", key):
            cases[key] = (133, 10)
    cases.update({
        "ui.title": (306, 10), "ui.return_title": (220, 10),
        "ui.start": (88, 10), "ui.continue": (88, 10),
        "slice.lang": (74, 10), "slice.language_hud": (40, 10), "slice.hints": (34, 10),
        "slice.title_back": (62, 10), "slice.replay": (92, 10), "slice.rooms": (276, 10),
        "slice.complete": (178, 13), "slice.stats": (278, 10), "slice.count": (170, 10),
        "altar.rest": (112, 10), "altar.spirit": (112, 10),
    })
    # interface.gd shrinks the single-line hint strip to 7 px when needed.
    hints = """slice.shrine stomach.aim mouth.bone stomach.candle lung.water stomach.brittle
               stomach.soft slice.stones slice.plate lung.deep slice.vane lung.land heart.ceiling
               slice.anchor brain.bridge return.head return.exit slice.controls slice.spirit
               slice.clear slice.crack slice.unlock"""
    cases.update(dict.fromkeys(hints.split(), (271, 7)))
    return cases


def text_width(value, size):
    units = sum(2 if unicodedata.east_asian_width(c) in {"F", "W"} else 1
                for c in value if not unicodedata.combining(c))
    return math.ceil(units * size / 2)


def audit_width(rows, detailed, report):
    samples = {"current": "2.5", "max": "3", "count": "999", "time": "999:59", "acts": "6", "holds": "3"}
    cases = width_cases(rows)
    failures = []
    if detailed:
        print("locale\tkey\twidth_px\tbudget_px\tfont_px\tlongest_run_px\tresult\ttext", file=report)
    for locale in LOCALES:
        samples.update(fire=rows["input.fire"][locale], cling="Shift")
        measurements = []
        for key, (budget, size) in cases.items():
            value = rows[key][locale].format_map(samples)
            width = text_width(value, size)
            run = max(text_width(word, size) for word in value.split())
            result = "OK" if width <= budget and "\n" not in value else "OVER"
            if result == "OVER":
                failures.append(f"{locale}/{key}: {width}/{budget}px ({value})")
            if detailed:
                print(f"{locale}\t{key}\t{width}\t{budget}\t{size}\t{run}\t{result}\t{value}", file=report)
            measurements.append((budget-width, key, width, budget))
        slack, key, used, budget = min(measurements)
        print(f"{locale:5} smallest margin {slack:3}px   {key} {used}/{budget}px")
    require(not failures, "width risk:\n" + "\n".join(failures))
    print(f"320×180: {len(cases)} labels × {len(LOCALES)} locales; 0 estimated overflows.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, default=PACK.parents[1] / "99_历史归档与废弃原型",
                        help="directory containing the original Godot, calibration and forge sources")
    parser.add_argument("--width-report", action="store_true", help="print every width measurement")
    args = parser.parse_args()
    report = sys.stdout
    with redirect_stdout(sys.stderr if args.width_report else sys.stdout):
        rows = audit_catalog(args.source_root)
        audit_store()
        audit_width(rows, args.width_report, report)
        print("PASS")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, csv.Error) as error:
        sys.exit(f"FAIL: {error}")
