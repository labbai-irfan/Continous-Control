#!/usr/bin/env bash
# ==============================================================================
# C2 — status | render (text, short and JSON output)
# File: lib/status/render.sh
# Load: c2_load_module status render
#
# c2_status_line                "On main  ·  2 changes to save" (also the menu's)
# c2_status_print_simple        that line, the files, and what to do next
# c2_status_print_long          REPOSITORY, CHANGES, FILES, NEXT ACTIONS, git status
# c2_status_print_short         one "XY path" line per file
# c2_status_print_json          one JSON object on stdout, nothing else
#
# Reads the result store filled by lib/status/collect.sh. It never runs Git
# (except the raw `git status` text that --long appends). Output goes to STDOUT.
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_STATUS_RENDER_LOADED:-}" ]]; then return 0; fi
_C2_STATUS_RENDER_LOADED=1

c2_load_module changes files

# The default view lists at most this many lines; --short, --long and --json
# always list all of them.
C2_STATUS_LIST_MAX=50
_C2_STATUS_DISP=""         # result of _c2_status_display

# "1 path" / "3 paths"
_c2_status_paths() {
    if (("${1:-0}" == 1)); then
        printf '1 path'
    else
        printf '%s paths' "${1:-0}"
    fi
}

# Sets _C2_STATUS_DISP to a terminal-safe form of a path: control characters
# (newline, tab, ESC, ...) are shown as \n, \t, \xNN so a file name can never
# break the layout or inject terminal escape sequences. --json is exact.
_c2_status_display() {
    c2_display_escape "${1-}"
    _C2_STATUS_DISP="$C2_DISPLAY_OUT"
}

_c2_status_heading() {
    printf '\n%s%s%s\n' "$C_BOLD" "${1:-}" "$C_RESET"
}

# 0 when the named operation is in progress.
_c2_status_op_active() {
    case $'\n'"$_C2_STATUS_OPS"$'\n' in
        *$'\n'"${1:-}"$'\n'*) return 0 ;;
    esac
    return 1
}

_c2_status_bool() {
    if [[ "${1:-}" == true ]]; then printf 'true'; else printf 'false'; fi
}

# ==============================================================================
# TEXT OUTPUT
# ==============================================================================

# "merge", "rebase", ... as a readable list: "merge, bisect"
_c2_status_ops_text() {
    local op="" out="" sep=""
    while IFS= read -r op; do
        [[ -n "$op" ]] || continue
        case "$op" in
            am) op="git am" ;;
        esac
        out+="${sep}${op}"
        sep=", "
    done <<<"$_C2_STATUS_OPS"
    printf '%s' "$out"
}

# One file line: "  [kind]  XY  path" (a rename shows "old -> new").
_c2_status_print_file_line() {
    local i="$1" shown=""
    _c2_status_display "${_C2_CHANGES_REC_PATH[$i]}"
    shown="$_C2_STATUS_DISP"
    if [[ -n "${_C2_CHANGES_REC_ORIG[$i]}" ]]; then
        _c2_status_display "${_C2_CHANGES_REC_ORIG[$i]}"
        shown="${_C2_STATUS_DISP} -> ${shown}"
    fi
    printf '  %s%-17s%s %s  %s\n' "$C_MUTED" "[${_C2_CHANGES_REC_KIND[$i]}]" "$C_RESET" \
        "${_C2_CHANGES_REC_XY[$i]}" "$shown"
}

_c2_status_print_conflict_guidance() {
    local n="$_C2_CHANGES_N_CONFLICTS" cont="" abort=""

    _c2_status_heading "CONFLICTS"
    printf '  %s need to be resolved.\n' "$(_c2_status_paths "$n")"
    printf '  Step by step:  c2 merge conflicts\n'
    printf '  Or by hand:\n'
    printf '  1. Edit each conflicted file and remove the conflict markers.\n'
    printf '  2. Mark it resolved:  c2 stage <path>\n'
    if _c2_status_op_active merge; then
        cont="git merge --continue" abort="git merge --abort"
    elif _c2_status_op_active rebase; then
        cont="git rebase --continue" abort="git rebase --abort"
    elif _c2_status_op_active cherry-pick; then
        cont="git cherry-pick --continue" abort="git cherry-pick --abort"
    elif _c2_status_op_active revert; then
        cont="git revert --continue" abort="git revert --abort"
    elif _c2_status_op_active am; then
        cont="git am --continue" abort="git am --abort"
    fi
    if [[ -n "$cont" ]]; then
        printf '  3. Finish with Git:  %s   (or cancel: %s)\n' "$cont" "$abort"
    fi
}

