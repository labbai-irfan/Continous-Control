#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/logger.sh
#
# PURPOSE
#   Shared library used by every command module. Not dispatched from c2.sh directly.
#
# GROUP CONTEXT
#   Shared foundation (not a routed command group).
#
# WHEN EDITING CORE
#   - No business logic for a single command — only reusable primitives.
#   - Mutations: c2_run / c2_git. Reads: c2_run_read / c2_git_read.
#   - See BLUEPRINT.md section 3 (Core API contract).
#
# IMPLEMENTATION STATUS
#   Maintained core file — see inline HOW TO USE comments below.
# ==============================================================================
#
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_LOGGER_LOADED:-}" ]]; then return 0; fi
_C2_LOGGER_LOADED=1

# Numeric threshold cached by c2_logger_init (avoids a subshell per message).
C2_LOG_LEVEL_NUM=20

# ------------------------------------------------------------------------------
# c2_logger_init
#   What:    Converts LOG_LEVEL (debug|info|warn|error) into a numeric level.
#   Why:     Called at bootstrap and after --verbose/--quiet are parsed.
#   Args:    None (reads LOG_LEVEL).
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_logger_init() {
    case "${LOG_LEVEL:-info}" in
        debug | DEBUG) C2_LOG_LEVEL_NUM=10 ;;
        info | INFO) C2_LOG_LEVEL_NUM=20 ;;
        warn | WARN | warning | WARNING) C2_LOG_LEVEL_NUM=30 ;;
        error | ERROR) C2_LOG_LEVEL_NUM=40 ;;
        *) C2_LOG_LEVEL_NUM=20 ;;
    esac
}

