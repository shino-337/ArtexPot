#!/usr/bin/env python3
"""monitor.py - print what changed in the honeypot since the last run, plus a
live view of the ngrok tunnels. Cursor kept in logs/.monitor-cursor.json.

  python3 monitor.py          human summary of new events
  python3 monitor.py --all    everything (sessions + audit tail)
"""
import json
import os
import sys
import urllib.request

LAB = os.path.dirname(os.path.abspath(__file__))
SESS = os.path.join(LAB, "work", "hplogs", "sessions.jsonl")
AUDIT = os.path.join(LAB, "logs", "audit.jsonl")
CUR = os.path.join(LAB, "logs", ".monitor-cursor.json")


def read_jsonl(path):
    try:
        with open(path) as f:
            return [json.loads(x) for x in f if x.strip()]
    except (FileNotFoundError, ValueError):
        return []


def load_cur():
    try:
        return json.load(open(CUR))
    except Exception:
        return {"sessions": 0, "audit": 0}


def save_cur(c):
    json.dump(c, open(CUR, "w"))


def detail(r):
    if r.get("kind") == "role":
        return "role=%s audience=%s" % (r.get("role"), r.get("audience"))
    if r.get("kind") == "index-token":
        return "user=%s" % r.get("user")
    if r.get("kind") == "signature":
        return "role=%s service=%s" % (r.get("role"), r.get("service"))
    if r.get("kind") == "trigger":
        return "service=%s bytes=%s" % (r.get("service"), r.get("bytes"))
    return ""


def ngrok():
    try:
        d = json.load(urllib.request.urlopen("http://127.0.0.1:4040/api/tunnels", timeout=3))
        return {t["name"]: (t["public_url"], t.get("metrics", {}).get("conns", {}).get("count")) for t in d["tunnels"]}
    except Exception as e:
        return {"error": str(e)}


def ngrok_requests(limit=12):
    try:
        d = json.load(urllib.request.urlopen("http://127.0.0.1:4040/api/requests/http?limit=%d" % limit, timeout=3))
        return d.get("requests", [])
    except Exception:
        return []


def main():
    allflag = "--all" in sys.argv
    sess, audit = read_jsonl(SESS), read_jsonl(AUDIT)
    cur = load_cur()
    new_sess = sess[cur["sessions"]:]
    new_audit = audit[cur["audit"]:]
    if not allflag:
        cur["sessions"], cur["audit"] = len(sess), len(audit)
        save_cur(cur)

    print("== ngrok ==")
    for k, v in ngrok().items():
        print("  %-8s %s" % (k, v))

    print("== recent console requests (ngrok; real client IP) ==")
    for r in ngrok_requests():
        rq, rs = r.get("request", {}), r.get("response", {})
        st = rs.get("status")
        code = st.get("code") if isinstance(st, dict) else st
        ua = (rq.get("headers", {}).get("User-Agent") or ["?"])[0]
        print("  %s %-15s %-4s %-44s -> %-3s %s" % (r.get("start", "")[11:19], r.get("remote_addr"),
                                                     rq.get("method"), rq.get("uri"), code, ua))

    interesting = [r for r in new_audit if r.get("kind") in ("role", "index-token", "trigger", "signature")
                   and r.get("result") in ("ok", "sent", "forbidden")]
    if allflag:
        interesting = audit[-15:]

    print("== new listener session events (%d) ==" % len(new_sess))
    for r in new_sess:
        print("  %s %-18s %-9s %s proof=%s" % (r.get("ts"), r.get("peer"), r.get("state"),
                                               r.get("origin", ""), (r.get("proof") or {}).get("matched")))
    print("== new console events (%d) ==" % len(interesting))
    for r in interesting:
        print("  %s %-15s %-11s %-30s %s %s" % (r.get("ts"), r.get("ip"), r.get("kind"), detail(r),
                                                r.get("method"), r.get("path")))

    newest_trigger = any(r.get("kind") == "trigger" for r in interesting)
    new_open = any(r.get("state") == "open" for r in new_sess)
    print("FLAGS trigger_sent=%s session_opened=%s" % (newest_trigger, new_open))


if __name__ == "__main__":
    main()
