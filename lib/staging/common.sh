#!/usr/bin/env bash
# ==============================================================================
# C2 — Staging group (support library)
# File: lib/staging/common.sh
#
# NOT A USER COMMAND — no c2_staging_common in the router.
#
# PURPOSE
#   The parts that `c2 stage` and `c2 unstage` (and partly `c2 restore`) share:
#   flag parsing, the choose-what-to-do dispatch, the interactive guide menu,
#   the "advanced: parts of a file" runner and the staged-files summary.
#   Each command keeps only what is really different: its git commands and
#   its wording.
#
# LOAD
#   c2_load_module staging common      (also loads changes files)
#
# CALLBACK CONTRACT (c2_staging_dispatch / c2_staging_guide)
#   <name> is "stage" or "unstage". The command file must define:
#     _c2_staging_<name>_pathspecs <pathspec...>   apply to those paths
#     _c2_staging_<name>_select_hunks [paths...]   advanced, parts of a file
#     _c2_staging_<name>_show_summary              print the result
#
# API
#   c2_staging_parse_args <name> "$@"       -> _C2_STAGING_ALL/_PATCH/_PATHS
#   c2_staging_dispatch <name> <all> <patch> [paths...]
#   c2_staging_guide <name> <refresh_fn> <empty_msg> <heading> <intro> \
#                    <question> <cancel_msg>
#   c2_staging_run_hunks <noop_msg> <done_msg> <git args...>
#   c2_staging_print_summary <heading> <one_msg> <many_msg_with_%s>
#   c2_staging_require_terminal <name>
#   c2_staging_require_hunk_terminal <flag>
#   c2_staging_noun <count>                 -> "file" | "files"
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_STAGING_COMMON_LOADED:-}" ]]; then return 0; fi
_C2_STAGING_COMMON_LOADED=1

c2_load_module changes files

# Result of c2_staging_parse_args.
_C2_STAGING_ALL=false
_C2_STAGING_PATCH=false
_C2_STAGING_PATHS=()

# ------------------------------------------------------------------------------
# c2_staging_parse_args
#   What:    Parses -a/--all, -p/--select/--patch, "--" and paths.
#   Args:    $1 - command name (stage|unstage), used in the help hint
#            $2.. - the command's arguments
#   Returns: 0. Results in _C2_STAGING_ALL, _C2_STAGING_PATCH, _C2_STAGING_PATHS.
#            Unknown options exit E_USAGE.
# ------------------------------------------------------------------------------
c2_staging_parse_args() {
    local name="${1:-stage}"
    shift || true

    _C2_STAGING_ALL=false
    _C2_STAGING_PATCH=false
    _C2_STAGING_PATHS=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -a | --all)
                _C2_STAGING_ALL=true
                shift
                ;;
            -p | --select | --patch)
                _C2_STAGING_PATCH=true
                shift
                ;;
            --)
                shift
                _C2_STAGING_PATHS+=("$@")
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 $name --help"
                ;;
            *)
                _C2_STAGING_PATHS+=("$1")
                shift
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# c2_staging_noun
#   Args:    $1 - count
#   Returns: Prints "file" for 1, otherwise "files".
# ------------------------------------------------------------------------------
c2_staging_noun() {
    if (("${1:-0}" == 1)); then
        printf 'file'
    else
        printf 'files'
    fi
}

# ------------------------------------------------------------------------------
# c2_staging_require_terminal / c2_staging_require_hunk_terminal
#   What:    Dies with E_USAGE when a guide or a hunk picker has no terminal.
#   Args:    $1 - command name (guide) or flag name (hunks)
# ------------------------------------------------------------------------------
c2_staging_require_terminal() {
    if ! c2_interaction_may_prompt; then
        c2_die "$E_USAGE" "Interactive guide needs a terminal." \
            "" "Use: c2 ${1:-stage} --all  or  c2 ${1:-stage} <files...>"
    fi
}

c2_staging_require_hunk_terminal() {
    if ! c2_interaction_may_prompt; then
        c2_die "$E_USAGE" "${1:---select} requires a terminal (not piped/redirected)."
    fi
}

