#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | c2 github pr [list | status | create | view | checkout]
# Router: c2 pr = c2 github pull-request  ->  c2_github_pull_request
#
# A layer over `gh pr`. create collects everything first, publishes the branch
# with c2_sync_push when needed (never forced), then opens the pull request.
#
# Exit codes: 0; 2 usage, or create without a terminal and --yes; 3 gh missing;
# 5 the push failed; 6 not logged in, or gh failed; 7 declined; 8 not a
# repository, or in the wrong state (detached, on the base branch, no commits).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module sync push

c2_github_pull_request_help() {
    cat <<'HELP'
Usage:
  c2 github pr [list | status]
  c2 github pr create [--base B] [--title T] [--body TEXT] [--draft] [--fill]
  c2 github pr view [N]
  c2 github pr checkout <N>

Work with pull requests. "c2 pr" is a shortcut; "pull-request" works too.

Actions:
  list         Open pull requests of this repository (default)
  status       Pull requests that concern you
  create       Open a pull request for the current branch
  view [N]     Show one (default: the one of the current branch)
  checkout N   Switch to the branch of a pull request

Options for create:
  --base B     Branch to merge into (default: DEFAULT_BASE_BRANCH)
  --title T    Pull request title
  --body TEXT  Pull request description
  --draft      Open as a draft
  --fill       Use commit messages for title and description
  -h, --help   Show this help

Without --title or --fill, create asks for the title and description; without a
terminal one of the two is required, and --yes (before the command).

Examples:
  c2 pr
  c2 pr create --fill --draft
  c2 pr view 42
  c2 pr checkout 42

Warnings:
  Requires gh. create offers to push your branch first and asks before
  opening the pull request.
HELP
}

# Run a read-only gh command; no pager, so output works the same everywhere.
_c2_github_pr_show() {
    GH_PAGER="cat" c2_gh_read pr "$@" ||
        c2_die "$E_GITHUB" "GitHub could not answer (see above)."
}

c2_github_pull_request() {
    local action="" number="" base="" title="" body=""
    local have_title=false have_body=false draft=false fill=false create_opt=""

    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_github_pull_request_help; return 0 ;;
            --base | --title | --body)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 pr --help"
                create_opt="$1"
                case "$1" in
                    --base) base="$2" ;;
                    --title) title="$2"; have_title=true ;;
                    --body) body="$2"; have_body=true ;;
                esac
                shift 2
                ;;
            --draft) draft=true; create_opt="$1"; shift ;;
            --fill) fill=true; create_opt="$1"; shift ;;
            -*) c2_die_unknown_option "$1" "c2 pr --help" ;;
            *)
                if [[ -z "$action" ]]; then action="$1"
                elif [[ -z "$number" && ("$action" == view || "$action" == checkout) ]]; then number="${1#\#}"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 pr --help"; fi
                shift
                ;;
        esac
    done
    case "${action:=list}" in
        list | status | create | view | checkout) ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "Use: list, status, create, view or checkout" ;;
    esac
    if [[ -n "$create_opt" && "$action" != create ]]; then
        c2_die "$E_USAGE" "$create_opt only works with: c2 pr create"
    fi
    if [[ -n "$number" && ! "$number" =~ ^[1-9][0-9]*$ ]]; then
        c2_die "$E_USAGE" "Not a pull request number: $number" "Example: c2 pr $action 42"
    fi

    c2_require_repo
    case "$action" in
        list | status) _c2_github_pr_show "$action" ;;
        view) _c2_github_pr_show view ${number:+"$number"} ;;
        checkout) _c2_github_pr_checkout "$number" ;;
        create) _c2_github_pr_create ;;
    esac
}

_c2_github_pr_checkout() {
    local number="$1"
    [[ -n "$number" ]] || c2_die "$E_USAGE" "Which pull request?" "Use: c2 pr checkout <N>   (see: c2 pr list)"
    c2_require_no_operation
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: gh pr checkout $number"
        return 0
    fi
    c2_gh_try pr checkout "$number" ||
        c2_die "$E_GITHUB" "Could not check out pull request #$number (see above)." \
            "" "If you have uncommitted changes in the way:  c2 stash create"
    c2_success "On branch $(c2_current_branch) (pull request #$number)."
}

