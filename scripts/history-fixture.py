"""Create a synthetic v14 history import for check-collections.ps1."""

import sqlite3
import sys
import time
from pathlib import Path

target = Path(sys.argv[1])
target.touch(exist_ok=False)
now = int(time.time() * 1000)
with sqlite3.connect(target) as db:
    db.execute("""CREATE TABLE play_history (
        id INTEGER PRIMARY KEY, song_id TEXT, title TEXT, artists TEXT,
        album TEXT, duration INTEGER, thumbnail_url TEXT, played_at INTEGER
    )""")
    db.executemany(
        "INSERT INTO play_history VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        [
            (i, f"sample{(i - 1) % 205 + 1:05}", f"Recording {(i - 1) % 205 + 1}", f"Artist {i % 3}",
             "Sessions", 180, None, now - i * 3600000)
            for i in range(1, 207)
        ],
    )
