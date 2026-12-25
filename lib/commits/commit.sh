#!/usr/bin/env bash
# ==============================================================================
# C2 — commits group | c2 commit
# Router: c2 commit → c2_commits_commit
#
# The ONE commit implementation. `c2 save` calls c2_commits_commit and `c2 amend`
# uses the helpers below; no other file runs `git commit`.
#
#   c2 commit [-m MSG] [--all] [--allow-secrets] [Git options]
#
# Flow: parse → repository and operation checks → optionally stage everything
# (--all) → require staged changes → message (flag, prompt, or usage error) →
# `git commit` through the shared Git layer → verify HEAD moved → report.
#
# Exit codes: 0 committed (or dry-run); 2 usage (no/empty message without a
# terminal, bad option); 4 looks like a secret and
# cannot ask; 5 Git or a hook refused the commit; 7 cancelled;
# 8 not a repository, operation in progress, or nothing staged.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module security staged

c2_commits_commit_help() {
    cat <<'HELP'
Usage:
  c2 commit [-m MSG] [--all] [options]

Create a commit from the changes you have staged. Unlike Git's -a, the -a here also
takes new files.

Options:
  -m, --message MSG  Commit message; a second -m adds a paragraph
  -F, --file FILE    Read the message from FILE ("-" is standard input)
  -a, --all          Stage all changes first (like c2 stage --all)
  --amend            Change the last commit instead (the same as c2 amend)
  --author AUTHOR    Record another author: "Name <email>"
  --date DATE        Record another date
  -s, --signoff      Add a "Signed-off-by" line with your name
  -S, --gpg-sign     Sign the commit with your key
  -n, --no-verify    Skip the commit hooks
  --allow-empty      Commit even when nothing is staged
  --fixup REF        Mark this as a correction of commit REF; join them later with
                     c2 rebase interactive --autosquash
  --allow-secrets    Commit even if something looks like a password or key
  -h, --help         Show this help

Before committing, C2 looks for passwords and keys in what you added. On a terminal
it asks; otherwise it stops (exit 4), also with --yes. The check cannot find every
secret.

Without -m on a terminal, C2 asks for the message; an empty answer cancels.
Without a terminal, -m is required (exit 2). Nothing staged: C2 stops and says
how to stage (exit 8); it never stages files unless you pass --all.

With CONVENTIONAL_COMMITS=true the message must look like
"type(scope): text", for example "fix(auth): handle expired tokens".

Git hooks run as usual. If a hook rejects the commit, C2 reports the failure
(exit 5) and does not claim success.

Examples:
  c2 commit
  c2 commit -m "Fix login redirect"
  c2 commit --all -m "feat: add search"
  c2 commit -am "Fix typo"
  c2 --dry-run commit -m "preview"
HELP
}

# True when the index differs from HEAD (or HEAD does not exist yet and the
# index has entries).
_c2_commits_has_staged() {
    if c2_has_commits; then
        ! git diff --cached --quiet 2>/dev/null
    else
        [[ -n "$(git ls-files --cached 2>/dev/null)" ]]
    fi
}

# _c2_commits_check_message MSG USAGE: stop (exit 2) on an empty message, or on a
# non-conventional one when CONVENTIONAL_COMMITS=true.
_c2_commits_check_message() {
    local msg="$1" usage="$2"
    if [[ -z "${msg//[[:space:]]/}" ]]; then
        c2_die "$E_USAGE" "The commit message is empty." "Use: $usage"
    fi
    if c2_is_true "${CONVENTIONAL_COMMITS:-false}" &&
        [[ ! "$msg" =~ ^[a-z]+(\([^\)]+\))?!?:\ .+ ]]; then
        c2_die "$E_USAGE" "The commit message does not follow Conventional Commits." \
            "" "Expected: type(scope): text   for example: fix(auth): handle expired tokens" \
            "(CONVENTIONAL_COMMITS=true is set.)"
    fi
}

# _c2_commits_git ARGS...: the only `git commit` call in C2. Stops (exit 5) when
# Git or a hook refuses.
_c2_commits_git() {
    local rc=0
    if [[ "${C2_PART_OF_SAVE:-false}" == true ]]; then set -- --quiet "$@"; fi
    # Git repeats the subject on stdout. Hooks use stderr, which stays as it is.
    c2_git_try commit "$@" | c2_sanitize_stream || rc=$?
    if ((rc != 0)); then
        c2_die "$E_GIT" "Git did not create the commit (exit $rc)." \
            "" "A hook may have rejected it, or Git reported an error above." \
            "Nothing was committed. Your staged changes are unchanged."
    fi
}

# _c2_commits_git_option ARGS...: when the first argument is an option that Git's
# commit command handles itself, add it to _C2_COMMIT_EXTRA and set _C2_COMMIT_SHIFT
# to the number of arguments used. Otherwise returns 1.
_C2_COMMIT_EXTRA=()
_C2_COMMIT_SHIFT=0
_c2_commits_git_option() {
    _C2_COMMIT_SHIFT=1
    case "$1" in
        --author | --date)
            (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1"
            _C2_COMMIT_EXTRA+=("$1=$2")
            _C2_COMMIT_SHIFT=2
            ;;
        --author=* | --date=* | -s | --signoff | -S | -S?* | --gpg-sign | --gpg-sign=* | -n | --no-verify)
            _C2_COMMIT_EXTRA+=("$1")
            ;;
        *) return 1 ;;
    esac
}

