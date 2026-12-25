#!/usr/bin/env python3
"""Help parse the allowlists in tests/mocks.lua and compare them with a
snapshot of the real Roblox API dump (tests/roblox_api_snapshot.json).

Run tests/update_api_snapshot.py after adding new Roblox names to the mocks.
"""
import json
import os
import re

BASE = os.path.dirname(os.path.abspath(__file__))
MOCKS = os.path.join(BASE, "mocks.lua")
SNAPSHOT = os.path.join(BASE, "roblox_api_snapshot.json")
DUMP_URL = "https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/roblox/API-Dump.json"
# The mock names a few Roblox classes differently from the API dump.
CLASS_ALIASES = {"Game": "DataModel"}
# Reflection-only properties that exist on every Roblox Instance but are not
# listed as members in the API dump.
BUILTIN_PROPS = {"ClassName"}
# Class names used by the mock's own helpers (not in the public allowlists).
EXTRA_CLASSES = ["Instance"]


def _block(text, name):
    m = re.search(r"local\s+" + name + r"\s*=\s*(?:[A-Za-z]+\(\s*)?\{", text)
    if not m:
        raise ValueError("table %s not found in mocks.lua" % name)
    start = m.end()
    depth = 1
    i = start
    quoted = False
    while i < len(text):
        ch = text[i]
        if ch == '"':
            quoted = not quoted
        elif not quoted and ch == "{":
            depth += 1
        elif not quoted and ch == "}":
            depth -= 1
            if depth == 0:
                return text[start:i]
        i += 1
    raise ValueError("table %s is not closed" % name)


def _names_in_list(body):
    return re.findall(r'"([A-Za-z0-9_]+)"', body)


def _entries(body):
    """Return {Name: [item, ...]} for one-line `Name = {...}` entries."""
    out = {}
    for line in body.splitlines():
        line = line.strip()
        m = re.match(r"([A-Za-z0-9_]+)\s*=\s*\{([^}]*)\}", line)
        if m:
            items = re.findall(r"([A-Za-z0-9_]+)\s*=\s*true", m.group(2))
            if not items:
                items = _names_in_list(m.group(2))
            out[m.group(1)] = items
    return out


def parse_mocks(path=MOCKS):
    text = open(path, encoding="utf-8").read()
    classes = sorted(set(re.findall(r"([A-Za-z0-9_]+)\s*=\s*true", _block(text, "VALID_CLASSES"))))
    services = sorted(set(re.findall(r"([A-Za-z0-9_]+)\s*=\s*true", _block(text, "VALID_SERVICES"))))

    enums = {}
    for name, body in _entries(_block(text, "VALID_ENUMS")).items():
        enums[name] = sorted(set(body))

    instance_signals = sorted(set(re.findall(r"([A-Za-z0-9_]+)\s*=\s*true", _block(text, "INSTANCE_SIGNALS"))))
    signals = {}
    for name, items in _entries(_block(text, "CLASS_SIGNALS")).items():
        signals[name] = sorted(set(items))

    methods = {}
    for name, items in _entries(_block(text, "CLASS_METHODS")).items():
        methods[name] = sorted(set(items))

    # Property tables: lists, aliases, propList({...}) and extendProps(BASE, {...})
    groups = {
        "BASE_PROPS": sorted(set(re.findall(r"([A-Za-z0-9_]+)\s*=\s*true", _block(text, "BASE_PROPS")))),
        "BASEPART_PROPS": sorted(set(_names_in_list(_block(text, "BASEPART_PROPS")))),
        "GUI_PROPS": sorted(set(_names_in_list(_block(text, "GUI_PROPS")))),
    }
    # TEXT_PROPS = extendProps(GUI_PROPS, {"Text", ...})
    m = re.search(r"local\s+TEXT_PROPS\s*=\s*extendProps\(GUI_PROPS,\s*\{(.*?)\}\)", text, re.S)
    if not m:
        raise ValueError("TEXT_PROPS not found")
    groups["TEXT_PROPS"] = sorted(set(groups["GUI_PROPS"]) | set(_names_in_list(m.group(1))))

    props = {}
    for line in _block(text, "CLASS_PROPS").splitlines():
        line = line.strip()
        m = re.match(r"([A-Za-z0-9_]+)\s*=\s*propList\(\{([^}]*)\}\)", line)
        if m:
            props[m.group(1)] = sorted(set(_names_in_list(m.group(2))))
            continue
        m = re.match(r"([A-Za-z0-9_]+)\s*=\s*extendProps\(([A-Za-z0-9_]+)(?:,\s*\{([^}]*)\})?\)", line)
        if m:
            base = groups.get(m.group(2))
            if base is None:
                raise ValueError("unknown property group " + m.group(2))
            extra = _names_in_list(m.group(3) or "")
            props[m.group(1)] = sorted(set(base) | set(extra))
            continue
        m = re.match(r"([A-Za-z0-9_]+)\s*=\s*([A-Za-z0-9_]+),?$", line)
        if m and m.group(2) in groups:
            props[m.group(1)] = sorted(set(groups[m.group(2)]))
    # multi-line propList entries (ParticleEmitter, ProximityPrompt, SpawnLocation)
    for m in re.finditer(r"([A-Za-z0-9_]+)\s*=\s*propList\(\{(.*?)\}\)", _block(text, "CLASS_PROPS"), re.S):
        props[m.group(1)] = sorted(set(_names_in_list(m.group(2))))

    generic_methods = sorted(set(re.findall(r"function\s+InstanceMethods:([A-Za-z0-9_]+)", text)))
        
    return {
        "base_props": groups["BASE_PROPS"],
        "classes": classes,
        "services": services,
        "enums": enums,
        "instance_signals": instance_signals,
        "signals": signals,
        "props": props,
        "base_props": groups["BASE_PROPS"],
        "methods": methods,
        "generic_methods": generic_methods,
    }