# "1 change" / "3 changes"
_c2_status_count() {
    if (($1 == 1)); then printf '1 %s' "$2"; else printf '%s %ss' "$1" "$2"; fi
}

# The unfinished operation that must end before other work ("" for none). A bisect
# does not stop anyone from saving.
_c2_status_blocking_op() {
    local op=""
    while IFS= read -r op; do
        if [[ -n "$op" && "$op" != bisect ]]; then
            printf '%s' "$op"
            return 0
        fi
    done <<<"$_C2_STATUS_OPS"
}

# 0 when the branch has commits and a remote exists, but it is on no remote yet.
_c2_status_unpublished() {
    [[ "$_C2_STATUS_HAS_REMOTE" == true && "$_C2_STATUS_HAS_COMMIT" == true &&
        "$_C2_CHANGES_DETACHED" != true && -z "$_C2_CHANGES_UPSTREAM" ]]
}

# ------------------------------------------------------------------------------
# c2_status_line
#   What:    One line that says where the work stands. Used by c2 status and by
#            the home menu, so both use the same words.
#   Args:    None (reads the result store).
# ------------------------------------------------------------------------------
c2_status_line() {
    local line="" sep="  ·  " n=${#_C2_CHANGES_REC_XY[@]}
    if [[ "$C2_SYM_BULLET" == - ]]; then sep="  -  "; fi

    if [[ "$_C2_CHANGES_DETACHED" == true ]]; then
        line="Not on a branch (at $_C2_STATUS_HEAD_SHORT)"
    else
        _c2_status_display "${_C2_CHANGES_BRANCH:-(unknown)}"
        line="On $_C2_STATUS_DISP"
    fi
    if [[ -n "$_C2_STATUS_OPS" ]]; then line+="${sep}unfinished $(_c2_status_ops_text)"; fi
    if ((_C2_CHANGES_N_CONFLICTS > 0)); then
        line+="${sep}$(_c2_status_count "$_C2_CHANGES_N_CONFLICTS" file) in conflict"
    elif ((n > 0)); then
        line+="${sep}$(_c2_status_count "$n" change) to save"
    else
        line+="${sep}nothing to save"
    fi
    if ((${_C2_CHANGES_AHEAD:-0} > 0)); then
        line+="${sep}$(_c2_status_count "$_C2_CHANGES_AHEAD" commit) to send"
    fi
    if ((${_C2_CHANGES_BEHIND:-0} > 0)); then
        line+="${sep}$(_c2_status_count "$_C2_CHANGES_BEHIND" commit) to get"
    fi
    if _c2_status_unpublished; then line+="${sep}not published yet"; fi
    printf '%s\n' "$line"
}

# "  c2 save            Save your work"
_c2_status_hint() { printf '  %-22s %s\n' "$1" "$2"; }

# Only commands that exist are suggested, and only ones that fit the state.
_c2_status_print_hints() {
    local op="" n=${#_C2_CHANGES_REC_XY[@]}
    op="$(_c2_status_blocking_op)"

    if ((_C2_CHANGES_N_CONFLICTS > 0)); then
        _c2_status_hint "c2 merge conflicts" "Solve the conflicts step by step"
    fi
    if [[ -n "$op" ]]; then
        case "$op" in
            merge | rebase)
                ((_C2_CHANGES_N_CONFLICTS > 0)) || _c2_status_hint "c2 $op continue" "Finish the $op"
                _c2_status_hint "c2 $op abort" "Cancel the $op"
                ;;
            cherry-pick | revert)
                ((_C2_CHANGES_N_CONFLICTS > 0)) || _c2_status_hint "c2 $op --continue" "Finish the $op"
                _c2_status_hint "c2 $op --abort" "Cancel the $op"
                ;;
            am)
                ((_C2_CHANGES_N_CONFLICTS > 0)) || _c2_status_hint "git am --continue" "Go on with the patches"
                _c2_status_hint "git am --abort" "Cancel"
                ;;
        esac
        return 0
    fi
    if ((_C2_CHANGES_N_CONFLICTS > 0)); then return 0; fi

    if ((n > 0)); then
        _c2_status_hint "c2 save" "Save your work"
        _c2_status_hint "c2 diff" "See what changed inside the files"
    fi
    if _c2_status_op_active bisect; then _c2_status_hint "c2 bisect reset" "End the search and go back"; fi
    if [[ "$_C2_CHANGES_DETACHED" == true ]]; then
        _c2_status_hint "c2 branch create" "Keep working here, on a new branch"
        _c2_status_hint "c2 switch" "Go to a branch"
    elif _c2_status_unpublished; then
        _c2_status_hint "c2 push" "Publish this branch"
    elif ((${_C2_CHANGES_AHEAD:-0} > 0 && ${_C2_CHANGES_BEHIND:-0} > 0)); then
        _c2_status_hint "c2 sync" "Get the new commits and send yours"
    elif ((${_C2_CHANGES_AHEAD:-0} > 0)); then
        _c2_status_hint "c2 sync" "Send your commits"
    elif ((${_C2_CHANGES_BEHIND:-0} > 0)); then
        _c2_status_hint "c2 sync" "Get the new commits"
    fi
}

