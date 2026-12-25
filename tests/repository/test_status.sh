#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/repository/test_status.sh   (c2 status + the shared changes parser)
#
#   parser      lib/changes/files.sh fed with synthetic `git status -z` streams
#               (an NTFS checkout cannot create names with a tab, newline, quote
#               or backslash, so those names are tested through the stream)
#   consumers   the parser's other users: stage, unstage, diff
#   end-to-end  `c2.sh status` in temporary repositories (local remotes only,
#               no network), stdin closed, with a timeout
#   read-only   status must not change anything
# Everything happens in a temporary sandbox (tests/helpers.sh).
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
_skip=0

assert_ok() {
    local msg="${1:-}" code="${2:-0}"
    if ((code == 0)); then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (exit $code)" >&2
    ((_fail++)) || true
    return 1
}

c2_test_setup
trap c2_test_teardown EXIT
git config --global core.autocrlf false
git config --global core.safecrlf false

# --- small assertion helpers --------------------------------------------------
contains() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
eq() { [[ "$1" == "$2" ]]; }

expect() {
    local msg="$1"
    shift
    if "$@"; then
        assert_ok "$msg" 0
    else
        echo "      output was:" >&2
        printf '%s\n' "${OUT:-}${ERR:+$'\n'$ERR}${out:+$'\n'$out}" | sed 's/^/        /' >&2
        assert_ok "$msg" 1 || true
    fi
    return 0
}

skip() {
    echo "SKIP: $1" >&2
    ((_skip++)) || true
}

# checks_ok <output> <minimum "ok" lines>: an in-process script prints "ok name"
# or "BAD name: ..." per check; it passes when nothing is BAD and enough ran.
checks_ok() {
    local text="$1" min="$2" n=0
    n="$(grep -c '^ok ' <<<"$text" || true)"
    [[ "$text" != *BAD* ]] && ((n >= min))
}

run_timeout() {
    if command -v timeout >/dev/null 2>&1; then
        timeout 180 "$@"
    else
        "$@"
    fi
}

# Run c2.sh in a directory with stdin closed. Sets OUT (stdout), ERR (stderr), RC.
run_c2_in() {
    local dir="$1"
    shift
    local so="$C2_TEST_SANDBOX/stdout.txt" se="$C2_TEST_SANDBOX/stderr.txt"
    RC=0
    (cd "$dir" && run_timeout bash "$ROOT/c2.sh" "$@" </dev/null >"$so" 2>"$se") || RC=$?
    OUT="$(<"$so")"
    ERR="$(<"$se")"
}

# Every status output is collected so the suggested commands can be validated.
ALL_TEXT=""
st() {
    local dir="$1"
    shift
    run_c2_in "$dir" status "$@"
    ALL_TEXT+="$OUT"$'\n'
}

# Value of a "  Key   value" line of the default report.
kv() {
    local re=$'\n'"  $2 +([^"$'\n'"]*)"
    if [[ $'\n'"$1" =~ $re ]]; then printf '%s' "${BASH_REMATCH[1]}"; fi
}

JSON_TOOL=""
for _t in python3 python; do
    if command -v "$_t" >/dev/null 2>&1 \
        && [[ "$(printf '{"a": [1]}' | "$_t" -c 'import json,sys; print(json.load(sys.stdin)["a"][0])' 2>/dev/null)" == 1 ]]; then
        JSON_TOOL="$_t"
        break
    fi
done
json_valid() {
    if [[ -n "$JSON_TOOL" ]]; then
        printf '%s' "$1" | "$JSON_TOOL" -c 'import json,sys; json.load(sys.stdin)' >/dev/null 2>&1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$1" | jq -e . >/dev/null 2>&1
    else
        [[ "$1" == "{"* && "$1" == *"}" ]]
    fi
}
if [[ -z "$JSON_TOOL" ]] && ! command -v jq >/dev/null 2>&1; then
    echo "NOTE: no python or jq found; JSON output is only checked for its outline." >&2
fi

# --- fixtures ------------------------------------------------------------------
SB="$C2_TEST_SANDBOX"

new_repo() {
    local dir="$SB/$1"
    c2_test_make_repo "$dir"
    printf '%s' "$dir"
}

commit_file() { # <dir> <file> <content> [message]
    printf '%s\n' "$3" >"$1/$2"
    git -C "$1" add -- "$2"
    git -C "$1" commit -qm "${4:-add $2}"
}

# A repository with main and side diverged on f.txt, gone.txt and both.txt.
# Merging side into main gives UU f.txt, DU gone.txt, AA both.txt.
mk_conflict_base() {
    local d
    d="$(new_repo "$1")"
    printf 'base\n' >"$d/f.txt"
    printf 'base\n' >"$d/gone.txt"
    git -C "$d" add f.txt gone.txt
    git -C "$d" commit -qm base
    git -C "$d" checkout -q -b side
    printf 'side\n' >"$d/f.txt"
    printf 'side\n' >"$d/gone.txt"
    printf 'side\n' >"$d/both.txt"
    git -C "$d" add -A
    git -C "$d" commit -qm side
    git -C "$d" checkout -q main
    printf 'main\n' >"$d/f.txt"
    git -C "$d" rm -q gone.txt
    printf 'main\n' >"$d/both.txt"
    git -C "$d" add -A
    git -C "$d" commit -qm main
    printf '%s' "$d"
}

# A repository with a local bare remote. Sets PAIR_WORK, PAIR_BARE, PAIR_OTHER.
mk_pair() {
    local base="$SB/$1"
    mkdir -p "$base"
    PAIR_BARE="$base/origin.git"
    PAIR_WORK="$base/work"
    PAIR_OTHER="$base/other"
    git init -q --bare "$PAIR_BARE"
    c2_test_make_repo "$PAIR_WORK"
    git -C "$PAIR_WORK" remote add origin "$PAIR_BARE"
    git -C "$PAIR_WORK" push -q -u origin main 2>/dev/null
    git clone -q "$PAIR_BARE" "$PAIR_OTHER" 2>/dev/null
}

push_from_other() {
    printf 'more %s\n' "$RANDOM" >>"$PAIR_OTHER/o.txt"
    git -C "$PAIR_OTHER" add o.txt
    git -C "$PAIR_OTHER" commit -qm "other"
    git -C "$PAIR_OTHER" push -q origin main 2>/dev/null
}

# Everything status must not touch, in one comparable string.
snapshot() {
    local d="$1"
    {
        cksum <"$d/.git/index"
        git -C "$d" rev-parse HEAD 2>/dev/null || echo "no-head"
        git -C "$d" for-each-ref | cksum
        git -C "$d" config --local --list | cksum
        git -C "$d" ls-files -s -u | cksum
        for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG; do
            if [[ -e "$d/.git/$f" ]]; then echo "$f: $(cksum <"$d/.git/$f")"; fi
        done
        find "$d" -path "$d/.git" -prune -o -type f -exec cksum {} + 2>/dev/null | sort
        ls -A "$d" | sort
    }
}

# Run an in-process script (read from stdin) with the parser loaded.
inproc() {
    local dir="$1" f="$SB/inproc.$$.sh"
    {
        cat <<'PRE'
set -Eeuo pipefail
source "$ROOT/lib/core/common.sh"
c2_bootstrap
c2_load_module changes files
chk() { if [[ "$2" == "$3" ]]; then echo "ok $1"; else echo "BAD $1: got [$2] want [$3]"; fi; }
cd "$D"
PRE
        cat
    } >"$f"
    ROOT="$ROOT" D="$dir" bash --norc --noprofile "$f" 2>&1 || echo "BAD script exited $?"
}

