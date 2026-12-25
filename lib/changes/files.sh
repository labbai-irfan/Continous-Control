#!/usr/bin/env bash
# ==============================================================================
# C2 — changes | files (the shared reader of "what changed")
# File: lib/changes/files.sh
#
# NOT A USER COMMAND. One reader of `git status` for every command that needs
# the list of changed files:
#   - c2 status
#   - staging: stage, unstage, restore, diff
#
# LOAD
#   c2_load_module changes files
#
# PIPELINE (each step is its own function; commands never parse Git themselves)
#   1. collect   _c2_changes_collect     ONE `git status --porcelain=v1 -z --branch`
#   2. parse     _c2_changes_parse_stream  NUL-separated records -> arrays below
#   3. classify  _c2_changes_kind_from_xy, _c2_changes_is_unmerged, ...
#   4. count     _C2_CHANGES_N_* (filled while parsing)
#   5. list      _c2_changes_refresh_worktree|staged|unstaged -> FILES/KINDS
#   Rendering (text, short, JSON) is NOT here: see lib/repository/status.sh.
#
# WHY NUL-SEPARATED
#   With -z, Git prints each path exactly as it is on disk: no quoting, and
#   spaces, tabs, newlines, quotes, backslashes and leading dashes are just
#   bytes. Records end with NUL, never with a newline. Format (v1, -z):
#       ## <branch header>\0                       (first record, --branch)
#       XY <path>\0                                 (one path)
#       XY <new path>\0<old path>\0                 (X or Y is R or C: TWO paths)
#   X is the index (staged) column, Y the work tree (unstaged) column.
#
# RECORD ARRAYS (one entry per changed path, same index in every array)
#   _C2_CHANGES_REC_XY[]     the two status characters, e.g. "MM", " M", "??"
#   _C2_CHANGES_REC_PATH[]   path relative to the CURRENT directory (what the
#                            file commands pass to `git add -- <path>`)
#   _C2_CHANGES_REC_ORIG[]   rename/copy source, same base; "" otherwise
#   _C2_CHANGES_REC_RPATH[]  path relative to the repository ROOT (JSON)
#   _C2_CHANGES_REC_RORIG[]  rename/copy source relative to the root
#   _C2_CHANGES_REC_KIND[]   label: conflict | new | staged-new |
#                            staged-modified | staged-deleted | staged-renamed |
#                            staged-copied | staged-typechange | modified |
#                            deleted | added | typechange | staged+unstaged
#
# BRANCH STATE (from the same Git call; EMPTY means "unavailable", never zero)
#   _C2_CHANGES_BRANCH       branch name, "" when detached
#   _C2_CHANGES_DETACHED     true | false
#   _C2_CHANGES_INITIAL      true when the branch has no commit yet
#   _C2_CHANGES_UPSTREAM     e.g. origin/main, "" when none is configured
#   _C2_CHANGES_UPSTREAM_GONE true when the upstream branch no longer exists
#   _C2_CHANGES_AHEAD / _BEHIND   counts, "" when they cannot be known
#
# COUNTING RULES (also documented in docs/commands/status.md)
#   staged     paths with an index change (X is not blank), conflicts excluded
#   unstaged   tracked paths with a work-tree change (Y is not blank), conflicts
#              excluded
#   untracked  paths shown as "??"
#   conflicts  unmerged paths; they are NOT also counted as staged or unstaged
#   unique     one per path: staged + unstaged paths are counted once
#   A path can be both staged and unstaged (MM, AM, ...). A rename or copy is
#   ONE record, counted once, under its destination path.
#   _C2_CHANGES_N_STAGED / _UNSTAGED / _UNTRACKED / _CONFLICTS / _UNIQUE
#
# LIST STATE (what the pickers and the staging commands read)
#   _C2_CHANGES_FILES[]   paths (current-directory relative)
#   _C2_CHANGES_KINDS[]   labels
#   _C2_CHANGES_PICKED[]  set by the pick_* functions
#
# API
#   _c2_changes_collect                   read Git, fill the record arrays
#   _c2_changes_refresh_worktree          every changed path (stage, diff, status)
#   _c2_changes_refresh_staged            paths with an index change (unstage)
#   _c2_changes_refresh_unstaged          tracked paths edited since staging (restore)
#   _c2_changes_is_unmerged <XY>          predicate
#   _c2_changes_has_index <XY>            predicate
#   _c2_changes_has_worktree <XY>         predicate
#   _c2_changes_print_numbered_list [empty-message]
#   _c2_changes_pick_files_by_numbers [prompt]
#   _c2_changes_pick_one_file [title]
#   _c2_changes_pick_files_interactive [menu-title]
#
# READ-ONLY: `git status` runs with GIT_OPTIONAL_LOCKS=0, so even the opportunistic
# index refresh Git normally does is skipped. Nothing here writes anything.
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_CHANGES_FILES_LOADED:-}" ]]; then return 0; fi
_C2_CHANGES_FILES_LOADED=1

