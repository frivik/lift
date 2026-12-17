#!/usr/bin/env python3
"""Builds Frivik Lift's String Catalogs (.xcstrings) from the translation tables.

Usage (from the project root, after a build so the extracted strings exist):
    python3 Project/Localization/make_catalogs.py build/DerivedData

It reads the strings the Swift compiler extracted (*.stringsdata, needs
SWIFT_EMIT_LOC_STRINGS = YES), checks that every one has a translation and that
each translation uses the same placeholders, then writes:
    FrivikLift/Localizable.xcstrings         app UI
    FrivikLift/Exercises.xcstrings           built-in exercise names
    FrivikLift/InfoPlist.xcstrings           permission texts
    FrivikLiftWidgets/Localizable.xcstrings  Lock Screen / Dynamic Island
    FrivikLiftWatch/Localizable.xcstrings    Apple Watch app
    FrivikLiftWatch/InfoPlist.xcstrings      Apple Watch permission texts
"""
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
from ui_strings import T, P, WIDGET, INFOPLIST, WATCH, WATCH_INFOPLIST  # noqa: E402
from exercise_names import N  # noqa: E402

LANGS = ["de", "fr", "es"]
SPEC = re.compile(r"%(?:(\d+)\$)?(lld|ld|d|@|lf|f|%)")


def specs(text):
    """Placeholder types in argument order (positional ones resolved)."""
    found, plain = {}, 0
    for match in SPEC.finditer(text):
        position, kind = match.groups()
        if kind == "%":
            continue
        if position:
            found[int(position)] = kind
        else:
            plain += 1
            found[plain] = kind
    return [found[i] for i in sorted(found)]


def percent_signs(text):
    return text.count("%%")


def typography(lang, text):
    # Non-breaking space between a number and "%".
    text = re.sub(r"(\d|%lld|\$lld) %", lambda m: m.group(1) + " %", text)
    if lang == "fr":
        # French: thin no-break space before ; ? ! and no-break space before : and inside « ».
        text = re.sub(r" ([;?!])", " \\1", text)
        text = re.sub(r" :", " :", text)
        text = text.replace("« ", "« ").replace(" »", " »")
    return text


def extracted_keys(derived):
    pattern = os.path.join(derived, "Build/Intermediates.noindex/*.build/*/*.build/Objects-normal/*/*.stringsdata")
    result = {"FrivikLift": {}, "FrivikLiftWidgets": {}, "FrivikLiftWatch": {}}
    for path in glob.glob(pattern):
        target = path.split(os.sep)[-4].replace(".build", "")
        if target not in result:
            continue
        data = json.load(open(path))
        for table, items in data.get("tables", {}).items():
            if table != "Localizable":
                raise SystemExit(f"Unexpected table {table} in {path}")
            for item in items:
                comments = result[target].setdefault(item["key"], set())
                if item.get("comment"):
                    comments.add(item["comment"])
    return result


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def check(key, value, problems, where):
    if specs(key) != specs(value):
        problems.append(f"{where}: placeholders differ\n  key:   {key}\n  value: {value}")
    if percent_signs(key) != percent_signs(value):
        problems.append(f"{where}: %% count differs\n  key:   {key}\n  value: {value}")


def catalog(keys, comments, problems, table_name, extra=None):
    table = {**T, **(extra or {})}
    strings = {}
    for key in sorted(keys, key=str.lower):
        entry = {}
        comment = " ".join(sorted(comments.get(key, [])))
        if comment:
            entry["comment"] = comment
        if key in P:
            plural = P[key]
            entry["localizations"] = {}
            for lang in ["en"] + LANGS:
                one, other = plural[lang]
                check(key, one, problems, f"{table_name}[{lang} one]")
                check(key, other, problems, f"{table_name}[{lang} other]")
                entry["localizations"][lang] = {"variations": {"plural": {
                    "one": unit(typography(lang, one)),
                    "other": unit(typography(lang, other)),
                }}}
        elif key in table:
            values = table[key]
            if values is None:
                entry["shouldTranslate"] = False
            else:
                entry["localizations"] = {}
                for lang, value in zip(LANGS, values):
                    check(key, value, problems, f"{table_name}[{lang}]")
                    entry["localizations"][lang] = unit(typography(lang, value))
        else:
            problems.append(f"{table_name}: no translation for {key!r}")
        strings[key] = entry
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}