# =============================================================================
# PARSER (synthetic streams)
# =============================================================================
test_parser_classification() {
    out="$(inproc "$SB" <<'EOF'
_c2_changes_parse_stream < <(printf '%s\0' ' M mod.txt' 'M  staged.txt' 'MM both.txt' 'A  added.txt' 'D  del-staged.txt' ' D del-work.txt' '?? untracked.txt')
chk kinds "${_C2_CHANGES_REC_KIND[*]}" "modified staged-modified staged+unstaged staged-new staged-deleted deleted new"
chk counts "$_C2_CHANGES_N_STAGED/$_C2_CHANGES_N_UNSTAGED/$_C2_CHANGES_N_UNTRACKED/$_C2_CHANGES_N_CONFLICTS/$_C2_CHANGES_N_UNIQUE" "4/3/1/0/7"
_c2_changes_parse_stream < <(printf '%s\0' 'MM only-once.txt')
chk mm-once "$_C2_CHANGES_N_UNIQUE" 1
_c2_changes_parse_stream < <(printf '%s\0' 'AM new-then-edited.txt')
chk am-kind "${_C2_CHANGES_REC_KIND[0]}" staged+unstaged
_c2_changes_parse_stream < <(printf '%s\0' ' T type.txt' 'T  type2.txt' ' A intent.txt')
chk typechange "${_C2_CHANGES_REC_KIND[*]}" "typechange staged-typechange added"
_c2_changes_parse_stream < <(printf '%s\0' '!! ignored.txt' '?? kept.txt')
chk ignored-skipped "${#_C2_CHANGES_REC_XY[@]}" 1
EOF
)"
    expect "parser: XY classification, counts, MM counted once, ignored skipped" checks_ok "$out" 6
}

test_parser_rename_copy() {
    out="$(inproc "$SB" <<'EOF'
_c2_changes_parse_stream < <(printf '%s\0' 'R  new name.txt' 'old name.txt' ' M after.txt')
chk n "${#_C2_CHANGES_REC_XY[@]}" 2
chk path "${_C2_CHANGES_REC_PATH[0]}" "new name.txt"
chk orig "${_C2_CHANGES_REC_ORIG[0]}" "old name.txt"
chk next "${_C2_CHANGES_REC_PATH[1]}" "after.txt"
chk kind "${_C2_CHANGES_REC_KIND[0]}" staged-renamed
chk counts "$_C2_CHANGES_N_STAGED/$_C2_CHANGES_N_UNSTAGED/$_C2_CHANGES_N_UNIQUE" "1/1/2"
_c2_changes_parse_stream < <(printf '%s\0' 'RM to.txt' 'from.txt')
chk rm-kind "${_C2_CHANGES_REC_KIND[0]}" staged+unstaged
chk rm-counts "$_C2_CHANGES_N_STAGED/$_C2_CHANGES_N_UNSTAGED/$_C2_CHANGES_N_UNIQUE" "1/1/1"
_c2_changes_parse_stream < <(printf '%s\0' 'C  copy.txt' 'src.txt' '?? z')
chk copy-kind "${_C2_CHANGES_REC_KIND[0]}" staged-copied
chk copy-orig "${_C2_CHANGES_REC_ORIG[0]}" src.txt
chk copy-n "${#_C2_CHANGES_REC_XY[@]}" 2
_c2_changes_parse_stream < <(printf '%s\0' ' R wt-rename.txt' 'wt-old.txt')
chk wt-rename-orig "${_C2_CHANGES_REC_ORIG[0]}" wt-old.txt
# the source record is consumed even when it looks like a status entry
_c2_changes_parse_stream < <(printf '%s\0' 'R  b' ' M fake' ' M c')
chk lookalike-n "${#_C2_CHANGES_REC_XY[@]}" 2
chk lookalike-orig "${_C2_CHANGES_REC_ORIG[0]}" " M fake"
EOF
)"
    expect "parser: rename and copy consume two records and keep both paths" checks_ok "$out" 14
}

test_parser_conflicts() {
    out="$(inproc "$SB" <<'EOF'
for xy in DD AU UD UA DU AA UU; do
    _c2_changes_parse_stream < <(printf '%s\0' "$xy f.txt")
    chk "conflict-$xy" "${_C2_CHANGES_REC_KIND[0]}/$_C2_CHANGES_N_CONFLICTS/$_C2_CHANGES_N_STAGED/$_C2_CHANGES_N_UNSTAGED" "conflict/1/0/0"
done
chk type-UU "$(_c2_changes_conflict_type UU)" both-modified
chk type-AA "$(_c2_changes_conflict_type AA)" both-added
chk type-DD "$(_c2_changes_conflict_type DD)" both-deleted
chk type-AU "$(_c2_changes_conflict_type AU)" added-by-us
chk type-UA "$(_c2_changes_conflict_type UA)" added-by-them
chk type-DU "$(_c2_changes_conflict_type DU)" deleted-by-us
chk type-UD "$(_c2_changes_conflict_type UD)" deleted-by-them
for xy in 'MM' 'A ' 'M ' ' M' ' D' 'D ' '??' 'AM' 'R ' 'AD' 'DM'; do
    if _c2_changes_is_unmerged "$xy"; then echo "BAD not-unmerged-$xy"; else echo "ok not-unmerged-$xy"; fi
done
EOF
)"
    expect "parser: all seven unmerged states classified from the two columns" checks_ok "$out" 25
}

test_parser_unusual_names() {
    local d="$SB/pwn"
    mkdir -p "$d"
    out="$(inproc "$d" <<'EOF'
nl=$'line1\nline2'
tab=$'a\tb'
names=("$nl" "$tab" 'q"uote' 'back\slash' '-dash' 'sp ace' 'ünï.txt' '*star' '$(touch pwned)' ';touch pwned2' "it's" '`touch pwned3`')
args=()
for n in "${names[@]}"; do args+=("?? $n"); done
_c2_changes_parse_stream < <(printf '%s\0' "${args[@]}")
chk count "${#_C2_CHANGES_REC_PATH[@]}" "${#names[@]}"
i=0
for n in "${names[@]}"; do
    chk "name-$i" "${_C2_CHANGES_REC_PATH[$i]}" "$n"
    i=$((i + 1))
done
chk untracked-count "$_C2_CHANGES_N_UNTRACKED" "${#names[@]}"
if [[ -e pwned || -e pwned2 || -e pwned3 ]]; then echo "BAD names were executed"; else echo "ok nothing executed"; fi
# a rename whose names carry newline/tab/leading dash
_c2_changes_parse_stream < <(printf '%s\0' "R  -to"$'\n'"x" $'-from\tx')
chk rename-odd "${_C2_CHANGES_REC_PATH[0]}|${_C2_CHANGES_REC_ORIG[0]}" "-to"$'\n'"x|-from"$'\t'"x"
# sentinel look-alikes are file names, the real sentinel is the last record
_c2_changes_parse_stream < <(printf '%s\0' '?? @@c2-status-rc=9' ' M x' 'R  r' '@@c2-status-rc=7' '@@c2-status-rc=0')
chk sentinel-n "${#_C2_CHANGES_REC_XY[@]}" 3
chk sentinel-name "${_C2_CHANGES_REC_PATH[0]}" "@@c2-status-rc=9"
chk sentinel-orig "${_C2_CHANGES_REC_ORIG[2]}" "@@c2-status-rc=7"
chk sentinel-rc "$_C2_CHANGES_STATUS_RC" 0
_c2_changes_parse_stream < <(printf '%s\0' ' M x' '@@c2-status-rc=128')
chk failing-rc "$_C2_CHANGES_STATUS_RC" 128
EOF
)"
    expect "parser: unusual file names are exact and never executed" checks_ok "$out" 21
}

