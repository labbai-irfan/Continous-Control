#!/usr/bin/env bash
# ==============================================================================
# C2 — security support | secrets in what is about to be committed
# File: lib/security/staged.sh
# Load: c2_load_module security staged
# API:  c2_security_staged_check COMMAND
#
# Looks only at what the staged changes add: new files whose name suggests
# credentials, and added lines that match the patterns of `c2 security secrets`.
# Old secrets in the same files are left to that command, so a save is not
# stopped again and again for a line it does not touch. Heuristic, local, and
# the matching text is never printed.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_SECURITY_STAGED_LOADED:-}" ]]; then return 0; fi
_C2_SECURITY_STAGED_LOADED=1

c2_load_module security secrets
c2_load_module security sensitive-files

# What the staged changes are compared with ("" = the last commit).
_C2_STAGED_BASE=""

# --no-renames: a renamed file is listed as a new one.
_c2_staged_diff() {
    git -c core.quotePath=false -c diff.noprefix=false -c diff.mnemonicPrefix=false \
        diff --cached --no-renames --no-color --no-ext-diff ${_C2_STAGED_BASE:+"$_C2_STAGED_BASE"} "$@"
}

# One "file:line<0x01>text" per added line. Git quotes control characters in names,
# so the first 0x01 is always this one.
_c2_staged_added_lines() {
    # --text: .gitattributes can mark a file as binary, which would hide its lines.
    _c2_staged_diff --diff-filter=AMT --text --no-textconv --unified=0 "$@" | LC_ALL=C awk '
        /^diff --git / { hunk = 0; next }
        /^@@ / {
            hunk = 1
            split($3, pos, ",")
            line = substr(pos[1], 2) + 0
            next
        }
        !hunk && /^\+\+\+ / {
            file = substr($0, 5)
            sub(/\t$/, "", file)
            sub(/^"b\//, "\"", file)
            sub(/^b\//, "", file)
            next
        }
        hunk && /^\+/ { printf "%s:%d\001%s\n", file, line, substr($0, 2); line++ }'
}

# Prints "file:line" for each added line that looks like a secret.
_c2_staged_secret_lines() {
    local sep=$'\001' p="" cs="" ci=""
    for p in "${_C2_SECRET_PATTERNS_CS[@]}"; do cs+="${cs:+|}$p"; done
    for p in "${_C2_SECRET_PATTERNS_CI[@]}"; do ci+="${ci:+|}$p"; done
    {
        _c2_staged_added_lines | LC_ALL=C grep -a -E "^[^$sep]*$sep.*($cs)" || true
        _c2_staged_added_lines | LC_ALL=C grep -a -i -E "^[^$sep]*$sep.*($ci)" || true
        _c2_staged_added_lines -- "${_C2_SECRET_ENV_PATHS[@]}" |
            LC_ALL=C grep -a -i -E "^[^$sep]*$sep${_C2_SECRET_PATTERN_ENV#^}" || true
    } | LC_ALL=C cut -d "$sep" -f 1 | LC_ALL=C sort -u
}

# Prints each new file whose name suggests credentials.
_c2_staged_sensitive_names() {
    local f=""
    while IFS= read -r -d '' f; do
        if _c2_security_is_sensitive_name "$f"; then
            c2_display_escape "$f"
            printf '%s\n' "$C2_DISPLAY_OUT"
        fi
    done < <(_c2_staged_diff --diff-filter=A --name-only -z)
}

# The lines that are in both lists.
_c2_staged_in_both() {
    LC_ALL=C comm -12 <(LC_ALL=C sort <<<"$1") <(LC_ALL=C sort <<<"$2") | sed '/^$/d'
}

# At most 10 lines, indented.
_c2_staged_print_list() {
    local -a shown=()
    mapfile -t shown <<<"$1"
    printf '  %s\n' "${shown[@]:0:10}" | c2_sanitize_stream >&2
    if ((${#shown[@]} > 10)); then printf '  ... and %s more\n' "$((${#shown[@]} - 10))" >&2; fi
}

# ------------------------------------------------------------------------------
# c2_security_staged_check
#   What:    Stops when the staged changes seem to add a password or key.
#   Args:    $1 - the command that goes on anyway, for the message
#   Returns: 0 when nothing was found or the user said to go on. Otherwise exits:
#            E_CANCELLED after "no", E_VALIDATION when it cannot ask. --yes does
#            not answer this question.
#   Danger:  None. The changes stay staged.
# ------------------------------------------------------------------------------
c2_security_staged_check() {
    local names="" lines=""
    _C2_STAGED_BASE=""
    names="$(_c2_staged_sensitive_names)"
    lines="$(_c2_staged_secret_lines)"
    # In a merge, what the other branch brings is already committed there. Only what
    # is new compared with both sides was added now.
    if [[ -n "$names$lines" ]] && _C2_STAGED_BASE="$(git rev-parse -q --verify MERGE_HEAD)"; then
        names="$(_c2_staged_in_both "$names" "$(_c2_staged_sensitive_names)")"
        lines="$(_c2_staged_in_both "$lines" "$(_c2_staged_secret_lines)")"
    fi
    _C2_STAGED_BASE=""
    if [[ -z "$names" && -z "$lines" ]]; then return 0; fi

    if [[ -n "$names" ]]; then
        c2_warn "New files that usually hold passwords or keys:"
        _c2_staged_print_list "$names"
    fi
    if [[ -n "$lines" ]]; then
        c2_warn "Lines that look like a password or key (file:line, text not shown):"
        _c2_staged_print_list "$lines"
    fi

    local -a help=(
        "Nothing was saved. Your changes are still there, and staged."
        "To leave a file out:  c2 unstage <file>, and add its name to .gitignore"
    )
    if c2_interaction_may_prompt && ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_info "Once shared, a secret in a commit is hard to take back."
        if c2_confirm "Save anyway?" "N"; then return 0; fi
        printf '%s\n' "${help[@]}" >&2
        exit "$E_CANCELLED"
    fi
    c2_die "$E_VALIDATION" "This may save a password or key." "" "${help[@]}" \
        "If it is not a secret:  $1"
}
