"""Runs the real file in a pseudo console, as a double-click would, until Claude Code draws its first screen."""
import os
import re
import sys
import threading
import time

import pyte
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


def screen():
    """What a person would see in the window right now."""
    view = pyte.Screen(120, 50)
    pyte.Stream(view).feed("".join(chunks))
    return "\n".join(line.rstrip() for line in view.display if line.strip())


def select(key, wanted):
    """Press an arrow key and wait until the wanted row is marked. Keys sent too early can get lost."""
    for _ in range(5):
        process.write(key)
        for _ in range(10):
            time.sleep(0.3)
            if re.search(wanted, screen()):
                return
    print(f"row not selected: {wanted}")


sys.stdout.reconfigure(encoding="utf-8", errors="replace")
time.sleep(3)
print(screen() or text[-3000:])

if found and "walk" in sys.argv:
    # Answer the questions the way the README tells the user to. Only the made-up key is extra.
    found = False
    for step in range(10):
        before = screen()
        if "Merhaba Claude" in before:
            found = True
            break
        if not process.isalive():
            break
        if "use this API key" in before:
            select("\x1b[A", r">\s*Yes")
        # The safe answer "No, exit" is preselected, so the user has to move down, as the README says.
        # Match the dialog's own answer: the installer's help text also contains "Trust this folder?".
        if "Yes, I trust this folder" in before:
            select("\x1b[B", r">\s*Yes, I trust")
        before = screen()
        process.write("\r")
        for _ in range(20):
            time.sleep(0.5)
            if screen() != before:
                break
        time.sleep(2)
        print(f"===== after answer {step + 1}\n{screen()}")

process.terminate(force=True)
print("PASS  expected screen reached" if found else "FAIL  expected screen not reached")
sys.exit(0 if found else 1)