test_parser_header() {
    out="$(inproc "$SB" <<'EOF'
hdr() {
    _c2_changes_parse_stream < <(printf '%s\0' "## $1")
    echo "$_C2_CHANGES_BRANCH|$_C2_CHANGES_DETACHED|$_C2_CHANGES_INITIAL|$_C2_CHANGES_UPSTREAM|$_C2_CHANGES_UPSTREAM_GONE|$_C2_CHANGES_AHEAD|$_C2_CHANGES_BEHIND"
}
chk plain "$(hdr 'main')" 'main|false|false||false||'
chk in-sync "$(hdr 'main...origin/main')" 'main|false|false|origin/main|false|0|0'
chk ahead "$(hdr 'feat/x...origin/feat/x [ahead 2]')" 'feat/x|false|false|origin/feat/x|false|2|0'
chk behind "$(hdr 'main...origin/main [behind 3]')" 'main|false|false|origin/main|false|0|3'
chk diverged "$(hdr 'main...origin/main [ahead 2, behind 3]')" 'main|false|false|origin/main|false|2|3'
chk gone "$(hdr 'main...origin/main [gone]')" 'main|false|false|origin/main|true||'
chk detached "$(hdr 'HEAD (no branch)')" '|true|false||false||'
chk initial "$(hdr 'No commits yet on main')" 'main|false|true||false||'
chk initial-old "$(hdr 'Initial commit on master')" 'master|false|true||false||'
EOF
)"
    expect "parser: every branch header shape" checks_ok "$out" 9
}

test_parser_relativize() {
    out="$(inproc "$SB" <<'EOF'
_C2_CHANGES_PREFIX="src/lib/"
_c2_changes_parse_stream < <(printf '%s\0' '?? src/lib/a.txt' '?? src/b.txt' '?? z.txt' '?? src/lib/deep/c.txt' '?? src/lib/')
chk rel-here "${_C2_CHANGES_REC_PATH[0]}" "a.txt"
chk rel-up1 "${_C2_CHANGES_REC_PATH[1]}" "../b.txt"
chk rel-up2 "${_C2_CHANGES_REC_PATH[2]}" "../../z.txt"
chk rel-down "${_C2_CHANGES_REC_PATH[3]}" "deep/c.txt"
chk rel-dot "${_C2_CHANGES_REC_PATH[4]}" "."
chk rpath-root-relative "${_C2_CHANGES_REC_RPATH[1]}" "src/b.txt"
EOF
)"
    expect "parser: root-relative paths become cwd-relative, root-relative kept" checks_ok "$out" 6
}

test_parser_predicates() {
    out="$(inproc "$SB" <<'EOF'
p() { if "$@"; then echo true; else echo false; fi; }
chk idx-M "$(p _c2_changes_has_index 'M ')" true
chk idx-wt "$(p _c2_changes_has_index ' M')" false
chk idx-untracked "$(p _c2_changes_has_index '??')" false
chk idx-conflict "$(p _c2_changes_has_index 'UU')" false
chk wt-M "$(p _c2_changes_has_worktree ' M')" true
chk wt-idx "$(p _c2_changes_has_worktree 'M ')" false
chk wt-untracked "$(p _c2_changes_has_worktree '??')" false
chk wt-conflict "$(p _c2_changes_has_worktree 'AA')" false
chk wt-MM "$(p _c2_changes_has_worktree 'MM')" true
EOF
)"
    expect "parser: index/worktree predicates exclude conflicts and untracked" checks_ok "$out" 9
}

# =============================================================================
# PARSER (real git)
# =============================================================================
test_parser_real_rename_and_subdir() {
    local d
    d="$(new_repo parser_real)"
    mkdir -p "$d/sub/deep"
    commit_file "$d" "old.txt" "rename me"
    commit_file "$d" "sub/in-sub.txt" "x"
    git -C "$d" mv old.txt "new name.txt"
    printf 'changed\n' >>"$d/sub/in-sub.txt"
    printf 'new\n' >"$d/sub/deep/untracked.txt"
    out="$(inproc "$d/sub" <<'EOF'
_c2_changes_collect
chk rc "$_C2_CHANGES_STATUS_RC" 0
chk n "${#_C2_CHANGES_REC_XY[@]}" 3
all="${_C2_CHANGES_REC_XY[*]}|${_C2_CHANGES_REC_PATH[*]}"
case "$all" in *"R "*) echo "ok has-rename" ;; *) echo "BAD no rename: $all" ;; esac
case "$all" in *"../new name.txt"*) echo "ok rename-dest-relative" ;; *) echo "BAD dest: $all" ;; esac
case "$all" in *"in-sub.txt"*) echo "ok sub-file" ;; *) echo "BAD sub-file: $all" ;; esac
case "$all" in *"deep/"*) echo "ok untracked-dir" ;; *) echo "BAD untracked: $all" ;; esac
_c2_changes_refresh_worktree
git add -- "${_C2_CHANGES_FILES[@]}"
rest="$(git status --porcelain | grep -v '^[AMDRC]  *' || true)"
chk all-staged-via-list "$rest" ""
EOF
)"
    expect "parser: real rename from a sub-folder; listed paths are usable from there" checks_ok "$out" 7
    expect "parser: after staging the list the rename is still a single R entry" eq "$(git -C "$d" status --porcelain | grep -c '^R' || true)" 1
}

test_parser_real_conflicts() {
    local d
    d="$(mk_conflict_base parser_conflict)"
    git -C "$d" merge side >/dev/null 2>&1 || true
    out="$(inproc "$d" <<'EOF'
_c2_changes_collect
chk conflicts "$_C2_CHANGES_N_CONFLICTS" 3
chk staged "$_C2_CHANGES_N_STAGED" 0
chk unstaged "$_C2_CHANGES_N_UNSTAGED" 0
chk xys "${_C2_CHANGES_REC_XY[*]}" "AA UU DU"
_c2_changes_refresh_unstaged
chk unstaged-list-excludes-conflicts "${#_C2_CHANGES_FILES[@]}" 0
_c2_changes_refresh_staged
chk staged-list-excludes-conflicts "${#_C2_CHANGES_FILES[@]}" 0
_c2_changes_refresh_worktree
chk worktree-list-has-conflicts "${#_C2_CHANGES_FILES[@]}" 3
chk conflict-kind "${_C2_CHANGES_KINDS[0]}" conflict
EOF
)"
    expect "parser: real merge conflicts (UU, DU, AA) are conflicts only" checks_ok "$out" 8
}

