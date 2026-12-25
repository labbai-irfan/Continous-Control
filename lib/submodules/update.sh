#!/usr/bin/env bash
# ==============================================================================
# C2 — submodules group | c2 submodule update [--remote] [--no-recursive]
# Router: c2 submodule update  ->  c2_submodules_update
#
# Downloads submodules and checks out the commit this repository expects
# (implies --init, so a prior `c2 submodule init` is not required). --remote
# instead moves each submodule to the LATEST commit of its branch, which
# changes what this repository records — that result must then be committed.
# Contacts the network, so it authorizes first (confirm, or --yes; no terminal
# and no --yes exits 2). Never changes Git config.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_submodules_update_help() {
    cat <<'HELP'
Usage:
  c2 submodule update [--remote] [--no-recursive]

Download submodules and check out the commits this repository expects.

Options:
  --remote        Move each submodule to the latest commit of its branch instead
  --no-recursive  Do not update nested submodules
  -h, --help      Show this help

Pulling submodules contacts the network, so C2 asks first. With no terminal
or in --direct mode, pass --yes (before the command).

Examples:
  c2 submodule update
  c2 submodule update --remote
  c2 --yes submodule update        # no prompt (CI)

Warnings:
  --remote changes the recorded submodule commits (asks first); commit the result.
HELP
}

c2_submodules_update() {
    local remote=false recursive=true
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --remote) remote=true; shift ;;
            --no-recursive) recursive=false; shift ;;
            -h | --help) c2_submodules_update_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 submodule update --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 submodule update --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 submodule update --help" ;;
        esac
    done

    c2_require_repo
    local root=""
    root="$(c2_repo_root)"
    [[ -f "$root/.gitmodules" ]] || c2_die "$E_REPO_STATE" "No .gitmodules file; this repository has no submodules."

    local -a gargs=(submodule update --init)
    [[ "$recursive" == true ]] && gargs+=(--recursive)
    [[ "$remote" == true ]] && gargs+=(--remote)

    c2_section "Update submodules"
    c2_kv "Mode" "$([[ "$remote" == true ]] && echo 'latest remote commit (changes recorded pointers)' || echo 'commit recorded in this repository')"
    c2_kv "Recursive" "$([[ "$recursive" == true ]] && echo yes || echo no)"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]} (nothing downloaded)"
        return 0
    fi

    if c2_interaction_may_prompt; then
        local q="Download/update submodules now?"
        [[ "$remote" == true ]] && q="This moves each submodule to the LATEST remote commit, which changes what this repository records. Continue?"
        c2_confirm_or_cancel "$q" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "Updating submodules contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes submodule update"
    fi

    local rc=0
    c2_git_non_interactive "${gargs[@]}" || rc=$?
    if ((rc != 0)); then
        c2_die "$E_GIT" "Submodule update failed (git exit $rc)." \
            "" "Check the submodule URL(s), your network, and your access."
    fi

    if [[ "$remote" == true ]]; then
        c2_success "Updated to the latest remote commit(s). Commit the new pointers:  c2 stage . && c2 commit"
    else
        c2_success "Submodules match what this repository records."
    fi
}
