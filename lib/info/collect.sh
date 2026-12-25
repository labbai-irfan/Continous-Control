#!/usr/bin/env bash
# ==============================================================================
# C2 — info | collect (read the repository facts)
# File: lib/info/collect.sh
# Load: c2_load_module info collect
#
# c2_info_collect   resets the result store and fills it from local, read-only
#                   Git queries: identity, HEAD, latest commit, remotes, counts.
#
# RESULT STORE (_C2_INFO_*)
#   An EMPTY value means "unavailable", never "zero". Optional details that
#   cannot be read add a warning (_C2_INFO_WARNINGS) and do not fail the command.
#   A damaged repository ends the command with E_GIT; a folder that is not a
#   repository ends it with E_REPO_STATE.
#
# READ-ONLY: rev-parse, symbolic-ref, log -1, remote get-url, config --get-all,
#   for-each-ref, show-ref, rev-list. No network, no writes, no `git status`.
#
# REMOTE URLS: c2_redact_url hides credentials before a URL is stored.
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_INFO_COLLECT_LOADED:-}" ]]; then return 0; fi
_C2_INFO_COLLECT_LOADED=1

# ==============================================================================
# STATE
# ==============================================================================


_C2_INFO_TYPE=""        # working | bare | git-dir
_C2_INFO_NAME=""
_C2_INFO_ROOT=""
_C2_INFO_WORKDIR=""
_C2_INFO_GIT_DIR=""
_C2_INFO_COMMON_DIR=""
_C2_INFO_LINKED=""      # true | false
_C2_INFO_SHALLOW=""     # true | false
_C2_INFO_BRANCH=""
_C2_INFO_DETACHED=""    # true | false
_C2_INFO_HEAD_STATE=""  # commit | unborn | unreadable
_C2_INFO_HEAD_FULL=""
_C2_INFO_HEAD_SHORT=""
_C2_INFO_COMMIT_AUTHOR=""
_C2_INFO_COMMIT_DATE=""
_C2_INFO_COMMIT_SUBJECT=""
_C2_INFO_COMMITS=""
_C2_INFO_TAGS=""
_C2_INFO_STASHES=""
_C2_INFO_REMOTE_NAME=()
_C2_INFO_REMOTE_FETCH=()
_C2_INFO_REMOTE_PUSH=()    # empty when it is the same as the fetch URL
_C2_INFO_REMOTE_EXTRA=()   # number of additional fetch URLs
_C2_INFO_WARNINGS=()

_c2_info_reset() {
    _C2_INFO_TYPE="" _C2_INFO_NAME="" _C2_INFO_ROOT="" _C2_INFO_WORKDIR=""
    _C2_INFO_GIT_DIR="" _C2_INFO_COMMON_DIR="" _C2_INFO_LINKED="" _C2_INFO_SHALLOW=""
    _C2_INFO_BRANCH="" _C2_INFO_DETACHED="" _C2_INFO_HEAD_STATE=""
    _C2_INFO_HEAD_FULL="" _C2_INFO_HEAD_SHORT=""
    _C2_INFO_COMMIT_AUTHOR="" _C2_INFO_COMMIT_DATE="" _C2_INFO_COMMIT_SUBJECT=""
    _C2_INFO_COMMITS="" _C2_INFO_TAGS="" _C2_INFO_STASHES=""
    _C2_INFO_REMOTE_NAME=() _C2_INFO_REMOTE_FETCH=() _C2_INFO_REMOTE_PUSH=()
    _C2_INFO_REMOTE_EXTRA=() _C2_INFO_WARNINGS=()
}

# Optional details never fail the command; they are reported on stderr.
_c2_info_warn() {
    _C2_INFO_WARNINGS+=("${1:-}")
}

# ==============================================================================
# COLLECTION
# ==============================================================================

# Name of a repository from its Git directory: <name>/.git -> <name>,
# <name>.git (bare) -> <name>. Prints nothing when it cannot be told.
_c2_info_name_from_git_dir() {
    local dir="${1:-}" base=""
    while [[ "$dir" == */ && "$dir" != "/" ]]; do dir="${dir%/}"; done
    base="${dir##*/}"
    if [[ "$base" == ".git" ]]; then
        dir="${dir%/*}"
        base="${dir##*/}"
    else
        base="${base%.git}"
    fi
    case "$base" in
        "" | "." | "..") return 0 ;;
    esac
    printf '%s' "$base"
}

