#!/usr/bin/env python3
"""Copy the honeypot + listener sources into ./work/src, normalise CRLF -> LF
(the repo lives on a Windows drive) and apply the small lab-only path overrides
to the listener. Run by 00_setup.sh; safe to re-run.
"""
import os
import shutil

LAB = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(LAB, "..", "..", ".."))
SRC_ORIGIN = os.path.join(REPO, "honeypots", "billing-sdk")
LST_ORIGIN = os.path.join(REPO, "listener")
DEST = os.path.join(LAB, "work", "src")
SRC = os.path.join(DEST, "honeypots", "billing-sdk")
LST = os.path.join(DEST, "listener")
SKIP = shutil.ignore_patterns("__pycache__", "*.pyc", "poc", "work", "logs", "venv-*")


def norm(root):
    n = 0
    for dp, _, fs in os.walk(root):
        for f in fs:
            p = os.path.join(dp, f)
            try:
                b = open(p, "rb").read()
            except OSError:
                continue
            if b"\r\n" not in b:
                continue
            try:
                b.decode("utf-8")
            except UnicodeDecodeError:
                continue
            open(p, "wb").write(b.replace(b"\r\n", b"\n"))
            n += 1
    return n


def sub(path, pairs):
    s = open(path).read()
    missed = []
    for a, b in pairs:
        if a in s:
            s = s.replace(a, b, 1)
        else:
            missed.append(a)
    open(path, "w").write(s)
    return missed


shutil.rmtree(DEST, ignore_errors=True)
os.makedirs(os.path.dirname(SRC), exist_ok=True)
shutil.copytree(SRC_ORIGIN, SRC, ignore=SKIP)
shutil.copytree(LST_ORIGIN, LST, ignore=SKIP)
for d, _, _ in list(os.walk(DEST)):
    if os.path.basename(d) == "__pycache__":
        shutil.rmtree(d, ignore_errors=True)

print("normalised %d files CRLF->LF" % norm(DEST))

missed = []
missed += sub(os.path.join(LST, "hp-shelld.py"), [
    ('CONF = "/etc/hp-shell"', 'CONF = os.environ.get("HP_CONF", "/etc/hp-shell")'),
    ('LOGDIR = "/var/log/hp-shell"', 'LOGDIR = os.environ.get("HP_LOGDIR", "/var/log/hp-shell")'),
    ('CTL = "/run/hp-shell/ctl.sock"', 'CTL = os.environ.get("HP_CTL", "/run/hp-shell/ctl.sock")'),
])
missed += sub(os.path.join(LST, "hpctl"), [
    ('CONF = "/etc/hp-shell"', 'CONF = os.environ.get("HP_CONF", "/etc/hp-shell")'),
    ('LOGDIR = "/var/log/hp-shell"', 'LOGDIR = os.environ.get("HP_LOGDIR", "/var/log/hp-shell")'),
    ('CTL = "/run/hp-shell/ctl.sock"', 'CTL = os.environ.get("HP_CTL", "/run/hp-shell/ctl.sock")'),
    ('    if os.geteuid() != 0:', '    if os.geteuid() != 0 and not os.environ.get("HP_ALLOW_NONROOT"):'),
])
if missed:
    print("WARN: patterns not found (upstream changed?):")
    for m in missed:
        print("   ", m)
print("sources prepared in", DEST)
