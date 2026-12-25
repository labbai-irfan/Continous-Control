#!/usr/bin/env bash
# ==============================================================================
# C2 — maintenance group | c2 update [--check]
# Router: c2 maintenance update / c2 update  ->  c2_maintenance_update
#
# Updates C2 itself, never the project you are in: C2 is a Git clone, so this
# fetches its own remote and fast-forwards. It refuses when C2's files were
# changed, never merges or rebases, and goes back when the new version does not
# start. Git writes new files instead of changing open ones, so replacing C2
# while it runs is safe; nothing is loaded after the update.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_maintenance_update_help() {
    cat <<'HELP'
Usage:
  c2 update [--check]

Get the newest version of C2 itself. It shows what is new and asks first. Your
projects are not touched. (To get new commits for a project, use c2 sync.)

Options:
  --check     Only say whether there is a new version
  -h, --help  Show this help

Examples:
  c2 update
  c2 update --check
  c2 --yes update      # without asking

Warnings:
  Uses the network. Works only when C2 was installed with git clone.
HELP
}

_c2_update_git() { git -C "$C2_ROOT" "$@"; }

# The version written in lib/core/common.sh of a commit ("" when unreadable).
_c2_update_version() {
    _c2_update_git show "$1:lib/core/common.sh" 2>/dev/null |
        sed -n 's/^readonly C2_VERSION="\([0-9A-Za-z.+-]*\)"$/\1/p'
}

c2_maintenance_update() {
    local check=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --check) check=true; shift ;;
            -h | --help) c2_maintenance_update_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 update --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 update --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" \
                "c2 update updates C2 itself. For your project, use:  c2 sync" "Run: c2 update --help" ;;
        esac
    done
    c2_require_command git

    # Git sets these for hooks; they would point at the project instead of C2.
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX

    # C2's folder must be the top of a clone, not just lie inside some repository.
    local prefix="" top=""
    top="$(_c2_update_git rev-parse --is-inside-work-tree 2>/dev/null)" || top=""
    prefix="$(_c2_update_git rev-parse --show-prefix 2>/dev/null)" || prefix=""
    if [[ "$top" != true || -n "$prefix" ]]; then
        c2_die "$E_REPO_STATE" "C2 cannot update itself: it was not installed with git clone." \
            "" "C2 is in:  $C2_ROOT" "Download the new version and replace that folder."
    fi
    if [[ -z "$(_c2_update_git remote)" ]]; then
        c2_die "$E_REPO_STATE" "C2 does not know where to look for updates." \
            "" "Its folder has no download address:  $C2_ROOT" \
            "Nothing is wrong; this is normal for a copy that is not online."
    fi
    if ! _c2_update_git rev-parse -q --verify '@{upstream}' >/dev/null 2>&1; then
        c2_die "$E_REPO_STATE" "C2 is not on a branch that gets updates." \
            "" "Go to the main branch in:  $C2_ROOT"
    fi
    if [[ -n "$(_c2_update_git status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
        c2_die "$E_REPO_STATE" "C2's own files were changed, so it was not updated." \
            "" "See the changes:  git -C $(printf '%q' "$C2_ROOT") status"
    fi

    if c2_is_dry_run; then
        c2_info "[dry-run] Would look for a new version of C2 and install it."
        return 0
    fi

    c2_info "Looking for a new version of C2..."
    c2_git_non_interactive -C "$C2_ROOT" fetch --quiet ||
        c2_die "$E_GIT" "Could not reach the place C2 comes from." \
            "" "Check your network and try again. Nothing was changed."

    local ahead=0 behind=0 old="" new="" from="${C2_VERSION:-?}" to="" to_id=""
    read -r ahead behind < <(_c2_update_git rev-list --left-right --count 'HEAD...@{upstream}')
    if ((behind == 0)); then
        c2_success "C2 is up to date ($from)."
        return 0
    fi
    if ((ahead > 0)); then
        c2_die "$E_REPO_STATE" "This copy of C2 has its own commits, so it was not updated." \
            "" "$ahead of its own, $behind new ones. Combine them yourself in:  $C2_ROOT"
    fi

    old="$(_c2_update_git rev-parse HEAD)"
    new="$(_c2_update_git rev-parse '@{upstream}')"
    to="$(_c2_update_version "$new")"
    to_id="$(_c2_update_git rev-parse --short "$new")"
    if [[ -n "$to" && "$to" != "$from" ]]; then
        c2_info "New version: $from -> $to"
    else
        c2_info "There are $behind new change(s) to version $from."
    fi
    printf '\n'
    _c2_update_git --no-pager log --no-color --max-count=10 --format='  - %s' "$old..$new" | c2_sanitize_stream
    if ((behind > 10)); then printf '  ... and %s more\n' "$((behind - 10))"; fi
    printf '\n'

    if [[ "$check" == true ]]; then
        c2_info "Install it with:  c2 update"
        return 0
    fi
    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Update C2 now?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "There is no terminal to ask before updating." \
            "" "Allow it (the flag goes before the command):  c2 --yes update"
    fi

    _c2_update_git merge --quiet --ff-only "$new" ||
        c2_die "$E_GIT" "Git could not update C2; its message above says why." "" "C2 is in:  $C2_ROOT"
    if ! bash "$C2_ROOT/c2.sh" --version >/dev/null 2>&1; then
        _c2_update_git reset --quiet --keep "$old" ||
            c2_die "$E_GENERAL" "The new version does not start, and going back failed." \
                "" "Go back with:  git -C $(printf '%q' "$C2_ROOT") reset --keep $old"
        c2_die "$E_GENERAL" "The new version does not start on this computer, so C2 went back to $from."
    fi
    c2_success "C2 is updated to ${to:-$from} ($to_id)."
    c2_info "What is new:  $C2_ROOT/CHANGELOG.md"
}
