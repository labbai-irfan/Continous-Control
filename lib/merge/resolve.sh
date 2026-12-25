#!/usr/bin/env bash
# ==============================================================================
# C2 — merge support | step-by-step conflict help
# File: lib/merge/resolve.sh
# Load: c2_load_module merge resolve
# API:  _c2_resolve_load          reads the conflicted files
#       _c2_resolve_describe I    one line about file I
#       _c2_resolve_guide         asks about each file (needs a terminal)
#
# "Mine" is always the user's own work. Git's "ours" is something else in a
# rebase: there it is the branch being rebased onto, and "theirs" is the user's
# commit. Everything here works with stage numbers (2 = ours, 3 = theirs).
#
# Keeping one side of a text file only decides the places that clash; what the
# other side changed elsewhere in the file stays, as in a normal merge.
#
# DANGER: replaces the conflicted file on disk. Asks first when it was edited.
# `git checkout -m -- FILE` brings a solved conflict back until the commit.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_MERGE_RESOLVE_LOADED:-}" ]]; then return 0; fi
_C2_MERGE_RESOLVE_LOADED=1

_C2_RESOLVE_ROOT=""
_C2_RESOLVE_TMP=""
_C2_RESOLVE_FILES=()
declare -gA _C2_RESOLVE_MODE=() _C2_RESOLVE_SHA=() # key: "<stage> <path>"

# Paths are relative to the top folder and never patterns.
_c2_resolve_git() { git -C "$_C2_RESOLVE_ROOT" --literal-pathspecs "$@"; }
# The same for commands that change something: logged, but without a spinner.
_c2_resolve_change() {
    c2_log_cmd git "$@"
    _c2_resolve_git "$@"
}

_c2_resolve_load() {
    local rec="" meta="" path="" last="" mode="" sha="" stage=""
    _C2_RESOLVE_ROOT="$(git rev-parse --show-toplevel)" || return 1
    _C2_RESOLVE_FILES=()
    _C2_RESOLVE_MODE=()
    _C2_RESOLVE_SHA=()
    # -z: any name is possible. "<mode> <sha> <stage>TAB<path>", sorted by path.
    while IFS= read -r -d '' rec; do
        meta="${rec%%$'\t'*}"
        path="${rec#*$'\t'}"
        read -r mode sha stage <<<"$meta"
        _C2_RESOLVE_MODE["$stage $path"]="$mode"
        _C2_RESOLVE_SHA["$stage $path"]="$sha"
        if ((${#_C2_RESOLVE_FILES[@]} == 0)) || [[ "$path" != "$last" ]]; then
            _C2_RESOLVE_FILES+=("$path")
        fi
        last="$path"
    done < <(_c2_resolve_git ls-files -u -z)
}

_c2_resolve_has() { [[ -n "${_C2_RESOLVE_SHA["$1 $2"]:-}" ]]; }

# Conflict marks in the file on disk, into _C2_RESOLVE_MARKS.
_C2_RESOLVE_MARKS=0
_c2_resolve_count_marks() {
    local file="$_C2_RESOLVE_ROOT/$1"
    _C2_RESOLVE_MARKS=0
    if [[ -f "$file" && ! -L "$file" ]]; then
        _C2_RESOLVE_MARKS="$(LC_ALL=C grep -a -c -E '^(<<<<<<<|>>>>>>>)([[:space:]]|$)' <"$file")" || true
        # One place has an opening and a closing mark; half a place still counts.
        _C2_RESOLVE_MARKS=$(((${_C2_RESOLVE_MARKS:-0} + 1) / 2))
    fi
}

# What happened to a file, into _C2_RESOLVE_KIND: text, whole (one side must be
# taken as it is: binary, link, no common version), deleted, submodule.
_C2_RESOLVE_KIND=""
_c2_resolve_kind() {
    local path="$1" stage="" mode="" size=""
    _C2_RESOLVE_KIND=text
    for stage in 1 2 3; do
        mode="${_C2_RESOLVE_MODE["$stage $path"]:-}"
        case "$mode" in
            160000) _C2_RESOLVE_KIND=submodule; return 0 ;;
            120000) _C2_RESOLVE_KIND=whole ;;
        esac
    done
    if ! _c2_resolve_has 2 "$path" || ! _c2_resolve_has 3 "$path"; then
        _C2_RESOLVE_KIND=deleted
        return 0
    fi
    if ! _c2_resolve_has 1 "$path"; then
        _C2_RESOLVE_KIND=whole
        return 0
    fi
    # "-  -  path" is how Git counts the lines of a binary file.
    size="$(git diff --numstat "${_C2_RESOLVE_SHA["2 $path"]}" "${_C2_RESOLVE_SHA["3 $path"]}" 2>/dev/null)"
    if [[ "$size" == -$'\t'-* ]]; then _C2_RESOLVE_KIND=whole; fi
}

_c2_resolve_describe() {
    local path="$1" what=""
    _c2_resolve_kind "$path"
    _c2_resolve_count_marks "$path"
    case "$_C2_RESOLVE_KIND" in
        submodule) what="submodule" ;;
        deleted)
            if ! _c2_resolve_has 2 "$path" && ! _c2_resolve_has 3 "$path"; then
                what="deleted or renamed on both sides"
            elif _c2_resolve_has 1 "$path"; then
                what="changed on one side, deleted on the other"
            else
                what="exists on one side only"
            fi
            ;;
        whole)
            what="$_C2_RESOLVE_MARKS conflict block(s)"
            if ((_C2_RESOLVE_MARKS == 0)); then what="the two versions cannot be mixed"; fi
            ;;
        *) what="$_C2_RESOLVE_MARKS conflict block(s)" ;;
    esac
    printf '%s' "$what"
}

