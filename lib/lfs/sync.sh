#!/usr/bin/env bash
# ==============================================================================
# C2 — lfs group | c2 lfs sync [--push]
# Router: c2_lfs_sync
#
# Downloads with git lfs pull; --push then uploads the current branch's files.
#
# Exit codes: 0; 2 usage, or no terminal and no --yes; 3 git-lfs missing; 5 git
# failed; 7 declined; 8 not a repository, LFS not set up, no remote, or --push
# without a branch.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module lfs common

c2_lfs_sync_help() {
    cat <<'HELP'
Usage:
  c2 lfs sync [--push]

Download the LFS files for the current checkout. With --push, also
upload your local LFS files.

Options:
  --push      Upload local LFS objects for the current branch
  -h, --help  Show this help

Examples:
  c2 lfs sync
  c2 lfs sync --push

Warnings:
  Contacts the network, so it asks first. Requires git-lfs.
HELP
}

c2_lfs_sync() {
    local push=false
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_lfs_sync_help; return 0 ;;
            --push) push=true; shift ;;
            -*) c2_die_unknown_option "$1" "c2 lfs sync --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 lfs sync --help" ;;
        esac
    done
    c2_require_repo
    _c2_lfs_require
    _c2_lfs_is_set_up || c2_die "$E_REPO_STATE" "Git LFS is installed but not set up yet." \
        "" "Set it up first:  c2 lfs install"
    c2_has_commits || c2_die "$E_REPO_STATE" "There are no commits yet, so there is nothing to sync."

    # The remote that the branch tracks, else the default one.
    local branch="" remote=""
    branch="$(c2_current_branch)"
    if [[ "$push" == true ]]; then
        c2_require_branch
        c2_require_ref_arg branch "$branch"
    fi
    if [[ -n "$branch" ]]; then remote="$(git config --get "branch.$branch.remote" || true)"; fi
    if [[ -z "$remote" || "$remote" == . ]]; then remote="${DEFAULT_REMOTE:-origin}"; fi
    git remote get-url "$remote" >/dev/null 2>&1 ||
        c2_die "$E_REPO_STATE" "There is no remote called '$remote'." "" "Add one with:  c2 remote add $remote <url>"

    c2_section "Git LFS sync"
    c2_kv "Remote" "$remote ($(c2_redact_url "$(git remote get-url "$remote")"))"
    c2_kv "Download" "files of the current checkout"
    if [[ "$push" == true ]]; then c2_kv "Upload" "files of $branch"; fi
    # A cloned repository can choose the LFS server with a committed .lfsconfig.
    local redirect=""
    redirect="$(git config --file "$(git rev-parse --show-toplevel)/.lfsconfig" \
        --get-regexp '^(lfs|remote\..*)\.(lfs)?(push)?url$' 2>/dev/null | head -n 1 | cut -d ' ' -f 2-)" || true
    if [[ -n "$redirect" ]]; then
        c2_display_escape "$(c2_redact_url "$redirect")"
        c2_warn "This repository's .lfsconfig chooses the LFS server: $C2_DISPLAY_OUT"
    fi
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git lfs pull $remote"
        if [[ "$push" == true ]]; then c2_info "[dry-run] Would run: git lfs push $remote $branch"; fi
        return 0
    fi
    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "$([[ "$push" == true ]] && echo 'Download and upload' || echo Download) LFS files now?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "This contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes lfs sync$([[ "$push" == true ]] && echo ' --push')"
    fi

    # shellcheck disable=SC2034 # read by c2_run; Git LFS shows its own progress
    local SHOW_SPINNER=false
    c2_git_non_interactive lfs pull "$remote" ||
        c2_die "$E_GIT" "The download failed (see above)." "" "Check the remote, your network, and your credentials."
    if [[ "$push" == true ]]; then
        c2_git_non_interactive lfs push "$remote" "$branch" ||
            c2_die "$E_GIT" "The upload failed (see above)." "" "Check the remote, your network, and your credentials."
        c2_success "LFS files downloaded and uploaded."
        c2_info "This sends only the LFS files. Send the commits with:  c2 push"
    else
        c2_success "LFS files downloaded."
    fi
}
