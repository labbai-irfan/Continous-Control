#!/usr/bin/env bash
# ==============================================================================
# C2 — security group | c2 security secrets [--history]  (read-only)
# Router: c2 security secrets  ->  c2_security_secrets
#
# Looks for likely secrets (API keys, private keys, tokens, passwords) in
# tracked files, by pattern — never prints the match itself, only file:line
# (or, in --history mode, the commit). Heuristic only, not a complete scanner.
# Everything runs locally via `git grep` / `git log`; nothing is uploaded.
# Exit 4 when something is found.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# Specific token signatures (case-sensitive).
_C2_SECRET_PATTERNS_CS=(
    'AKIA[0-9A-Z]{16}'
    'ASIA[0-9A-Z]{16}'
    'gh[oprsu]_[A-Za-z0-9]{36}'
    'github_pat_[A-Za-z0-9_]{22,}'
    'xox[baprs]-[A-Za-z0-9-]{10,}'
    'AIza[0-9A-Za-z_-]{35}'
    'sk-[A-Za-z0-9]{20,}'
    'sk-(proj|svcacct|admin|ant|or)-[A-Za-z0-9_-]{20,}'
    '[-]{5}BEGIN[A-Z ]*PRIVATE KEY[-]{5}'
)
# Generic "name = 'long quoted value'" assignments (case-insensitive).
_C2_SECRET_PATTERNS_CI=(
    "(password|passwd|pwd|secret|api[_-]?key|apikey|access[_-]?key|auth[_-]?token|private[_-]?key)[[:space:]]*[:=][[:space:]]*[\"'][^\"']{6,}[\"']"
)
# Unquoted NAME=value lines, as in .env files (case-insensitive). Only searched in
# settings files: in source code this would match ordinary assignments. Values
# starting with $, < or { are references or placeholders.
_C2_SECRET_PATTERN_ENV='^[[:space:]]*(export[[:space:]]+)?[A-Za-z0-9_.-]*(password|passwd|pwd|secret|secret[_-]?key|api[_-]?key|access[_-]?key|private[_-]?key|token)[[:space:]]*=[[:space:]]*[^[:space:]"'"'"'$<{][^[:space:]]{5,}'
# ":(top)" searches the whole repository, whatever folder C2 is run from.
_C2_SECRET_ENV_PATHS=(
    ':(top,glob)**/.env' ':(top,glob)**/.env.*' ':(top)*.env'
    ':(top)*.ini' ':(top)*.cfg' ':(top)*.conf' ':(top)*.properties'
    ':(top,exclude)*.example' ':(top,exclude)*.sample' ':(top,exclude)*.template'
)

c2_security_secrets_help() {
    cat <<'HELP'
Usage:
  c2 security secrets [--history]

Look for likely secrets (API keys, private keys, tokens, passwords) in
tracked files. Only file and line are shown, never the secret itself.

Options:
  --history   Also search past commits (slow)
  -h, --help  Show this help

Examples:
  c2 security secrets
  c2 security secrets --history

Warnings:
  Heuristic checks only, not a complete secret scanner.
  Everything runs locally; nothing is uploaded. Exit code 4 when found.
HELP
}

_c2_secrets_grep() {
    git -c core.quotePath=false grep -n -a --no-color "$@" 2>/dev/null || true
}

c2_security_secrets() {
    local history=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --history) history=true; shift ;;
            -h | --help) c2_security_secrets_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 security secrets --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 security secrets --help" ;;
        esac
    done

    c2_require_repo
    if ! c2_has_commits; then
        history=false
        if [[ -z "$(git ls-files -- ':/' | head -n 1)" ]]; then
            c2_info "No commits yet, and nothing is staged."
            return 0
        fi
    fi

    c2_section "Secret scan ($([[ "$history" == true ]] && echo 'working tree + history' || echo 'working tree'))"
    local found="" commits="" where="" p=""
    # -a: a repository can mark a file as binary in .gitattributes, which would hide
    # it. --cached: what is staged can differ from the file on disk.
    found="$(
        for where in "" --cached; do
            for p in "${_C2_SECRET_PATTERNS_CS[@]}"; do
                _c2_secrets_grep ${where:+"$where"} -E "$p" -- ':/'
            done
            for p in "${_C2_SECRET_PATTERNS_CI[@]}"; do
                _c2_secrets_grep ${where:+"$where"} -i -E "$p" -- ':/'
            done
            _c2_secrets_grep ${where:+"$where"} -i -E "$_C2_SECRET_PATTERN_ENV" -- "${_C2_SECRET_ENV_PATHS[@]}"
        done | LC_ALL=C awk -F: '{print $1":"$2}' | sort -u
    )"
    if [[ "$history" == true ]]; then
        commits="$(
            {
                for p in "${_C2_SECRET_PATTERNS_CS[@]}"; do
                    git --no-pager log --all --text --oneline -G"$p" 2>/dev/null || true
                done
                for p in "${_C2_SECRET_PATTERNS_CI[@]}"; do
                    git --no-pager log --all --text --oneline --regexp-ignore-case -G"$p" 2>/dev/null || true
                done
                git --no-pager log --all --text --oneline --regexp-ignore-case -G"$_C2_SECRET_PATTERN_ENV" \
                    -- "${_C2_SECRET_ENV_PATHS[@]}" 2>/dev/null || true
            } | sort -u
        )"
    fi

    if [[ -z "$found" && -z "$commits" ]]; then
        c2_success "No likely secrets found in $([[ "$history" == true ]] && echo 'the working tree or history' || echo 'tracked files')."
        return 0
    fi
    if [[ -n "$found" ]]; then
        c2_warn "Possible secrets at (file:line; content never shown):"
        printf '%s\n' "$found" | c2_sanitize_stream
    fi
    if [[ -n "$commits" ]]; then
        c2_warn "Commits that may have introduced a secret (message shown, content never is):"
        printf '%s\n' "$commits" | c2_sanitize_stream
        c2_die "$E_VALIDATION" "Possible secrets found in history." \
            "" "Deleting the file in a new commit does NOT remove it from history." \
            "Rotate/revoke the credential first; rewrite history only if you must" \
            "(git filter-repo or BFG), and coordinate with anyone who has a clone."
    fi
    c2_die "$E_VALIDATION" "Possible secrets found in tracked files." \
        "" "Review each line above by hand — this is a heuristic, not proof." \
        "Also search history:  c2 security secrets --history"
}
