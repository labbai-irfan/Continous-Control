#!/usr/bin/env bash
# ==============================================================================
# C2 — tags group | c2 tag push [name | --all] [remote]  (publishes to a remote)
# Router: c2 tag push  ->  c2_tags_push
#
# Publishes one tag (an explicit refspec, never a branch) or all tags. It
# contacts the network, so it authorizes first (confirm, or --yes; no terminal
# and no --yes exits 2). It never changes Git config and never force-pushes.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tags_push_help() {
    cat <<'HELP'
Usage:
  c2 tag push [name | --all] [remote]

Publish one tag, or all tags, to the remote (default: DEFAULT_REMOTE / origin).

Options:
  --all       Push every tag
  -h, --help  Show this help

Pushing contacts the network, so C2 asks first. With no terminal or in --direct
mode, pass --yes (before the command).

Examples:
  c2 tag push v1.2.0
  c2 tag push v1.2.0 upstream
  c2 --yes tag push --all

Warnings:
  Published tags are hard to take back. Asks first.
HELP
}

c2_tags_push() {
    local all=false
    local -a positional=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all) all=true; shift ;;
            -h | --help) c2_tags_push_help; return 0 ;;
            --) shift; positional+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 tag push --help" ;;
            *) positional+=("$1"); shift ;;
        esac
    done

    c2_require_repo

    local name="" remote=""
    if [[ "$all" == true ]]; then
        if ((${#positional[@]} > 1)); then
            c2_die "$E_USAGE" "With --all, give at most a remote." "Run: c2 tag push --help"
        fi
        remote="${positional[0]:-}"
    else
        if ((${#positional[@]} == 0)); then
            c2_die "$E_USAGE" "Name a tag, or use --all." \
                "" "Examples:  c2 tag push v1.2.0   |   c2 tag push --all"
        fi
        if ((${#positional[@]} > 2)); then
            c2_die "$E_USAGE" "Unexpected argument: ${positional[2]}" "Run: c2 tag push --help"
        fi
        name="${positional[0]}"
        remote="${positional[1]:-}"
    fi
    [[ -n "$remote" ]] || remote="${DEFAULT_REMOTE:-origin}"

    if [[ "$all" != true ]]; then
        git rev-parse -q --verify "refs/tags/$name" >/dev/null 2>&1 || \
            c2_die "$E_VALIDATION" "No such tag: $name" "" "List tags with:  c2 tag list"
    fi

    if ! git remote get-url "$remote" >/dev/null 2>&1; then
        if [[ -z "$(git remote)" ]]; then
            c2_die "$E_REPO_STATE" "No remotes are configured." "" "Add one with:  c2 remote add origin <url>"
        fi
        c2_die "$E_VALIDATION" "Unknown remote: $remote" "" "Configured remotes: $(git remote | tr '\n' ' ')"
    fi

    local -a gargs=(push "$remote")
    local what=""
    if [[ "$all" == true ]]; then gargs+=(--tags); what="all tags"
    else gargs+=("refs/tags/$name"); what="tag $name"; fi

    c2_section "Push tags"
    c2_kv "To" "$remote"
    c2_kv "Tags" "$what"
    c2_kv "Command" "git ${gargs[*]}"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]} (nothing pushed)"
        return 0
    fi

    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Publish $what to $remote now?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "Pushing tags contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes tag push $([[ "$all" == true ]] && echo --all || echo "$name")"
    fi

    local rc=0
    c2_git_non_interactive "${gargs[@]}" || rc=$?
    if ((rc == 0)); then
        c2_success "Published $what to $remote."
        return 0
    fi
    c2_die "$E_GIT" "Pushing tags failed (git exit $rc)." \
        "" "Check the remote URL, your network, and your access."
}
