#!/usr/bin/env python3
"""Open a Porch Mail thread in the app, the way clicking a Porch notification does.

Usage: open.py <thread-id>    (e.g. t1234)
Uses the app's own local session; starts the app first if it isn't running.
"""
import json
import os
import re
import subprocess
import sys
import urllib.request

RUNTIME = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
DAEMON = os.path.join(RUNTIME, "porch-mail", "daemon.json")


def session():
    with open(DAEMON, encoding="utf-8") as f:
        d = json.load(f)
    # /v1/notifications/click only accepts the desktop app's own session
    # ("token"); it is used for this one call and nothing else.
    return int(d["port"]), str(d["token"])


def click(thread):
    port, token = session()
    req = urllib.request.Request(
        f"http://127.0.0.1:{port}/v1/notifications/click",
        data=json.dumps({"thread": thread}).encode(),
        headers={"authorization": f"Bearer {token}", "content-type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=5) as r:
        return bool(json.loads(r.read(65536)).get("delivered"))


def focus():
    subprocess.run(["hyprctl", "dispatch", "focuswindow", "class:dev.porch.mail"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)


def window_open():
    try:
        out = subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True, timeout=3).stdout
        return any(c.get("class") == "dev.porch.mail" for c in json.loads(out))
    except Exception:  # noqa: BLE001
        return False


def launch(thread=None):
    # MAIL_OPEN_THREAD is how Porch's own notifications start the app on a thread.
    env = ["env", "GDK_BACKEND=x11"] + ([f"MAIL_OPEN_THREAD={thread}"] if thread else [])
    subprocess.Popen(["uwsm-app", "--", *env, "porch-mail"],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def main():
    thread = sys.argv[1] if len(sys.argv) > 1 else ""
    if not re.fullmatch(r"[A-Za-z0-9_.:@+=/-]{1,300}", thread):
        launch(); return 0
    try:
        if click(thread):
            focus(); return 0
    except Exception:  # noqa: BLE001
        pass
    if window_open():
        focus()  # app is up but didn't take the request: at least bring it forward
    else:
        launch(thread)  # not running: start it straight on the thread
    return 0


if __name__ == "__main__":
    sys.exit(main())
