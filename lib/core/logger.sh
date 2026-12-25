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
#   Why:     The one redaction for everything that is displayed or logged:
#            https://user:token@host URLs, secret query values, GitHub tokens.
#   Args:    $* - text to redact
#   Returns: Prints the redacted text; returns 0.
#   Runs:    sed (only when the text looks like it has userinfo or a token).
#   Danger:  None.
#   Rules:
#   - scheme://user[:password]@host  ->  scheme://***@host
#     (everything up to the LAST "@" of the authority, as Git parses it)
#   - ?name=value, &name=value, #name=value whose name suggests a secret
#     (token, secret, pass, key, auth, sig, credential) -> name=***
#   - well-known token shapes (ghp_..., github_pat_...)
# ------------------------------------------------------------------------------
c2_redact() {
    local text="$*" out="" match="" key=""
    local re="[?&#]([^=&#?[:space:]]+)=[^&#[:space:]\"']+"
    while [[ "$text" =~ $re ]]; do
        match="${BASH_REMATCH[0]}"
        key="${BASH_REMATCH[1]}"
        out+="${text%%"$match"*}"
        text="${text#*"$match"}"
        if [[ "${key,,}" =~ (token|secret|pass|key|auth|sig|credential) ]]; then
            match="${match%%=*}=***"
        fi
        out+="$match"
    done
    text="$out$text"
    if [[ "$text" == *://*@* || "$text" =~ gh[pousr]_|github_pat_ ]]; then
        printf '%s\n' "$text" | sed -E \
            -e 's#(://)[^/?#[:space:]]*@#\1***@#g' \
            -e 's#(gh[pousr]_|github_pat_)[A-Za-z0-9_]+#\1***#g'
    else
        printf '%s\n' "$text"
    fi
}

# ------------------------------------------------------------------------------
# c2_redact_url
#   What:    c2_redact for one value that is a URL (a remote, one argument).
#   Why:     As a whole value, the authority is known even when the password has
#            a space in it, which the free-text rule cannot tell.
#   Args:    $1 - URL, "--option=URL", or any text that may be one
#   Returns: Prints the safe text; returns 0.
#   Runs:    Only what c2_redact runs.
#   Danger:  None. The configured value itself is never modified.
#   scp-style addresses (git@host:owner/repo) and local paths carry no secret
#   and are shown unchanged.
# ------------------------------------------------------------------------------
c2_redact_url() {
    local url="${1:-}" scheme="" rest="" authority=""
    if [[ "$url" != *$'\n'* && "$url" =~ ^([^[:space:]]*=)?[A-Za-z][A-Za-z0-9+.-]*:// ]]; then
        scheme="${BASH_REMATCH[0]}"
        rest="${url#"$scheme"}"
        authority="${rest%%[/?#]*}"
        if [[ "$authority" == *@* ]]; then
            url="${scheme}***@${authority##*@}${rest#"$authority"}"
        fi
    fi
    c2_redact "$url"
}

# ------------------------------------------------------------------------------
# _c2_redact_arg
#   c2_redact_url without the subshell for arguments that cannot hold a secret.
#   Args: $1 - argument.  Returns: sets C2_REDACTED_ARG; returns 0.
# ------------------------------------------------------------------------------
C2_REDACTED_ARG=""
_c2_redact_arg() {
    C2_REDACTED_ARG="$1"
    if [[ "$1" == *://* || "$1" =~ [?\&#][^=]+=|gh[pousr]_|github_pat_ ]]; then
        C2_REDACTED_ARG="$(c2_redact_url "$1")"
    fi
}

# ------------------------------------------------------------------------------
# c2_redact_stream
#   What:    c2_redact as a filter (stdin to stdout) for Git's own messages.
#   Why:     Git prints remote URLs in its errors, with the secret in the query
#            or a part of the password still in them.
#   Args:    None.
#   Returns: 0.
#   Runs:    What c2_redact runs, only for lines that may hold a secret.
#   Danger:  None.
#   A progress line ends in CR, not LF. It is shown within 0.2 seconds; other
#   text without a line end is held back, as it may be half of a secret.
# ------------------------------------------------------------------------------
c2_redact_stream() {
    local part="" held="" rc=0
    while true; do
        rc=0
        IFS= read -r -t 0.2 part || rc=$?
        held+="$part"
        if ((rc == 0)); then
            _c2_redact_text "$held"
            printf '%s\n' "$C2_REDACTED_ARG"
            held=""
        elif ((rc > 128)); then
            if [[ "$held" == *$'\r'* ]]; then
                part="${held##*$'\r'}"
                _c2_redact_text "${held%"$part"}"
                printf '%s' "$C2_REDACTED_ARG"
                held="$part"
            fi
        else
            _c2_redact_text "$held"
            printf '%s' "$C2_REDACTED_ARG"
            return 0
        fi
    done
}

# c2_redact into C2_REDACTED_ARG, without a subshell for ordinary text.
_c2_redact_text() {
    C2_REDACTED_ARG="$1"
    if [[ "$1" == *://* || "$1" =~ [?\&#][^=]+=|gh[pousr]_|github_pat_ ]]; then
        C2_REDACTED_ARG="$(c2_redact "$1")"
    fi
}

# ------------------------------------------------------------------------------
# c2_run_redacted
#   What:    Runs a command with its stderr passed through c2_redact_stream.
#            stdout is not touched.
#   Args:    $@ - command or function. It runs in a subshell, so c2_die inside it
#            only ends that: the caller must look at the status.
#   Returns: The command's status (needs pipefail).
#   Danger:  Whatever the command does.
# ------------------------------------------------------------------------------
c2_run_redacted() {
    local status=0
    { "$@" 2>&1 >&3 3>&- | c2_redact_stream >&2 3>&-; } 3>&1 || status=$?
    return "$status"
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
    # A new log file is private; an existing one keeps the mode its owner chose.
    if [[ ! -e "$LOG_FILE" ]]; then
        (umask 077 && : >>"$LOG_FILE") 2>/dev/null || true
    fi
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
#   Runs:    Nothing external except c2_redact_url.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_format_cmd() {
    local out="" arg
    for arg in "$@"; do
        _c2_redact_arg "$arg"
        arg="$C2_REDACTED_ARG"
        if [[ "$arg" =~ ^[A-Za-z0-9_./:@%+=,~^-]+$ ]]; then
            out+="$arg "
        else
            # Single-quote anything with spaces/special chars; escape embedded quotes.
            out+="'${arg//\'/\'\\\'\'}' "
        fi
    done
    printf '%s\n' "${out% }"
}

c2_logger_init