test_parser_real_copy() {
    local d
    d="$(new_repo parser_copy)"
    # Copy detection needs a sizeable file and an unchanged source.
    for i in $(seq 1 40); do printf 'line number %s of the original file\n' "$i"; done >"$d/orig.txt"
    git -C "$d" add orig.txt
    git -C "$d" commit -qm orig
    cp "$d/orig.txt" "$d/copy.txt"
    printf 'tail\n' >>"$d/copy.txt"
    git -C "$d" add copy.txt
    git config --global status.renames copies
    local raw
    raw="$(git -C "$d" status --porcelain 2>/dev/null || true)"
    if [[ "$raw" != "C "* ]]; then
        git config --global --unset status.renames || true
        skip "this Git does not report a copy (C ) here; copy covered by synthetic stream"
        return 0
    fi
    out="$(inproc "$d" <<'EOF'
_c2_changes_collect
chk n "${#_C2_CHANGES_REC_XY[@]}" 1
chk xy "${_C2_CHANGES_REC_XY[0]}" "C "
chk path "${_C2_CHANGES_REC_PATH[0]}" copy.txt
chk orig "${_C2_CHANGES_REC_ORIG[0]}" orig.txt
chk kind "${_C2_CHANGES_REC_KIND[0]}" staged-copied
EOF
)"
    git config --global --unset status.renames || true
    expect "parser: a real Git copy record (C ) keeps both paths" checks_ok "$out" 5
}

# =============================================================================
# CONSUMERS: stage / unstage / diff
# =============================================================================
test_consumer_unstage_list_for_rename() {
    local d
    d="$(new_repo cons_rename)"
    commit_file "$d" "old.txt" "x"
    git -C "$d" mv old.txt "new name.txt"
    out="$(inproc "$d" <<'EOF'
_c2_changes_refresh_staged
chk n "${#_C2_CHANGES_FILES[@]}" 2
chk kinds "${_C2_CHANGES_KINDS[*]}" "staged-renamed staged-renamed-from"
git restore --staged -- "${_C2_CHANGES_FILES[@]}"
if git diff --cached --quiet; then echo "ok index-empty-after-unstage"; else echo "BAD index still has changes"; fi
EOF
)"
    expect "unstage list: a rename lists destination and source; unstaging both empties the index" checks_ok "$out" 3
    expect "the renamed file is back where it started (old.txt tracked, new untracked)" eq "$(git -C "$d" status --porcelain)" "$(printf ' D old.txt\n?? "new name.txt"')"
}

test_consumer_unstage_unstaged_lists() {
    local d
    d="$(new_repo cons_unstaged)"
    commit_file "$d" "a.txt" "a"
    commit_file "$d" "b.txt" "b"
    printf 'a2\n' >>"$d/a.txt"
    printf 'b2\n' >>"$d/b.txt"
    git -C "$d" add b.txt
    printf 'b3\n' >>"$d/b.txt"
    printf 'u\n' >"$d/u.txt"
    out="$(inproc "$d" <<'EOF'
_c2_changes_refresh_unstaged
chk unstaged "${_C2_CHANGES_FILES[*]}" "a.txt b.txt"
_c2_changes_refresh_staged
chk staged "${_C2_CHANGES_FILES[*]}" "b.txt"
_c2_changes_refresh_worktree
chk worktree "${_C2_CHANGES_FILES[*]}" "a.txt b.txt u.txt"
EOF
)"
    expect "lists: unstaged excludes untracked; MM is in both lists; worktree has all" checks_ok "$out" 3
}

test_consumer_commands_with_odd_names() {
    local d name
    d="$(new_repo cons_names)"
    commit_file "$d" "space name.txt" "v1"
    commit_file "$d" "-dash.txt" "v1"
    commit_file "$d" "ünï.txt" "v1"
    for name in "space name.txt" "-dash.txt" "ünï.txt"; do
        printf 'v2\n' >"$d/$name"
    done

    run_c2_in "$d" diff -- "space name.txt"
    expect "diff -- 'space name.txt' succeeds and shows the change" eq "$RC/$(contains "$OUT$ERR" '+v2' && echo y)" "0/y"
    run_c2_in "$d" diff -- "-dash.txt"
    expect "diff -- '-dash.txt' (leading dash) shows the change" eq "$RC/$(contains "$OUT$ERR" '+v2' && echo y)" "0/y"

    run_c2_in "$d" stage -- "space name.txt" "-dash.txt" "ünï.txt"
    expect "stage handles space, leading dash and unicode names (exit 0)" eq "$RC" 0
    expect "all three were staged" eq "$(git -C "$d" -c core.quotepath=off diff --cached --name-only | sort | tr '\n' '|')" "-dash.txt|space name.txt|ünï.txt|"

    run_c2_in "$d" diff --staged
    expect "diff --staged shows the staged change" eq "$RC/$(contains "$OUT$ERR" '+v2' && echo y)" "0/y"

    run_c2_in "$d" unstage --all
    expect "unstage --all succeeds" eq "$RC" 0
    expect "nothing staged afterwards" eq "$(git -C "$d" diff --cached --name-only)" ""
    expect "worktree edits survive unstage" eq "$(<"$d/space name.txt")" "v2"
}

test_consumer_stage_resolves_conflict() {
    local d
    d="$(mk_conflict_base cons_conflict)"
    git -C "$d" merge side >/dev/null 2>&1 || true
    printf 'resolved\n' >"$d/f.txt"
    run_c2_in "$d" stage f.txt
    expect "stage <conflicted path> exits 0" eq "$RC" 0
    expect "the path is marked resolved (no unmerged entries for it)" eq "$(git -C "$d" ls-files -u -- f.txt | wc -l | tr -d ' ')" 0
    expect "the other conflicts are left alone" eq "$(git -C "$d" ls-files -u | cut -f2 | sort -u | tr '\n' ' ')" "both.txt gone.txt "
    st "$d" -s
    expect "status short shows the resolved file as staged and the rest as conflicts" eq "$OUT" "$(printf 'AA both.txt\nM  f.txt\nDU gone.txt')"
}

test_consumer_unstage_with_conflicts_is_safe() {
    local d before after
    d="$(mk_conflict_base cons_unstage_conf)"
    git -C "$d" merge side >/dev/null 2>&1 || true
    before="$(snapshot "$d")"
    run_c2_in "$d" unstage --all
    after="$(snapshot "$d")"
    # Git itself refuses `git restore --staged` over unmerged paths; C2 must
    # report that as a Git error and must not change the repository.
    expect "unstage --all during a conflict fails with the Git error code (5), not a crash" eq "$RC" 5
    expect "and leaves the repository untouched" eq "$before" "$after"
}

# =============================================================================
# STATUS: end to end
# =============================================================================
test_e2e_args() {
    local d
    d="$(new_repo args)"
    run_c2_in "$d" status --help
    expect "--help exits 0, prints usage on stdout" eq "$RC/$(contains "$OUT" 'Usage:' && contains "$OUT" '--json' && contains "$OUT" '--long' && echo y)" "0/y"
    run_c2_in "$d" status -h
    expect "-h exits 0" eq "$RC" 0
    run_c2_in "$d" status --bogus
    expect "unknown option exits 2" eq "$RC" 2
    expect "unknown option names the option on stderr" contains "$ERR" "--bogus"
    expect "unknown option prints nothing on stdout" eq "$OUT" ""
    run_c2_in "$d" status extra
    expect "positional argument exits 2" eq "$RC" 2
    run_c2_in "$d" status --long --short
    expect "--long with --short exits 2" eq "$RC" 2
    run_c2_in "$d" status --json -s
    expect "--json with -s exits 2" eq "$RC" 2
    run_c2_in "$d" status -- x
    expect "'-- x' exits 2" eq "$RC" 2
    run_c2_in "$d" status --
    expect "a bare '--' is accepted" eq "$RC" 0
    run_c2_in "$d" status -s -s
    expect "repeating the same mode is accepted" eq "$RC" 0
}