# ==============================================================================
# DEFAULT OUTPUT
# ==============================================================================

# A letter of git status in one everyday word.
_c2_status_word() {
    case "$1" in
        '?' | A) printf 'new' ;;
        D) printf 'deleted' ;;
        R) printf 'renamed' ;;
        C) printf 'copied' ;;
        *) printf 'changed' ;;
    esac
}

# _c2_status_print_group WHICH - one line per file of a group:
#   all        every file, whatever its state
#   prepared   what is in the next save (staged)
#   other      what is not
# Stops at C2_STATUS_LIST_MAX lines over all groups (_C2_STATUS_SHOWN).
_C2_STATUS_SHOWN=0
_C2_STATUS_LEFT=0
_c2_status_print_group() {
    local which="$1" i=0 xy="" letter="" word="" shown=""
    for ((i = 0; i < ${#_C2_CHANGES_REC_XY[@]}; i++)); do
        xy="${_C2_CHANGES_REC_XY[$i]}"
        if _c2_changes_is_unmerged "$xy"; then
            if [[ "$which" == prepared ]]; then continue; fi
            word=conflict
        else
            letter="${xy:1:1}"
            case "$which" in
                prepared) _c2_changes_has_index "$xy" || continue; letter="${xy:0:1}" ;;
                other) [[ "$xy" == '??' ]] || _c2_changes_has_worktree "$xy" || continue ;;
                *) if [[ "$letter" == ' ' ]]; then letter="${xy:0:1}"; fi ;;
            esac
            word="$(_c2_status_word "$letter")"
        fi
        if ((_C2_STATUS_SHOWN >= C2_STATUS_LIST_MAX)); then
            _C2_STATUS_LEFT=$((_C2_STATUS_LEFT + 1))
            continue
        fi
        _C2_STATUS_SHOWN=$((_C2_STATUS_SHOWN + 1))
        _c2_status_display "${_C2_CHANGES_REC_PATH[$i]}"
        shown="$_C2_STATUS_DISP"
        if [[ -n "${_C2_CHANGES_REC_ORIG[$i]}" && "$letter" == [RC] ]]; then
            _c2_status_display "${_C2_CHANGES_REC_ORIG[$i]}"
            shown="${_C2_STATUS_DISP} -> ${shown}"
        fi
        printf '  %s%-9s%s %s\n' "$C_MUTED" "$word" "$C_RESET" "$shown"
    done
}

