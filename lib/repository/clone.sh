#!/usr/bin/env bash
# ==============================================================================
# C2 — repository group | c2 clone
# Pattern: same as lib/staging/stage.sh — parse args, then act or guide.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module clone workflow

c2_repository_clone_help() {
    cat <<'HELP'
Usage:
  c2 clone [url] [directory] [options]

Interactive clone with validation, project detection, C2 configuration, and optional setup.

Does not require a local .c2/config before the clone. After a successful clone, C2 writes .c2/config from the detected profile (no second configuration wizard).

Options:
  --branch NAME    Branch to check out (default: remote HEAD)
  --path DIR       Clone destination (same as positional directory)
  --type ID        Project type slug (react, node, django, …)
  --setup          Run setup after clone (non-interactive)
  --no-setup       Skip setup (default for CLI with URL)
  --depth N        Shallow clone (advanced; not prompted interactively)
  -h, --help       Show this help

Examples:
  c2 clone
  c2 clone https://github.com/owner/repo.git
  c2 clone git@github.com:owner/repo.git my-app --branch develop --setup

Environment:
  CLONE_PROJECTS_DIR   Default parent for clones (default: ~/Projects)

See lib/clone/README.md for module layout.
HELP
}

c2_repository_clone() {
    local url="" dir=""
    local -a rest=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_repository_clone_help
                return 0
                ;;
            --)
                shift
                rest+=("$@")
                break
                ;;
            -*)
                rest+=("$1")
                shift
                ;;
            *)
                if [[ -z "$url" ]]; then
                    url="$1"
                elif [[ -z "$dir" ]]; then
                    dir="$1"
                else
                    rest+=("$1")
                fi
                shift
                ;;
        esac
    done

    c2_require_dependencies

    if [[ -z "$url" ]]; then
        if ! c2_is_interactive; then
            c2_die "$E_USAGE" "Repository URL required in non-interactive mode." \
                "" "Use: c2 clone <url> [dir]" \
                "     c2 clone --help"
        fi
        c2_clone_workflow_interactive
        return $?
    fi

    if ((${#rest[@]} > 0)); then
        c2_clone_workflow_cli "$url" "$dir" "${rest[@]}"
    elif [[ -n "$dir" ]]; then
        c2_clone_workflow_cli "$url" "$dir"
    else
        c2_clone_workflow_cli "$url"
    fi
}
