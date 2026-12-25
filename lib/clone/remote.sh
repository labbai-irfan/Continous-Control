#!/usr/bin/env bash
# ==============================================================================
# C2 — clone support | remote
# File: lib/clone/remote.sh
# Load: c2_load_module clone remote
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_CLONE_REMOTE_LOADED:-}" ]]; then return 0; fi
_C2_CLONE_REMOTE_LOADED=1

C2_CLONE_REMOTE_BRANCH=""
C2_CLONE_REMOTE_HEAD=""
C2_CLONE_REMOTE_ERROR=""
C2_CLONE_REMOTE_PROBE_CACHED_URL=""
C2_CLONE_REMOTE_HEADS_CACHE_URL=""
C2_CLONE_REMOTE_HEADS_LIST=""

c2_clone_remote_reset_cache() {
    C2_CLONE_REMOTE_PROBE_CACHED_URL=""
    C2_CLONE_REMOTE_HEADS_CACHE_URL=""
    C2_CLONE_REMOTE_HEADS_LIST=""
    C2_CLONE_REMOTE_BRANCH=""
    C2_CLONE_REMOTE_HEAD=""
    C2_CLONE_REMOTE_ERROR=""
}

c2_clone_remote_normalize_url() {
    local url="${1:-}"
    url="${url#"${url%%[![:space:]]*}"}"
    url="${url%"${url##*[![:space:]]}"}"
    url="${url%/}"
    printf '%s' "$url"
}

c2_clone_remote_repo_name() {
    local url="${1:-}" name="" path=""
    case "$url" in
        git@*:*/*) path="${url#*:}"; name="${path##*/}" ;;
        *://*/*)
            path="${url#*://}"
            path="${path#*/}"
            path="${path#*/}"
            name="${path##*/}"
            ;;
        *) name="${url##*/}" ;;
    esac
    name="${name%.git}"
    printf '%s' "$name"
}

c2_clone_remote_repo_owner() {
    local url="${1:-}" owner="" path=""
    case "$url" in
        git@*:*/*) path="${url#*:}"; owner="${path%%/*}" ;;
        *://*/*/*)
            path="${url#*://}"
            path="${path#*/}"
            owner="${path%%/*}"
            ;;
        *) owner="" ;;
    esac
    printf '%s' "$owner"
}

_c2_clone_remote_classify_err() {
    local err="${1:-}"
    C2_CLONE_REMOTE_ERROR="remote_unreachable"
    if grep -qiE 'authentication failed|permission denied|403|401' <<<"$err"; then
        C2_CLONE_REMOTE_ERROR="auth_failed"
    elif grep -qiE 'not found|404|does not exist|repository .* not found' <<<"$err"; then
        C2_CLONE_REMOTE_ERROR="not_found"
    elif grep -qiE 'could not resolve|timed out|unable to access|Connection refused' <<<"$err"; then
        C2_CLONE_REMOTE_ERROR="network"
    fi
}

_c2_clone_remote_apply_symref_output() {
    local out="${1:-}"
    C2_CLONE_REMOTE_BRANCH="$(awk '/^ref:/ { sub(/^ref: refs\/heads\//, ""); print $2; exit }' <<<"$out")"
    C2_CLONE_REMOTE_HEAD="$(awk '$2=="HEAD" { print $1; exit }' <<<"$out")"
}

_c2_clone_remote_run_ls_remote_head() {
    local url="${1:-}" out="" err="" code=0
    err="$(mktemp)"
    if out="$(git ls-remote --symref "$url" HEAD 2>"$err")"; then
        rm -f "$err"
        printf '%s' "$out"
        return 0
    fi
    code=$?
    _c2_clone_remote_classify_err "$(cat "$err")"
    c2_debug "ls-remote failed ($code): $(cat "$err")"
    rm -f "$err"
    return "$code"
}

c2_clone_remote_probe() {
    local url="${1:-}" out="" norm="" outf="" errf=""
    norm="$(c2_clone_remote_normalize_url "$url")"
    if [[ -n "$C2_CLONE_REMOTE_PROBE_CACHED_URL" && "$norm" == "$C2_CLONE_REMOTE_PROBE_CACHED_URL" \
        && -n "$C2_CLONE_REMOTE_BRANCH" ]]; then
        return 0
    fi
    C2_CLONE_REMOTE_BRANCH=""
    C2_CLONE_REMOTE_HEAD=""
    C2_CLONE_REMOTE_ERROR=""
    c2_require_arg "URL" "$norm"

    if c2_command_require_function c2_loader_run && c2_spinner_enabled; then
        outf="$(mktemp)"
        errf="$(mktemp)"
        if c2_loader_run "Checking repository…" -- git ls-remote --symref "$norm" HEAD >"$outf" 2>"$errf"; then
            out="$(cat -- "$outf")"
        else
            _c2_clone_remote_classify_err "$(cat -- "$errf")"
            rm -f "$outf" "$errf"
            return 1
        fi
        rm -f "$outf" "$errf"
    elif ! out="$(_c2_clone_remote_run_ls_remote_head "$norm")"; then
        return 1
    fi

    _c2_clone_remote_apply_symref_output "$out"
    C2_CLONE_REMOTE_PROBE_CACHED_URL="$norm"
    return 0
}

_c2_clone_remote_load_heads_cache() {
    local norm="${1:-}" raw=""
    [[ -n "$norm" ]] || return 1
    if [[ "$norm" == "$C2_CLONE_REMOTE_HEADS_CACHE_URL" && -n "$C2_CLONE_REMOTE_HEADS_LIST" ]]; then
        return 0
    fi
    raw="$(git ls-remote --heads "$norm" 2>/dev/null)" || return 1
    C2_CLONE_REMOTE_HEADS_LIST="$(awk '{ sub(/.*refs\/heads\//, ""); if ($0 != "") print }' <<<"$raw")"
    C2_CLONE_REMOTE_HEADS_CACHE_URL="$norm"
    return 0
}

c2_clone_remote_has_branch() {
    local url="${1:-}" branch="${2:-}" norm="" line=""
    [[ -n "$url" && -n "$branch" ]] || return 1
    norm="$(c2_clone_remote_normalize_url "$url")"
    if ! c2_clone_remote_probe "$url"; then
        return 1
    fi
    if ! _c2_clone_remote_load_heads_cache "$norm"; then
        return 1
    fi
    while IFS= read -r line; do
        [[ "$line" == "$branch" ]] && return 0
    done <<<"$C2_CLONE_REMOTE_HEADS_LIST"
    return 1
}
