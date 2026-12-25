#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows group | c2 feature  (start a feature branch from the base)
# Router: c2 feature [name] [--base B] [--no-switch]  ->  c2_workflows_feature
#
# Normalizes the name ("Login Page" -> feature/login-page; an already-namespaced
# name like fix/crash is kept) and creates the branch from the base, reusing the
# c2 branch create operation (it is not reimplemented here). It never changes
# Git config and makes no network call.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_workflows_feature_help() {
    cat <<'HELP'
Usage:
  c2 feature [name] [--base B] [--no-switch]

Start a new feature branch from the base branch. Names are normalized:
"Login Page" becomes feature/login-page. A name that already contains a "/"
(for example fix/crash) is used as-is.

Options:
  --base B     Start from B (default: DEFAULT_BASE_BRANCH)
  --no-switch  Create the branch but stay on the current one
  -h, --help   Show this help

Examples:
  c2 feature "Login Page"
  c2 feature fix/crash --base develop
  c2 feature experiment --no-switch

Warnings:
  Creating a branch does not change your files. Uncommitted changes move with
  you unless you pass --no-switch.
HELP
}

c2_workflows_feature() {
    local base="" name="" no_switch=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --base)
                base="${2:-}"
                [[ -n "$base" ]] || c2_die "$E_USAGE" "--base needs a branch name." "Run: c2 feature --help"
                shift 2
                ;;
            --base=*) base="${1#*=}"; shift ;;
            --no-switch) no_switch=true; shift ;;
            -h | --help) c2_workflows_feature_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && name="$1"; break ;;
            -*) c2_die_unknown_option "$1" "c2 feature --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 feature --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo

    if [[ -z "$name" ]]; then
        if c2_interaction_may_prompt; then
            c2_prompt name "Feature name" "" || true
        fi
        [[ -n "$name" ]] || c2_die "$E_USAGE" "A feature name is required." "Use: c2 feature <name>"
    fi

    [[ -n "$base" ]] || base="${DEFAULT_BASE_BRANCH:-main}"
    git rev-parse --verify --quiet "$base" >/dev/null ||
        c2_die "$E_VALIDATION" "Base branch not found: $base" "" "Pass one with:  c2 feature <name> --base <branch>"

    # Normalize: lowercase, spaces -> dashes; add the feature/ prefix only when
    # the name is not already namespaced with a "/".
    local norm="${name,,}"
    norm="${norm// /-}"
    [[ "$norm" == */* ]] || norm="feature/$norm"

    c2_section "Feature"
    c2_kv "Name" "$norm"
    c2_kv "From" "$base"

    # Reuse the real branch-create operation (do not reimplement it).
    c2_load_module branches create
    local -a cargs=("$norm" "$base")
    [[ "$no_switch" == true ]] && cargs+=(--no-switch)
    c2_branches_create "${cargs[@]}"
}
