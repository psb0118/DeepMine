#!/usr/bin/env python3
"""Check that every Roblox API name allowed by tests/mocks.lua exists in the
real Roblox API dump snapshot. Fails when a wrong or misspelled name is added
to the mock allowlists. Run tests/update_api_snapshot.py to refresh the snapshot.
"""
import copy
import json
import sys

import mock_api_lib as lib


def self_check(snapshot):
    """Make sure a wrong name in each allowlist is actually reported."""
    bad = copy.deepcopy(lib.parse_mocks())
    bad["classes"].append("NotAClass")
    bad["services"].append("NotAService")
    bad["enums"]["NotAnEnum"] = ["Value"]
    bad["enums"]["Material"].append("NotAMaterial")
    bad["props"].setdefault("Part", []).append("NotAProp")
    bad["signals"].setdefault("Part", []).append("NotASignal")
    bad["methods"].setdefault("Part", []).append("NotAMethod")
    bad["instance_signals"].append("NotAnInstanceSignal")
    bad["generic_methods"].append("NotAGenericMethod")
    bad["base_props"].append("NotABaseProp")
    errors = lib.check(bad, snapshot)
    joined = "\n".join(errors)
    expected = [
        "Instance.new class NotAClass",
        "GetService name NotAService",
        "Enum.NotAnEnum",
        "Enum.Material.NotAMaterial",
        "prop Part.NotAProp",
        "signal Part.NotASignal",
        "method Part.NotAMethod",
        "instance signal NotAnInstanceSignal",
        "generic mock method NotAGenericMethod",
        "base property NotABaseProp",
    ]
    missing = [part for part in expected if part not in joined]
    if missing:
        for part in missing:
            print("SELF-CHECK FAIL: checker did not reject " + part)
        return 1
    return 0


def main():
    with open(lib.SNAPSHOT, encoding="utf-8") as f:
        snapshot = json.load(f)
    if self_check(snapshot) != 0:
        print("MOCK API SELF-CHECK FAILED")
        return 1
    mocks = lib.parse_mocks()
    errors = lib.check(mocks, snapshot)
    if errors:
        for e in errors:
            print("FAIL: " + e)
        print("MOCK API CHECK FAILED: %d problem(s)" % len(errors))
        return 1
    print("MOCK API CHECK PASSED: %d classes, %d services, %d enums, %d class prop tables, %d signal tables, %d method tables, %d generic methods match the Roblox API dump (self-check rejected all bad names)" % (
        len(mocks["classes"]), len(mocks["services"]), len(mocks["enums"]), len(mocks["props"]),
        len(mocks["signals"]), len(mocks["methods"]), len(mocks["generic_methods"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
