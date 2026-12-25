# C2 security

The `security` group runs local, heuristic checks for things that should not
end up in the repository. Shipped: **secrets**, **sensitive-files**,
**security-check**. Bare `c2 security` runs `security-check`. Everything runs
locally via `git grep` / `git log` — nothing is uploaded, and nothing is
automatically fixed, only reported.

> These are **heuristic checks, not a complete secret scanner**. A clean result
> is not proof there is nothing sensitive in the repository; always review by
> hand before relying on it (e.g. before making a repo public).

## c2 security secrets

```bash
c2 security secrets [--history]
```

Looks for likely secrets (AWS/GitHub/Slack/Google/OpenAI-style tokens, PEM
private keys, and generic `password = "..."`-style assignments) in **tracked
files** across the whole repository, whatever folder you run it from. Unquoted
`NAME=value` lines are checked in `.env`, `.ini`, `.cfg`, `.conf` and
`.properties` files only. Only `file:line` is ever shown — never the matched text. `--history`
also searches every commit reachable from any branch (slow); it reports the
**commit**, not file:line, still never the match. Exit: 0 (clean), 4 (found), 8
(not a repo).

> If `--history` finds something, deleting the file in a new commit does **not**
> remove it from history — rotate the credential first.

## c2 security sensitive-files

```bash
c2 security sensitive-files
```

Finds **tracked** files whose *name* suggests credentials or private data —
`.env` and `.env.*`, SSH private keys (`id_rsa`, …), `*.pem`/`*.key`/`*.p12`/
`*.pfx`, credential/service-account JSON, `*secrets*.{yml,yaml,json}`, `.npmrc`/
`.pypirc`/`.netrc`. Public keys (`*.pub`) and documented examples/templates
(`*.example`, `*.sample`, `*.template`, including `.env.example`) are never
flagged. Exit: 0 (clean), 4 (found), 8 (not a repo).

## c2 security security-check

```bash
c2 security security-check
```

Runs every check in one pass, for CI: **secrets** (working tree) and
**sensitive-files**, both reused from the commands above (no reimplementation);
plus two checks that are not their own commands — **large tracked files**
(over `LARGE_FILE_THRESHOLD_MB`, default 10) and **sensitive filenames
anywhere in history**, even ones since removed. One finding does not stop the
rest from running; every section prints, then it exits non-zero if **any**
section found something. Exit: 0 (all clean), 4 (one or more found), 8 (not a
repo).

## Tests

`tests/security/test_security.sh`: a clean repo passes all three commands and
the bare-group default; `.env` is flagged by `sensitive-files` (exit 4) while
`.env.example`/`*.pub` are not; an AWS-style key is found by `secrets` (file:line,
key never printed) and by `secrets --history` (commit, key never printed);
`security-check` on a dirty repo still runs and prints every section before
exiting 4; a large file is flagged with a lowered `LARGE_FILE_THRESHOLD_MB`.