# Uses the option variables of c2_github_pull_request (bash dynamic scope).
_c2_github_pr_create() {
    local current="" remote="" upstream="" push_needed=false
    c2_require_branch
    c2_require_no_operation
    c2_has_commits || c2_die "$E_REPO_STATE" "There are no commits yet."
    current="$(c2_current_branch)"
    [[ -n "$base" ]] || base="${DEFAULT_BASE_BRANCH:-main}"
    if [[ "$current" == "$base" ]]; then
        c2_die "$E_REPO_STATE" "You are on '$base', the branch to merge into." \
            "" "Work on a branch of its own first:  c2 feature <name>" \
            "Or merge into another branch:       c2 pr create --base <branch>"
    fi

    # An upstream with another name (origin/main right after branching from it) is
    # not this branch's own copy on the remote, so it still has to be published.
    remote="${DEFAULT_REMOTE:-origin}"
    upstream="$(c2_upstream)"
    if [[ "$upstream" == */"$current" ]]; then
        remote="${upstream%"/$current"}"
        if [[ "$(git rev-list --count "$upstream..HEAD")" != 0 ]]; then push_needed=true; fi
    else
        push_needed=true
    fi
    git remote get-url "$remote" >/dev/null 2>&1 ||
        c2_die "$E_REPO_STATE" "There is no remote called '$remote'." "" "Add one with:  c2 remote add $remote <url>"
    if git rev-parse -q --verify "refs/remotes/$remote/$base" >/dev/null &&
        [[ "$(git rev-list --count "refs/remotes/$remote/$base..HEAD")" == 0 ]]; then
        c2_die "$E_REPO_STATE" "'$current' has no commits that are not already in $remote/$base."
    fi

    if ! c2_is_dry_run; then
        c2_gh_require
        if ! c2_interaction_may_prompt && ! c2_is_true "${ASSUME_YES:-false}"; then
            c2_die "$E_USAGE" "Opening a pull request needs a confirmation, and there is no terminal to ask." \
                "" "Re-run allowing it (the flag goes before the command):  c2 --yes pr create --fill"
        fi
    fi

    # Settle the text before anything is pushed.
    if [[ "$have_title" == false && "$fill" == false ]]; then
        c2_interaction_may_prompt || c2_die "$E_USAGE" "The pull request needs a title." \
            "" "Give one:                 c2 pr create --title \"...\"" \
            "Or use the commit messages: c2 pr create --fill"
        c2_prompt title "Title" "$(git log -1 --format=%s)" || c2_cancelled "No answer; nothing was created."
        have_title=true
        if [[ "$have_body" == false ]]; then
            c2_prompt body "Description (optional)" "" || c2_cancelled "No answer; nothing was created."
        fi
    fi
    if [[ "$have_title" == true && -z "${title//[[:space:]]/}" ]]; then
        c2_die "$E_USAGE" "The title is empty."
    fi

    local -a gargs=(pr create --base "$base")
    if [[ "$fill" == true ]]; then gargs+=(--fill); fi
    if [[ "$have_title" == true ]]; then gargs+=(--title "$title"); fi
    # gh needs a description, even an empty one, unless --fill supplies it.
    if [[ "$have_body" == true || "$fill" == false ]]; then gargs+=(--body "$body"); fi
    if [[ "$draft" == true ]]; then gargs+=(--draft); fi

    c2_section "New pull request"
    c2_kv "From" "$current"
    c2_kv "Into" "$base"
    c2_kv "Title" "$([[ "$have_title" == true ]] && printf '%s' "$title" || echo '(from the commit messages)')"
    c2_kv "Draft" "$([[ "$draft" == true ]] && echo yes || echo no)"
    if [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
        c2_warn "You have uncommitted changes; they will not be part of the pull request."
    fi

    if [[ "$push_needed" == true ]]; then
        c2_info "Your latest commits are not on $remote yet, so the branch is pushed first."
        local rc=0
        (c2_sync_push -u "$remote" "$current") || rc=$?
        if ((rc != 0)); then
            c2_warn "No pull request was created, because the branch was not pushed."
            return "$rc"
        fi
    fi

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: $(c2_format_cmd gh "${gargs[@]}")"
        return 0
    fi
    c2_confirm_or_cancel "Open this pull request on GitHub now?" "Y"
    c2_gh_non_interactive "${gargs[@]}" ||
        c2_die "$E_GITHUB" "GitHub did not create the pull request (see above)." \
            "" "Try again with:  c2 pr create"
    c2_success "Pull request opened."
}
