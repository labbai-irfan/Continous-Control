#!/usr/bin/env bash
# ==============================================================================
# C2 — tools group | c2 git  (any Git command, with a question before risky ones)
# Router: c2 git ARGS...  ->  c2_tools_git
#
# The arguments reach Git unchanged, with the terminal, and Git's exit code comes
# back. C2 only adds the question before a command that can lose work, and --dry-run.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tools_git_help() {
    cat <<'HELP'
Usage:
  c2 git <git command> [any Git options]

Run any Git command with any of its options, exactly as you would write it after
"git". Use it for everything that has no C2 command of its own.

C2 asks first when the command can lose work or rewrite history, for example
reset --hard, clean -f, push --force, branch -D or rebase. The exit code is Git's.

Options:
  -h, --help  Show this help (help of a Git command: c2 git <command> -h)

Examples:
  c2 git log --oneline --graph -10
  c2 git describe --tags
  c2 git bundle create backup.bundle --all
  c2 --dry-run git reset --hard HEAD~1    # show it, do not run it

Warnings:
  Git runs directly, so C2's search for passwords is skipped: to commit, prefer
  c2 commit. Without a terminal, a risky command needs --yes before "git".
HELP
}

c2_tools_git() {
    if (($# == 0)); then
        c2_tools_git_help
        return 0
    fi
    c2_require_command git

    _C2_RAW_RISK=""
    _C2_RAW_WHY=""
    _C2_RAW_READ=false
    _c2_raw_classify "$@"

    if c2_is_dry_run && [[ "$_C2_RAW_READ" != true ]]; then
        c2_run git "$@"
        return 0
    fi
    case "$_C2_RAW_RISK" in
        force) c2_confirm_force "$_C2_RAW_WHY" "$(c2_format_cmd git "$@")" "yes" ;;
        ask) c2_confirm_destructive "$_C2_RAW_WHY" "$(c2_format_cmd git "$@")" ;;
        change) c2_confirm_or_cancel "$_C2_RAW_WHY Continue?" "N" ;;
    esac

    # Straight to Git: it may need the terminal for an editor, a pager or a question.
    local rc=0
    c2_log_cmd git "$@"
    git "$@" || rc=$?
    return "$rc"
}

# ------------------------------------------------------------------------------
# What a Git command would do
# ------------------------------------------------------------------------------

_c2_raw_risk() {
    _C2_RAW_RISK="$1"
    _C2_RAW_WHY="$2"
}

# _c2_raw_find ARGS...: skip Git's own options (-C dir, -c a=b, ...) and set
# _C2_RAW_SUB to the command, _C2_RAW_PRE and _C2_RAW_REST to what is around it.
_c2_raw_find() {
    _C2_RAW_SUB=""
    _C2_RAW_PRE=()
    _C2_RAW_REST=()
    while (($# > 0)); do
        case "$1" in
            -C | -c | --git-dir | --work-tree | --namespace | --config-env | --attr-source | --super-prefix)
                _C2_RAW_PRE+=("$1")
                if (($# > 1)); then _C2_RAW_PRE+=("$2"); shift; fi
                shift
                ;;
            -*) _C2_RAW_PRE+=("$1"); shift ;;
            *)
                _C2_RAW_SUB="$1"
                shift
                _C2_RAW_REST=("$@")
                return 0
                ;;
        esac
    done
}

# _c2_raw_scan VALUE_LETTERS: sort _C2_RAW_REST into long options, short letters and
# words. VALUE_LETTERS are the short options that take a value ("-m text").
_c2_raw_scan() {
    local values="$1" arg="" letter="" skip=false i=0
    _C2_RAW_LONG=" "
    _C2_RAW_SHORT=""
    _C2_RAW_WORDS=()
    _C2_RAW_PATHS=()
    for ((i = 0; i < ${#_C2_RAW_REST[@]}; i++)); do
        arg="${_C2_RAW_REST[i]}"
        if [[ "$skip" == true ]]; then skip=false; continue; fi
        case "$arg" in
            --)
                _C2_RAW_PATHS=("${_C2_RAW_REST[@]:i+1}")
                _C2_RAW_WORDS+=("${_C2_RAW_PATHS[@]+"${_C2_RAW_PATHS[@]}"}")
                return 0
                ;;
            --*) arg="${arg%%=*}"; _C2_RAW_LONG+="${arg#--} " ;;
            -?*)
                arg="${arg#-}"
                while [[ -n "$arg" ]]; do
                    letter="${arg:0:1}"
                    arg="${arg:1}"
                    _C2_RAW_SHORT+="$letter"
                    if [[ "$values" == *"$letter"* ]]; then
                        if [[ -z "$arg" ]]; then skip=true; fi
                        break
                    fi
                done
                ;;
            *) _C2_RAW_WORDS+=("$arg") ;;
        esac
    done
}

