"""Keep jpackage's Linux launcher data small even with long installation paths."""
from pathlib import Path
import sys
from urllib.parse import quote
from zipfile import ZipFile

app = Path(sys.argv[1]) / "lib/app"
config = app / "Metrolist.cfg"
lines = config.read_text().splitlines()
prefix = "app.classpath=$APPDIR/"
jars = [line.removeprefix(prefix) for line in lines if line.startswith(prefix)]
if not jars or any(not (app / jar).is_file() for jar in jars):
    raise SystemExit("Missing or invalid jpackage classpath")

# jpackage passes expanded paths to its JVM launcher through a pipe. Use a
# manifest to preserve the exact classpath order without repeating the root.
index = "metrolist-classpath.jar"
if jars != [index]:
    field = "Class-Path: " + " ".join(quote(jar) for jar in jars)
    folded = "\r\n ".join(field[i:i + 70] for i in range(0, len(field), 70))
    with ZipFile(app / index, "w") as archive:
        archive.writestr("META-INF/MANIFEST.MF", f"Manifest-Version: 1.0\r\n{folded}\r\n\r\n")
    lines[lines.index(prefix + jars[0])] = prefix + index
    config.write_text("\n".join(line for line in lines if not line.startswith(prefix)
                                or line == prefix + index) + "\n")
