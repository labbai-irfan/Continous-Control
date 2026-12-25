#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash create  (set uncommitted changes aside)
# Router: c2 stash create  ->  c2_stash_create   (aliases: stash save, stash push)
#
# Saves tracked modifications (and, with -u, untracked files) onto the stash,
# leaving a clean working tree. A clean tree stashes nothing and says so. Not
# destructive: the changes come back with c2 stash pop/apply.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_stash_create_help() {
    cat <<'HELP'
Usage:
  c2 stash create [-m MSG] [--include-untracked] [--keep-index] [-- paths]

Put your uncommitted changes aside, leaving a clean working tree.

Options:
  -m, --message MSG        Description of the stash
  -u, --include-untracked  Also stash new, untracked files
  -k, --keep-index         Keep staged changes in place
  -h, --help               Show this help

Examples:
  c2 stash create -m "half-done login"
  c2 stash create -u
  c2 stash create -m "only the styles" -- css/

Warnings:
  None. Bring the changes back with c2 stash pop.
HELP
}

c2_stash_create() {
    local msg="" have_msg=false untracked=false keep_index=false
    local -a paths=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -m | --message) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "-m needs a message." "Run: c2 stash create --help"
                msg="$1"; have_msg=true; shift ;;
            -m*) msg="${1#-m}"; have_msg=true; shift ;;
            --message=*) msg="${1#--message=}"; have_msg=true; shift ;;
            -u | --include-untracked) untracked=true; shift ;;
            -k | --keep-index) keep_index=true; shift ;;
            -h | --help) c2_stash_create_help; return 0 ;;
            --) shift; paths=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 stash create --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 stash create --help" ;;
        esac
    done

    c2_require_repo
    c2_require_no_operation
    c2_has_commits || c2_die "$E_REPO_STATE" "You need at least one commit before stashing." \
        "" "Make one first:  c2 commit -m \"...\""

    # Is there anything the stash would actually save?
    local -a probe=(status --porcelain)
    [[ "$untracked" == true ]] || probe+=(--untracked-files=no)
    if [[ -z "$(git "${probe[@]}" -- "${paths[@]+"${paths[@]}"}" 2>/dev/null)" ]]; then
        if ((${#paths[@]} > 0)); then c2_info "Nothing to stash in: ${paths[*]}"
        else c2_info "Nothing to stash — your working tree is already clean."; fi
        [[ "$untracked" != true ]] && c2_info "New, untracked files are ignored unless you pass -u."
        return 0
    fi

    local -a gargs=(stash push)
    [[ "$keep_index" == true ]] && gargs+=(--keep-index)
    [[ "$untracked" == true ]] && gargs+=(--include-untracked)
    [[ "$have_msg" == true ]] && gargs+=(-m "$msg")
    if ((${#paths[@]} > 0)); then gargs+=(-- "${paths[@]}"); fi

    c2_section "Stash changes"
    [[ "$have_msg" == true ]] && c2_kv "Message" "$msg"
    c2_kv "Untracked" "$([[ "$untracked" == true ]] && echo included || echo "left in place")"
    c2_kv "Staged" "$([[ "$keep_index" == true ]] && echo "kept in place" || echo stashed)"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]}"
        return 0
    fi

    c2_git "${gargs[@]}"
    if ((${#paths[@]} > 0)); then c2_success "Stashed: ${paths[*]}.  Bring it back with:  c2 stash pop"
    else c2_success "Stashed. Your working tree is clean.  Bring it back with:  c2 stash pop"; fi
}