# ------------------------------------------------------------------------------
# c2_redact
#   What:    Masks credentials in a string.
#   Why:     Command logs and error messages must never leak secrets such as
#            https://user:token@host URLs or GitHub tokens.
#   Args:    $* - text to redact
#   Returns: Prints the redacted text; returns 0.
#   Runs:    sed (only when the text looks like it may contain a secret).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_redact() {
    local text="$*"
    if [[ "$text" == *://*@* || "$text" =~ gh[pousr]_|github_pat_ ]]; then
        printf '%s\n' "$text" | sed -E \
            -e 's#(://)[^/@[:space:]]+@#\1***@#g' \
            -e 's#(gh[pousr]_|github_pat_)[A-Za-z0-9_]+#\1***#g'
    else
        printf '%s\n' "$text"
    fi
}

# ------------------------------------------------------------------------------
# c2_redact_url
#   What:    Makes a Git remote URL safe to show.
#   Why:     c2_redact masks credentials after "://"; remote URLs also need
#            query secrets hidden and the userinfo cut at the last "@".
#   Args:    $1 - URL (or any text that may be one)
#   Returns: Prints the safe text; returns 0.
#   Runs:    sed (through c2_redact, only when a token shape is present).
#   Danger:  None. The configured URL itself is never modified.
#   Rules:
#   - scheme://user[:password]@host/...  ->  scheme://***@host/...
#     (everything before the LAST "@" of the authority, as Git parses it)
#   - query values whose name suggests a secret (token, secret, pass, key,
#     auth, sig, credential) -> name=***
#   - well-known token shapes (ghp_..., github_pat_...) through c2_redact
#   scp-style addresses (git@host:owner/repo) and local paths carry no secret
#   and are shown unchanged. The configured value itself is never modified.
c2_redact_url() {
    local url="${1:-}" scheme="" rest="" authority="" tail=""
    local base="" query="" fragment="" part="" key="" out="" sep=""
    local -a parts=()

    if [[ "$url" == *://* ]]; then
        scheme="${url%%://*}://"
        rest="${url#*://}"
        authority="${rest%%[/?#]*}"
        tail="${rest#"$authority"}"
        if [[ "$authority" == *@* ]]; then
            authority="***@${authority##*@}"
        fi
        url="${scheme}${authority}${tail}"
    fi

    if [[ "$url" == *\?* ]]; then
        base="${url%%\?*}"
        query="${url#*\?}"
        if [[ "$query" == *\#* ]]; then
            fragment="#${query#*\#}"
            query="${query%%\#*}"
        fi
        IFS='&' read -r -a parts <<<"$query" || true
        for part in "${parts[@]+"${parts[@]}"}"; do
            key="${part%%=*}"
            if [[ "$part" == *=* && "${key,,}" =~ (token|secret|pass|key|auth|sig|credential) ]]; then
                part="${key}=***"
            fi
            out+="${sep}${part}"
            sep="&"
        done
        url="${base}?${out}${fragment}"
    fi

    c2_redact "$url"
}

# ------------------------------------------------------------------------------
# c2_log_file_write
#   What:    Appends a timestamped, colorless line to LOG_FILE if configured.
#   Why:     Provides an audit trail of what the tool did.
#   Args:    $1 - level label, $2.. - message
#   Returns: 0 (log-file problems never abort the program).
#   Runs:    Nothing external (uses the printf %(...)T builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_log_file_write() {
    if [[ -z "${LOG_FILE:-}" ]]; then return 0; fi
    local level="$1"
    shift
    local msg
    msg="$(c2_redact "$*")"
    printf '%(%Y-%m-%d %H:%M:%S)T [%s] %s\n' -1 "$level" "$msg" >>"$LOG_FILE" 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# _c2_log
#   What:    Shared implementation behind the public log functions.
#   Args:    $1 numeric level, $2 label, $3 color, $4 symbol, $5.. message
#   Returns: 0.
# ------------------------------------------------------------------------------
_c2_log() {
    local num="$1" label="$2" color="$3" symbol="$4"
    shift 4
    c2_log_file_write "$label" "$*"
    if ((num < C2_LOG_LEVEL_NUM)); then return 0; fi
    printf '%s%s%s %s\n' "$color" "$symbol" "$C_RESET" "$*" >&2
}

# ------------------------------------------------------------------------------
# Public logging API
#   c2_debug   - diagnostic detail, only with --verbose / LOG_LEVEL=debug
#   c2_info    - normal progress messages
#   c2_success - a step completed successfully
#   c2_warn    - something needs attention but the program continues
#   c2_error   - a non-fatal error (use c2_die for fatal ones)
#   Args:    $* - message.  Returns: 0.  Runs: nothing external.  Danger: none.
# ------------------------------------------------------------------------------
c2_debug() { _c2_log 10 DEBUG "$C_MUTED" "[debug]" "$@"; }
c2_info() { _c2_log 20 INFO "$C_INFO" "$C2_SYM_INFO" "$@"; }
c2_success() { _c2_log 20 SUCCESS "$C_SUCCESS" "$C2_SYM_OK" "$@"; }
c2_warn() { _c2_log 30 WARN "$C_WARNING" "$C2_SYM_WARN" "$@"; }
c2_error() { _c2_log 40 ERROR "$C_ERROR" "$C2_SYM_FAIL" "$@"; }

# ------------------------------------------------------------------------------
# c2_log_cmd
#   What:    Logs a command before it runs (visible with --verbose).
#   Why:     Transparency: users can see exactly which Git commands execute.
#   Args:    $@ - the command and its arguments
#   Returns: 0.
#   Runs:    Nothing external except c2_redact.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_log_cmd() {
    local formatted
    formatted="$(c2_format_cmd "$@")"
    c2_log_file_write "CMD" "$formatted"
    if ((C2_LOG_LEVEL_NUM <= 10)); then
        printf '%s$ %s%s\n' "$C_MUTED" "$formatted" "$C_RESET" >&2
    fi
}

# ------------------------------------------------------------------------------
# c2_format_cmd
#   What:    Renders a command array as a readable, copy-pasteable string.
#   Why:     Used for dry-run output, confirmations and error context.
#   Args:    $@ - command and arguments
#   Returns: Prints the redacted command line; returns 0.
#   Runs:    Nothing external except c2_redact.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_format_cmd() {
    local out="" arg
    for arg in "$@"; do
        if [[ "$arg" =~ ^[A-Za-z0-9_./:@%+=,~^-]+$ ]]; then
            out+="$arg "
        else
            # Single-quote anything with spaces/special chars; escape embedded quotes.
            out+="'${arg//\'/\'\\\'\'}' "
        fi
    done
    c2_redact "${out% }"
}

c2_logger_init