test_e2e_clean() {
    local d
    d="$(new_repo clean)"
    st "$d" --long
    expect "clean: exit 0, empty stderr" eq "$RC/$ERR" "0/"
    expect "clean: says the working tree is clean" contains "$OUT" "Working tree clean"
    expect "clean: all counts are zero" eq "$(kv "$OUT" Staged)|$(kv "$OUT" Unstaged)|$(kv "$OUT" Untracked)|$(kv "$OUT" Conflicts)" "0 paths|0 paths|0 paths|0 paths"
    expect "clean: sections REPOSITORY, CHANGES and NEXT ACTIONS" eq "$(contains "$OUT" REPOSITORY && contains "$OUT" CHANGES && contains "$OUT" 'NEXT ACTIONS' && echo y)" y
    expect "clean: branch is main" eq "$(kv "$OUT" Branch)" main
    expect "clean: no FILES section" lacks "$OUT" "FILES"
    st "$d" -s
    expect "clean: short output is empty" eq "$RC/$OUT" "0/"
    st "$d" --json
    expect "clean: JSON valid" json_valid "$OUT"
    expect "clean: JSON clean=true, no files" eq "$(contains "$OUT" '"clean": true' && contains "$OUT" '"files": []' && echo y)" y
}

# The default output: one line, the files in everyday words, what to do next.
test_e2e_simple() {
    local d w
    first() { printf '%s' "${OUT%%$'\n'*}"; }
    export LC_ALL=C.UTF-8

    d="$(new_repo s_clean)"
    st "$d"
    expect "simple: clean without a remote is one line" eq "$RC/$ERR/$OUT" "0//On main  ·  nothing to save"
    printf 'x\n' >>"$d/README.md"
    printf 'x\n' >"$d/n.txt"
    st "$d"
    expect "simple: line, files and next steps" eq "$OUT" "$(printf '%s\n' 'On main  ·  2 changes to save' '' \
        '  changed   README.md' '  new       n.txt' '' 'Next:' \
        '  c2 save                Save your work' '  c2 diff                See what changed inside the files')"
    git -C "$d" add n.txt
    printf 'y\n' >>"$d/n.txt"
    st "$d"
    expect "simple: prepared and other changes in two groups" contains "$OUT" "$(printf '%s\n' 'Prepared for the next save:' \
        '  new       n.txt' '' 'Other changes:' '  changed   README.md' '  changed   n.txt')"
    git -C "$d" add -A
    st "$d"
    expect "simple: everything prepared is one list" lacks "$OUT" "Prepared"
    git -C "$d" commit -qm x
    git -C "$d" mv n.txt m.txt
    st "$d"
    expect "simple: rename" contains "$OUT" "renamed   n.txt -> m.txt"

    git init -q "$SB/s_empty"
    st "$SB/s_empty"
    expect "simple: no commits yet" contains "$OUT" "No commits yet."

    mk_pair s_pair
    w="$PAIR_WORK"
    st "$w"
    expect "simple: in sync suggests nothing" eq "$OUT" "On main  ·  nothing to save"
    commit_file "$w" l.txt l
    st "$w"
    expect "simple: to send" eq "$(first)" "On main  ·  nothing to save  ·  1 commit to send"
    expect "simple: suggests sync" contains "$OUT" "c2 sync                Send your commits"
    push_from_other
    push_from_other
    git -C "$w" fetch -q
    st "$w"
    expect "simple: to send and to get" contains "$(first)" "1 commit to send  ·  2 commits to get"
    git -C "$w" switch -q -c feat
    st "$w"
    expect "simple: not published" contains "$OUT" "not published yet"
    expect "simple: suggests push" contains "$OUT" "c2 push"
    git -C "$w" checkout -q --detach
    st "$w"
    expect "simple: detached" contains "$OUT" "Not on a branch (at $(git -C "$w" rev-parse --short HEAD))"
    expect "simple: detached suggests a branch" contains "$OUT" "c2 branch create"

    d="$(mk_conflict_base s_conflict)"
    git -C "$d" merge side >/dev/null 2>&1 || true
    st "$d"
    expect "simple: conflict line" eq "$(first)" "On main  ·  unfinished merge  ·  3 files in conflict"
    expect "simple: conflict guide and cancel" eq "$(contains "$OUT" 'c2 merge conflicts' && contains "$OUT" 'c2 merge abort' && echo y)" y
    expect "simple: conflict does not suggest saving" lacks "$OUT" "c2 save"
    git -C "$d" add -A
    st "$d"
    expect "simple: solved, so finish it" contains "$OUT" "c2 merge continue"
    export LC_ALL=C
    st "$d"
    expect "simple: plain ASCII without UTF-8" eq "$(first)" "On main  -  unfinished merge  -  $(git -C "$d" status --porcelain | grep -c .) changes to save"
    unset LC_ALL
}

make_dirty_repo() { # <name> -> prints dir
    local d
    d="$(new_repo "$1")"
    for f in mod.txt stagedmod.txt both.txt del.txt; do printf 'base\n' >"$d/$f"; done
    git -C "$d" add -A
    git -C "$d" commit -qm base
    printf 'x\n' >>"$d/mod.txt"
    printf 'x\n' >>"$d/stagedmod.txt"
    printf 'x\n' >>"$d/both.txt"
    git -C "$d" add stagedmod.txt both.txt
    printf 'y\n' >"$d/added.txt"
    git -C "$d" add added.txt
    printf 'y\n' >>"$d/both.txt"
    rm "$d/del.txt"
    printf 'u\n' >"$d/untracked.txt"
    printf '%s' "$d"
}