# ------------------------------------------------------------------------------
# The two sides
# ------------------------------------------------------------------------------

_C2_RESOLVE_OP=""
_C2_RESOLVE_MINE=2
_C2_RESOLVE_MINE_LABEL=""
_C2_RESOLVE_THEIRS_LABEL=""

# A branch name (or short commit) for the first commit in a state file.
_c2_resolve_name() {
    local sha="" name=""
    sha="$(git rev-parse -q --verify "$1^{commit}" 2>/dev/null)" || return 0
    name="$(git name-rev --name-only --no-undefined --refs='refs/heads/*' --refs='refs/remotes/*' "$sha" 2>/dev/null)" || name=""
    # "branch~2" is a commit further down, which says little.
    if [[ -z "$name" || "$name" == *[~^]* ]]; then name="$(git rev-parse --short "$sha")"; fi
    c2_display_escape "${name#remotes/}"
    printf '%s' "$C2_DISPLAY_OUT"
}

_c2_resolve_sides() {
    local branch="" other=""
    _C2_RESOLVE_OP="$(c2_operation_in_progress)"
    if [[ "$_C2_RESOLVE_OP" == bisect ]]; then _C2_RESOLVE_OP=""; fi
    _C2_RESOLVE_MINE=2
    branch="$(git branch --show-current 2>/dev/null)" || branch=""
    c2_display_escape "$branch"
    _C2_RESOLVE_MINE_LABEL="Keep mine${C2_DISPLAY_OUT:+ ($C2_DISPLAY_OUT)}"
    case "$_C2_RESOLVE_OP" in
        merge)
            other="$(_c2_resolve_name MERGE_HEAD)"
            _C2_RESOLVE_THEIRS_LABEL="Keep theirs${other:+ ($other)}"
            ;;
        rebase)
            _C2_RESOLVE_MINE=3
            _C2_RESOLVE_MINE_LABEL="Keep mine (your commit)"
            _C2_RESOLVE_THEIRS_LABEL="Keep theirs (the branch you are moving onto)"
            ;;
        cherry-pick)
            other="$(_c2_resolve_name CHERRY_PICK_HEAD)"
            _C2_RESOLVE_THEIRS_LABEL="Keep theirs (the copied commit${other:+, $other})"
            ;;
        revert)
            _C2_RESOLVE_MINE_LABEL="Keep the file as it was (do not take the change back)"
            _C2_RESOLVE_THEIRS_LABEL="Take the change back"
            ;;
        am) _C2_RESOLVE_THEIRS_LABEL="Keep theirs (the patch)" ;;
        *)
            if [[ -f "$(c2_git_dir)/SQUASH_MSG" ]]; then
                _C2_RESOLVE_THEIRS_LABEL="Keep theirs (the squashed branch)"
            else
                # A stash, or local changes carried to another branch: both are mine.
                _C2_RESOLVE_MINE_LABEL="Keep the committed version"
                _C2_RESOLVE_THEIRS_LABEL="Keep the stashed (or carried over) version"
            fi
            ;;
    esac
}

