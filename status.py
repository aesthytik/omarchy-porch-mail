#!/usr/bin/env python3
"""Collect a Porch Mail summary for the Omarchy bar as one JSON object.

Uses the running app's own local session ($XDG_RUNTIME_DIR/porch-mail/daemon.json,
the same one `porch sync`/`porch tui` use), so no agent token is needed.
Read-only: only GET requests to 127.0.0.1. Never raises; problems become
{"state": "offline", "error": ...}.
"""
import json
import os
import sys
import urllib.parse
import urllib.request

LIMIT = 8
TIMEOUT = 5
MAX_BYTES = 4_000_000


def clip(value, n=160):
    s = "" if value is None else str(value)
    s = " ".join(s.split())
    return s if len(s) <= n else s[: n - 1] + "…"


def session():
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    path = os.path.join(runtime, "porch-mail", "daemon.json")
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
    port = int(d["port"])
    token = str(d.get("userToken") or d.get("token") or "")
    if not (0 < port < 65536) or not token:
        raise RuntimeError("bad daemon.json")
    return port, token


def make_get(port, token):
    def get(path, **params):
        q = urllib.parse.urlencode({k: v for k, v in params.items() if v is not None})
        url = f"http://127.0.0.1:{port}{path}" + (f"?{q}" if q else "")
        req = urllib.request.Request(url, headers={"authorization": f"Bearer {token}"})
        with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
            return json.loads(r.read(MAX_BYTES))
    return get


def thread(t):
    return {
        "id": str(t.get("key") or "")[:300],
        "from": clip(t.get("from"), 80),
        "subject": clip(t.get("subject"), 160),
        "snippet": clip(t.get("snippet"), 200),
        "time": clip(t.get("time"), 24),
        "new": bool(t.get("isNew")),
        "important": bool(t.get("highPriority")),
        "warned": bool(t.get("warned")),
    }


def threads(get, box, limit=50):
    data = get(f"/v1/boxes/{urllib.parse.quote(box)}/threads", stacks="open", limit=limit)
    return [thread(t) for t in (data.get("threads") or []) if isinstance(t, dict)]


def main():
    try:
        port, token = session()
    except Exception:  # noqa: BLE001
        return {"state": "offline", "error": ""}
    get = make_get(port, token)

    try:
        boxes = {str(b.get("box")): b for b in get("/v1/boxes") if isinstance(b, dict)}
    except Exception as e:  # noqa: BLE001
        return {"state": "offline", "error": clip(e, 200)}

    def n(box, key):
        try:
            return max(0, int((boxes.get(box) or {}).get(key) or 0))
        except (TypeError, ValueError):
            return 0

    result = {
        "state": "ok",
        "error": "",
        "counts": {
            "inbox": n("front", "count"), "inboxNew": n("front", "new"),
            "newsletters": n("reader", "new"), "updates": n("ledger", "new"),
            "queue": n("queue", "count"), "awaiting": n("awaiting", "count"),
            "gateSenders": n("gate", "count"),
        },
    }

    # Inbox: new threads first, then important ones, up to LIMIT.
    try:
        inbox = threads(get, "front")
        new = [t for t in inbox if t["new"]]
        important = [t for t in inbox if t["important"] and not t["new"]]
        result["inbox"] = (new + important)[:LIMIT]
        result["counts"]["important"] = sum(1 for t in inbox if t["important"])
    except Exception:  # noqa: BLE001
        result["inbox"] = []

    try:
        g = get("/v1/gate")
        senders = [s for s in (g.get("senders") or []) if isinstance(s, dict)]
        senders.sort(key=lambda s: s.get("newestAt") or 0, reverse=True)
        waiting = 0
        out = []
        for s in senders:
            try:
                w = max(0, min(int(s.get("waiting") or 0), 100000))
            except (TypeError, ValueError):
                w = 0
            waiting += w
            ai = s.get("ai") if isinstance(s.get("ai"), dict) else {}
            sug = ai.get("verdict") or s.get("suggestion") or ""
            out.append({
                "address": clip(s.get("address"), 120),
                "name": clip(s.get("name"), 80),
                "waiting": w,
                "subject": clip(s.get("newestSubject"), 160),
                "suggestion": clip(sug if isinstance(sug, str) else "", 40),
                "seen": clip(s.get("firstSeenLabel"), 30),
                "warned": bool(s.get("warned")),
                "id": next((str(t)[:300] for t in (s.get("threads") or []) if isinstance(t, str)), ""),
            })
        result["counts"]["gateWaiting"] = waiting
        result["gate"] = out[:LIMIT]
    except Exception:  # noqa: BLE001
        result["gate"] = []

    try:
        result["queue"] = threads(get, "queue", LIMIT)
    except Exception:  # noqa: BLE001
        result["queue"] = []

    try:
        lic = get("/v1/licence")
        st = lic.get("state")
        if st == "licensed":
            text = "Licensed"
        elif st == "trial":
            d = int(lic.get("daysLeft") or 0)
            text = f"Trial: {d} day{'s' if d != 1 else ''} left"
        else:
            text = "Trial over: sending paused"
        result["licence"] = {"state": clip(st, 20), "text": text}
    except Exception:  # noqa: BLE001
        pass

    return result


if __name__ == "__main__":
    try:
        out = main()
    except Exception as e:  # noqa: BLE001
        out = {"state": "offline", "error": clip(e, 300)}
    print(json.dumps(out))
    sys.exit(0)
