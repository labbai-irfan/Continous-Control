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
  -b, --branch NAME
                   Branch to check out (default: remote HEAD)
  --path DIR       Clone destination (same as positional directory)
  --type ID        Project type slug (react, node, django, …)
  --setup          Run setup after clone (non-interactive)
  --no-setup       Skip setup (default for CLI with URL)
  --depth N        Shallow clone (advanced; not prompted interactively)
  --single-branch  Download only the branch that is checked out
  --recurse-submodules
                   Also download the submodules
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
    local url="" dir="" end_of_options=false arg=""
    local -a opts=() words=()

    # Options and their values go to opts, the rest is the URL and directory.
    while [[ $# -gt 0 ]]; do
        if [[ "$end_of_options" == true ]]; then
            words+=("$1")
            shift
            continue
        fi
        case "$1" in
            -h | --help)
                c2_repository_clone_help
                return 0
                ;;
            --)
                end_of_options=true
                shift
                ;;
            -b)
                c2_clone_require_value --branch "${2:-}"
                opts+=(--branch "$2")
                shift 2
                ;;
            --branch | --path | --depth | --type)
                c2_clone_require_value "$1" "${2:-}"
                opts+=("$1" "$2")
                shift 2
                ;;
            -*)
                opts+=("$1")
                shift
                ;;
            *)
                words+=("$1")
                shift
                ;;
        esac
    done
    for arg in "${words[@]+"${words[@]}"}"; do
        if [[ -z "$url" ]]; then
            url="$arg"
        elif [[ -z "$dir" ]]; then
            dir="$arg"
        else
            c2_die "$E_USAGE" "Unexpected argument: $arg" "Run: c2 clone --help"
        fi
    done

    c2_require_dependencies

    if [[ -z "$url" ]]; then
        if ! c2_is_interactive; then
            # Name a mistyped option rather than asking for the URL.
            for arg in "${opts[@]+"${opts[@]}"}"; do
                case "$arg" in
                    --setup | --no-setup | --branch | --path | --depth | --type) ;;
                    --single-branch | --recurse-submodules) ;;
                    -*) c2_die_unknown_option "$arg" "c2 clone --help" ;;
                esac
            done
            c2_die "$E_USAGE" "Repository URL required in non-interactive mode." \
                "" "Use: c2 clone <url> [dir]" \
                "     c2 clone --help"
        fi
        # With options, the command-line path asks for the URL and keeps them.
        if ((${#opts[@]} == 0)); then
            c2_clone_workflow_interactive
            return $?
        fi
    fi

    if [[ -n "$dir" ]]; then
        opts+=(-- "$dir")
    fi
    c2_clone_workflow_cli "$url" "${opts[@]+"${opts[@]}"}"
}
