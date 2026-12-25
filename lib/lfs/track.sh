#!/usr/bin/env bash
# ==============================================================================
# C2 — lfs group | c2 lfs track [patterns...]
# Router: c2_lfs_track
#
# Exit codes: 0; 2 usage; 3 git-lfs missing; 5 git failed; 8 not a repository, or
# LFS not set up (git add would then store the full files without a word).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module lfs common

c2_lfs_track_help() {
    cat <<'HELP'
Usage:
  c2 lfs track [patterns...]

Without patterns, list what LFS tracks. With patterns, store matching
files with LFS from now on.

Options:
  -h, --help  Show this help

Examples:
  c2 lfs track
  c2 lfs track "*.psd" "*.mp4"

Warnings:
  Quote patterns so the shell does not expand them.
  Commit .gitattributes afterwards (you will be offered to stage it).
HELP
}

c2_lfs_track() {
    local -a patterns=()
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_lfs_track_help; return 0 ;;
            --) shift; patterns+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 lfs track --help" ;;
            "") c2_die "$E_USAGE" "A pattern is empty." "Run: c2 lfs track --help" ;;
            *) patterns+=("$1"); shift ;;
        esac
    done
    c2_require_repo
    _c2_lfs_require
    if ((${#patterns[@]} == 0)); then
        c2_git_read lfs track || c2_die "$E_GIT" "Git LFS could not list the patterns (see above)."
        return 0
    fi
    _c2_lfs_is_set_up || c2_die "$E_REPO_STATE" "Git LFS is installed but not set up yet." \
        "" "Set it up first:  c2 lfs install"

    c2_git lfs track -- "${patterns[@]}"
    if c2_is_dry_run; then return 0; fi

    local pattern="" existing=0
    for pattern in "${patterns[@]}"; do
        if [[ "$pattern" != *[*?[]* && -f "$pattern" ]]; then
            c2_info "'$pattern' is one single file. For a whole type, quote the pattern:  c2 lfs track \"*.${pattern##*.}\""
        fi
    done
    existing="$(git ls-files -- "${patterns[@]}" | wc -l)"
    if ((existing > 0)); then
        c2_info "$((existing)) matching file(s) are already in Git. Commit them again to move them to LFS; old commits keep the full files."
    fi

    # Git LFS writes to the .gitattributes of the current folder.
    if [[ -z "$(git status --porcelain -- .gitattributes)" ]]; then return 0; fi
    if { c2_interaction_may_prompt || c2_is_true "${ASSUME_YES:-false}"; } &&
        c2_confirm "Stage .gitattributes, so that the next commit has it?" "Y"; then
        c2_git add -- .gitattributes
        c2_success "Staged .gitattributes. Commit it with:  c2 commit"
    else
        c2_info "Commit .gitattributes, or others will not use LFS:  c2 stage .gitattributes"
    fi
}