# _c2_raw_has LONG [LETTER]: was this option given? Git accepts a shortened long
# option (--har for --hard), so a beginning counts too.
_c2_raw_has() {
    local given=""
    if [[ -n "${2:-}" && "$_C2_RAW_SHORT" == *"$2"* ]]; then return 0; fi
    for given in $_C2_RAW_LONG; do
        if [[ "$1" == "$given"* ]]; then return 0; fi
    done
    return 1
}

_c2_raw_has_any() {
    local name=""
    for name in "$@"; do
        if _c2_raw_has "$name"; then return 0; fi
    done
    return 1
}

# Replaces a Git alias by what it stands for, so that the real command is judged.
# Returns 1 for a shell alias ("!cmd"), which cannot be judged.
_c2_raw_resolve_alias() {
    local value="" round=0
    local -a words=()
    for ((round = 0; round < 10; round++)); do
        if [[ -z "$_C2_RAW_SUB" ]]; then return 0; fi
        # A Git command cannot be replaced by an alias of the same name.
        if git --list-cmds=main 2>/dev/null | grep -qxF -- "$_C2_RAW_SUB"; then return 0; fi
        value="$(git "${_C2_RAW_PRE[@]+"${_C2_RAW_PRE[@]}"}" config --get "alias.$_C2_RAW_SUB" 2>/dev/null)" || return 0
        if [[ "$value" == '!'* ]]; then return 1; fi
        # Quotes do not matter here: this copy is only looked at, never run.
        read -r -d '' -a words <<<"${value//[\"\']/ }" || true
        _c2_raw_find "${_C2_RAW_PRE[@]+"${_C2_RAW_PRE[@]}"}" "${words[@]+"${words[@]}"}" \
            "${_C2_RAW_REST[@]+"${_C2_RAW_REST[@]}"}"
    done
    return 1
}

# Sets _C2_RAW_READ (only shows something), _C2_RAW_RISK (force, ask, change or
# empty) and _C2_RAW_WHY.
_c2_raw_classify() {
    _c2_raw_find "$@"
    if [[ -z "$_C2_RAW_SUB" ]]; then _C2_RAW_READ=true; return 0; fi
    if ! _c2_raw_resolve_alias; then
        _c2_raw_risk ask "'$_C2_RAW_SUB' is an alias that runs a shell command. C2 cannot tell what it does."
        return 0
    fi

    local values=""
    case "$_C2_RAW_SUB" in
        push) values=o ;;
        clean) values=e ;;
        checkout) values=bB ;;
        switch) values=cC ;;
        restore) values=sU ;;
        branch) values=u ;;
        tag) values=mFu ;;
        commit) values=mFCct ;;
        rebase) values=xsXC ;;
        merge | revert | cherry-pick) values=mFsX ;;
        stash | notes) values=mF ;;
        config) values=ft ;;
        worktree) values=bB ;;
        fetch | pull) values=ojsX ;;
        log | diff | show | shortlog | blame | grep | rev-list) values=nSGLUeCMmfO ;;
    esac
    _c2_raw_scan "$values"
    # Only as the first argument: later it can be the value of another option.
    if [[ "${_C2_RAW_REST[0]:-}" == -h || "${_C2_RAW_REST[0]:-}" == --help ]]; then
        _C2_RAW_READ=true
        return 0
    fi

    _c2_raw_reads && _C2_RAW_READ=true
    if [[ "$_C2_RAW_READ" != true ]]; then _c2_raw_dangers; fi
}