_c2_info_collect_identity() {
    local out="" rc=0 git_dir="" is_bare="" inside="" prefix="" common="" gd_n="" cd_n=""

    c2_repo_identity git_dir is_bare inside || rc=$?
    if ((rc == 2)); then
        c2_die_not_repo "No Git repository was found in the current directory."
    elif ((rc != 0)); then
        c2_die "$E_GIT" "Git could not read this repository." \
            "" \
            "$(c2_redact "$C2_REPO_IDENTITY_ERR")" \
            "" \
            "Nothing was changed."
    fi
    if [[ -z "$git_dir" || ("$is_bare" != true && "$is_bare" != false) || ("$inside" != true && "$inside" != false) ]]; then
        c2_die "$E_GIT" "Git returned unexpected output while locating the repository." \
            "" "Nothing was changed."
    fi

    _C2_INFO_GIT_DIR="$git_dir"
    if [[ "$is_bare" == true ]]; then
        _C2_INFO_TYPE="bare"
    elif [[ "$inside" == true ]]; then
        _C2_INFO_TYPE="working"
    else
        _C2_INFO_TYPE="git-dir"
    fi

    if [[ "$_C2_INFO_TYPE" == "working" ]]; then
        _C2_INFO_ROOT="$(c2_git_read rev-parse --show-toplevel 2>/dev/null)" || _C2_INFO_ROOT=""
        if [[ -n "$_C2_INFO_ROOT" ]]; then
            prefix="$(c2_git_read rev-parse --show-prefix 2>/dev/null)" || prefix=""
            _C2_INFO_WORKDIR="${_C2_INFO_ROOT%/}/${prefix%/}"
            _C2_INFO_WORKDIR="${_C2_INFO_WORKDIR%/}"
        else
            _c2_info_warn "The repository root could not be determined."
        fi
    fi

    # A linked worktree has its own Git directory but shares the common one.
    common="$(c2_git_read rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || common=""
    if [[ -z "$common" ]]; then
        common="$(c2_git_read rev-parse --git-common-dir 2>/dev/null)" || common=""
        if [[ -n "$common" ]]; then
            common="$(c2_abs_dir "$common")" || common=""
        fi
    fi
    if [[ -n "$common" ]]; then
        _C2_INFO_COMMON_DIR="$common"
        gd_n="$(c2_abs_dir "$git_dir")" || gd_n=""
        cd_n="$(c2_abs_dir "$common")" || cd_n=""
        if [[ -n "$gd_n" && -n "$cd_n" ]]; then
            if [[ "$gd_n" == "$cd_n" ]]; then
                _C2_INFO_LINKED="false"
            else
                _C2_INFO_LINKED="true"
            fi
        fi
    fi

    # Name: never taken from .git/worktrees/<id>.
    if [[ "$_C2_INFO_TYPE" == "working" && "$_C2_INFO_LINKED" != "true" && -n "$_C2_INFO_ROOT" ]]; then
        _C2_INFO_NAME="${_C2_INFO_ROOT%/}"
        _C2_INFO_NAME="${_C2_INFO_NAME##*/}"
        case "$_C2_INFO_NAME" in
            "" | "." | "..") _C2_INFO_NAME="" ;;
        esac
    elif [[ "$_C2_INFO_LINKED" == "true" ]]; then
        _C2_INFO_NAME="$(_c2_info_name_from_git_dir "$_C2_INFO_COMMON_DIR")"
    else
        _C2_INFO_NAME="$(_c2_info_name_from_git_dir "$git_dir")"
    fi

    out="$(c2_git_read rev-parse --is-shallow-repository 2>/dev/null)" || out=""
    case "$out" in
        true | false) _C2_INFO_SHALLOW="$out" ;;
    esac
    return 0
}

_c2_info_collect_head() {
    local branch=""
    branch="$(c2_current_branch)"
    _C2_INFO_BRANCH="$branch"

    if c2_has_commits; then
        _C2_INFO_HEAD_STATE="commit"
        _C2_INFO_HEAD_FULL="$(c2_git_read rev-parse --verify --quiet HEAD 2>/dev/null)" || _C2_INFO_HEAD_FULL=""
        _C2_INFO_HEAD_SHORT="$(c2_head_short)"
        if [[ -z "$branch" ]]; then
            _C2_INFO_DETACHED="true"
        else
            _C2_INFO_DETACHED="false"
        fi
    elif [[ -n "$branch" ]] && ! c2_branch_exists "$branch"; then
        _C2_INFO_HEAD_STATE="unborn"
        _C2_INFO_DETACHED="false"
    else
        # HEAD names a branch that exists, or names nothing at all: the
        # repository is damaged. That is an error, not a missing detail.
        c2_die "$E_GIT" "Git cannot resolve HEAD in this repository." \
            "" \
            "HEAD does not point to a commit and is not an empty new branch." \
            "The repository may be damaged. Nothing was changed."
    fi
    return 0
}

