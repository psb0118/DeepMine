#!/usr/bin/env python3
"""Build tests/run.lua: mock prelude + embedded game sources + tests."""
import os

BASE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(os.path.dirname(BASE), "src")


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def lua_long(src, label):
    if "]=====]" in src:
        raise SystemExit("long bracket conflict in " + label)
    return "[=====[" + src + "]=====]"


def main():
    parts = [read(os.path.join(BASE, "mocks.lua")), "\nM.sources = {\n"]
    for name in ["GameConfig", "DataService", "Main", "Client", "PickaxeClient"]:
        parts.append("    %s = %s,\n" % (name, lua_long(read(os.path.join(SRC, name + ".lua")), name)))
    parts.append("}\n\n")
    parts.append(read(os.path.join(BASE, "tests.lua")))
    out = "".join(parts)
    with open(os.path.join(BASE, "run.lua"), "w", encoding="utf-8") as f:
        f.write(out)
    print("wrote run.lua (%d bytes)" % len(out))


if __name__ == "__main__":
    main()