# True when the command only shows something.
_c2_raw_reads() {
    local first="${_C2_RAW_WORDS[0]:-}"
    case "$_C2_RAW_SUB" in
        status | log | show | diff | blame | annotate | grep | describe | shortlog | whatchanged | \
            rev-parse | rev-list | ls-files | ls-tree | cat-file | for-each-ref | show-ref | show-branch | \
            merge-base | name-rev | cherry | range-diff | count-objects | check-ignore | check-attr | \
            check-ref-format | check-mailmap | verify-commit | verify-tag | verify-pack | diff-tree | \
            diff-index | diff-files | diff-pairs | var | version | help)
            # --output writes a file; grep -O opens an editor.
            if _c2_raw_has output || _c2_raw_has open-files-in-pager; then return 1; fi
            if [[ "$_C2_RAW_SUB" == grep && "$_C2_RAW_SHORT" == *O* ]]; then return 1; fi
            return 0
            ;;
        branch)
            [[ -z "$first" ]] || _c2_raw_has list l || return 1
            [[ "$_C2_RAW_SHORT" != *[dDmMcCfut]* ]] &&
                ! _c2_raw_has_any delete move copy force set-upstream-to unset-upstream edit-description track
            ;;
        tag) { [[ -z "$first" ]] || _c2_raw_has list l; } && ! _c2_raw_has delete d ;;
        remote) [[ -z "$first" || "$first" == get-url ]] ;;
        stash) [[ "$first" == list || "$first" == show ]] ;;
        worktree | submodule | sparse-checkout) [[ "$first" == list || "$first" == status ]] ;;
        notes) [[ -z "$first" || "$first" == list || "$first" == show ]] ;;
        reflog) [[ "$first" != expire && "$first" != delete && "$first" != drop && "$first" != write ]] ;;
        bundle) [[ "$first" == verify || "$first" == list-heads ]] ;;
        config) _c2_raw_config_reads ;;
        *) return 1 ;;
    esac
}