_c2_info_collect_commit() {
    local out="" rc=0 id="" short="" author="" date="" subject="" msg=""

    [[ "$_C2_INFO_HEAD_STATE" == "commit" ]] || return 0

    # Unit separator (0x1f) cannot occur in these fields, so the split is exact.
    out="$(c2_git_read log -1 --no-show-signature --format='%H%x1f%h%x1f%an%x1f%cI%x1f%s' HEAD -- 2>/dev/null)" || rc=$?
    if ((rc != 0)) || [[ -z "$out" ]]; then
        # HEAD names a commit, but it cannot be read: genuine damage.
        msg="$(LC_ALL=C c2_git_read log -1 --format=%H HEAD -- 2>&1)" || true
        c2_die "$E_GIT" "Git cannot read the latest commit." \
            "" \
            "$(c2_redact "$msg")" \
            "" \
            "The repository may be damaged. Nothing was changed."
    fi
    IFS=$'\x1f' read -r id short author date subject <<<"$out" || true
    _C2_INFO_COMMIT_AUTHOR="$author"
    _C2_INFO_COMMIT_DATE="$date"
    _C2_INFO_COMMIT_SUBJECT="$subject"
    [[ -n "$id" ]] && _C2_INFO_HEAD_FULL="$id"
    [[ -n "$short" ]] && _C2_INFO_HEAD_SHORT="$short"
    return 0
}

_c2_info_collect_remotes() {
    local names="" rc=0 name="" fetch_all="" push_all="" fetch="" push="" extra=0 explicit=0 line=""
    local -a fetch_lines=()

    names="$(c2_git_read remote 2>/dev/null)" || rc=$?
    if ((rc != 0)); then
        _c2_info_warn "The list of remotes could not be read."
        return 0
    fi
    [[ -n "$names" ]] || return 0

    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        fetch="" push="" extra=0 explicit=0

        fetch_all="$(c2_git_read remote get-url --all "$name" 2>/dev/null)" || fetch_all=""
        if [[ -n "$fetch_all" ]]; then
            mapfile -t fetch_lines <<<"$fetch_all"
            fetch="$(c2_redact_url "${fetch_lines[0]}")"
            extra=$((${#fetch_lines[@]} - 1))
        fi

        if c2_git_read config --get-all "remote.${name}.pushurl" >/dev/null 2>&1; then
            explicit=1
        fi
        push_all="$(c2_git_read remote get-url --push --all "$name" 2>/dev/null)" || push_all=""
        if [[ -n "$push_all" ]]; then
            line="${push_all%%$'\n'*}"
            push="$(c2_redact_url "$line")"
        fi
        # Show the push URL only when it is explicit or differs from fetch.
        if ((explicit == 0)) && [[ "$push" == "$fetch" ]]; then
            push=""
        fi

        _C2_INFO_REMOTE_NAME+=("$name")
        _C2_INFO_REMOTE_FETCH+=("$fetch")
        _C2_INFO_REMOTE_PUSH+=("$push")
        _C2_INFO_REMOTE_EXTRA+=("$extra")
    done <<<"$names"
    return 0
}

# Counts the lines of a Git listing (0 for an empty one).
_c2_info_count_lines() {
    local text="${1:-}"
    local -a arr=()
    if [[ -z "$text" ]]; then
        printf '0'
        return 0
    fi
    mapfile -t arr <<<"$text"
    printf '%s' "${#arr[@]}"
}

_c2_info_collect_stats() {
    local out="" rc=0
    local -a revs=(--branches --tags --remotes)

    if [[ "$_C2_INFO_HEAD_STATE" == "commit" ]]; then
        revs=(HEAD "${revs[@]}")
    fi
    out="$(c2_git_read rev-list --count "${revs[@]}" 2>/dev/null)" || rc=$?
    if ((rc == 0)) && [[ "$out" =~ ^[0-9]+$ ]]; then
        _C2_INFO_COMMITS="$out"
    else
        _c2_info_warn "The commit count could not be determined."
    fi

    rc=0
    out="$(c2_git_read for-each-ref --format='%(refname)' refs/tags 2>/dev/null)" || rc=$?
    if ((rc == 0)); then
        _C2_INFO_TAGS="$(_c2_info_count_lines "$out")"
    else
        _c2_info_warn "The tag count could not be determined."
    fi

    # refs/stash is absent when there are no stashes: that is zero, not an error.
    rc=0
    c2_git_read show-ref --verify --quiet refs/stash >/dev/null 2>&1 || rc=$?
    if ((rc == 1)); then
        _C2_INFO_STASHES="0"
    elif ((rc == 0)); then
        rc=0
        out="$(c2_git_read rev-list --walk-reflogs --count refs/stash 2>/dev/null)" || rc=$?
        if ((rc == 0)) && [[ "$out" =~ ^[0-9]+$ ]]; then
            _C2_INFO_STASHES="$out"
        else
            _c2_info_warn "The stash count could not be determined."
        fi
    else
        _c2_info_warn "The stash count could not be determined."
    fi
    return 0
}


# ==============================================================================
# ENTRY POINT
# ==============================================================================

c2_info_collect() {
    _c2_info_reset
    _c2_info_collect_identity
    _c2_info_collect_head
    _c2_info_collect_commit
    _c2_info_collect_remotes
    _c2_info_collect_stats
    return 0
}
