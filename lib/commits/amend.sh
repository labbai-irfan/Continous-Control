#!/usr/bin/env bash
# ==============================================================================
# C2 — commits group | c2 amend
# Router: c2 amend = c2 commits amend  ->  c2_commits_amend
#
#   c2 amend [-m MSG] [--no-edit]
#
# Replaces the last commit: new message and/or the staged changes added to it.
# Git itself is called by _c2_commits_git in commit.sh, which stays the only file
# that runs `git commit`.
#
# Rewrites history, so it always asks. When a remote-tracking branch already
# contains the commit, "yes" must be typed. The undo command is printed.
#
# Exit codes: 0 amended (or dry-run); 2 usage (no -m/--no-edit without a
# terminal, bad message); 5 Git or a hook refused; 7 cancelled; 8 not a
# repository, no commits, detached HEAD, operation in progress, nothing to change.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module commits commit

c2_commits_amend_help() {
    cat <<'HELP'
Usage:
  c2 amend [-m MSG | --no-edit] [options]

Change the last commit: its message and/or add the currently staged changes.

Options:
  -m, --message MSG  New commit message (replaces the whole old message)
  --no-edit          Keep the current message
  -a, --all          Stage all changes first
  --author AUTHOR    Record another author: "Name <email>"
  --reset-author     Make yourself the author
  --date DATE        Record another date
  -s, --signoff      Add a "Signed-off-by" line with your name
  -S, --gpg-sign     Sign the commit with your key
  -n, --no-verify    Skip the commit hooks
  --allow-secrets    Go on even if something looks like a password or key
  -h, --help         Show this help

Staged changes are always included, also with -m. Without an option C2 asks for
the message; press Enter to keep the current one. Without a terminal, pass -m or
--no-edit, and --yes (before the command) to confirm.

Examples:
  c2 amend -m "Better message"
  c2 amend --no-edit            # add staged changes to the last commit
  c2 --dry-run amend --no-edit

Warnings:
  Rewrites history. If the commit is already pushed you must type "yes",
  and you will need "c2 push --force" afterwards.
HELP
}

c2_commits_amend() {
    local msg="" have_msg=false no_edit=false all=false allow_secrets=false
    _C2_COMMIT_EXTRA=()

    while (($# > 0)); do
        if [[ "$1" == -a?* ]]; then set -- -a "-${1#-a}" "${@:2}"; fi
        case "$1" in
            -h | --help) c2_commits_amend_help; return 0 ;;
            -a | --all) all=true; shift ;;
            --allow-secrets) allow_secrets=true; shift ;;
            --reset-author) _C2_COMMIT_EXTRA+=("$1"); shift ;;
            -m | --message)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 amend --help"
                msg+="${msg:+$'\n\n'}$2"
                have_msg=true
                shift 2
                ;;
            -m?* | --message=*)
                msg+="${msg:+$'\n\n'}"
                if [[ "$1" == -m* ]]; then msg+="${1#-m}"; else msg+="${1#--message=}"; fi
                have_msg=true
                shift
                ;;
            --no-edit) no_edit=true; shift ;;
            -*)
                _c2_commits_git_option "$@" || c2_die_unknown_option "$1" "c2 amend --help"
                shift "$_C2_COMMIT_SHIFT"
                ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 amend --help" ;;
        esac
    done
    if [[ "$have_msg" == true && "$no_edit" == true ]]; then
        c2_die "$E_USAGE" "Use either -m or --no-edit, not both." "Run: c2 amend --help"
    fi

    c2_require_repo
    c2_has_commits || c2_die "$E_REPO_STATE" "There is no commit to amend yet." \
        "" "Make the first one:  c2 commit -m \"message\""
    c2_require_no_operation
    c2_require_branch

    local old="" old_short="" subject="" staged=false
    old="$(git rev-parse HEAD)"
    old_short="$(git rev-parse --short HEAD)"
    subject="$(git log -1 --format=%s | c2_sanitize_stream)"
    if [[ "$all" == true ]]; then
        c2_commits_require_no_conflicts
        c2_git add -A -- :/
    fi
    if _c2_commits_has_staged; then staged=true; fi
    if [[ "$staged" == true && "$allow_secrets" == false ]] && ! c2_is_dry_run; then
        c2_security_staged_check "c2 amend --allow-secrets"
    fi

    c2_section "Amend last commit"
    c2_kv "Commit" "$old_short  $subject"

    if [[ "$have_msg" == false && "$no_edit" == false ]]; then
        c2_interaction_may_prompt || c2_die "$E_USAGE" "Say what to do with the commit message." \
            "" "New message:     c2 amend -m \"message\"" \
            "Keep the message:  c2 amend --no-edit"
        # An empty answer keeps the whole message, body included.
        c2_prompt msg "New message (Enter keeps the current one)" "" ||
            c2_cancelled "No answer; nothing was changed."
        if [[ -n "${msg//[[:space:]]/}" ]]; then have_msg=true; fi
    fi

    if [[ "$have_msg" == true ]]; then
        _c2_commits_check_message "$msg" "c2 amend -m \"message\""
        c2_display_escape "${msg%%$'\n'*}"
        c2_kv "New message" "$C2_DISPLAY_OUT"
        if [[ -n "$(git log -1 --format=%b)" ]]; then
            c2_warn "The current message has more than one paragraph; all of it is replaced."
        fi
    elif [[ "$staged" == false && ${#_C2_COMMIT_EXTRA[@]} -eq 0 ]]; then
        c2_die "$E_REPO_STATE" "Nothing is staged and the message stays the same, so there is nothing to amend." \
            "" "Stage changes first:  c2 stage" \
            "Or change the message:  c2 amend -m \"message\""
    fi
    if [[ "$staged" == true ]]; then
        c2_kv "Adding" "these staged changes:"
        git --no-pager diff --cached --stat
    fi

    local -a gargs=(--amend "${_C2_COMMIT_EXTRA[@]+"${_C2_COMMIT_EXTRA[@]}"}")
    if [[ "$have_msg" == true ]]; then gargs+=(-m "$msg"); else gargs+=(--no-edit); fi

    local pushed=""
    pushed="$(git for-each-ref --contains "$old" --format='%(refname:short)' refs/remotes)"
    pushed="${pushed%%$'\n'*}"
    if [[ -n "$pushed" ]]; then
        c2_confirm_force \
            "This commit is already on $pushed. Amending replaces it, so people who have it will get a diverged branch, and you will need: c2 push --force" \
            "$(c2_format_cmd git commit "${gargs[@]}")" "yes"
    else
        c2_confirm_or_cancel "Replace commit $old_short?" "Y"
    fi

    _c2_commits_git "${gargs[@]}"
    if c2_is_dry_run; then return 0; fi

    c2_success "Amended: $old_short is now $(git rev-parse --short HEAD): $(git log -1 --format=%s | c2_sanitize_stream)"
    c2_info "Undo (keeps your files as they are):  git reset --soft $old_short"
    if [[ -n "$pushed" ]]; then
        c2_info "Update the remote when ready:  c2 push --force"
    fi
}
