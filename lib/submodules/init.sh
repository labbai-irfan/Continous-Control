#!/usr/bin/env bash
# ==============================================================================
# C2 — submodules group | c2 submodule init [path]
# Router: c2 submodule init  ->  c2_submodules_init
# Registers the submodule(s) listed in .gitmodules (writes to .git/config).
# Purely local — does not download anything. Follow with c2 submodule update.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_submodules_init_help() {
    cat <<'HELP'
Usage:
  c2 submodule init [path]

Register the submodules listed in .gitmodules.

Options:
  -h, --help  Show this help

Examples:
  c2 submodule init

Warnings:
  None. Then download them with c2 submodule update.
HELP
}

c2_submodules_init() {
    local path=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_submodules_init_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { path="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "One path at a time: unexpected '$1'." "Run: c2 submodule init --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 submodule init --help" ;;
            *)
                if [[ -z "$path" ]]; then path="$1"
                else c2_die "$E_USAGE" "One path at a time: unexpected '$1'." "Run: c2 submodule init --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    local root=""
    root="$(c2_repo_root)"
    [[ -f "$root/.gitmodules" ]] || c2_die "$E_REPO_STATE" "No .gitmodules file; this repository has no submodules." \
        "" "Add one with:  git submodule add <url> <path>"

    local -a gargs=(submodule init)
    [[ -n "$path" ]] && gargs+=("$path")

    c2_section "Init submodules"
    [[ -n "$path" ]] && c2_kv "Path" "$path"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]}"
        return 0
    fi

    c2_run_redacted c2_git "${gargs[@]}" || exit $?
    c2_success "Registered.  Download them with:  c2 submodule update"
}
