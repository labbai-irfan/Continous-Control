#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | c2 github repo [view | create | clone | browse]
# Router: c2 github repo [view | create | clone | browse]  ->  c2_github_repository
#
# create makes the repository and adds it as a remote; --push then publishes the
# current branch with c2_sync_push.
#
# Exit codes: 0; 2 usage, or a change without a terminal and --yes; 3 gh missing;
# 6 not logged in, or gh failed; 7 declined; 8 not a repository, or wrong state.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module github common
c2_load_module sync push

c2_github_repository_help() {
    cat <<'HELP'
Usage:
  c2 github repository [view [OWNER/REPO]]
  c2 github repository create [NAME] [--public | --private] [--push]
  c2 github repository clone <OWNER/REPO> [dir]
  c2 github repository browse

View, create, clone or open GitHub repositories. "repo" also works.

Options:
  --public    Create a public repository
  --private   Create a private repository (default)
  --push      Push the current branch after creating
  -h, --help  Show this help

Examples:
  c2 github repo
  c2 github repo create my-app --private --push
  c2 github repo clone owner/repo
  c2 github repo browse                          # open in the browser

Warnings:
  Requires gh. create publishes a repository (private by default; asks first).
HELP
}

c2_github_repository() {
    local action="" name="" dir="" visibility="" push=false create_opt=""
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_github_repository_help; return 0 ;;
            --public | --private)
                if [[ -n "$visibility" && "$visibility" != "$1" ]]; then
                    c2_die "$E_USAGE" "Use either --public or --private, not both."
                fi
                visibility="$1"
                create_opt="$1"
                shift
                ;;
            --push) push=true; create_opt="$1"; shift ;;
            -*) c2_die_unknown_option "$1" "c2 github repo --help" ;;
            *)
                if [[ -z "$action" ]]; then action="$1"
                elif [[ -z "$name" && "$action" != browse ]]; then name="$1"
                elif [[ -z "$dir" && "$action" == clone ]]; then dir="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 github repo --help"; fi
                shift
                ;;
        esac
    done
    case "${action:=view}" in
        view | create | clone | browse) ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "Use: view, create, clone or browse" ;;
    esac
    if [[ -n "$create_opt" && "$action" != create ]]; then
        c2_die "$E_USAGE" "$create_opt only works with: c2 github repo create"
    fi
    if [[ -n "$name" && "$action" != create && ! "$name" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
        c2_die "$E_USAGE" "Not a repository name: $name" "Example: c2 github repo $action owner/repo"
    fi

    case "$action" in
        view)
            [[ -n "$name" ]] || c2_require_repo
            _c2_github_show repo view ${name:+"$name"}
            ;;
        browse)
            c2_require_repo
            if c2_is_dry_run; then
                c2_info "[dry-run] Would open the repository in the browser."
            else
                _c2_github_show repo view --web
            fi
            ;;
        clone)
            [[ -n "$name" ]] || c2_die "$E_USAGE" "Which repository?" "Use: c2 github repo clone <OWNER/REPO> [dir]"
            if c2_is_dry_run; then
                c2_info "[dry-run] Would run: gh repo clone $name${dir:+ $dir}"
                return 0
            fi
            c2_gh_try repo clone "$name" ${dir:+"$dir"} || c2_die "$E_GITHUB" "Could not clone $name (see above)."
            c2_success "Cloned $name into ${dir:-${name#*/}}."
            c2_info "Set it up for C2:  c2 init --path ${dir:-${name#*/}}"
            ;;
        create) _c2_github_repository_create ;;
    esac
}

# Uses the option variables of c2_github_repository (bash dynamic scope).
_c2_github_repository_create() {
    local root="" remote="${DEFAULT_REMOTE:-origin}" current="" question=""
    c2_require_repo
    root="$(c2_repo_root)"
    [[ -n "$name" ]] || name="$(basename "$root")"
    if [[ ! "$name" =~ ^([A-Za-z0-9._-]+/)?[A-Za-z0-9._-]+$ ]]; then
        c2_die "$E_USAGE" "GitHub does not allow this repository name: $name" \
            "Use letters, digits, '.', '_' and '-':  c2 github repo create my-app"
    fi
    if git remote get-url "$remote" >/dev/null 2>&1; then
        c2_die "$E_REPO_STATE" "This project already has a remote called '$remote'." \
            "" "See it with:  c2 remote list"
    fi
    if [[ "$push" == true ]]; then
        c2_require_branch
        c2_has_commits || c2_die "$E_REPO_STATE" "There are no commits to push yet." "" "Make one first:  c2 save"
        current="$(c2_current_branch)"
    fi
    : "${visibility:=--private}"
    _c2_github_ready "c2 --yes github repo create $name"

    c2_section "New GitHub repository"
    c2_kv "Name" "$name"
    c2_kv "Visibility" "${visibility#--}"
    c2_kv "Remote" "$remote"
    c2_kv "Push" "${current:-no}"
    question="Create this private repository on GitHub?"
    if [[ "$visibility" == --public ]]; then
        c2_warn "PUBLIC: anyone can see it, including the full history of what you push and the author emails in it."
        question="Create this PUBLIC repository on GitHub?"
    fi
    _c2_github_change "$question" "$([[ "$visibility" == --public ]] && echo N || echo Y)" \
        repo create "$name" "$visibility" --source "$root" --remote "$remote"

    if c2_is_dry_run; then
        if [[ "$push" == true ]]; then c2_info "[dry-run] Would then push $current to $remote."; fi
        return 0
    fi
    c2_success "Created $name on GitHub and added it as '$remote'."
    if [[ "$push" == true ]]; then
        # Already confirmed above, where the branch to push was shown.
        local rc=0
        (export ASSUME_YES=true; c2_sync_push -u "$remote" "$current") || rc=$?
        if ((rc != 0)); then
            c2_warn "The repository exists, but the push failed. Retry with:  c2 push -u $remote $current"
            return "$rc"
        fi
    else
        c2_info "Publish your branch with:  c2 push -u $remote <branch>"
    fi
}
