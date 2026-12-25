#!/usr/bin/env python3
"""Rebuild DeepMine_PC_Mobile_Ore_Effects.rbxlx from src/*.lua.

The existing .rbxlx is used as the template: every Script/ModuleScript/LocalScript
with a matching Name gets its Source replaced, and all other objects stay as they are.
"""
import os
import re
import tempfile
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "src")
OUTPUT = os.path.join(ROOT, "DeepMine_PC_Mobile_Ore_Effects.rbxlx")

SCRIPTS = {
    "GameConfig": "ModuleScript",
    "DataService": "ModuleScript",
    "Main": "Script",
    "PickaxeClient": "LocalScript",
    "Client": "LocalScript",
}
REMOTES = [
    "MineRequest", "SellRequest", "UpgradeRequest", "BagUpgradeRequest", "ShopRequest",
    "DailyRequest", "StateUpdate", "Notify", "OreBroken", "MineResult", "StateRequest",
]


UTF8_BOM = b"\xef\xbb\xbf"


def read_text_utf8(path):
    """Read a source file as UTF-8. Reject ANSI/CP949 and already broken text."""
    with open(path, "rb") as f:
        data = f.read()
    if data.startswith(UTF8_BOM):
        data = data[len(UTF8_BOM):]
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError as e:
        raise SystemExit(
            "%s is not UTF-8 (%s). Save it as UTF-8, not ANSI, and build again." % (path, e)
        )
    if "\ufffd" in text:
        raise SystemExit(
            "%s has broken characters (U+FFFD). Fix the text and save it as UTF-8." % path
        )
    return text


def count_hangul(text):
    return len(re.findall(r"[\uac00-\ud7a3]", text))


def read_sources():
    sources = {}
    for name in SCRIPTS:
        sources[name] = read_text_utf8(os.path.join(SRC, name + ".lua"))
    return sources


def collect_scripts(root):
    """Return ({name: (class, source_text)}, {remote_name: count}) from a parsed place."""
    scripts = {}
    remotes = {}
    for item in root.iter("Item"):
        props = item.find("Properties")
        if props is None:
            continue
        name = props.findtext("string[@name='Name']")
        if item.get("class") == "RemoteEvent":
            remotes[name] = remotes.get(name, 0) + 1
        src = props.find("ProtectedString[@name='Source']")
        if name in SCRIPTS and src is not None:
            scripts[name] = (item.get("class"), src.text or "")
    return scripts, remotes


def main():
    sources = read_sources()
    original_text = read_text_utf8(OUTPUT)
    try:
        tree = ET.parse(OUTPUT)
    except ET.ParseError as e:
        raise SystemExit(
            "cannot read %s as XML (%s). Restore it from git; the place file must be UTF-8." % (OUTPUT, e)
        )
    root = tree.getroot()
    scripts, remotes = collect_scripts(root)
    source_hangul = sum(count_hangul(text) for text in sources.values())
    # The template holds other Korean text (for example the pickaxe ToolTip); keep it intact.
    old_script_hangul = sum(count_hangul(src) for _, src in scripts.values())
    expected_hangul = count_hangul(original_text) - old_script_hangul + source_hangul

    missing = [name for name in SCRIPTS if name not in scripts]
    if missing:
        raise SystemExit("missing scripts in template: %s" % ", ".join(missing))
    for name, expected_class in SCRIPTS.items():
        actual_class = scripts[name][0]
        if actual_class != expected_class:
            raise SystemExit("class mismatch for %s: %s (expected %s)" % (name, actual_class, expected_class))

    for name in REMOTES:
        count = remotes.get(name, 0)
        if count != 1:
            raise SystemExit("RemoteEvent %s must exist once (found %d)" % (name, count))
    unexpected = sorted(set(remotes) - set(REMOTES))
    if unexpected:
        raise SystemExit("unexpected RemoteEvent in template: %s" % ", ".join(unexpected))

    count = 0
    for item in root.iter("Item"):
        props = item.find("Properties")
        if props is None:
            continue
        name = props.findtext("string[@name='Name']")
        src = props.find("ProtectedString[@name='Source']")
        if name in SCRIPTS and src is not None:
            src.text = sources[name]
            count += 1
    if count != len(SCRIPTS):
        raise SystemExit("expected to replace %d scripts, replaced %d" % (len(SCRIPTS), count))

    ET.indent(tree, space="  ")
    fd, tmp_path = tempfile.mkstemp(prefix=".build-", suffix=".rbxlx", dir=ROOT)
    os.close(fd)
    try:
        tree.write(tmp_path, encoding="utf-8", xml_declaration=True)
        with open(tmp_path, "rb") as f:
            written_bytes = f.read()
        if written_bytes.startswith(UTF8_BOM):
            raise SystemExit("written place has a UTF-8 BOM; expected plain UTF-8")
        try:
            written_text = written_bytes.decode("utf-8")
        except UnicodeDecodeError as e:
            raise SystemExit("written place is not valid UTF-8: %s" % e)
        head = written_text.split("\n", 1)[0]
        if "encoding='utf-8'" not in head and 'encoding="utf-8"' not in head:
            raise SystemExit("written place does not declare UTF-8: %s" % head)
        if "\ufffd" in written_text:
            raise SystemExit("written place contains broken characters (U+FFFD)")
        written_hangul = count_hangul(written_text)
        if written_hangul != expected_hangul:
            raise SystemExit(
                "Hangul count mismatch: expected %d, place has %d" % (expected_hangul, written_hangul)
            )
        # Read the written file back and verify scripts, sources and remotes.
        written_scripts, written_remotes = collect_scripts(ET.parse(tmp_path).getroot())
        for name, expected_class in SCRIPTS.items():
            if written_scripts.get(name) != (expected_class, sources[name]):
                raise SystemExit("verification failed for script %s" % name)
        if written_remotes != remotes:
            raise SystemExit("RemoteEvent set changed while writing")
        os.replace(tmp_path, OUTPUT)
    finally:
        if os.path.exists(tmp_path):
            os.remove(tmp_path)

    print("wrote %s (%d bytes)" % (OUTPUT, os.path.getsize(OUTPUT)))
    print("encoding: UTF-8 without BOM, Hangul characters: %d" % written_hangul)
    print("scripts:", ", ".join("%s=%s" % (k, v) for k, v in SCRIPTS.items()))
    print("remotes (%d): %s" % (len(written_remotes), ", ".join(REMOTES)))


if __name__ == "__main__":
    main()