test_e2e_dirty() {
    local d
    d="$(make_dirty_repo dirty)"
    st "$d" --long
    expect "dirty: exit 0, empty stderr" eq "$RC/$ERR" "0/"
    expect "dirty: staged 3 (MM counted in staged and unstaged)" eq "$(kv "$OUT" Staged)" "3 paths"
    expect "dirty: unstaged 3" eq "$(kv "$OUT" Unstaged)" "3 paths"
    expect "dirty: untracked 1 (singular)" eq "$(kv "$OUT" Untracked)" "1 path"
    expect "dirty: conflicts 0" eq "$(kv "$OUT" Conflicts)" "0 paths"
    expect "dirty: FILES lists the labelled kinds" eq "$(contains "$OUT" '[staged+unstaged]' && contains "$OUT" '[staged-new]' && contains "$OUT" '[staged-modified]' && contains "$OUT" '[deleted]' && contains "$OUT" '[modified]' && contains "$OUT" '[new]' && echo y)" y
    expect "dirty: suggests c2 save" contains "$OUT" 'c2 save'
    expect "dirty: does not claim the tree is clean" lacks "$OUT" "Working tree clean"

    st "$d" -s
    expect "dirty short: git-like XY lines, git order" eq "$OUT" "$(printf 'A  added.txt\nMM both.txt\n D del.txt\n M mod.txt\nM  stagedmod.txt\n?? untracked.txt')"
    expect "dirty short: identical to git status --short" eq "$OUT" "$(git -C "$d" status --short)"
    expect "dirty short: no headings on stdout" lacks "$OUT" "REPOSITORY"

    st "$d" --long
    expect "dirty long: exit 0" eq "$RC" 0
    expect "dirty long: extended fields and git status" eq "$(contains "$OUT" 'Full commit' && contains "$OUT" 'GIT STATUS' && contains "$OUT" 'On branch main' && echo y)" y
    expect "dirty long: same counts as default" eq "$(kv "$OUT" Staged)|$(kv "$OUT" Unstaged)" "3 paths|3 paths"

    st "$d" --json
    expect "dirty json: valid" json_valid "$OUT"
    expect "dirty json: counts" eq "$(contains "$OUT" '"staged": 3' && contains "$OUT" '"unstaged": 3' && contains "$OUT" '"untracked": 1' && contains "$OUT" '"conflicts": 0' && contains "$OUT" '"unique_paths": 6' && contains "$OUT" '"clean": false' && echo y)" y
    expect "dirty json: stderr empty, JSON only on stdout" eq "$RC/$ERR/${OUT:0:1}/${OUT: -1}" "0//{/}"
}

test_e2e_rename() {
    local d
    d="$(new_repo rename)"
    commit_file "$d" "old name.txt" "content"
    git -C "$d" mv "old name.txt" "new name.txt"
    st "$d" --long
    expect "rename: shown as old -> new" contains "$OUT" "old name.txt -> new name.txt"
    expect "rename: one staged path" eq "$(kv "$OUT" Staged)" "1 path"
    st "$d" -s
    expect "rename short matches git" eq "$OUT" "$(git -C "$d" status --short | sed 's/"//g')"
    expect "rename short format 'R  old -> new'" eq "$OUT" "R  old name.txt -> new name.txt"
    st "$d" --json
    expect "rename json: valid" json_valid "$OUT"
    expect "rename json: path, orig_path and kind" eq "$(contains "$OUT" '"path": "new name.txt"' && contains "$OUT" '"orig_path": "old name.txt"' && contains "$OUT" '"kind": "staged-renamed"' && echo y)" y
    expect "rename json: unique_paths is 1" contains "$OUT" '"unique_paths": 1'
}

test_e2e_conflicts() {
    local d before after
    d="$(mk_conflict_base conflict)"
    git -C "$d" merge side >/dev/null 2>&1 || true
    before="$(snapshot "$d")"
    st "$d" --long
    expect "conflict: exit 0 (a conflict is a state, not an error)" eq "$RC/$ERR" "0/"
    expect "conflict: 3 conflicts, none counted as staged/unstaged" eq "$(kv "$OUT" Conflicts)|$(kv "$OUT" Staged)|$(kv "$OUT" Unstaged)" "3 paths|0 paths|0 paths"
    expect "conflict: operation is merge" eq "$(kv "$OUT" Operation)" "merge in progress"
    expect "conflict: files labelled conflict" eq "$(contains "$OUT" '[conflict]' && echo y)" y
    expect "conflict: explains how to resolve" eq "$(contains "$OUT" 'CONFLICTS' && contains "$OUT" 'c2 stage <path>' && contains "$OUT" 'git merge --continue' && contains "$OUT" 'git merge --abort' && echo y)" y
    expect "conflict: does not suggest saving" lacks "$OUT" "c2 save"
    st "$d" -s
    expect "conflict short: UU/DU/AA like git" eq "$OUT" "$(git -C "$d" status --short)"
    st "$d" --json
    expect "conflict json: valid" json_valid "$OUT"
    expect "conflict json: conflict types from the two columns" eq "$(contains "$OUT" '"conflict_type": "both-modified"' && contains "$OUT" '"conflict_type": "deleted-by-us"' && contains "$OUT" '"conflict_type": "both-added"' && echo y)" y
    expect "conflict json: merge operation true" contains "$OUT" '"merge": true'
    after="$(snapshot "$d")"
    expect "conflict: status did not resolve, stage, abort or rewrite anything" eq "$before" "$after"
    expect "conflict: MERGE_HEAD is still there" test -f "$d/.git/MERGE_HEAD"
}

test_e2e_detached() {
    local d sha short
    d="$(new_repo detached)"
    commit_file "$d" "two.txt" "2"
    sha="$(git -C "$d" rev-parse HEAD)"
    short="$(git -C "$d" rev-parse --short HEAD)"
    git -C "$d" checkout -q --detach
    st "$d" --long
    expect "detached: exit 0" eq "$RC/$ERR" "0/"
    expect "detached: says detached" contains "$OUT" "Detached"
    expect "detached: shows the commit" eq "$(kv "$OUT" Commit)" "$short"
    expect "detached: relation unknown, not an error" contains "$OUT" "Unknown (HEAD is detached)"
    st "$d" --long
    expect "detached long: full commit" contains "$OUT" "$sha"
    st "$d" --json
    expect "detached json: valid" json_valid "$OUT"
    expect "detached json: detached true, head and branch null" eq "$(contains "$OUT" '"detached": true' && contains "$OUT" "\"head\": \"$sha\"" && contains "$OUT" '"branch": null' && echo y)" y
}

test_e2e_no_upstream() {
    local d
    d="$(new_repo noup)"
    st "$d" --long
    expect "no upstream: exit 0 and no error output" eq "$RC/$ERR" "0/"
    expect "no upstream: clear state" eq "$(kv "$OUT" Upstream)" "Not configured"
    expect "no upstream: relation unknown (never 0)" contains "$OUT" "Unknown (no upstream configured)"
    expect "no upstream: no push suggestion" lacks "$OUT" "push"
    st "$d" --json
    expect "no upstream json: valid" json_valid "$OUT"
    expect "no upstream json: counts null, not 0" eq "$(contains "$OUT" '"configured": false' && contains "$OUT" '"ahead": null' && contains "$OUT" '"behind": null' && contains "$OUT" '"counts_available": false' && echo y)" y
}

test_e2e_initial_commit() {
    local d="$SB/initial"
    git init -q "$d"
    st "$d" --long
    expect "initial: exit 0" eq "$RC/$ERR" "0/"
    expect "initial: branch shown, no commit yet" eq "$(kv "$OUT" Branch)" main
    expect "initial: commit explained" contains "$OUT" "none yet (no commits on this branch)"
    printf 'a\n' >"$d/a.txt"
    git -C "$d" add a.txt
    st "$d" -s
    expect "initial short: staged new file" eq "$OUT" "A  a.txt"
    st "$d" --json
    expect "initial json: valid" json_valid "$OUT"
    expect "initial json: has_initial_commit false, head null" eq "$(contains "$OUT" '"has_initial_commit": false' && contains "$OUT" '"head": null' && echo y)" y
}