# ------------------------------------------------------------------------------
# Solving one file
# ------------------------------------------------------------------------------

# The file mode after a merge: the side that changed it, else the kept side.
_c2_resolve_merged_mode() {
    local path="$1" keep="$2" base="" ours="" theirs=""
    base="${_C2_RESOLVE_MODE["1 $path"]}"
    ours="${_C2_RESOLVE_MODE["2 $path"]}"
    theirs="${_C2_RESOLVE_MODE["3 $path"]}"
    if [[ "$ours" == "$theirs" || "$base" == "$theirs" ]]; then
        printf '%s' "$ours"
    elif [[ "$base" == "$ours" ]]; then
        printf '%s' "$theirs"
    else
        printf '%s' "${_C2_RESOLVE_MODE["$keep $path"]}"
    fi
}

# Writes the three versions of a text file to a temporary folder ($dir).
_c2_resolve_extract() {
    local path="$1" stage=""
    if [[ -z "$_C2_RESOLVE_TMP" ]]; then c2_mktemp _C2_RESOLVE_TMP -d; fi
    for stage in 1 2 3; do
        git cat-file blob "${_C2_RESOLVE_SHA["$stage $path"]}" >"$_C2_RESOLVE_TMP/$stage" || return 1
    done
}

# 0 when the file on disk no longer looks the way Git left it.
_c2_resolve_was_edited() {
    local path="$1" left="" now="" expected=0
    if [[ ! -f "$_C2_RESOLVE_ROOT/$path" || -L "$_C2_RESOLVE_ROOT/$path" ]]; then return 1; fi
    # Git 2.33 and newer record the files exactly as they were left.
    if left="$(git rev-parse -q --verify "AUTO_MERGE:$path" 2>/dev/null)"; then
        now="$(_c2_resolve_git hash-object -- "$path" 2>/dev/null)"
        [[ "$now" != "$left" ]]
        return
    fi
    # Without that: a place that clashes has been solved by hand.
    if [[ "$_C2_RESOLVE_KIND" != text ]]; then return 1; fi
    _c2_resolve_extract "$path" || return 1
    # Its exit status is the number of places that clash (at most 127).
    git merge-file -p "$_C2_RESOLVE_TMP/2" "$_C2_RESOLVE_TMP/1" "$_C2_RESOLVE_TMP/3" >/dev/null 2>&1 || expected=$?
    _c2_resolve_count_marks "$path"
    ((expected < 127 && _C2_RESOLVE_MARKS != expected))
}

