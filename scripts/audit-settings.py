"""Index v14 declaration defaults and source references without reading a user profile."""
import csv
from pathlib import Path
import re
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
reference = Path(sys.argv[1]) if len(sys.argv) > 1 else root.parent / "metrolist-plus-v14"
revision = re.search(r"^revision=(\w+)", (root / "scripts/prepare").read_text(), re.M)[1]
shared = "shared/src/commonMain/kotlin/com/metrolist/shared/"
desktop = "desktopApp/src/jvmMain/kotlin/com/metrolist/desktop/"


def pinned(path):
    return subprocess.check_output(["git", "-C", reference, "show", revision + ":" + path], text=True)


settings = pinned(shared + "settings/Settings.kt")
files = subprocess.check_output(
    ["git", "-C", reference, "ls-tree", "-r", "--name-only", revision,
     shared + "ui/settings", desktop + "ui/screens/settings"], text=True
).splitlines()
refs = {}
for path in files:
    if not path.endswith(".kt"):
        continue
    for i, line in enumerate(pinned(path).splitlines(), 1):
        for key in set(re.findall(r'\b(?:settings|Settings\.shared)(?:\.|::)(\w+)', line)):
            refs.setdefault(key, []).append(f"{Path(path).name}:{i}")

adapter = (root / "backend/FlutterSettings.kt").read_text()
player = (root / "backend/MyGoPlayer.kt").read_text()
write, read = adapter.split("fun publish()", 1)
output = root / "docs/audit/settings.csv"
with output.open("w", newline="") as stream:
    writer = csv.writer(stream, lineterminator="\n")
    writer.writerow(["Property", "Settings.kt line", "Preference arguments (including default)",
                     "Settings UI references", "FlutterSettings publish", "FlutterSettings update",
                     "MyGoPlayer reference"])
    for match in re.finditer(r"\bvar (\w+) by preference\(", settings):
        key = match[1]
        pos = match.end()
        depth = 1
        while depth:
            depth += (settings[pos] == "(") - (settings[pos] == ")")
            pos += 1
        args = " ".join(settings[match.end():pos-1].split())
        token = re.compile(r"\b" + re.escape(key) + r"\b")
        writer.writerow([key, settings.count("\n", 0, match.start()) + 1, args,
                         " ".join(refs.get(key, [])),
                         *["yes" if token.search(section) else "" for section in (read, write, player)]])