def simple_catalog(table, comment, problems, name, with_source=False):
    strings = {}
    for key in sorted(table, key=str.lower):
        values = table[key]
        entry = {"comment": comment, "localizations": {}}
        if with_source:
            source, values = values[0], values[1:]
            entry["localizations"]["en"] = unit(source)
        for lang, value in zip(LANGS, values):
            if not with_source:
                check(key, value, problems, f"{name}[{lang}]")
            entry["localizations"][lang] = unit(typography(lang, value))
        strings[key] = entry
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}


def write(path, data):
    with open(os.path.join(ROOT, path), "w", encoding="utf-8") as handle:
        json.dump(data, handle, ensure_ascii=False, indent=2, sort_keys=True)
        handle.write("\n")


def main():
    derived = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build/DerivedData")
    extracted = extracted_keys(derived)
    if not extracted["FrivikLift"]:
        raise SystemExit("No extracted strings found. Build the app first.")
    problems = []

    app_keys = set(extracted["FrivikLift"])
    unused = sorted((set(T) | set(P)) - app_keys)
    app = catalog(app_keys, extracted["FrivikLift"], problems, "Localizable")

    widget_keys = set(extracted["FrivikLiftWidgets"])
    missing_widget = widget_keys - set(WIDGET)
    problems += [f"Widget: no translation for {key!r}" for key in sorted(missing_widget)]
    widget = simple_catalog({k: v for k, v in WIDGET.items() if k in widget_keys}, "Rest timer on the Lock Screen and in the Dynamic Island", problems, "Widget")

    catalog_names = set()
    swift = open(os.path.join(ROOT, "FrivikLift/Data/ExerciseCatalog.swift"), encoding="utf-8").read()
    catalog_names = set(re.findall(r'\be\("([^"]+)"', swift))
    problems += [f"Exercises: no translation for {name!r}" for name in sorted(catalog_names - set(N))]
    problems += [f"Exercises: {name!r} is not in the catalog" for name in sorted(set(N) - catalog_names)]
    exercises = simple_catalog(N, "Name of a built-in exercise", problems, "Exercises")

    info = simple_catalog(INFOPLIST, "Permission text shown by iOS", problems, "InfoPlist", with_source=True)

    watch_keys = set(extracted["FrivikLiftWatch"])
    watch = catalog(watch_keys, extracted["FrivikLiftWatch"], problems, "Watch", extra=WATCH)
    watch_info = simple_catalog(WATCH_INFOPLIST, "Permission text shown by watchOS", problems, "WatchInfoPlist", with_source=True)

    if problems:
        print("\n".join(problems))
        raise SystemExit(f"{len(problems)} problem(s); nothing written.")

    write("FrivikLift/Localizable.xcstrings", app)
    write("FrivikLift/Exercises.xcstrings", exercises)
    write("FrivikLift/InfoPlist.xcstrings", info)
    write("FrivikLiftWidgets/Localizable.xcstrings", widget)
    if watch_keys:
        write("FrivikLiftWatch/Localizable.xcstrings", watch)
        write("FrivikLiftWatch/InfoPlist.xcstrings", watch_info)
    print(f"App: {len(app_keys)} strings, widget: {len(widget_keys)}, watch: {len(watch_keys)}, exercises: {len(N)}, Info.plist: {len(INFOPLIST)}.")
    if unused:
        print("Translated but no longer in the code (safe to delete from ui_strings.py):")
        for key in unused:
            print("  " + key)


if __name__ == "__main__":
    main()
