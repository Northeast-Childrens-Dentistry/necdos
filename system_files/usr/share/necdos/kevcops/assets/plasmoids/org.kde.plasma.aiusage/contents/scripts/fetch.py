#!/usr/bin/python3
"""Print {"claude": {...}, "openai": {...}} with session/week % used and reset epoch.
A provider that fails gets {"error": "..."} instead, so one outage never blanks the other."""
import json, os, select, subprocess, time, urllib.request
from datetime import datetime
from pathlib import Path


def claude():
    creds = Path(os.environ.get("CLAUDE_CONFIG_DIR", Path.home() / ".claude")) / ".credentials.json"
    token = json.loads(creds.read_text())["claudeAiOauth"]["accessToken"]
    req = urllib.request.Request("https://api.anthropic.com/api/oauth/usage", headers={
        "Authorization": f"Bearer {token}", "anthropic-beta": "oauth-2025-04-20"})
    d = json.load(urllib.request.urlopen(req, timeout=15))
    ts = lambda s: int(datetime.fromisoformat(s).timestamp()) if s else 0
    w = lambda k: {"pct": d[k]["utilization"], "reset": ts(d[k]["resets_at"])}
    return {"session": w("five_hour"), "week": w("seven_day")}


def openai():
    # Codex's own app-server speaks JSON-RPC on stdio and reads the ChatGPT plan limits.
    p = subprocess.Popen(["codex", "-s", "read-only", "-a", "on-request", "app-server"],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    try:
        for m in ({"id": 1, "method": "initialize", "params": {"clientInfo": {"name": "aiusage", "version": "1"}}},
                  {"method": "initialized", "params": {}},
                  {"id": 2, "method": "account/rateLimits/read", "params": {}}):
            p.stdin.write(json.dumps(m) + "\n")
        p.stdin.flush()
        deadline = time.time() + 15
        while time.time() < deadline:
            if not select.select([p.stdout], [], [], deadline - time.time())[0]:
                break
            line = p.stdout.readline()
            if not line:
                break
            msg = json.loads(line)
            if msg.get("id") == 2:
                rl = msg["result"]["rateLimits"]
                w = lambda k: {"pct": rl[k]["usedPercent"], "reset": rl[k]["resetsAt"]}
                return {"session": w("primary"), "week": w("secondary")}
        raise TimeoutError("codex app-server did not answer")
    finally:
        p.kill()


CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "aiusage"
FRESH = 240  # seconds: plasmashell restarts and tooltip opens reuse this instead of re-asking


def safe(name, fn):
    # Anthropic's usage endpoint 429s readily, so a failure keeps showing the
    # last good numbers (marked stale) instead of blanking the meter.
    path = CACHE / f"{name}.json"
    try:
        cached = json.loads(path.read_text())
    except (OSError, ValueError):
        cached = None
    if cached and time.time() - path.stat().st_mtime < FRESH:
        return cached
    try:
        data = fn()
    except Exception as e:  # noqa: BLE001 - shown in the tooltip
        err = f"{type(e).__name__}: {e}"[:200]
        if not cached:
            return {"error": err}
        # Rewriting the cache backs off: the next try waits FRESH seconds too.
        data = {**cached, "stale": err}
    CACHE.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data))
    return data


if __name__ == "__main__":
    print(json.dumps({"claude": safe("claude", claude), "openai": safe("openai", openai)}))
