#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows group | save
# Router: c2 save / c2 workflow save → c2_workflows_save
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module staging stage
c2_load_module commits commit
c2_load_module security staged

c2_workflows_save_help() {
    cat <<'HELP'
Usage:
  c2 save [-m MSG] [--allow-secrets]
  c2 workflow save [-m MSG] [--allow-secrets]

Save your work: choose the changes, write a message, done. It stages and
commits in one step, and does not send anything anywhere.

Options:
  -m, --message MSG  Commit message (required in non-interactive mode)
  --allow-secrets    Save even if something looks like a password or key
  -h, --help         Show this help

Examples:
  c2 save
  c2 save -m "WIP: login form"
  c2 save --yes -m "automated save"

Notes:
  Without a terminal, or with --yes, every change is saved.
  Take a save back with:  c2 undo
  Before saving, C2 looks for passwords and keys in what you added. On a terminal
  it asks; otherwise it stops (exit 4), also with --yes. The check cannot find
  every secret.
HELP
}

c2_workflows_save() {
    local msg="" allow_secrets=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_workflows_save_help
                return 0
                ;;
            -m | --message)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 save --help"
                msg="$2"
                shift 2
                ;;
            --allow-secrets)
                allow_secrets=true
                shift
                ;;
            -y | --yes)
                ASSUME_YES=true
                shift
                ;;
            *)
                c2_die_unknown_option "$1" "c2 save --help"
                ;;
        esac
    done

    c2_require_repo
    if ! c2_is_dirty; then
        c2_info "Nothing to save: there are no changes."
        return 0
    fi
    c2_require_no_operation merge
    c2_commits_require_no_conflicts

    # Fail before touching the index: if we cannot ask (direct mode, --yes, or no
    # terminal) a message must have been supplied.
    if [[ -z "$msg" ]] && ! c2_interaction_may_prompt; then
        c2_die "$E_USAGE" "Commit message required." "Use: c2 save -m \"message\""
    fi

    c2_require_identity "c2 save"

    # Guide the staging only when prompts are allowed and the user did not ask to
    # assume yes; otherwise stage everything. Both steps stay quiet: save prints
    # one result at the end. A dry run keeps the previews of the steps.
    # shellcheck disable=SC2034 # read by the stage and commit steps
    local C2_PART_OF_SAVE=true
    if c2_is_dry_run; then C2_PART_OF_SAVE=false; fi
    if c2_interaction_may_prompt && ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_staging_stage
    else
        c2_staging_stage --all
    fi

    # A dry run staged nothing, so there is nothing to look at.
    if [[ "$allow_secrets" == false ]] && ! c2_is_dry_run; then
        c2_security_staged_check "c2 save --allow-secrets"
    fi

    if [[ -z "$msg" ]]; then
        c2_prompt msg "Commit message" ""
        [[ -n "$msg" ]] || {
            c2_warn "No commit message; save cancelled."
            return "$E_CANCELLED"
        }
    fi

    # The one commit implementation (lib/commits/commit.sh), shared with c2 commit.
    c2_commits_commit -m "$msg"
    if c2_is_dry_run; then return 0; fi
    _c2_workflows_save_result
}

# What was saved, and the two likely next steps.
_c2_workflows_save_result() {
    local status="" path="" to="" label="" n=0 total=0
    c2_success "Saved $(git rev-parse --short HEAD): $(git log -1 --format=%s | c2_sanitize_stream)"
    total="$(git diff-tree --root --no-commit-id --name-only -r -M HEAD | grep -c . || true)"
    while IFS=$'\t' read -r status path to; do
        case "$status" in
            A) label="new" ;;
            D) label="deleted" ;;
            R*) label="renamed" path="$path -> $to" ;;
            *) label="changed" ;;
        esac
        printf '  %-8s  %s\n' "$label" "$path"
        n=$((n + 1))
        if ((n == 10)); then break; fi
    done < <(git -c core.quotePath=false diff-tree --root --no-commit-id --name-status -r -M HEAD | c2_sanitize_stream)
    if ((total > n)); then printf '  ... and %s more\n' "$((total - n))"; fi

    c2_info "Take it back:  c2 undo"
    if c2_upstream_parts; then
        c2_info "Send it:       c2 sync"
    elif [[ -n "$(git remote)" ]]; then
        c2_info "Publish it:    c2 push"
    fi
}
