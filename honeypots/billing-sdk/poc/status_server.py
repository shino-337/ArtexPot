#!/usr/bin/env python3
"""Loopback-only status endpoint for the honeypot (not tunneled by ngrok).

GET /state -> JSON {sig, counts, sessions[], audit[]}

`sig` changes whenever the listener session log or the console audit log grows,
so an automation can poll this and only alert on change.
"""
import hashlib
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

LAB = os.path.dirname(os.path.abspath(__file__))
SESS = os.path.join(LAB, "work", "hplogs", "sessions.jsonl")
AUDIT = os.path.join(LAB, "logs", "audit.jsonl")
PORT = int(os.environ.get("MON_PORT") or 8899)


def read_jsonl(path):
    out = []
    try:
        with open(path) as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    out.append(json.loads(line))
                except ValueError:
                    pass
    except FileNotFoundError:
        pass
    return out


def fold(rows):
    last, order = {}, []
    for r in rows:
        if r.get("id") not in last:
            order.append(r.get("id"))
        last[r.get("id")] = r
    return [last[i] for i in order]


def state():
    sess = fold(read_jsonl(SESS))
    audit = read_jsonl(AUDIT)
    sig = hashlib.sha256((json.dumps(sess) + json.dumps(audit[-5:])).encode()).hexdigest()[:16]
    return {
        "sig": sig,
        "counts": {"sessions": len(sess), "audit": len(audit),
                   "triggers": sum(1 for a in audit if a.get("kind") == "trigger")},
        "sessions": sess,
        "audit": audit[-8:],
    }


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/state"):
            body = json.dumps(state()).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    print("status endpoint on 127.0.0.1:%d" % PORT, flush=True)
    HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