test_e2e_ahead_behind() {
    mk_pair ab
    local w="$PAIR_WORK"
    st "$w" --long
    expect "in sync: up to date" eq "$(kv "$OUT" Relation)|$(kv "$OUT" Upstream)" "Up to date|origin/main"

    commit_file "$w" "local.txt" "l" "local"
    st "$w" --long
    expect "ahead: Ahead 1, behind 0" eq "$(kv "$OUT" Relation)" "Ahead 1, behind 0"
    st "$w" --json
    expect "ahead json: valid and counts" eq "$(json_valid "$OUT" && contains "$OUT" '"ahead": 1' && contains "$OUT" '"behind": 0' && contains "$OUT" '"relation": "ahead"' && echo y)" y

    git -C "$w" reset -q --hard origin/main
    push_from_other
    st "$w" --long
    expect "status does not fetch: remote moved but status still says up to date" eq "$(kv "$OUT" Relation)" "Up to date"
    expect "status did not create FETCH_HEAD" test ! -e "$w/.git/FETCH_HEAD"
    git -C "$w" fetch -q origin
    st "$w" --long
    expect "behind (after a manual fetch): Ahead 0, behind 1" eq "$(kv "$OUT" Relation)" "Ahead 0, behind 1"
    st "$w" --json
    expect "behind json" eq "$(json_valid "$OUT" && contains "$OUT" '"behind": 1' && contains "$OUT" '"relation": "behind"' && echo y)" y

    commit_file "$w" "diverge.txt" "d" "diverge"
    st "$w" --long
    expect "diverged: both counts, flagged" eq "$(kv "$OUT" Relation)" "Ahead 1, behind 1 (diverged)"
    st "$w" --json
    expect "diverged json" eq "$(json_valid "$OUT" && contains "$OUT" '"relation": "diverged"' && echo y)" y
    expect "diverged: no push suggestion" lacks "$OUT" "c2 push"
}

test_e2e_upstream_gone() {
    mk_pair gone
    local w="$PAIR_WORK"
    git -C "$w" checkout -q -b feat
    git -C "$w" push -q -u origin feat 2>/dev/null
    git -C "$PAIR_OTHER" fetch -q origin
    git -C "$PAIR_OTHER" push -q origin --delete feat 2>/dev/null
    git -C "$w" fetch -q --prune origin
    st "$w" --long
    expect "upstream gone: exit 0, explained" eq "$RC/$(contains "$OUT" 'no longer exists' && echo y)" "0/y"
    st "$w" --json
    expect "upstream gone json: valid, gone true, counts null" eq "$(json_valid "$OUT" && contains "$OUT" '"gone": true' && contains "$OUT" '"ahead": null' && echo y)" y
}

# Merge, rebase, cherry-pick, revert and bisect: each is detected, reported and
# left exactly as it was.
op_check() { # <label> <dir> <json key> <other keys...>
    local label="$1" d="$2" key="$3" other before after k ok=y
    shift 3
    before="$(snapshot "$d")"
    st "$d" --json
    expect "$label: JSON valid" json_valid "$OUT"
    contains "$OUT" "\"$key\": true" || ok=n
    for k in "$@"; do contains "$OUT" "\"$k\": false" || ok=n; done
    expect "$label: only $key is reported" eq "$ok" y
    st "$d" --long
    expect "$label: default output names the operation" eq "$RC/$(contains "$(kv "$OUT" Operation)" "in progress" && echo y)" "0/y"
    after="$(snapshot "$d")"
    expect "$label: status changed nothing" eq "$before" "$after"
}

test_e2e_operations() {
    local d
    d="$(mk_conflict_base op_merge)"
    git -C "$d" merge side >/dev/null 2>&1 || true
    op_check "merge" "$d" merge rebase cherry_pick revert bisect

    d="$(mk_conflict_base op_rebase)"
    git -C "$d" checkout -q side
    git -C "$d" rebase main >/dev/null 2>&1 || true
    op_check "rebase" "$d" rebase merge cherry_pick revert bisect
    st "$d" --json
    expect "rebase: detached HEAD while stopped" contains "$OUT" '"detached": true'

    d="$(mk_conflict_base op_pick)"
    git -C "$d" cherry-pick side >/dev/null 2>&1 || true
    op_check "cherry-pick" "$d" cherry_pick merge rebase revert bisect

    d="$(mk_conflict_base op_revert)"
    commit_file "$d" "f.txt" "later" "later"
    git -C "$d" revert --no-edit HEAD~1 >/dev/null 2>&1 || true
    op_check "revert" "$d" revert merge rebase cherry_pick bisect

    d="$(mk_conflict_base op_bisect)"
    git -C "$d" bisect start HEAD HEAD~2 >/dev/null 2>&1 || true
    op_check "bisect" "$d" bisect merge rebase cherry_pick revert
}

test_e2e_linked_worktree_operation() {
    local d wt
    d="$(mk_conflict_base op_wt)"
    wt="$SB/op_wt_linked"
    git -C "$d" worktree add -q "$wt" side 2>/dev/null
    git -C "$wt" merge main >/dev/null 2>&1 || true
    st "$wt" --json
    expect "linked worktree: its own merge is detected" eq "$(json_valid "$OUT" && contains "$OUT" '"merge": true' && echo y)" y
    st "$d" --json
    expect "main worktree: unaffected by the linked worktree's merge" eq "$(contains "$OUT" '"merge": false' && contains "$OUT" '"conflicts": 0' && echo y)" y
}

test_e2e_not_a_repo() {
    local d="$SB/plain"
    mkdir -p "$d"
    st "$d"
    expect "not a repo: exit 8" eq "$RC" 8
    expect "not a repo: guidance on stderr" contains "$ERR" "Git repository"
    expect "not a repo: stdout empty" eq "$OUT" ""
    expect "not a repo: no .git or .c2 was created" eq "$(test -e "$d/.git" -o -e "$d/.c2" && echo y || echo n)" n
    st "$d" --json
    expect "not a repo (--json): exit 8, stdout empty" eq "$RC/$OUT" "8/"
}

test_e2e_bare_repo() {
    local d="$SB/bare.git"
    git init -q --bare "$d"
    st "$d"
    expect "bare repo: exit 8" eq "$RC" 8
    expect "bare repo: says it has no working tree" contains "$ERR" "bare repository"
    expect "bare repo: not reported as a missing repository" lacks "$ERR" "not a Git repository"
    expect "bare repo: nothing created inside" eq "$(test -e "$d/.c2" && echo y || echo n)" n
}

# untracked_has DIR NAME: Git lists exactly NAME. Compared in Bash because grep
# would split a name containing a newline into two patterns.
untracked_has() {
    local f=""
    while IFS= read -r -d '' f; do
        if [[ "$f" == "$2" ]]; then return 0; fi
    done < <(git -C "$1" ls-files -o -z)
    return 1
}