c2_status_print_simple() {
    local n=${#_C2_CHANGES_REC_XY[@]} hints=""
    _C2_STATUS_SHOWN=0
    _C2_STATUS_LEFT=0

    printf '%s%s%s\n' "$C_BOLD" "$(c2_status_line)" "$C_RESET"
    if [[ "$_C2_CHANGES_UPSTREAM_GONE" == true ]]; then
        _c2_status_display "$_C2_CHANGES_UPSTREAM"
        printf '%s no longer exists on the remote.\n' "$_C2_STATUS_DISP"
    fi
    if [[ "$_C2_STATUS_HAS_COMMIT" != true ]]; then printf 'No commits yet.\n'; fi

    # Two groups only when it matters: some files are prepared (staged), some not.
    if ((_C2_CHANGES_N_STAGED > 0 && _C2_CHANGES_N_UNSTAGED + _C2_CHANGES_N_UNTRACKED > 0)); then
        printf '\nPrepared for the next save:\n'
        _c2_status_print_group prepared
        printf '\nOther changes:\n'
        _c2_status_print_group other
    elif ((n > 0)); then
        printf '\n'
        _c2_status_print_group all
    fi
    if ((_C2_STATUS_LEFT > 0)); then
        printf '  ... and %s more. Use --short, --long or --json for the full list.\n' "$_C2_STATUS_LEFT"
    fi

    hints="$(_c2_status_print_hints)"
    if [[ -n "$hints" ]]; then printf '\nNext:\n%s\n' "$hints"; fi
}

# ==============================================================================
# LONG OUTPUT
# ==============================================================================

c2_status_print_long() {
    local i=0 n=0 branch_shown="" upstream_shown="" hints=""

    c2_section "C2 STATUS"

    _c2_status_heading "REPOSITORY"
    if [[ "$_C2_CHANGES_DETACHED" == true ]]; then
        branch_shown="Detached HEAD"
    elif [[ -n "$_C2_CHANGES_BRANCH" ]]; then
        branch_shown="$_C2_CHANGES_BRANCH"
    else
        branch_shown="(unknown)"
    fi
    c2_kv "Branch" "$branch_shown"
    if [[ "$_C2_STATUS_HAS_COMMIT" == true ]]; then
        c2_kv "Commit" "$_C2_STATUS_HEAD_SHORT"
    elif [[ "$_C2_CHANGES_INITIAL" == true ]]; then
        c2_kv "Commit" "none yet (no commits on this branch)"
    else
        c2_kv "Commit" "unavailable"
    fi
    if [[ "$_C2_CHANGES_DETACHED" == true ]]; then
        upstream_shown="Not applicable (detached HEAD)"
    elif [[ -z "$_C2_CHANGES_UPSTREAM" ]]; then
        upstream_shown="Not configured"
    elif [[ "$_C2_CHANGES_UPSTREAM_GONE" == true ]]; then
        upstream_shown="${_C2_CHANGES_UPSTREAM} (no longer exists)"
    else
        upstream_shown="$_C2_CHANGES_UPSTREAM"
    fi
    c2_kv "Upstream" "$upstream_shown"
    c2_kv "Relation" "$_C2_STATUS_RELATION_TEXT"
    if [[ -n "$_C2_STATUS_OPS" ]]; then
        c2_kv "Operation" "$(_c2_status_ops_text) in progress"
    fi
    c2_kv "Root" "$_C2_STATUS_ROOT"
    if [[ "$_C2_STATUS_HAS_COMMIT" == true ]]; then
        c2_kv "Full commit" "$_C2_STATUS_HEAD_FULL"
    fi
    if [[ "$_C2_STATUS_RELATION" != unknown ]]; then
        c2_kv "Note" "Counts use the upstream as last fetched; nothing was fetched."
    fi

    _c2_status_heading "CHANGES"
    c2_kv "Staged" "$(_c2_status_paths "$_C2_CHANGES_N_STAGED")"
    c2_kv "Unstaged" "$(_c2_status_paths "$_C2_CHANGES_N_UNSTAGED")"
    c2_kv "Untracked" "$(_c2_status_paths "$_C2_CHANGES_N_UNTRACKED")"
    c2_kv "Conflicts" "$(_c2_status_paths "$_C2_CHANGES_N_CONFLICTS")"

    n=${#_C2_CHANGES_REC_XY[@]}
    if ((n == 0)); then
        printf '\n  Working tree clean (no uncommitted changes).\n'
    else
        _c2_status_heading "FILES"
        for ((i = 0; i < n; i++)); do
            _c2_status_print_file_line "$i"
        done
    fi

    if ((_C2_CHANGES_N_CONFLICTS > 0)); then
        _c2_status_print_conflict_guidance
    fi
    hints="$(_c2_status_print_hints)"
    _c2_status_heading "NEXT ACTIONS"
    printf '%s\n' "${hints:-  Nothing to do in the working tree.}"

    _c2_status_heading "GIT STATUS"
    c2_git_read status
}

# ==============================================================================
# SHORT OUTPUT: "XY path", like `git status --short`
# ==============================================================================
# Differences from Git: paths are never wrapped in quotes (control characters
# are shown escaped instead), there is no color, and the paths are relative to
# the current folder exactly as `git status --short` prints them.

c2_status_print_short() {
    local i=0 n=${#_C2_CHANGES_REC_XY[@]} shown=""
    for ((i = 0; i < n; i++)); do
        _c2_status_display "${_C2_CHANGES_REC_PATH[$i]}"
        shown="$_C2_STATUS_DISP"
        if [[ -n "${_C2_CHANGES_REC_ORIG[$i]}" ]]; then
            _c2_status_display "${_C2_CHANGES_REC_ORIG[$i]}"
            shown="${_C2_STATUS_DISP} -> ${shown}"
        fi
        printf '%s %s\n' "${_C2_CHANGES_REC_XY[$i]}" "$shown"
    done
}

# ==============================================================================
# JSON OUTPUT
# ==============================================================================
# Stable schema, documented in docs/commands/status.md. A value that cannot be
# known is null, never 0 or "". File paths are relative to the repository root.

_c2_status_json_str() {
    if [[ -z "${1:-}" ]]; then
        printf 'null'
    else
        printf '"%s"' "$(c2_json_escape "$1")"
    fi
}

_c2_status_json_word() {
    local w=""
    w="$(_c2_changes_status_word "${1:-}")"
    _c2_status_json_str "$w"
}

_c2_status_print_json_file() {
    local i="$1" xy="" x="" y="" staged=false unstaged=false conflict=false untracked=false ctype=""
    xy="${_C2_CHANGES_REC_XY[$i]}"
    x="${xy:0:1}"
    y="${xy:1:1}"
    if [[ "$xy" == '??' ]]; then
        untracked=true
    elif _c2_changes_is_unmerged "$xy"; then
        conflict=true
        ctype="$(_c2_changes_conflict_type "$xy")"
    else
        if _c2_changes_has_index "$xy"; then staged=true; fi
        if _c2_changes_has_worktree "$xy"; then unstaged=true; fi
    fi

    printf '    {"path": %s, "orig_path": %s, "xy": "%s", ' \
        "$(_c2_status_json_str "${_C2_CHANGES_REC_RPATH[$i]}")" \
        "$(_c2_status_json_str "${_C2_CHANGES_REC_RORIG[$i]}")" \
        "$(c2_json_escape "$xy")"
    if [[ "$untracked" == true || "$conflict" == true ]]; then
        printf '"index": null, "worktree": null, '
    else
        printf '"index": %s, "worktree": %s, ' \
            "$(_c2_status_json_word "$x")" "$(_c2_status_json_word "$y")"
    fi
    printf '"kind": %s, "staged": %s, "unstaged": %s, "untracked": %s, "conflict": %s, "conflict_type": %s}' \
        "$(_c2_status_json_str "${_C2_CHANGES_REC_KIND[$i]}")" "$staged" "$unstaged" "$untracked" "$conflict" \
        "$(_c2_status_json_str "$ctype")"
}

c2_status_print_json() {
    local i=0 n=${#_C2_CHANGES_REC_XY[@]} sep="," clean=false counts_ok=false
    local ahead="null" behind="null" configured=false limitations="" lsep=""

    if ((n == 0)); then clean=true; fi
    if [[ -n "$_C2_CHANGES_UPSTREAM" ]]; then configured=true; fi
    if [[ -n "$_C2_CHANGES_AHEAD" && -n "$_C2_CHANGES_BEHIND" ]]; then
        counts_ok=true
        ahead="$_C2_CHANGES_AHEAD"
        behind="$_C2_CHANGES_BEHIND"
    fi

    if [[ "$_C2_CHANGES_DETACHED" == true ]]; then
        limitations+="${lsep}\"HEAD is detached: there is no upstream to compare with.\""
        lsep=", "
    elif [[ "$configured" != true ]]; then
        limitations+="${lsep}\"No upstream is configured: ahead and behind are unavailable.\""
        lsep=", "
    elif [[ "$_C2_CHANGES_UPSTREAM_GONE" == true ]]; then
        limitations+="${lsep}\"The upstream branch no longer exists: ahead and behind are unavailable.\""
        lsep=", "
    else
        limitations+="${lsep}\"Ahead and behind use the upstream as last fetched; nothing was fetched.\""
        lsep=", "
    fi

    printf '{\n'
    printf '  "schema_version": 1,\n'
    printf '  "repository": {\n'
    printf '    "root": %s,\n' "$(_c2_status_json_str "$_C2_STATUS_ROOT")"
    printf '    "branch": %s,\n' "$(_c2_status_json_str "$_C2_CHANGES_BRANCH")"
    printf '    "detached": %s,\n' "$(_c2_status_bool "$_C2_CHANGES_DETACHED")"
    printf '    "head": %s,\n' "$(_c2_status_json_str "$_C2_STATUS_HEAD_FULL")"
    printf '    "head_short": %s,\n' "$(_c2_status_json_str "$_C2_STATUS_HEAD_SHORT")"
    printf '    "has_initial_commit": %s\n' "$(_c2_status_bool "$_C2_STATUS_HAS_COMMIT")"
    printf '  },\n'
    printf '  "upstream": {\n'
    printf '    "configured": %s,\n' "$configured"
    printf '    "name": %s,\n' "$(_c2_status_json_str "$_C2_CHANGES_UPSTREAM")"
    printf '    "gone": %s,\n' "$(_c2_status_bool "$_C2_CHANGES_UPSTREAM_GONE")"
    printf '    "ahead": %s,\n' "$ahead"
    printf '    "behind": %s,\n' "$behind"
    printf '    "counts_available": %s,\n' "$counts_ok"
    printf '    "relation": "%s"\n' "$_C2_STATUS_RELATION"
    printf '  },\n'
    printf '  "changes": {\n'
    printf '    "staged": %s,\n' "$_C2_CHANGES_N_STAGED"
    printf '    "unstaged": %s,\n' "$_C2_CHANGES_N_UNSTAGED"
    printf '    "untracked": %s,\n' "$_C2_CHANGES_N_UNTRACKED"
    printf '    "conflicts": %s,\n' "$_C2_CHANGES_N_CONFLICTS"
    printf '    "unique_paths": %s,\n' "$_C2_CHANGES_N_UNIQUE"
    printf '    "clean": %s\n' "$clean"
    printf '  },\n'
    printf '  "operation": {\n'
    printf '    "merge": %s,\n' "$(_c2_status_op_active merge && echo true || echo false)"
    printf '    "rebase": %s,\n' "$(_c2_status_op_active rebase && echo true || echo false)"
    printf '    "am": %s,\n' "$(_c2_status_op_active am && echo true || echo false)"
    printf '    "cherry_pick": %s,\n' "$(_c2_status_op_active cherry-pick && echo true || echo false)"
    printf '    "revert": %s,\n' "$(_c2_status_op_active revert && echo true || echo false)"
    printf '    "bisect": %s\n' "$(_c2_status_op_active bisect && echo true || echo false)"
    printf '  },\n'
    printf '  "files": ['
    if ((n > 0)); then
        printf '\n'
        for ((i = 0; i < n; i++)); do
            if ((i == n - 1)); then sep=""; fi
            _c2_status_print_json_file "$i"
            printf '%s\n' "$sep"
        done
        printf '  '
    fi
    printf '],\n'
    printf '  "limitations": [%s]\n' "$limitations"
    printf '}\n'
}