# --- list state (read by the pickers and by stage / unstage / restore / diff) ---
_C2_CHANGES_FILES=()
_C2_CHANGES_KINDS=()
_C2_CHANGES_PICKED=()

# --- record arrays -------------------------------------------------------------
_C2_CHANGES_REC_XY=()
_C2_CHANGES_REC_PATH=()
_C2_CHANGES_REC_ORIG=()
_C2_CHANGES_REC_RPATH=()
_C2_CHANGES_REC_RORIG=()
_C2_CHANGES_REC_KIND=()

# --- branch state --------------------------------------------------------------
_C2_CHANGES_BRANCH=""
_C2_CHANGES_DETACHED=false
_C2_CHANGES_INITIAL=false
_C2_CHANGES_UPSTREAM=""
_C2_CHANGES_UPSTREAM_GONE=false
_C2_CHANGES_AHEAD=""
_C2_CHANGES_BEHIND=""

# --- counts --------------------------------------------------------------------
_C2_CHANGES_N_STAGED=0
_C2_CHANGES_N_UNSTAGED=0
_C2_CHANGES_N_UNTRACKED=0
_C2_CHANGES_N_CONFLICTS=0
_C2_CHANGES_N_UNIQUE=0

# --- misc ----------------------------------------------------------------------
_C2_CHANGES_PREFIX=""     # current directory relative to the repository root
_C2_CHANGES_STATUS_RC=""  # exit status of the `git status` call
_C2_CHANGES_REL=""        # result of _c2_changes_relativize
_C2_CHANGES_KIND_OUT=""   # result of _c2_changes_kind_set
_C2_CHANGES_SUFFIX=""     # result of _c2_changes_staged_suffix

# ==============================================================================
# CLASSIFICATION
# ==============================================================================

# True when the two-character status is an unmerged (conflict) state. Git's
# unmerged states are exactly: any pair with U, plus AA and DD.
_c2_changes_is_unmerged() {
    local xy="${1:-}" x="${1:0:1}" y="${1:1:1}"
    [[ "$x" == U || "$y" == U || "$xy" == AA || "$xy" == DD ]]
}

# True when the index (staged) column reports a change for a tracked path.
_c2_changes_has_index() {
    local xy="${1:-}"
    _c2_changes_is_unmerged "$xy" && return 1
    case "${xy:0:1}" in
        ' ' | '?' | '!' | '') return 1 ;;
    esac
    return 0
}

# True when the work-tree (unstaged) column reports a change for a tracked path.
_c2_changes_has_worktree() {
    local xy="${1:-}"
    _c2_changes_is_unmerged "$xy" && return 1
    case "${xy:1:1}" in
        ' ' | '?' | '!' | '') return 1 ;;
    esac
    return 0
}

# One status letter -> the word used in JSON and in help. "" for blank/unknown.
_c2_changes_status_word() {
    case "${1:-}" in
        M) printf 'modified' ;;
        A) printf 'added' ;;
        D) printf 'deleted' ;;
        R) printf 'renamed' ;;
        C) printf 'copied' ;;
        T) printf 'typechange' ;;
    esac
}

# The two letters of an unmerged state -> who changed what ("" if not unmerged).
_c2_changes_conflict_type() {
    case "${1:-}" in
        UU) printf 'both-modified' ;;
        AA) printf 'both-added' ;;
        DD) printf 'both-deleted' ;;
        AU) printf 'added-by-us' ;;
        UA) printf 'added-by-them' ;;
        DU) printf 'deleted-by-us' ;;
        UD) printf 'deleted-by-them' ;;
    esac
}

