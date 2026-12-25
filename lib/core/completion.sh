#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer | tab completion
# File: lib/core/completion.sh   (loaded by c2.sh only for these two commands)
#
#   c2 completion bash|zsh    prints the script that connects the shell to C2
#   c2 __complete WORDS...    prints the possible values for the last word
#
# The values come from the router tables and the help texts, so they cannot
# drift from what C2 really accepts.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_completion_help() {
    cat <<'HELP'
Usage:
  c2 completion bash
  c2 completion zsh

Print the script that lets the Tab key complete C2 commands, options, branches,
tags and remotes.

Turn it on:
  Bash:  mkdir -p ~/.local/share/bash-completion/completions
         c2 completion bash > ~/.local/share/bash-completion/completions/c2
  Zsh:   add this line to ~/.zshrc, after compinit:
         source <(c2 completion zsh)
Then open a new terminal.
HELP
}

c2_completion_script() {
    case "${1:-}" in
        bash) ;;
        zsh) printf 'autoload -Uz bashcompinit && bashcompinit\n' ;;
        "" | -h | --help) c2_completion_help; return 0 ;;
        *) c2_die "$E_USAGE" "No completion for: $1" "Use: c2 completion bash   or   c2 completion zsh" ;;
    esac
    cat <<'SCRIPT'
_c2_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}" line=""
    COMPREPLY=()
    while IFS= read -r line; do
        if [[ "$line" == "$cur"* ]]; then COMPREPLY+=("$line"); fi
    done < <(command c2 __complete "${COMP_WORDS[@]:1:COMP_CWORD}" 2>/dev/null)
}
complete -o bashdefault -o default -F _c2_complete c2
SCRIPT
}

# Names that the shell would read as code are left out: a repository chooses its
# branch and tag names, and the shell puts a completed word on the command line.
_c2_completion_safe() {
    grep -E '^[A-Za-z0-9_][A-Za-z0-9_./@%+=-]*$' || true
}

_c2_completion_refs() {
    git for-each-ref --format='%(refname:strip=2)' "$1" 2>/dev/null | _c2_completion_safe
}

# Options in an action's help text: the lines that start with a dash. LC_ALL=C
# keeps the order the same in every language.
_c2_completion_options() {
    local fn=""
    fn="$(c2_module_function "$1" "$2")_help"
    c2_load_module "$1" "$2"
    declare -F "$fn" >/dev/null 2>&1 || return 0
    "$fn" | sed -nE 's/^ +(-.*)$/\1/p' | sed -E 's/ {2,}.*//' |
        grep -oE '(^|[ ,])--?[A-Za-z][A-Za-z-]*' | tr -d ' ,' | LC_ALL=C sort -u || true
}

_c2_completion_values() {
    local key="$1" position="$2"
    case "$key" in
        branches/switch | branches/delete | branches/rename | branches/compare | merge/merge | \
            rebase/rebase | rebase/interactive) _c2_completion_refs refs/heads ;;
        tags/delete | tags/push) _c2_completion_refs refs/tags ;;
        remotes/remove | remotes/rename | remotes/update | remotes/prune | remotes/health)
            if ((position == 0)); then git remote 2>/dev/null | _c2_completion_safe; fi ;;
        sync/fetch | sync/pull | sync/push | workflows/sync)
            if ((position == 0)); then git remote 2>/dev/null | _c2_completion_safe
            elif ((position == 1)); then _c2_completion_refs refs/heads; fi ;;
        stash/apply | stash/pop | stash/show | stash/drop) git stash list --format=%gd 2>/dev/null | grep -oE '[0-9]+' || true ;;
        branches/upstream) if ((position == 0)); then _c2_completion_refs refs/remotes; fi ;;
        history/log | history/contributors) _c2_completion_refs refs/heads ;;
        tools/note) if ((position == 0)); then printf '%s\n' show add remove list; fi ;;
        tools/patch) if ((position == 0)); then printf '%s\n' create apply; fi ;;
        tools/git) if ((position == 0)); then git --list-cmds=main,nohelpers 2>/dev/null | _c2_completion_safe; fi ;;
        hooks/manage) if ((position == 0)); then printf '%s\n' show enable disable remove; fi ;;
    esac
    return 0
}

c2_completion_words() {
    local cur="" first="" group="" action="" word=""
    local -a words=() rest=()
    while (($# > 1)); do
        words+=("$1")
        shift
    done
    cur="${1:-}"
    # Global options stand before the command.
    while ((${#words[@]} > 0)) && [[ "${words[0]}" == -* ]]; do words=("${words[@]:1}"); done

    if ((${#words[@]} == 0)); then
        if [[ "$cur" == -* ]]; then
            printf '%s\n' --help --version --verbose --quiet --dry-run --yes --interactive --direct --no-color
        else
            printf '%s\n' "${!C2_SHORTCUT[@]}" "${!C2_GROUP_TITLE[@]}" "${!C2_GROUP_ALIAS[@]}" menu help version completion | LC_ALL=C sort -u
        fi
        return 0
    fi

    first="${words[0]}"
    case "$first" in
        help) ((${#words[@]} > 1)) || printf '%s\n' "${!C2_GROUP_TITLE[@]}" | LC_ALL=C sort; return 0 ;;
        completion) ((${#words[@]} > 1)) || printf '%s\n' bash zsh; return 0 ;;
    esac
    if [[ -n "${C2_SHORTCUT[$first]:-}" ]]; then
        read -r group action <<<"${C2_SHORTCUT[$first]}"
        rest=("${words[@]:1}")
    else
        group="$(c2_router_normalize_group "$first")" || return 0
        if ((${#words[@]} == 1)); then
            [[ "$cur" == -* ]] || printf '%s\n' ${C2_GROUP_ACTIONS[$group]}
            action="${C2_GROUP_DEFAULT[$group]:-}"
            if [[ -n "${C2_GROUP_DEFAULT_ROUTE[$group]:-}" ]]; then
                read -r group action <<<"${C2_GROUP_DEFAULT_ROUTE[$group]}"
            fi
            [[ -n "$action" ]] || return 0
        else
            action="$(c2_router_normalize_action "$group" "${words[1]}")" || return 0
            rest=("${words[@]:2}")
        fi
    fi

    if [[ "$cur" == -* ]]; then
        _c2_completion_options "$group" "$action"
        return 0
    fi
    local position=0
    for word in "${rest[@]+"${rest[@]}"}"; do
        if [[ "$word" != -* ]]; then position=$((position + 1)); fi
    done
    _c2_completion_values "$group/$action" "$position"
}