# _c2_resolve_keep PATH STAGE - solve the file with one side.
_c2_resolve_keep() {
    local path="$1" keep="$2" side="--ours" blob="" mode=""
    if ((keep == 3)); then side="--theirs"; fi

    if _c2_resolve_was_edited "$path"; then
        c2_warn "You have already edited this file. This replaces your edits."
        c2_confirm "Replace them?" "N" || return 2
    fi
    if ! _c2_resolve_has "$keep" "$path"; then
        _c2_resolve_change rm -q -f -- "$path"
        return
    fi
    if [[ "$_C2_RESOLVE_KIND" == text ]]; then
        _c2_resolve_extract "$path" || return 1
        git merge-file -p "$side" "$_C2_RESOLVE_TMP/2" "$_C2_RESOLVE_TMP/1" \
            "$_C2_RESOLVE_TMP/3" >"$_C2_RESOLVE_TMP/out" || return 1
        blob="$(git hash-object -w --no-filters -- "$_C2_RESOLVE_TMP/out")" || return 1
        mode="$(_c2_resolve_merged_mode "$path" "$keep")"
        # Through the index, so that line endings and other filters are applied.
        _c2_resolve_change update-index --cacheinfo "$mode,$blob,$path" || return 1
        _c2_resolve_change checkout-index -q -f -- "$path"
        return
    fi
    _c2_resolve_change checkout -q "$side" -- "$path" || return 1
    _c2_resolve_change add -- "$path"
}

_c2_resolve_edit() {
    local path="$1" editor=""
    editor="$(git var GIT_EDITOR 2>/dev/null)" || editor=""
    if [[ -z "$editor" ]]; then
        c2_warn "No editor is set. Choose one with:  c2 git-config set --global core.editor nano"
        return 1
    fi
    c2_info "Look for <<<<<<< and >>>>>>>. Keep the lines you want and delete the marks."
    # Like Git: the editor setting is a shell command.
    if ! (cd "$_C2_RESOLVE_ROOT" && sh -c "$editor \"\$@\"" "$editor" "./$path"); then
        c2_warn "The editor reported a problem; the file is not marked as solved."
        return 1
    fi
}

# Marks the file as it is on disk as solved, unless marks are left in it.
_c2_resolve_accept() {
    local path="$1"
    _c2_resolve_count_marks "$path"
    if ((_C2_RESOLVE_MARKS > 0)); then
        c2_warn "The file still has $_C2_RESOLVE_MARKS conflict block(s)."
        return 1
    fi
    c2_confirm "No conflict marks are left. Is the file ready?" "Y" || return 1
    _c2_resolve_change add -- "$path"
}

# _c2_resolve_one PATH POSITION - returns 0 solved, 3 skipped, 4 stop here.
_c2_resolve_one() {
    local path="$1" position="$2" what="" choice="" name="" theirs=$((5 - _C2_RESOLVE_MINE)) rc=0
    local mine_label="" theirs_label=""
    local -a labels=() acts=()
    local C2_MENU_ZERO="Stop here (what is solved stays solved)"

    while true; do
        what="$(_c2_resolve_describe "$path")"
        _c2_resolve_kind "$path"
        _c2_resolve_count_marks "$path"
        c2_display_escape "$path"
        name="$C2_DISPLAY_OUT"
        mine_label="$_C2_RESOLVE_MINE_LABEL"
        theirs_label="$_C2_RESOLVE_THEIRS_LABEL"
        _c2_resolve_has "$_C2_RESOLVE_MINE" "$path" || mine_label+=": delete the file"
        _c2_resolve_has "$theirs" "$path" || theirs_label+=": delete the file"

        labels=() acts=()
        if [[ "$_C2_RESOLVE_KIND" != submodule ]]; then
            labels+=("$mine_label" "$theirs_label")
            acts+=(mine theirs)
        fi
        if [[ "$_C2_RESOLVE_KIND" == text || -n "$(_c2_resolve_editable "$path")" ]]; then
            labels+=("Edit the file")
            acts+=(edit)
            if ((_C2_RESOLVE_MARKS == 0)) && [[ "$_C2_RESOLVE_KIND" == text ]]; then
                labels+=("Use the file as it is now")
                acts+=(accept)
            fi
        fi
        labels+=("Show both versions" "Skip this file for now")
        acts+=(show skip)

        c2_menu choice "$name ($position): $what" "${labels[@]}"
        if ((choice == 0)); then return 4; fi
        rc=0
        case "${acts[choice - 1]}" in
            mine) _c2_resolve_keep "$path" "$_C2_RESOLVE_MINE" || rc=$? ;;
            theirs) _c2_resolve_keep "$path" "$theirs" || rc=$? ;;
            edit) _c2_resolve_edit "$path" && _c2_resolve_accept "$path" || rc=2 ;;
            accept) _c2_resolve_accept "$path" || rc=2 ;;
            show) _c2_resolve_show "$path"; rc=2 ;;
            skip) return 3 ;;
        esac
        if ((rc == 0)); then
            c2_success "Solved: $name"
            return 0
        fi
        if ((rc != 2)); then c2_warn "Git could not do that; the file is still in conflict."; fi
    done
}

