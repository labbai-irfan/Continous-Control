#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/info/test_info.sh
#
# c2 info: detection, metadata, redaction, JSON, errors, and read-only behavior.
# Temp repositories and an isolated Git config only; no network.
# ==============================================================================
set -u
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../git-config/prelude.sh"

json_outline() { [[ "$1" == "{"* && "$1" == *"}" ]]; }

# --- inside a repository -------------------------------------------------------
R="$(new_repo info-basic)"
git -C "$R" tag v1
git -C "$R" tag v2
c2_run "$R" info
ok "text: exit 0" is "$RC" 0
ok "text: title" has "$OUT" "C2 INFO"
ok "text: name" has "$OUT" "info-basic"
ok "text: branch main" has "$OUT" "main"
ok "text: tags counted" has "$OUT" "Tags"
ok "text: no remotes" has "$OUT" "None configured"
ok "text: not a prompt (no stderr)" is "$ERR" ""

c2_run "$R" info --verbose
ok "verbose: exit 0" is "$RC" 0
ok "verbose: full commit id" has "$OUT" "Commit id"
ok "verbose: bare flag" has "$OUT" "Bare"

c2_run "$R" info --json
ok "json: exit 0" is "$RC" 0
ok "json: outline" json_outline "$OUT"
ok "json: schema_version" has "$OUT" '"schema_version": 1'
ok "json: branch" has "$OUT" '"branch": "main"'
ok "json: initial commit" has "$OUT" '"has_initial_commit": true'
ok "json: tags" has "$OUT" '"tags": 2'
ok "json: stashes zero" has "$OUT" '"stashes": 0'
ok "json: no remotes" has "$OUT" '"remotes": []'
ok "json: stdout carries only JSON" json_outline "$OUT"

# --- read-only ----------------------------------------------------------------
before="$(git -C "$R" status --porcelain=v1; git -C "$R" rev-parse HEAD)"
c2_run "$R" info --json
after="$(git -C "$R" status --porcelain=v1; git -C "$R" rev-parse HEAD)"
ok "read-only: repository state unchanged" is "$before" "$after"
ok "read-only: no .c2 created" test ! -e "$R/.c2"

# --- subdirectory -------------------------------------------------------------
mkdir -p "$R/sub/deeper"
c2_run "$R/sub/deeper" info --json
ok "subdir: exit 0" is "$RC" 0
ok "subdir: same repo name" has "$OUT" '"name": "info-basic"'
ok "subdir: no .c2 created" test ! -e "$R/sub/deeper/.c2"

# --- detached HEAD ------------------------------------------------------------
D="$(new_repo info-detached)"
git -C "$D" checkout -q --detach
c2_run "$D" info --json
ok "detached: exit 0" is "$RC" 0
ok "detached: flag" has "$OUT" '"detached": true'
c2_run "$D" info
ok "detached: text label" has "$OUT" "(detached HEAD)"

# --- unborn repository --------------------------------------------------------
U="$(new_dir info-unborn)"
git -C "$U" init -q
c2_run "$U" info
ok "unborn: exit 0" is "$RC" 0
ok "unborn: no commit yet" has "$OUT" "(no commit yet)"
c2_run "$U" info --json
ok "unborn: json has no initial commit" has "$OUT" '"has_initial_commit": false'
ok "unborn: latest_commit null" has "$OUT" '"latest_commit": null'
ok "unborn: json outline" json_outline "$OUT"

# --- remotes and credential redaction -----------------------------------------
G="$(new_repo info-remote)"
git -C "$G" remote add origin "https://alice:s3cretT0ken@example.invalid/team/repo.git"
c2_run "$G" info
ok "remote: exit 0" is "$RC" 0
ok "remote: name shown" has "$OUT" "origin"
ok "remote: password not printed" lacks "$OUT$ERR" "s3cretT0ken"
ok "remote: redaction marker" has "$OUT" "***"
c2_run "$G" info --verbose
ok "remote verbose: password not printed" lacks "$OUT$ERR" "s3cretT0ken"
c2_run "$G" info --json
ok "remote json: password not printed" lacks "$OUT$ERR" "s3cretT0ken"
ok "remote json: outline" json_outline "$OUT"
ok "remote json: remote listed" has "$OUT" '"name": "origin"'

# --- errors -------------------------------------------------------------------
N="$(new_dir info-norepo)"
c2_run "$N" info
ok "outside repo: exit 8" is "$RC" 8
c2_run "$N" info --json
ok "outside repo json: exit 8" is "$RC" 8
ok "outside repo json: stdout empty" is "$OUT" ""
ok "outside repo: no .c2 created" test ! -e "$N/.c2"

c2_run "$R" info --nope
ok "unknown option: exit 2" is "$RC" 2
c2_run "$R" info extra
ok "extra argument: exit 2" is "$RC" 2
c2_run "$R" info --help
ok "help: exit 0" is "$RC" 0
ok "help: usage" has "$OUT" "c2 info"
c2_run "$N" info --help
ok "help works outside a repository" is "$RC" 0

# --- routing ------------------------------------------------------------------
c2_run "$R" repository info
ok "repository info alias: exit 0" is "$RC" 0
ok "repository info alias: same output" has "$OUT" "C2 INFO"

# --- sandbox -------------------------------------------------------------------
ok "sandbox: global config is the isolated one" \
    has "$(git config --global --show-origin --get user.name)" "$(basename "$C2_TEST_SANDBOX")"

finish
