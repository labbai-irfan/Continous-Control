#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | shared helpers (a library, not a command)
#
# One place for how the github commands read, ask, change and fail. All calls to
# gh go through lib/core/github.sh.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# _c2_github_show ARGS...: run a read-only gh command, without a pager.
_c2_github_show() {
    GH_PAGER="cat" c2_gh_read "$@" ||
        c2_die "$E_GITHUB" "GitHub could not answer (see above)."
}

# _c2_github_ready EXAMPLE: before a change, make sure that gh is usable and that
# the change can be confirmed. A dry run needs neither.
_c2_github_ready() {
    if c2_is_dry_run; then return 0; fi
    c2_gh_require
    if ! c2_interaction_may_prompt && ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "This changes something on GitHub and needs a confirmation, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  $1"
    fi
}

# _c2_github_change QUESTION DEFAULT ARGS...: confirm, then run gh without letting
# it prompt. Stops with exit 7 when declined and 6 when gh fails.
_c2_github_change() {
    local question="$1" default="$2"
    shift 2
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: $(c2_format_cmd gh "$@")"
        return 0
    fi
    c2_confirm_or_cancel "$question" "$default"
    c2_gh_non_interactive "$@" ||
        c2_die "$E_GITHUB" "GitHub did not accept this (see above)."
}

# _c2_github_ask_text KIND FLAGS_HINT DEFAULT_TITLE: ask for what is missing in the
# caller's title / body / have_title / have_body.
# shellcheck disable=SC2154 # the variables belong to the caller
_c2_github_ask_text() {
    if [[ "$have_title" == false ]]; then
        c2_interaction_may_prompt || c2_die "$E_USAGE" "The $1 needs a title." "" "$2"
        c2_prompt title "Title" "$3" || c2_cancelled "No answer; nothing was created."
        have_title=true
        if [[ "$have_body" == false ]]; then
            c2_prompt body "Description (optional)" "" || c2_cancelled "No answer; nothing was created."
        fi
    fi
    [[ -n "${title//[[:space:]]/}" ]] || c2_die "$E_USAGE" "The title is empty."
}
