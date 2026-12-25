#!/usr/bin/env bash
# ==============================================================================
# C2 — tools group | c2 patch  (changes as files that you can send)
# Router: c2 tools patch / c2 patch  ->  c2_tools_patch
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tools_patch_help() {
    cat <<'HELP'
Usage:
  c2 patch create [-N | RANGE] [-o FOLDER]
  c2 patch apply <file>... [--check]
  c2 patch --continue | --skip | --abort

Save commits as files that you can send to somebody, or use files that somebody sent
you. (Git: git format-patch, git am and git apply)

Options:
  -N, -n N          Make files for the last N commits, e.g. -3
  -o, --output DIR  Put the files in this folder (default: this folder)
  --check           Only test if the patch fits; change nothing
  --continue        Go on after you solved a conflict
  --skip            Leave out the patch that does not fit
  --abort           Stop and go back to where you started
  -h, --help        Show this help

create without a number: the commits you have not sent yet, or else the last one.
A patch made from commits is added as commits. A plain diff only changes your files.

Examples:
  c2 patch create -3 -o patches
  c2 patch create main..feature/login
  c2 patch apply patches/*.patch
  c2 patch apply fix.diff --check

Warnings:
  Only apply patches from people you trust, and look at them first.
HELP
}

c2_tools_patch() {
    local action="" n="" folder="" check=false
    local -a words=()
    case "${1:-}" in
        create | apply) action="$1"; shift ;;
    esac
    while (($# > 0)); do
        case "$1" in
            --continue | --skip | --abort)
                [[ -z "$action" ]] || c2_die "$E_USAGE" "Use $1 on its own." "Use: c2 patch $1"
                action="${1#--}"
                shift
                ;;
            -n | -o | --output)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 patch --help"
                if [[ "$1" == -n ]]; then n="$2"; else folder="$2"; fi
                shift 2
                ;;
            --output=*) folder="${1#--output=}"; shift ;;
            -[0-9]*) n="${1#-}"; shift ;;
            --check) check=true; shift ;;
            -h | --help) c2_tools_patch_help; return 0 ;;
            --) shift; words+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 patch --help" ;;
            *) words+=("$1"); shift ;;
        esac
    done
    [[ -n "$action" ]] || c2_die "$E_USAGE" "Say what to do: create or apply." "Run: c2 patch --help"

    c2_require_repo
    case "$action" in
        create) _c2_tools_patch_create "$n" "$folder" "${words[@]+"${words[@]}"}" ;;
        apply)
            ((${#words[@]} > 0)) || c2_die "$E_USAGE" "Name the patch file." "Use: c2 patch apply <file>"
            _c2_tools_patch_apply "$check" "${words[@]}"
            ;;
        *) _c2_tools_patch_step "$action" ;;
    esac
}

_c2_tools_patch_create() {
    local n="$1" folder="$2" range="${3:-}"
    (($# <= 3)) || c2_die "$E_USAGE" "Unexpected argument: $4" "Run: c2 patch --help"
    c2_require_commits
    local -a gargs=(format-patch)
    if [[ -n "$folder" ]]; then gargs+=(-o "$folder"); fi
    if [[ -n "$n" ]]; then
        c2_is_positive_int "$n" || c2_die "$E_USAGE" "Not a positive number: $n" "Run: c2 patch --help"
        [[ -z "$range" ]] || c2_die "$E_USAGE" "Use either a number or a range, not both."
        gargs+=("-$n")
    elif [[ -n "$range" ]]; then
        c2_require_ref_arg range "$range"
        git rev-parse -q "$range" -- >/dev/null 2>&1 || c2_die "$E_VALIDATION" "No such commit or range: $range"
        gargs+=("$range")
    elif [[ -n "$(c2_upstream)" && -n "$(git rev-list --max-count=1 '@{upstream}..HEAD')" ]]; then
        gargs+=('@{upstream}..HEAD')
    else
        gargs+=(-1)
    fi

    if c2_is_dry_run; then c2_git "${gargs[@]}"; return 0; fi
    local files=""
    files="$(git "${gargs[@]}")" || c2_die "$E_GIT" "Git could not make the files (see above)."
    if [[ -z "$files" ]]; then
        c2_info "There are no commits in this range, so no file was made."
        return 0
    fi
    c2_success "Made $(grep -c . <<<"$files") patch $([[ "$files" == *$'\n'* ]] && echo files || echo file):"
    sed 's/^/  /' <<<"$files" | c2_sanitize_stream
}

_c2_tools_patch_apply() {
    local check="$1" file="" mail=0
    shift
    for file in "$@"; do
        [[ -f "$file" && -r "$file" ]] || c2_die "$E_VALIDATION" "Cannot read this file: $file"
        # format-patch files begin with "From <commit id>", like a mailbox.
        if [[ "$(head -c 5 "$file")" == "From " ]]; then mail=$((mail + 1)); fi
    done
    if ((mail > 0 && mail < $#)); then
        c2_die "$E_USAGE" "Some of these files hold commits and others are plain diffs." "Apply them separately."
    fi

    # Each patch builds on the one before, so only the first can be checked alone.
    if [[ "$check" == true ]]; then
        if (($# > 1)); then c2_die "$E_USAGE" "Check one file at a time."; fi
        if git apply --check -- "$1"; then
            c2_success "This patch fits: $1"
            return 0
        fi
        c2_die "$E_VALIDATION" "This patch does not fit here: $1"
    fi

    c2_section "Apply patch"
    if ! c2_git_read_safe plain apply --stat -- "$@"; then c2_die "$E_VALIDATION" "This is not a patch (see above)."; fi
    local rc=0
    if ((mail == 0)); then
        c2_confirm_or_cancel "Change these files?" "Y"
        c2_git_try apply -- "$@" || rc=$?
        if ((rc != 0)); then c2_die "$E_GIT" "The patch does not fit; nothing was changed."; fi
        c2_is_dry_run || c2_success "Changed your files. Look at it with:  c2 diff"
        return 0
    fi

    c2_require_no_operation
    c2_require_clean_worktree --allow-untracked
    c2_require_identity "c2 patch apply"
    c2_confirm_or_cancel "Add $# $( (($# == 1)) && echo commit || echo commits) to '$(c2_current_branch)'?" "Y"
    # --3way leaves conflict marks to solve where the plain patch does not fit.
    c2_run_sanitized c2_git_try am --3way -- "$@" || rc=$?
    if ((rc != 0)); then _c2_tools_patch_stopped; fi
    c2_is_dry_run || c2_success "Added the commits. Look at them with:  c2 log"
}

_c2_tools_patch_stopped() {
    c2_die "$E_REPO_STATE" "This patch does not fit without help." \
        "" "Solve the conflicts, then:  c2 stage <files>   and   c2 patch --continue" \
        "Leave this patch out:       c2 patch --skip" \
        "Stop and go back:           c2 patch --abort"
}

_c2_tools_patch_step() {
    local rc=0
    [[ -f "$(git rev-parse --git-path rebase-apply/applying)" ]] ||
        c2_die "$E_REPO_STATE" "No patch is being applied."
    case "$1" in
        abort) c2_confirm_destructive "Stop, and throw away what these patches changed." "$(c2_format_cmd git am --abort)" ;;
        skip) c2_confirm_destructive "Leave out the current patch." "$(c2_format_cmd git am --skip)" ;;
    esac
    c2_run_sanitized c2_git_try am "--$1" || rc=$?
    if ((rc != 0)); then _c2_tools_patch_stopped; fi
    if c2_is_dry_run; then return 0; fi
    if [[ "$1" == abort ]]; then c2_success "Stopped; you are back where you started."
    else c2_success "Done. Look at the result with:  c2 log"; fi
}