# ------------------------------------------------------------------------------
# c2_staging_dispatch
#   What:    Chooses what to do from the parsed flags (same order for stage and
#            unstage): hunks, explicit paths, --all, interactive guide.
#   Args:    $1 name, $2 all (true|false), $3 patch (true|false), $4.. paths
#   Returns: 0 (the callbacks die on errors).
# ------------------------------------------------------------------------------
c2_staging_dispatch() {
    local name="${1:-stage}" all="${2:-false}" patch="${3:-false}"
    shift 3 || true

    if [[ "$patch" == "true" ]]; then
        "_c2_staging_${name}_select_hunks" "$@"
    elif (($# > 0)); then
        "_c2_staging_${name}_pathspecs" "$@"
    elif [[ "$all" == "true" ]]; then
        "_c2_staging_${name}_pathspecs" ":/"
    else
        c2_staging_require_terminal "$name"
        "_c2_staging_${name}_interactive_guide"
    fi
    "_c2_staging_${name}_show_summary"
    return 0
}

# ------------------------------------------------------------------------------
# c2_staging_guide
#   What:    The shared interactive menu: everything | pick files | hunks.
#   Args:    $1 name, $2 refresh function (fills _C2_CHANGES_FILES),
#            $3 message when the list is empty, $4 section heading,
#            $5 intro line, $6 menu question, $7 message when cancelled
#   Returns: 0 when finished; exits E_CANCELLED if the user cancels.
# ------------------------------------------------------------------------------
c2_staging_guide() {
    local name="${1:-stage}" refresh="${2:-}" empty_msg="${3:-}" heading="${4:-}" \
        intro="${5:-}" question="${6:-}" cancel_msg="${7:-}"
    local choice=""

    while true; do
        "$refresh"
        if ((${#_C2_CHANGES_FILES[@]} == 0)); then
            c2_info "$empty_msg"
            return 0
        fi

        c2_section "$heading"
        c2_info "$intro"
        _c2_changes_print_numbered_list

        c2_menu choice "$question" \
            "Everything in the list above" \
            "Pick specific files" \
            "Advanced: only parts inside a file"

        case "$choice" in
            1)
                "_c2_staging_${name}_pathspecs" ":/"
                return 0
                ;;
            2)
                if ! _c2_changes_pick_files_interactive \
                    "How do you want to pick files?" 1; then
                    c2_info "No files selected. Back to the menu."
                    continue
                fi
                "_c2_staging_${name}_pathspecs" "${_C2_CHANGES_PICKED[@]}"
                return 0
                ;;
            3)
                "_c2_staging_${name}_select_hunks"
                return 0
                ;;
            *)
                c2_cancelled "$cancel_msg"
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# c2_staging_run_hunks
#   What:    Runs an interactive git command (add -p / restore --staged -p) and
#            reports whether the staged diff changed.
#   Args:    $1 message when nothing changed, $2 message on success,
#            $3.. git arguments
#   Returns: 0.
# ------------------------------------------------------------------------------
c2_staging_run_hunks() {
    local noop_msg="${1:-}" done_msg="${2:-}" before="" after=""
    shift 2 || true

    before="$(git diff --cached)"
    c2_git "$@"
    after="$(git diff --cached)"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run advanced selection. Nothing was changed."
        return 0
    fi
    if [[ "$before" == "$after" ]]; then
        c2_info "$noop_msg"
        return 0
    fi
    c2_success "$done_msg"
}

# ------------------------------------------------------------------------------
# c2_staging_print_summary
#   What:    Prints the staged files (stat) and how many there are.
#   Args:    $1 section heading, $2 message for one file,
#            $3 message for many files (contains %s for the count)
#   Returns: 0 if something is staged and was printed, 1 if nothing is staged
#            (prints nothing, so the caller can say it in its own words).
# ------------------------------------------------------------------------------
c2_staging_print_summary() {
    local total

    if git diff --cached --quiet 2>/dev/null; then
        return 1
    fi

    total="$(c2_changes_count_staged)"
    c2_section "${1:-Prepared}"
    c2_git_read diff --cached --stat
    if ((total == 1)); then
        c2_info "$2"
    else
        # shellcheck disable=SC2059
        c2_info "$(printf "$3" "$total")"
    fi
    return 0
}