# Sets _C2_CHANGES_SUFFIX to the part of a "staged-*" label for the index letter
# X. (The label functions set a variable instead of printing: they run once per
# changed path, and a command substitution per path is a fork per path.)
_c2_changes_staged_suffix() {
    case "${1:-}" in
        A) _C2_CHANGES_SUFFIX='new' ;;
        M) _C2_CHANGES_SUFFIX='modified' ;;
        D) _C2_CHANGES_SUFFIX='deleted' ;;
        R) _C2_CHANGES_SUFFIX='renamed' ;;
        C) _C2_CHANGES_SUFFIX='copied' ;;
        T) _C2_CHANGES_SUFFIX='typechange' ;;
        *) _C2_CHANGES_SUFFIX='changed' ;;
    esac
}

# Sets _C2_CHANGES_KIND_OUT to the label shown next to a path (picker lists,
# status FILES, `kind` in JSON). Both columns changed -> "staged+unstaged": the
# raw two letters stay in _C2_CHANGES_REC_XY, nothing is lost.
_c2_changes_kind_set() {
    local xy="${1:-}" y="${1:1:1}" idx=false wt=false

    if [[ "$xy" == '??' ]]; then
        _C2_CHANGES_KIND_OUT='new'
        return 0
    fi
    if _c2_changes_is_unmerged "$xy"; then
        _C2_CHANGES_KIND_OUT='conflict'
        return 0
    fi
    if _c2_changes_has_index "$xy"; then idx=true; fi
    if _c2_changes_has_worktree "$xy"; then wt=true; fi

    if [[ "$idx" == true && "$wt" == true ]]; then
        _C2_CHANGES_KIND_OUT='staged+unstaged'
    elif [[ "$idx" == true ]]; then
        _c2_changes_staged_suffix "${xy:0:1}"
        _C2_CHANGES_KIND_OUT="staged-${_C2_CHANGES_SUFFIX}"
    else
        case "$y" in
            M) _C2_CHANGES_KIND_OUT='modified' ;;
            D) _C2_CHANGES_KIND_OUT='deleted' ;;
            A) _C2_CHANGES_KIND_OUT='added' ;; # intent-to-add (git add -N)
            T) _C2_CHANGES_KIND_OUT='typechange' ;;
            R) _C2_CHANGES_KIND_OUT='renamed' ;;
            C) _C2_CHANGES_KIND_OUT='copied' ;;
            *) _C2_CHANGES_KIND_OUT='changed' ;;
        esac
    fi
}

# Printing form of _c2_changes_kind_set (for callers that want a $(...) value).
_c2_changes_kind_from_xy() {
    _c2_changes_kind_set "${1:-}"
    printf '%s' "$_C2_CHANGES_KIND_OUT"
}

# ==============================================================================
# PARSING
# ==============================================================================