# Prints "yes" for a file without a common version that is still ordinary text.
_c2_resolve_editable() {
    if [[ "$_C2_RESOLVE_KIND" == whole ]] && ((_C2_RESOLVE_MARKS > 0)); then echo yes; fi
}

_c2_resolve_show() {
    local path="$1" keep=""
    if [[ "$_C2_RESOLVE_KIND" != deleted && "$_C2_RESOLVE_KIND" != submodule ]]; then
        # "-" lines are mine, "+" lines are theirs.
        c2_info "Lines with - are mine, lines with + are theirs:"
        c2_git_read_safe page diff ":$_C2_RESOLVE_MINE:$path" \
            ":$((5 - _C2_RESOLVE_MINE)):$path" || true
        return 0
    fi
    for keep in 2 3; do
        _c2_resolve_has "$keep" "$path" || continue
        if ((keep == _C2_RESOLVE_MINE)); then
            c2_info "Only my side has this file. Its content:"
        else
            c2_info "Only their side has this file. Its content:"
        fi
        if [[ "$_C2_RESOLVE_KIND" == submodule ]]; then
            printf '%s\n' "${_C2_RESOLVE_SHA["$keep $path"]}"
        else
            c2_git_read_safe page show "${_C2_RESOLVE_SHA["$keep $path"]}" || true
        fi
    done
}

# ------------------------------------------------------------------------------
# All files
# ------------------------------------------------------------------------------

_c2_resolve_guide() {
    local path="" i=0 solved=0 rc=0 total=${#_C2_RESOLVE_FILES[@]}
    _c2_resolve_sides
    for path in "${_C2_RESOLVE_FILES[@]}"; do
        i=$((i + 1))
        rc=0
        _c2_resolve_one "$path" "$i of $total" || rc=$?
        if ((rc == 4)); then break; fi
        if ((rc == 0)); then solved=$((solved + 1)); fi
    done

    if ((solved > 0)); then
        c2_info "To bring a solved conflict back:  git checkout -m -- <file>"
    fi
    if ((solved < total)); then
        c2_info "$((total - solved)) file(s) still in conflict. Go on with:  c2 merge conflicts"
        return 0
    fi
    c2_success "All conflicts are solved."
    _c2_resolve_finish
}

# Offers the last step of the operation that stopped.
_c2_resolve_finish() {
    local op="$_C2_RESOLVE_OP" next=""
    case "$op" in
        merge | rebase) next="c2 $op continue" ;;
        cherry-pick | revert) next="c2 $op --continue" ;;
        am) c2_info "Go on with:  git am --continue"; return 0 ;;
        *) c2_info "Save the result with:  c2 save"; return 0 ;;
    esac
    if ! c2_confirm "Finish the $op now?" "Y"; then
        c2_info "Finish it later with:  $next"
        return 0
    fi
    case "$op" in
        merge) c2_load_module merge continue; c2_merge_continue ;;
        rebase) c2_load_module rebase continue; c2_rebase_continue ;;
        cherry-pick) c2_load_module recovery cherry-pick; c2_recovery_cherry_pick --continue ;;
        revert) c2_load_module recovery revert; c2_recovery_revert --continue ;;
    esac
}
