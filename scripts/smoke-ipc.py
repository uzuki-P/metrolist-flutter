"""Launch the release runner as Kotlin does and check both directions of IPC."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

with tempfile.TemporaryDirectory() as config:
    exe = str(Path(sys.argv[1]).resolve())
    env = dict(os.environ, METROLIST_MYGO=exe, LOCALAPPDATA=config, XDG_CONFIG_HOME=config)
    with subprocess.Popen([exe], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          text=True, encoding="utf-8") as child:
        timeout = threading.Timer(30, child.kill)
        timeout.start()
        try:
            print(json.dumps({"home": "Home"}), file=child.stdin, flush=True)
            for line in child.stdout:
                if line.strip() == "view 1 home":
                    break
            else:
                raise SystemExit("Flutter did not request the home page")
            child.stdin.close()
            if child.wait():
                raise SystemExit("Flutter failed to close when the engine disconnected")
        finally:
            timeout.cancel()
            if child.poll() is None:
                child.kill()