# Sets _C2_CHANGES_REL to <path> expressed relative to the current directory
# (_C2_CHANGES_PREFIX is the current directory relative to the repository root,
# with a trailing slash, "" at the root). `git status --porcelain` always prints
# root-relative paths; `git add -- <path>` and friends resolve them from the
# current directory, so a status path from inside a sub-folder must be shifted.
_c2_changes_relativize() {
    local path="${1:-}" pre="$_C2_CHANGES_PREFIX" up=""
    while [[ -n "$pre" && "$path" != "$pre"* ]]; do
        pre="${pre%/}"
        if [[ "$pre" == */* ]]; then
            pre="${pre%/*}/"
        else
            pre=""
        fi
        up+="../"
    done
    _C2_CHANGES_REL="${up}${path#"$pre"}"
    if [[ -z "$_C2_CHANGES_REL" ]]; then
        _C2_CHANGES_REL="."
    fi
}

_c2_changes_reset() {
    _C2_CHANGES_REC_XY=()
    _C2_CHANGES_REC_PATH=()
    _C2_CHANGES_REC_ORIG=()
    _C2_CHANGES_REC_RPATH=()
    _C2_CHANGES_REC_RORIG=()
    _C2_CHANGES_REC_KIND=()
    _C2_CHANGES_BRANCH=""
    _C2_CHANGES_DETACHED=false
    _C2_CHANGES_INITIAL=false
    _C2_CHANGES_UPSTREAM=""
    _C2_CHANGES_UPSTREAM_GONE=false
    _C2_CHANGES_AHEAD=""
    _C2_CHANGES_BEHIND=""
    _C2_CHANGES_N_STAGED=0
    _C2_CHANGES_N_UNSTAGED=0
    _C2_CHANGES_N_UNTRACKED=0
    _C2_CHANGES_N_CONFLICTS=0
    _C2_CHANGES_N_UNIQUE=0
    _C2_CHANGES_STATUS_RC=""
}

# The "## ..." record. Shapes Git prints (porcelain v1, --branch):
#   ## main                              no upstream
#   ## main...origin/main                in sync with the upstream
#   ## main...origin/main [ahead 2]      (also [behind 1], [ahead 2, behind 1])
#   ## main...origin/main [gone]         the upstream branch does not exist
#   ## HEAD (no branch)                  detached HEAD
#   ## No commits yet on main            unborn branch ("Initial commit on" in old Git)
# Branch and upstream names cannot contain spaces or "..", so the split is exact.
_c2_changes_parse_header() {
    local h="${1:-}" name_part="" rest="" inner="" a="" b="" re=""

    case "$h" in
        "No commits yet on "*)
            _C2_CHANGES_BRANCH="${h#No commits yet on }"
            _C2_CHANGES_INITIAL=true
            return 0
            ;;
        "Initial commit on "*)
            _C2_CHANGES_BRANCH="${h#Initial commit on }"
            _C2_CHANGES_INITIAL=true
            return 0
            ;;
        "HEAD (no branch)")
            _C2_CHANGES_DETACHED=true
            return 0
            ;;
    esac

    name_part="${h%% *}"
    rest="${h#"$name_part"}"
    rest="${rest# }"
    if [[ "$name_part" == *...* ]]; then
        _C2_CHANGES_BRANCH="${name_part%%...*}"
        _C2_CHANGES_UPSTREAM="${name_part#*...}"
    else
        _C2_CHANGES_BRANCH="$name_part"
        return 0
    fi

    if [[ "$rest" == "["*"]" ]]; then
        inner="${rest#\[}"
        inner="${inner%\]}"
        if [[ "$inner" == gone ]]; then
            _C2_CHANGES_UPSTREAM_GONE=true
            return 0
        fi
        re='ahead ([0-9]+)'
        if [[ "$inner" =~ $re ]]; then a="${BASH_REMATCH[1]}"; fi
        re='behind ([0-9]+)'
        if [[ "$inner" =~ $re ]]; then b="${BASH_REMATCH[1]}"; fi
    fi
    # Git leaves a zero count out of the brackets, and prints no brackets when
    # both are zero: with a live upstream a missing number means 0.
    _C2_CHANGES_AHEAD="${a:-0}"
    _C2_CHANGES_BEHIND="${b:-0}"
}

# Reads the NUL-separated stream on stdin (see the format at the top of the
# file), fills the record arrays, the branch state and the counts. The stream
# may end with a "@@c2-status-rc=<n>" record written by _c2_changes_collect;
# that record is only looked for at a record boundary, so a file with that name
# cannot be mistaken for it (real records always start with "XY ").
# Tests feed this function synthetic streams (printf '...\0').
_c2_changes_parse_stream() {
    local rec="" orig="" xy="" path="" first=true

    _c2_changes_reset

    while IFS= read -r -d '' rec; do
        if [[ "$rec" == "@@c2-status-rc="* ]]; then
            _C2_CHANGES_STATUS_RC="${rec#*=}"
            continue
        fi
        if [[ "$first" == true && "$rec" == "## "* ]]; then
            first=false
            _c2_changes_parse_header "${rec#\#\# }"
            continue
        fi
        first=false

        # An entry is "XY <path>": the third character is always a space.
        if ((${#rec} < 4)) || [[ "${rec:2:1}" != ' ' ]]; then
            continue
        fi
        xy="${rec:0:2}"
        path="${rec:3}"
        orig=""
        # A rename or copy (R or C in either column) carries a second path.
        case "$xy" in
            R? | C? | ?R | ?C)
                IFS= read -r -d '' orig || orig=""
                ;;
        esac
        # Ignored files are not requested; skip them if a caller ever does.
        if [[ "$xy" == '!!' ]]; then
            continue
        fi

        _C2_CHANGES_REC_XY+=("$xy")
        _C2_CHANGES_REC_RPATH+=("$path")
        _C2_CHANGES_REC_RORIG+=("$orig")
        _c2_changes_relativize "$path"
        _C2_CHANGES_REC_PATH+=("$_C2_CHANGES_REL")
        if [[ -n "$orig" ]]; then
            _c2_changes_relativize "$orig"
            _C2_CHANGES_REC_ORIG+=("$_C2_CHANGES_REL")
        else
            _C2_CHANGES_REC_ORIG+=("")
        fi
        _c2_changes_kind_set "$xy"
        _C2_CHANGES_REC_KIND+=("$_C2_CHANGES_KIND_OUT")

        _C2_CHANGES_N_UNIQUE=$((_C2_CHANGES_N_UNIQUE + 1))
        if [[ "$xy" == '??' ]]; then
            _C2_CHANGES_N_UNTRACKED=$((_C2_CHANGES_N_UNTRACKED + 1))
        elif _c2_changes_is_unmerged "$xy"; then
            _C2_CHANGES_N_CONFLICTS=$((_C2_CHANGES_N_CONFLICTS + 1))
        else
            if _c2_changes_has_index "$xy"; then
                _C2_CHANGES_N_STAGED=$((_C2_CHANGES_N_STAGED + 1))
            fi
            if _c2_changes_has_worktree "$xy"; then
                _C2_CHANGES_N_UNSTAGED=$((_C2_CHANGES_N_UNSTAGED + 1))
            fi
        fi
    done
    return 0
}

# ==============================================================================
# COLLECTION
# ==============================================================================

# Runs the single `git status` and parses it. Returns 1 when Git failed or the
# stream was cut short (the record arrays are then not trustworthy).
_c2_changes_collect() {
    _C2_CHANGES_PREFIX="$(git rev-parse --show-prefix 2>/dev/null)" || _C2_CHANGES_PREFIX=""
    # `rc=...` keeps a failing git from ending the subshell before the rc record
    # is written (errexit is inherited by process substitutions).
    _c2_changes_parse_stream < <(
        rc=0
        GIT_OPTIONAL_LOCKS=0 git status --porcelain=v1 -z --branch --untracked-files=normal 2>/dev/null || rc=$?
        printf '@@c2-status-rc=%s\0' "$rc"
    )
    [[ "$_C2_CHANGES_STATUS_RC" == 0 ]]
}

_c2_changes_collect_or_die() {
    if ! _c2_changes_collect; then
        c2_die "$E_GIT" "Git could not read the status of this repository." \
            "" "Nothing was changed."
    fi
}

# ==============================================================================
# LISTS (paths + labels for the pickers and the staging commands)
# ==============================================================================

_c2_changes_refresh_worktree() {
    local i=0 n=0
    _c2_changes_collect_or_die
    _C2_CHANGES_FILES=()
    _C2_CHANGES_KINDS=()
    n=${#_C2_CHANGES_REC_XY[@]}
    for ((i = 0; i < n; i++)); do
        _C2_CHANGES_FILES+=("${_C2_CHANGES_REC_PATH[$i]}")
        _C2_CHANGES_KINDS+=("${_C2_CHANGES_REC_KIND[$i]}")
    done
}

# Paths that have something in the index. Conflicted paths are left out: they
# cannot be unstaged until they are resolved. A staged RENAME is two changes in
# the index (the new path appears, the old one disappears), so it is listed as
# two entries, "staged-renamed" and "staged-renamed-from"; unstaging both puts
# the file back. (A staged copy leaves its source untouched: one entry.)
_c2_changes_refresh_staged() {
    local i=0 n=0
    _c2_changes_collect_or_die
    _C2_CHANGES_FILES=()
    _C2_CHANGES_KINDS=()
    n=${#_C2_CHANGES_REC_XY[@]}
    for ((i = 0; i < n; i++)); do
        if _c2_changes_has_index "${_C2_CHANGES_REC_XY[$i]}"; then
            _c2_changes_staged_suffix "${_C2_CHANGES_REC_XY[$i]:0:1}"
            _C2_CHANGES_FILES+=("${_C2_CHANGES_REC_PATH[$i]}")
            _C2_CHANGES_KINDS+=("staged-${_C2_CHANGES_SUFFIX}")
            if [[ "${_C2_CHANGES_REC_XY[$i]:0:1}" == R && -n "${_C2_CHANGES_REC_ORIG[$i]}" ]]; then
                _C2_CHANGES_FILES+=("${_C2_CHANGES_REC_ORIG[$i]}")
                _C2_CHANGES_KINDS+=("staged-renamed-from")
            fi
        fi
    done
}

# Tracked paths edited since they were staged (or since the last commit).
# Untracked and conflicted paths are left out: `restore` cannot discard them.
_c2_changes_refresh_unstaged() {
    local i=0 n=0
    _c2_changes_collect_or_die
    _C2_CHANGES_FILES=()
    _C2_CHANGES_KINDS=()
    n=${#_C2_CHANGES_REC_XY[@]}
    for ((i = 0; i < n; i++)); do
        if _c2_changes_has_worktree "${_C2_CHANGES_REC_XY[$i]}"; then
            _C2_CHANGES_FILES+=("${_C2_CHANGES_REC_PATH[$i]}")
            _C2_CHANGES_KINDS+=("unstaged")
        fi
    done
}

# ------------------------------------------------------------------------------
# c2_changes_count_staged  [pathspec...]
#   What:    Fresh count of staged paths (index differs from HEAD), optionally
#            limited to a pathspec.
#   Why:     The staging summaries need the count read LIVE, right after the
#            index was changed, so they cannot use the _C2_CHANGES_N_STAGED
#            snapshot (which is taken before the mutation and follows different
#            conflict/rename rules). This counts `git diff --cached --name-only`,
#            the same raw per-path view both callers already used.
#   Args:    $@ - optional pathspec; none means the whole repository.
#   Returns: prints the integer; always 0.
# ------------------------------------------------------------------------------
c2_changes_count_staged() {
    git diff --cached --name-only -- "$@" 2>/dev/null | grep -c . || true
}

# ==============================================================================
# PICKERS
# ==============================================================================

_c2_changes_print_numbered_list() {
    _C2_PICKER_ITEMS=("${_C2_CHANGES_FILES[@]+"${_C2_CHANGES_FILES[@]}"}")
    _C2_PICKER_LABELS=("${_C2_CHANGES_KINDS[@]+"${_C2_CHANGES_KINDS[@]}"}")
    c2_print_numbered_list "${1:-No files in the list.}"
}

_c2_changes_pick_files_by_numbers() {
    _C2_PICKER_ITEMS=("${_C2_CHANGES_FILES[@]+"${_C2_CHANGES_FILES[@]}"}")
    _C2_PICKER_LABELS=("${_C2_CHANGES_KINDS[@]+"${_C2_CHANGES_KINDS[@]}"}")
    if ! c2_pick_by_numbers "${1:-Press Enter for all, or type numbers (example: 1 3)}"; then
        _C2_CHANGES_PICKED=()
        return 1
    fi
    _C2_CHANGES_PICKED=("${_C2_PICKER_SELECTED[@]}")
    return 0
}

_c2_changes_pick_one_file() {
    _C2_PICKER_ITEMS=("${_C2_CHANGES_FILES[@]+"${_C2_CHANGES_FILES[@]}"}")
    _C2_PICKER_LABELS=("${_C2_CHANGES_KINDS[@]+"${_C2_CHANGES_KINDS[@]}"}")
    if ! c2_pick_one_interactive "${1:-Pick one file}"; then
        _C2_CHANGES_PICKED=()
        return 1
    fi
    _C2_CHANGES_PICKED=("${_C2_PICKER_SELECTED[@]}")
    return 0
}

_c2_changes_pick_files_interactive() {
    _C2_PICKER_ITEMS=("${_C2_CHANGES_FILES[@]+"${_C2_CHANGES_FILES[@]}"}")
    _C2_PICKER_LABELS=("${_C2_CHANGES_KINDS[@]+"${_C2_CHANGES_KINDS[@]}"}")
    if ! c2_pick_files_interactive "${1:-How do you want to pick files?}" "${2:-}"; then
        _C2_CHANGES_PICKED=()
        return 1
    fi
    _C2_CHANGES_PICKED=("${_C2_PICKER_SELECTED[@]}")
    return 0
}