# Staging a conflicted file marks it as resolved, markers and all, so nothing may
# stage everything while there are conflicts.
c2_commits_require_no_conflicts() {
    local files=""
    files="$(git -c core.quotePath=false diff --name-only --diff-filter=U 2>/dev/null | sed 's/^/  /')"
    if [[ -z "$files" ]]; then return 0; fi
    c2_die "$E_REPO_STATE" "These files still have conflicts:" "$files" \
        "" "Step by step:  c2 merge conflicts" \
        "Or edit each one, then stage it yourself:  c2 stage <file>" \
        "Then run this again."
}

c2_commits_commit() {
    local msg="" have_msg=false all=false allow_secrets=false empty=false fixup="" file="" arg=""
    _C2_COMMIT_EXTRA=()

    local -a rest=()
    for arg in "$@"; do
        if [[ "$arg" != --amend ]]; then rest+=("$arg"); fi
    done
    if ((${#rest[@]} < $#)); then
        c2_load_module commits amend
        c2_commits_amend "${rest[@]+"${rest[@]}"}"
        return 0
    fi

    while (($# > 0)); do
        # -am "text" is -a -m "text"
        if [[ "$1" == -a?* ]]; then set -- -a "-${1#-a}" "${@:2}"; fi
        case "$1" in
            -h | --help)
                c2_commits_commit_help
                return 0
                ;;
            -m | --message)
                if (($# < 2)); then
                    c2_die "$E_USAGE" "Missing value for $1" "Run: c2 commit --help"
                fi
                msg+="${msg:+$'\n\n'}$2"
                have_msg=true
                shift 2
                ;;
            -m?* | --message=*)
                arg="${1#--message=}"
                msg+="${msg:+$'\n\n'}${arg#-m}"
                have_msg=true
                shift
                ;;
            -F | --file)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 commit --help"
                file="$2"
                shift 2
                ;;
            --file=*) file="${1#--file=}"; shift ;;
            --allow-empty) empty=true; shift ;;
            --fixup)
                (($# >= 2)) || c2_die "$E_USAGE" "--fixup needs a commit." "Run: c2 commit --help"
                fixup="$2"
                shift 2
                ;;
            --fixup=*) fixup="${1#--fixup=}"; shift ;;
            --allow-secrets)
                allow_secrets=true
                shift
                ;;
            -a | --all)
                all=true
                shift
                ;;
            *)
                _c2_commits_git_option "$@" || c2_die_unknown_option "$1" "c2 commit --help"
                shift "$_C2_COMMIT_SHIFT"
                ;;
        esac
    done
    if [[ -n "$file" ]]; then
        [[ "$have_msg" == false ]] || c2_die "$E_USAGE" "Use either -m or -F, not both." "Run: c2 commit --help"
        if [[ "$file" == - ]]; then msg="$(cat)"
        else
            [[ -f "$file" && -r "$file" ]] || c2_die "$E_VALIDATION" "Cannot read the message file: $file"
            msg="$(cat -- "$file")"
        fi
        have_msg=true
    fi
    if [[ -n "$fixup" && "$have_msg" == true ]]; then
        c2_die "$E_USAGE" "--fixup makes its own message; leave out -m and -F." "Run: c2 commit --help"
    fi

    c2_require_repo
    if [[ -n "$fixup" ]] && ! git rev-parse -q --verify "$fixup^{commit}" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "No such commit: $fixup" "" "Find one with:  c2 log"
    fi
    c2_require_no_operation merge
    c2_commits_require_no_conflicts
    c2_require_identity "c2 commit"

    if [[ "$all" == true ]]; then
        c2_git add -A -- :/
    fi

    # In a dry run the staging step (--all here, or c2 save before calling us)
    # was only previewed, so "nothing staged" would be misleading: the preview
    # still shows the command that would run.
    if [[ "$empty" == true ]]; then
        _C2_COMMIT_EXTRA+=(--allow-empty)
    elif ! _c2_commits_has_staged; then
        if c2_is_dry_run; then
            c2_info "Nothing is staged yet; this is a preview of the commit step only."
        else
            c2_die "$E_REPO_STATE" "Nothing is staged, so there is nothing to commit." \
                "" "Stage changes first:  c2 stage" \
                "Or commit everything:   c2 commit --all -m \"message\""
        fi
    fi

    # c2 save has already looked.
    if [[ "$allow_secrets" == false && "${C2_PART_OF_SAVE:-false}" != true ]] && ! c2_is_dry_run; then
        c2_security_staged_check "c2 commit --allow-secrets"
    fi

    if [[ "$have_msg" == false && -z "$fixup" ]]; then
        if c2_interaction_may_prompt; then
            c2_prompt msg "Commit message" "" || true
            if [[ -z "${msg//[[:space:]]/}" ]]; then
                c2_cancelled "No commit message; nothing was committed."
            fi
        else
            c2_die "$E_USAGE" "Commit message required." "Use: c2 commit -m \"message\""
        fi
    fi
    if [[ -n "$fixup" ]]; then
        _C2_COMMIT_EXTRA+=("--fixup=$fixup")
    else
        _c2_commits_check_message "$msg" "c2 commit -m \"message\""
        _C2_COMMIT_EXTRA+=(-m "$msg")
    fi

    local before="" after=""
    before="$(git rev-parse -q --verify HEAD 2>/dev/null || true)"

    _c2_commits_git "${_C2_COMMIT_EXTRA[@]}"

    if c2_is_dry_run; then
        return 0
    fi

    after="$(git rev-parse -q --verify HEAD 2>/dev/null || true)"
    if [[ -z "$after" || "$after" == "$before" ]]; then
        c2_die "$E_GIT" "Git reported success but no new commit was created."
    fi

    if [[ "${C2_PART_OF_SAVE:-false}" == true ]]; then return 0; fi
    c2_success "Committed $(git rev-parse --short HEAD 2>/dev/null): $(git log -1 --format=%s 2>/dev/null | c2_sanitize_stream)"
    return 0
}