def _dump_class_name(name):
    return CLASS_ALIASES.get(name, name)


def build_snapshot(dump, mocks):
    raw_classes = {c["Name"]: c for c in dump["Classes"]}
    all_classes = sorted(raw_classes)
    services = sorted(c["Name"] for c in dump["Classes"] if "Service" in c.get("Tags", []))
    not_creatable = sorted(c["Name"] for c in dump["Classes"] if "NotCreatable" in c.get("Tags", []))
    enums = {e["Name"]: sorted(i["Name"] for i in e["Items"]) for e in dump["Enums"]}

    # Classes whose members the mock allowlists depend on, plus all ancestors.
    needed = set(_dump_class_name(n) for n in mocks["classes"] + mocks["services"] + EXTRA_CLASSES)
    needed.update(_dump_class_name(n) for n in mocks["props"])
    needed.update(_dump_class_name(n) for n in mocks["signals"])
    needed.update(_dump_class_name(n) for n in mocks["methods"])
    for n in list(needed):
        cur = raw_classes.get(n)
        while cur:
            needed.add(cur["Name"])
            cur = raw_classes.get(cur.get("Superclass"))

    details = {}
    for name in sorted(needed):
        c = raw_classes.get(name)
        if not c:
            continue
        members = {"props": [], "signals": [], "methods": []}
        cur = c
        while cur:
            for member in cur.get("Members", []):
                mt = member.get("MemberType")
                if mt == "Property":
                    members["props"].append(member["Name"])
                elif mt == "Event":
                    members["signals"].append(member["Name"])
                elif mt in ("Function", "Callback"):
                    members["methods"].append(member["Name"])
            cur = raw_classes.get(cur.get("Superclass"))
        details[name] = {
            "super": c.get("Superclass"),
            "tags": sorted(c.get("Tags", [])),
            "props": sorted(set(members["props"])),
            "signals": sorted(set(members["signals"])),
            "methods": sorted(set(members["methods"])),
        }

    return {
        "source": DUMP_URL,
        "dumpVersion": dump.get("Version"),
        "allClasses": all_classes,
        "services": services,
        "notCreatable": not_creatable,
        "enums": enums,
        "details": details,
    }


def check(mocks, snapshot):
    errors = []
    all_classes = set(snapshot["allClasses"])
    services = set(snapshot["services"])
    not_creatable = set(snapshot["notCreatable"])
    details = snapshot["details"]
    enums = snapshot["enums"]

    for name in mocks["classes"]:
        api = _dump_class_name(name)
        if api not in all_classes:
            errors.append("Instance.new class %s is not in the Roblox API dump (update the snapshot?)" % name)
        elif api in not_creatable:
            errors.append("Instance.new class %s is NotCreatable in the Roblox API dump" % name)
        elif api not in details:
            errors.append("class %s is not covered by the snapshot (run tests/update_api_snapshot.py)" % name)

    for name in mocks["services"]:
        if name not in services:
            errors.append("GetService name %s is not a Service class in the Roblox API dump" % name)

    for enum_name, items in mocks["enums"].items():
        real_items = enums.get(enum_name)
        if real_items is None:
            errors.append("Enum.%s is not in the Roblox API dump" % enum_name)
            continue
        for item in items:
            if item not in real_items:
                errors.append("Enum.%s.%s is not in the Roblox API dump" % (enum_name, item))

    def member_set(class_name, kind):
        api = _dump_class_name(class_name)
        info = details.get(api)
        if info is None:
            errors.append("class %s is not covered by the snapshot (run tests/update_api_snapshot.py)" % class_name)
            return None
        return set(info[kind])

    for kind, table_name, field in (("props", "props", "props"), ("signals", "signals", "signals"), ("methods", "methods", "methods")):
        for class_name, names in mocks[table_name].items():
            allowed = member_set(class_name, field)
            if allowed is None:
                continue
            for name in names:
                if name not in allowed:
                    errors.append("%s %s.%s is not in the Roblox API dump" % (kind[:-1], class_name, name))

    for prop in mocks["base_props"]:
        if prop in BUILTIN_PROPS:
            continue
        instance_props = details.get("Instance", {}).get("props", [])
        if prop not in instance_props:
            errors.append("base property %s is not on Instance in the Roblox API dump" % prop)

    instance_signals = set(details.get("Instance", {}).get("signals", []))
    for name in mocks["instance_signals"]:
        if name not in instance_signals:
            errors.append("instance signal %s is not on Instance in the Roblox API dump" % name)

    instance_methods = set(details.get("Instance", {}).get("methods", []))
    owned = set()
    for class_name, names in mocks["methods"].items():
        owned.update(names)
        allowed = member_set(class_name, "methods")
        if allowed is None:
            continue
        for name in names:
            if name not in allowed:
                errors.append("method %s.%s is not in the Roblox API dump" % (class_name, name))
    for name in mocks["generic_methods"]:
        if name in owned:
            continue
        if name not in instance_methods:
            errors.append("generic mock method %s is not on Instance in the Roblox API dump" % name)

    return errors
