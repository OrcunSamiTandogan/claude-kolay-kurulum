"""Runs the real file in a pseudo console, as a double-click would, until Claude Code draws its first screen."""
import os
import re
import sys
import threading
import time

from winpty import PtyProcess

CMD_FILE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "claude-kolay-kurulum.cmd")
ANSI = re.compile(r"\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\x1b[\[\]()#;?]*[0-9;?]*[ -/]*[@-~]")
FIRST_SCREEN = re.compile(r"Welcometo\s*ClaudeCode|textstyle|Let'sgetstarted|Selectloginmethod", re.I)
LIMIT_SECONDS = 900

env = {k: v for k, v in os.environ.items() if k not in ("CI", "GITHUB_ACTIONS")}
process = PtyProcess.spawn(["cmd.exe", "/d", "/c", CMD_FILE], env=env, dimensions=(50, 120))
chunks = []


def read():
    try:
        while True:
            chunks.append(process.read(4096))
    except EOFError:
        pass


threading.Thread(target=read, daemon=True).start()
deadline = time.time() + LIMIT_SECONDS
found = False
while time.time() < deadline and not found:
    time.sleep(1)
    text = ANSI.sub("", "".join(chunks))
    found = bool(FIRST_SCREEN.search(re.sub(r"\s+", "", text)))
    if not process.isalive() or "bir tusa bas" in text:
        break
time.sleep(3)
text = ANSI.sub("", "".join(chunks))
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
print(text[-6000:])
process.terminate(force=True)
print("PASS  Claude Code drew its first screen" if found else "FAIL  no Claude Code screen")
sys.exit(0 if found else 1)