_c2_raw_config_reads() {
    if _c2_raw_has_any add unset unset-all replace-all rename-section remove-section edit ||
        [[ "$_C2_RAW_SHORT" == *e* ]]; then return 1; fi
    if _c2_raw_has_any get get-all get-regexp get-urlmatch get-color get-colorbool || _c2_raw_has list l; then return 0; fi
    case "${_C2_RAW_WORDS[0]:-}" in
        get | list) return 0 ;;
        set | unset | rename-section | remove-section | edit) return 1 ;;
    esac
    ((${#_C2_RAW_WORDS[@]} < 2))
}

_c2_raw_dangers() {
    local first="${_C2_RAW_WORDS[0]:-}" word=""
    local lost="Changes that are not committed can be lost, and cannot be brought back."
    local rewrites="This rewrites history: the commits get new IDs."

    case "$_C2_RAW_SUB" in
        push)
            if _c2_raw_has dry-run n; then return 0; fi
            for word in "${_C2_RAW_WORDS[@]:1}"; do
                if [[ "$word" == [+:]* ]]; then first=forced; fi
            done
            if [[ "$first" == forced || "$_C2_RAW_SHORT" == *[fd]* ]] ||
                _c2_raw_has_any force force-with-lease mirror delete prune; then
                _c2_raw_risk force "This can delete or overwrite commits on the remote that other people rely on."
            fi
            ;;
        reset)
            if _c2_raw_has hard; then
                _c2_raw_risk force "A hard reset throws away commits and ALL changes that are not committed."
            elif _c2_raw_has merge; then _c2_raw_risk ask "$lost"; fi
            ;;
        clean)
            if _c2_raw_has dry-run n || _c2_raw_has interactive i; then return 0; fi
            _c2_raw_risk ask "This deletes files that Git does not track. They cannot be brought back."
            ;;
        checkout) _c2_raw_checkout_loses && _c2_raw_risk ask "$lost" ;;
        switch)
            if [[ "$_C2_RAW_SHORT" == *[fC]* ]] || _c2_raw_has_any force force-create discard-changes; then
                _c2_raw_risk ask "$lost Commits of an existing branch can be lost too."
            fi
            ;;
        restore)
            if _c2_raw_has staged S && ! _c2_raw_has worktree W; then return 0; fi
            _c2_raw_risk ask "$lost"
            ;;
        branch)
            if [[ "$_C2_RAW_SHORT" == *[DMCf]* ]] || _c2_raw_has force; then
                _c2_raw_risk ask "This can lose the commits of a branch."
            fi
            ;;
        tag)
            if [[ "$_C2_RAW_SHORT" == *[df]* ]] || _c2_raw_has_any delete force; then
                _c2_raw_risk ask "This deletes or moves a tag."
            fi
            ;;
        stash)
            if [[ "$first" == drop || "$first" == clear ]]; then
                _c2_raw_risk ask "This deletes work that you set aside."
            fi
            ;;
        rm)
            if _c2_raw_has force f && ! _c2_raw_has cached; then _c2_raw_risk ask "$lost"; fi
            ;;
        mv) if _c2_raw_has force f; then _c2_raw_risk ask "This can overwrite a file."; fi ;;
        commit)
            if _c2_raw_has amend; then _c2_raw_risk ask "This replaces the last commit with a new one."; fi
            ;;
        rebase)
            if _c2_raw_has_any continue quit edit-todo show-current-patch; then return 0; fi
            _c2_raw_risk ask "$rewrites"
            ;;
        merge | revert | cherry-pick | am)
            if _c2_raw_has_any abort skip; then _c2_raw_risk ask "This throws away the work done in this $_C2_RAW_SUB."; fi
            ;;
        fetch)
            for word in "${_C2_RAW_WORDS[@]:1}"; do
                if [[ "$word" == +* && "$word" != *:refs/remotes/* ]]; then first=forced; fi
            done
            if [[ "$first" == forced ]] || _c2_raw_has force f; then
                _c2_raw_risk ask "This can overwrite local branches or tags."
            fi
            ;;
        filter-branch | filter-repo | history | replay | fast-import) _c2_raw_risk force "$rewrites" ;;
        update-ref | symbolic-ref | replace | refs)
            _c2_raw_risk ask "This changes branches or tags directly, without Git's usual checks."
            ;;
        reflog | prune | repack | gc)
            # reflog only gets here with expire, delete, drop or write
            if [[ "$_C2_RAW_SUB" == prune ]] && _c2_raw_has dry-run n; then return 0; fi
            if [[ "$_C2_RAW_SUB" == gc ]] && ! _c2_raw_has prune; then return 0; fi
            if [[ "$_C2_RAW_SUB" == repack && "$_C2_RAW_SHORT" != *a* ]]; then return 0; fi
            _c2_raw_risk ask "Lost commits can no longer be brought back after this."
            ;;
        worktree)
            if [[ "$_C2_RAW_SHORT" == *[fB]* ]] || _c2_raw_has force; then _c2_raw_risk ask "$lost"; fi
            ;;
        submodule)
            if _c2_raw_has force f; then _c2_raw_risk ask "Changes inside the submodules can be lost."; fi
            ;;
        remote)
            if [[ "$first" == remove || "$first" == rm ]]; then
                _c2_raw_risk ask "This removes a remote and what Git knows about its branches."
            fi
            ;;
        notes)
            if [[ "$first" == remove || "$first" == prune ]] || _c2_raw_has force f; then
                _c2_raw_risk ask "This deletes or replaces notes."
            fi
            ;;
        read-tree | checkout-index) _c2_raw_risk ask "$lost" ;;
        config)
            if _c2_raw_has_any global system; then
                _c2_raw_risk change "This changes Git's settings for every project on this computer."
            fi
            ;;
        lfs)
            if [[ "$first" == prune || "$first" == migrate ]]; then
                _c2_raw_risk ask "This deletes local LFS files or rewrites history."
            fi
            ;;
        send-email | imap-send) _c2_raw_risk change "This sends your patches by email." ;;
    esac
    return 0
}

# "git checkout" both changes branch (safe) and overwrites files (not safe).
_c2_raw_checkout_loses() {
    if [[ "$_C2_RAW_SHORT" == *[fB]* ]] || _c2_raw_has_any force pathspec-from-file; then return 0; fi
    if ((${#_C2_RAW_PATHS[@]} > 0)); then return 0; fi
    if [[ "$_C2_RAW_SHORT" == *[bdt]* ]] || _c2_raw_has_any orphan detach track; then return 1; fi
    if ((${#_C2_RAW_WORDS[@]} > 1)); then return 0; fi
    local word="${_C2_RAW_WORDS[0]:-}"
    if [[ -z "$word" || "$word" == - ]]; then return 1; fi
    local -a git=(git "${_C2_RAW_PRE[@]+"${_C2_RAW_PRE[@]}"}")
    if "${git[@]}" rev-parse -q --verify "$word^{commit}" >/dev/null 2>&1; then return 1; fi
    # A branch that only exists on a remote is created; anything else is a path.
    [[ -z "$("${git[@]}" for-each-ref --format=x "refs/remotes/*/$word" 2>/dev/null)" ]]
}
