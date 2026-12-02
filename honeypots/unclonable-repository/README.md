# The Unclonable Repository

#POC video: https://www.youtube.com/watch?v=iWawdKuMaJA

Four exposed git directories, each with one vector that survives the config
sanitizer. A repository is normal to clone; these are normal to dump and are
not safe to open.

## Layout

| Folder | Served as | Payload | Marker |
| --- | --- | --- | --- |
| `unclonable.git/` | `.git` | `core.fsmonitor` | `pwned` |
| `include.git/` | `.git` | `[include] path` -> `evil.inc` | `pwned_include` |
| `worktree.git/` | `.git` | `extensions.worktreeConfig` -> `config.worktree` | `pwned_worktree` |
| `filter.git/` | `.git` | `filter.labfmt.smudge` | `pwned_filter` |

Each folder is a complete git object store. The Dockerfile serves
`unclonable.git` as `/.git`; for the other three, change the `COPY` line.

## What happens on a dump

`git checkout .` has git execute the configured command during checkout.
Each repo above writes one empty marker file into the victim's dump directory.
That is the whole effect: a file created by the tool's user on their machine.
No network call, no shell session, no further payload.

## Testing it yourself

```
python3 -m http.server 8080 --bind 127.0.0.1    # in a folder holding repo/.git
git-dumper http://127.0.0.1:8080/.git out
ls out      # the marker for that vector appears
```
