#!/usr/bin/env python3
"""Recreate tests/roblox_api_snapshot.json from the Roblox API dump.

Usage:
  python3 tests/update_api_snapshot.py                 # download the latest dump
  python3 tests/update_api_snapshot.py path/to/API-Dump.json
"""
import json
import os
import sys
import urllib.request

import mock_api_lib as lib


def main():
    if len(sys.argv) > 1:
        with open(sys.argv[1], encoding="utf-8") as f:
            dump = json.load(f)
    else:
        req = urllib.request.Request(lib.DUMP_URL, headers={"User-Agent": "DeepMine-test"})
        with urllib.request.urlopen(req, timeout=60) as r:
            dump = json.loads(r.read().decode("utf-8"))
    mocks = lib.parse_mocks()
    snapshot = lib.build_snapshot(dump, mocks)
    with open(lib.SNAPSHOT, "w", encoding="utf-8") as f:
        json.dump(snapshot, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")
    print("wrote %s (%d bytes, %d classes, %d enums, %d detailed)" % (
        os.path.relpath(lib.SNAPSHOT, os.path.dirname(lib.BASE)),
        os.path.getsize(lib.SNAPSHOT), len(snapshot["allClasses"]), len(snapshot["enums"]), len(snapshot["details"])))


if __name__ == "__main__":
    main()
