#!/usr/bin/env bash
# ==============================================================================
# C2 — security group | c2 security sensitive-files  (read-only)
# Router: c2 security sensitive-files  ->  c2_security_sensitive_files
#
# Finds TRACKED files whose names suggest credentials or private data. Exit 4
# when something is found. Heuristic only. _c2_security_is_sensitive_name is
# also reused by security-check.sh (loaded via c2_load_module, which sources
# this file, so the function becomes available there too).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# _c2_security_is_sensitive_name <path>
#   0 (sensitive) if the basename looks like a credential/private-data file,
#   1 otherwise. Public keys and documented example/template files are excluded.
_c2_security_is_sensitive_name() {
    local base="${1##*/}"
    case "$base" in
        *.pub | *.example | *.sample | *.template) return 1 ;;
    esac
    case "$base" in
        .env | .env.*) return 0 ;;
        id_rsa | id_dsa | id_ecdsa | id_ed25519) return 0 ;;
        *.pem | *.key | *.p12 | *.pfx | *.keystore | *.jks | *.ppk) return 0 ;;
        *credential*.json) return 0 ;;
        *service-account*.json | *serviceaccount*.json) return 0 ;;
        *secrets*.yml | *secrets*.yaml | *secrets*.json) return 0 ;;
        .npmrc | .pypirc | .netrc) return 0 ;;
    esac
    return 1
}

c2_security_sensitive_files_help() {
    cat <<'HELP'
Usage:
  c2 security sensitive-files

Find tracked files whose names suggest credentials or private data:
.env files, private keys, credential files, service-account JSON, ...

Options:
  -h, --help  Show this help

Examples:
  c2 security sensitive-files

Warnings:
  Heuristic checks only. Exit code 4 when something is found.
HELP
}

c2_security_sensitive_files() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_security_sensitive_files_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 security sensitive-files --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 security sensitive-files --help" ;;
        esac
    done

    c2_require_repo
    c2_section "Sensitive files"

    local -a hits=()
    local f=""
    # -z: without it Git quotes unusual names ("cl\303\251.pem"), which hides them.
    while IFS= read -r -d '' f; do
        _c2_security_is_sensitive_name "$f" && hits+=("$f")
    done < <(git ls-files -z -- ':/' 2>/dev/null)

    if ((${#hits[@]} == 0)); then
        c2_success "No sensitive filenames found in tracked files."
        return 0
    fi

    local h=""
    for h in "${hits[@]}"; do
        c2_display_escape "$h"
        c2_kv "Found" "$C2_DISPLAY_OUT"
    done
    c2_die "$E_VALIDATION" "${#hits[@]} sensitive filename(s) found in tracked files." \
        "" "Review each one. If it holds real secrets, rotate them and stop tracking it:" \
        "  git rm --cached <file>" \
        "If it is a false positive (e.g. test fixture), no action is needed."
}
