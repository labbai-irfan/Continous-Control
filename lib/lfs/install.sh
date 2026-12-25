#!/usr/bin/env bash
# ==============================================================================
# C2 — lfs group | c2 lfs install [--local]
# Router: c2_lfs_install
#
# Exit codes: 0; 2 usage; 3 git-lfs missing; 5 git failed; 7 declined; 8 --local
# outside a repository.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module lfs common

c2_lfs_install_help() {
    cat <<'HELP'
Usage:
  c2 lfs install [--local]

Set up Git LFS for your user account (default) or only for this repository.

Options:
  --local     Only for the current repository
  -h, --help  Show this help

Examples:
  c2 lfs install
  c2 lfs install --local

Warnings:
  Requires git-lfs. The default changes your global Git config (asks first).
HELP
}

c2_lfs_install() {
    local scope=global in_repo=false
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_lfs_install_help; return 0 ;;
            --local) scope=local; shift ;;
            -*) c2_die_unknown_option "$1" "c2 lfs install --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 lfs install --help" ;;
        esac
    done
    if [[ "$scope" == local ]]; then c2_require_repo; fi
    _c2_lfs_require
    if git rev-parse --git-dir >/dev/null 2>&1; then in_repo=true; fi

    local -a gargs=(lfs install)
    if [[ "$scope" == local ]]; then
        gargs+=(--local)
    else
        c2_confirm_or_cancel "Set up Git LFS in your global Git configuration, for all your repositories?" "Y"
    fi
    # Git LFS fails on any pre-push hook that it did not write, C2's included.
    if [[ "$in_repo" == false || -f "$(git rev-parse --git-path hooks/pre-push)" ]]; then
        gargs+=(--skip-repo)
    fi

    local rc=0
    c2_git_try "${gargs[@]}" || rc=$?
    if c2_is_dry_run; then return 0; fi
    if ((rc != 0)); then
        # The pre-push hook comes first. The post-* ones only matter for file locking,
        # so somebody's own hook there is no reason to stop.
        if ! _c2_lfs_is_set_up || [[ "$in_repo" == false ]] ||
            ! grep -qs 'git lfs pre-push' "$(git rev-parse --git-path hooks/pre-push)"; then
            c2_die "$E_GIT" "Git LFS could not be set up (see above)."
        fi
        c2_warn "Git LFS left one of your own hooks alone (see above). That only affects LFS file locking."
    fi
    if [[ "$in_repo" == true ]] && _c2_lfs_hook_in_the_way; then _c2_lfs_warn_hook; fi
    c2_success "Git LFS is set up $([[ "$scope" == local ]] && echo 'for this repository' || echo 'for your user account')."
    c2_info "Choose what it stores:  c2 lfs track \"*.psd\""
    if [[ "$scope" == global && "$in_repo" == false ]]; then
        c2_info "Run it once inside each repository that you already have, to add the hook that uploads the files."
    fi
}