test_e2e_unusual_names() {
    local d name label created=() want total
    d="$(new_repo odd)"
    for name in "space name.txt" "ünï.txt" "-dash.txt" 'back\slash.txt' 'quo"te.txt' $'tab\there.txt' $'new\nline.txt'; do
        # The name must reach Git unchanged: Git Bash on Windows silently maps
        # characters such as " and tab to look-alikes, which would make the
        # exact-path assertion below test the filesystem, not C2.
        if printf 'x\n' >"$d/$name" 2>/dev/null && [[ -e "$d/$name" ]] &&
            untracked_has "$d" "$name"; then
            created+=("$name")
        else
            skip "this filesystem cannot create the name: ${name//[$'\t\n']/?}"
        fi
    done
    # Count what Git lists: a name the filesystem altered is still a file here.
    total="$(git -C "$d" ls-files -o -z | tr -cd '\0' | wc -c | tr -d ' ')"
    st "$d" --json
    expect "odd names: JSON valid and stderr empty" eq "$(json_valid "$OUT" && echo y)/$ERR" "y/"
    for name in "${created[@]}"; do
        want="$name"
        want="${want//\\/\\\\}"
        want="${want//\"/\\\"}"
        want="${want//$'\t'/\\t}"
        want="${want//$'\n'/\\n}"
        label="${name//[$'\t\n']/?}"
        expect "odd names: JSON path exact for '$label'" contains "$OUT" "\"path\": \"$want\""
    done
    st "$d" -s
    expect "odd names: short output is one line per file (control characters escaped)" eq "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" "$total"
    st "$d" --long
    expect "odd names: default output has no raw tab or newline inside a name" eq "$(contains "$OUT" $'tab\there' && echo y || echo n)" n
    expect "odd names: untracked count matches" eq "$(kv "$OUT" Untracked)" "$total paths"
}

test_e2e_file_cap() {
    local d i
    d="$(new_repo cap)"
    for i in $(seq 1 55); do printf 'x\n' >"$d/f$i.txt"; done
    st "$d"
    expect "cap: default view stops at 50 and says how many more" contains "$OUT" "and 5 more"
    expect "cap: the count is still the full 55" contains "$OUT" "55 changes to save"
    st "$d" --long
    expect "cap: --long counts 55" eq "$(kv "$OUT" Untracked)" "55 paths"
    expect "cap: --long lists every file" eq "$(lacks "$OUT" 'and 5 more' && echo y)" y
    st "$d" -s
    expect "cap: short lists every file" eq "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" 55
    st "$d" --json
    expect "cap: json lists every file" eq "$(grep -c '"path":' <<<"$OUT")" 55
}

test_e2e_subdirectory() {
    local d
    d="$(new_repo subdir)"
    mkdir -p "$d/sub"
    # A tracked file keeps Git from collapsing the untracked sub/ into "sub/".
    printf 'k\n' >"$d/sub/keep.txt"
    git -C "$d" add -- sub/keep.txt
    git -C "$d" commit -qm "add sub/keep.txt"
    printf 'x\n' >"$d/sub/in.txt"
    printf 'y\n' >"$d/top.txt"
    st "$d/sub" --long
    expect "subdir: exit 0" eq "$RC/$ERR" "0/"
    expect "subdir: paths relative to the current folder" eq "$(contains "$OUT" 'in.txt' && contains "$OUT" '../top.txt' && echo y)" y
    expect "subdir: whole repository counted" eq "$(kv "$OUT" Untracked)" "2 paths"
    st "$d/sub" --json
    expect "subdir json: root-relative paths" eq "$(json_valid "$OUT" && contains "$OUT" '"path": "sub/in.txt"' && contains "$OUT" '"path": "top.txt"' && echo y)" y
}

test_e2e_suggestions_exist() {
    local word bad=""
    for word in $(grep -o 'c2 [a-z][a-z-]*' <<<"$ALL_TEXT" | sort -u | cut -d' ' -f2); do
        run_c2_in "$SB" "$word" --help
        if ((RC != 0)); then bad+=" $word"; fi
    done
    expect "every command status suggests exists (checked:$(grep -o 'c2 [a-z][a-z-]*' <<<"$ALL_TEXT" | sort -u | cut -d' ' -f2 | tr '\n' ' '))" eq "$bad" ""
}

# =============================================================================
# READ-ONLY
# =============================================================================
test_e2e_read_only() {
    local d copy before after mode
    d="$(make_dirty_repo ro)"
    git -C "$d" remote add origin "file:///nonexistent/c2-remote"
    # Make the index stale (same content, new timestamp): a plain `git status`
    # would refresh and rewrite it.
    sleep 1
    touch "$d/mod.txt" "$d/untracked.txt"
    copy="$SB/ro_copy"
    cp -R "$d" "$copy"
    git -C "$copy" status >/dev/null 2>&1 || true
    if [[ "$(cksum <"$d/.git/index")" == "$(cksum <"$copy/.git/index")" ]]; then
        skip "plain 'git status' did not rewrite the index here; the stale-index check is weaker"
    fi
    before="$(snapshot "$d")"
    for mode in "" "--long" "-s" "--short" "--json"; do
        run_c2_in "$d" status $mode
        expect "read-only: status ${mode:-(default)} exits 0" eq "$RC" 0
    done
    after="$(snapshot "$d")"
    expect "read-only: index, HEAD, refs, config and every file are unchanged" eq "$before" "$after"
    expect "read-only: no .c2 created" test ! -e "$d/.c2"
    expect "read-only: no FETCH_HEAD (nothing was fetched)" test ! -e "$d/.git/FETCH_HEAD"
    expect "read-only: no index.lock left behind" test ! -e "$d/.git/index.lock"
    expect "read-only: unreachable remote did not slow or break status" eq "$(git -C "$d" remote get-url origin)" "file:///nonexistent/c2-remote"
}

test_e2e_no_config_needed() {
    local d
    d="$(new_repo noconfig)"
    st "$d"
    expect "works without .c2/config" eq "$RC" 0
    expect "does not create .c2" test ! -e "$d/.c2"
    printf 'garbage\n' >"$d/.c2-other"
    mkdir -p "$d/.c2"
    printf 'not a valid config\n' >"$d/.c2/config"
    st "$d"
    expect "an invalid .c2/config does not stop status" eq "$RC" 0
    expect "and is left untouched" eq "$(<"$d/.c2/config")" "not a valid config"
}

# --- run ---------------------------------------------------------------------
# C2_TEST_ONLY=parser runs only the tests whose name contains "parser".
run_test() {
    if [[ -z "${C2_TEST_ONLY:-}" || "$1" == *"$C2_TEST_ONLY"* ]]; then
        "$1"
    fi
}

run_test test_parser_classification
run_test test_parser_rename_copy
run_test test_parser_conflicts
run_test test_parser_unusual_names
run_test test_parser_header
run_test test_parser_relativize
run_test test_parser_predicates
run_test test_parser_real_rename_and_subdir
run_test test_parser_real_conflicts
run_test test_parser_real_copy
run_test test_consumer_unstage_list_for_rename
run_test test_consumer_unstage_unstaged_lists
run_test test_consumer_commands_with_odd_names
run_test test_consumer_stage_resolves_conflict
run_test test_consumer_unstage_with_conflicts_is_safe
run_test test_e2e_args
run_test test_e2e_clean
run_test test_e2e_dirty
run_test test_e2e_simple
run_test test_e2e_rename
run_test test_e2e_conflicts
run_test test_e2e_detached
run_test test_e2e_no_upstream
run_test test_e2e_initial_commit
run_test test_e2e_ahead_behind
run_test test_e2e_upstream_gone
run_test test_e2e_operations
run_test test_e2e_linked_worktree_operation
run_test test_e2e_not_a_repo
run_test test_e2e_bare_repo
run_test test_e2e_unusual_names
run_test test_e2e_file_cap
run_test test_e2e_subdirectory
run_test test_e2e_no_config_needed
run_test test_e2e_read_only
run_test test_e2e_suggestions_exist

echo "Passed: $_pass  Failed: $_fail  Skipped: $_skip"
[[ "$_fail" -eq 0 ]]
