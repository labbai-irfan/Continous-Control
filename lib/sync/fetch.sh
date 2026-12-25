#!/usr/bin/env bash
# ==============================================================================
# C2 — sync group | c2 fetch  (download remote refs; no working-tree change)
# Router: c2 fetch [remote] [--all] [--prune] [--tags]  ->  c2_sync_fetch
#
# Fetch updates remote-tracking refs only — it never touches the working tree,
# the index, or Git config. Because it reaches the network it authorizes first:
# it shows the remote and the command, then asks (when a prompt is allowed);
# with no terminal and no --yes it refuses with exit 2 and does NOT contact the
# remote. Credentials can never block it (GIT_TERMINAL_PROMPT=0 via
# c2_git_non_interactive), so automation cannot hang.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_sync_fetch_help() {
    cat <<'HELP'
Usage:
  c2 fetch [remote | --all] [--prune] [--tags] [--depth N]

Download new commits, branches and tags from a remote. It updates your
remote-tracking branches (origin/main, ...) and changes nothing in your working
tree or staging area.

Options:
  --all        Fetch from every configured remote
  -p, --prune  Drop remote-tracking branches deleted on the remote
               (already on by default when AUTO_PRUNE=true)
  -t, --tags   Also fetch all tags
  --depth N    Only the last N commits of each branch
  --unshallow  Get the whole history of a clone made with --depth
  -h, --help   Show this help

Fetching contacts the network, so C2 asks first. With no terminal (CI, a pipe)
or in --direct mode it does not prompt: pass --yes to allow it, otherwise it
exits with a usage error and does not contact the remote.

Examples:
  c2 fetch
  c2 fetch upstream
  c2 fetch --all --prune
  c2 --dry-run fetch            # show what would run, fetch nothing
  c2 --yes fetch                # allow the network call without a prompt

Warnings:
  None. Fetch does not change your files, your branch, or your Git settings.
HELP
}

c2_sync_fetch() {
    local all=false prune=false tags=false remote=""
    local -a extra=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all) all=true; shift ;;
            -p | --prune) prune=true; shift ;;
            -t | --tags) tags=true; shift ;;
            --unshallow) extra+=("$1"); shift ;;
            --depth | --depth=*)
                if [[ "$1" == --depth ]]; then
                    (($# >= 2)) || c2_die "$E_USAGE" "--depth needs a number." "Run: c2 fetch --help"
                    set -- "--depth=$2" "${@:3}"
                fi
                c2_validate_positive_int "--depth" "${1#--depth=}"
                extra+=("$1")
                shift
                ;;
            -h | --help) c2_sync_fetch_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && remote="$1"; break ;;
            -*) c2_die_unknown_option "$1" "c2 fetch --help" ;;
            *)
                if [[ -z "$remote" ]]; then
                    remote="$1"
                else
                    c2_die "$E_USAGE" "Fetch one remote at a time: unexpected '$1'." \
                        "Run: c2 fetch --help"
                fi
                shift
                ;;
        esac
    done

    c2_require_repo

    local -a fargs=()
    local label="" from=""

    if [[ "$all" == true ]]; then
        if [[ -z "$(git remote)" ]]; then
            c2_die "$E_REPO_STATE" "No remotes are configured." \
                "" "Add one with:  c2 remote add origin <url>"
        fi
        fargs+=(--all)
        label="all remotes"
        from="all remotes"
    else
        [[ -n "$remote" ]] || remote="${DEFAULT_REMOTE:-origin}"
        local url=""
        if ! url="$(git remote get-url "$remote" 2>/dev/null)"; then
            if [[ -z "$(git remote)" ]]; then
                c2_die "$E_REPO_STATE" "No remotes are configured." \
                    "" "Add one with:  c2 remote add $remote <url>"
            fi
            c2_die "$E_VALIDATION" "Unknown remote: $remote" \
                "" "Configured remotes: $(git remote | tr '\n' ' ')"
        fi
        fargs+=("$remote")
        label="$remote"
        from="$remote ($(c2_redact_url "$url"))"
    fi

    if [[ "$prune" == true ]] || c2_is_true "${AUTO_PRUNE:-false}"; then fargs+=(--prune); fi
    if [[ "$tags" == true ]]; then fargs+=(--tags); fi
    fargs+=("${extra[@]+"${extra[@]}"}")

    c2_section "Fetch"
    c2_kv "From" "$from"
    c2_kv "Command" "git fetch ${fargs[*]}"

    # Dry-run: show the plan, never reach the network.
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git fetch ${fargs[*]} (nothing fetched)"
        return 0
    fi

    # Authorize the network call: ask when we can, otherwise require --yes.
    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Fetch from $label now?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "Fetching contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes fetch${remote:+ $remote}"
    fi

    local rc=0
    c2_git_non_interactive fetch "${fargs[@]}" || rc=$?
    if ((rc != 0)); then
        c2_die "$E_GIT" "Fetch failed (git exit $rc)." \
            "" "Check the remote URL, your network, and your credentials."
    fi

    c2_success "Fetched from $label."
}
