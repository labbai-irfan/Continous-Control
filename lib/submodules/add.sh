#!/usr/bin/env bash
# ==============================================================================
# C2 — submodules group | c2 submodule add  (put another repository inside this one)
# Router: c2 submodule add  ->  c2_submodules_add
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_submodules_add_help() {
    cat <<'HELP'
Usage:
  c2 submodule add <url> [folder] [-b BRANCH]

Put another repository inside this one, in its own folder.

Options:
  -b, --branch BRANCH  Follow this branch of the other repository
  -h, --help           Show this help

Examples:
  c2 submodule add https://github.com/me/library.git libs/library

Warnings:
  Downloads from the network, so it asks first; without a terminal pass --yes.
  Only add repositories you trust.
HELP
}

c2_submodules_add() {
    local branch=""
    local -a words=()
    while (($# > 0)); do
        case "$1" in
            -b | --branch)
                (($# >= 2)) || c2_die "$E_USAGE" "$1 needs a name." "Run: c2 submodule add --help"
                branch="$2"
                shift 2
                ;;
            --branch=*) branch="${1#--branch=}"; shift ;;
            -h | --help) c2_submodules_add_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 submodule add --help" ;;
            *) words+=("$1"); shift ;;
        esac
    done
    ((${#words[@]} > 0)) || c2_die "$E_USAGE" "Name the repository." "Use: c2 submodule add <url> [folder]"
    ((${#words[@]} <= 2)) || c2_die "$E_USAGE" "Unexpected argument: ${words[2]}" "Run: c2 submodule add --help"
    c2_require_repo

    local shown=""
    shown="$(c2_redact_url "${words[0]}")"
    local -a gargs=(submodule add)
    if [[ -n "$branch" ]]; then gargs+=(-b "$branch"); fi
    gargs+=(-- "${words[@]}")
    c2_section "Add submodule"
    c2_kv "From" "$shown"
    if [[ -n "${words[1]:-}" ]]; then c2_kv "Folder" "${words[1]}"; fi
    if c2_is_dry_run; then c2_run git "${gargs[@]}"; return 0; fi
    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Download it into this project?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "This contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes submodule add ..."
    fi
    c2_git_non_interactive "${gargs[@]}" ||
        c2_die "$E_GIT" "The submodule was not added (see above)." "" "Check the URL, the folder, your network and your access."
    c2_success "Added. Save it with:  c2 commit -m \"Add submodule\""
}
