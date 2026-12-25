#!/usr/bin/env bash
# ==============================================================================
# C2 — main entry and command router
# ==============================================================================
set -Eeuo pipefail

_c2_resolve_root() {
    local src="${BASH_SOURCE[0]}" dir=""
    while [[ -L "$src" ]]; do
        dir="$(cd -P "$(dirname -- "$src")" && pwd)"
        src="$(readlink "$src")"
        [[ "$src" != /* ]] && src="$dir/$src"
    done
    dir="$(cd -P "$(dirname -- "$src")" && pwd)"
    C2_ROOT="$dir"
}

_c2_resolve_root

# shellcheck source=lib/core/common.sh
source "$C2_ROOT/lib/core/common.sh"
c2_bootstrap
# shellcheck source=lib/core/router.sh
source "$C2_ROOT/lib/core/router.sh"

C2_PASSTHROUGH_ARGS=()
C2_GLOBAL_FLAG_ARGS=()

c2_parse_global_flags() {
    C2_GLOBAL_FLAG_ARGS=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -V | --version)
                C2_GLOBAL_VERSION=1
                shift
                ;;
            -v | --verbose)
                LOG_LEVEL="debug"
                C2_GLOBAL_FLAG_ARGS+=(-v)
                shift
                ;;
            -q | --quiet)
                LOG_LEVEL="error"
                C2_GLOBAL_FLAG_ARGS+=(-q)
                shift
                ;;
            -n | --dry-run)
                DRY_RUN="true"
                C2_GLOBAL_FLAG_ARGS+=(-n)
                shift
                ;;
            -y | --yes)
                ASSUME_YES="true"
                C2_GLOBAL_FLAG_ARGS+=(-y)
                shift
                ;;
            --interactive)
                C2_INTERACTION_OVERRIDE="interactive"
                C2_GLOBAL_FLAG_ARGS+=(--interactive)
                shift
                ;;
            --direct | --no-interactive)
                C2_INTERACTION_OVERRIDE="direct"
                C2_GLOBAL_FLAG_ARGS+=(--direct)
                shift
                ;;
            --no-color)
                COLOR_ENABLED="false"
                C2_GLOBAL_FLAG_ARGS+=(--no-color)
                shift
                ;;
            --)
                C2_PASSTHROUGH_ARGS+=("$@")
                return 0
                ;;
            -*)
                C2_PASSTHROUGH_ARGS+=("$1")
                shift
                ;;
            *)
                C2_PASSTHROUGH_ARGS+=("$@")
                return 0
                ;;
        esac
    done
}

c2_main() {
    c2_parse_global_flags "$@"
    set -- "${C2_PASSTHROUGH_ARGS[@]}"

    c2_colors_init
    c2_logger_init
    c2_router_init

    if [[ -n "${C2_GLOBAL_VERSION:-}" ]]; then
        printf 'C2 %s\n' "${C2_VERSION:-?}"
        return 0
    fi

    if [[ -z "${1:-}" ]]; then
        if c2_interaction_may_prompt; then
            c2_interactive
            return 0
        fi
        c2_router_help
        return 0
    fi

    if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
        if [[ -z "${2:-}" ]]; then
            c2_router_help
        else
            c2_router_group_help "$2"
        fi
        return 0
    fi

    if [[ "${1:-}" == "menu" ]]; then
        c2_interactive
        return 0
    fi

    if [[ "${1:-}" == "help" ]]; then
        shift || true
        if [[ -z "${1:-}" ]]; then
            c2_router_help
        else
            c2_router_group_help "$1"
        fi
        return 0
    fi

    if [[ "${1:-}" == "completion" || "${1:-}" == "__complete" ]]; then
        # shellcheck source=lib/core/completion.sh
        source "$C2_ROOT/lib/core/completion.sh"
        if [[ "$1" == "completion" ]]; then
            c2_completion_script "${2:-}"
        else
            shift
            c2_completion_words "$@"
        fi
        return 0
    fi

    if [[ "${1:-}" == "version" ]]; then
        printf 'C2 %s\n' "${C2_VERSION:-?}"
        return 0
    fi

    if ! c2_router_resolve "$@"; then
        local group=""
        if group="$(c2_router_normalize_group "$1")"; then
            if [[ "${2:-}" == "-h" || "${2:-}" == "--help" || "${2:-}" == "help" ]]; then
                c2_router_group_help "$group"
                return 0
            fi
        fi
        c2_router_unknown "$@"
    fi

    set -- "${C2_ROUTE_ARGS[@]}"

    if [[ -z "${C2_ROUTE_ACTION:-}" ]]; then
        if c2_interaction_may_prompt; then
            c2_group_menu "${C2_ROUTE_GROUP}"
            return 0
        fi
        c2_router_group_help "${C2_ROUTE_GROUP}"
        return 0
    fi

    if [[ "${1:-}" != "-h" && "${1:-}" != "--help" ]]; then
        c2_load_module init bootstrap
        c2_init_router_bootstrap "${C2_ROUTE_GROUP}" "${C2_ROUTE_ACTION}" "$@" || return $?
    fi

    c2_router_dispatch "${C2_ROUTE_GROUP}" "${C2_ROUTE_ACTION}" "$@"
}

c2_main "$@" || exit $?
exit 0
