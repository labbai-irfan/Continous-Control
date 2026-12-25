#!/usr/bin/env bash
# ==============================================================================
# C2 — security group | c2 security security-check  (read-only)
# Router: c2 security security-check  ->  c2_security_security_check
#
# Runs every security check by composing the real operations (no
# reimplementation): secrets (working tree), sensitive filenames (working
# tree), large tracked files, and sensitive filenames anywhere in history.
# Each sub-op that would c2_die is run in a subshell so one finding does not
# stop the rest from running. Exit 4 if anything was found.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_security_security_check_help() {
    cat <<'HELP'
Usage:
  c2 security security-check

Run every security check: secrets, sensitive files, large files and
sensitive files in history. Useful in CI (exit code 4 when anything is found).

Options:
  -h, --help  Show this help

Examples:
  c2 security security-check

Warnings:
  Heuristic checks only, not a complete secret scanner. Nothing is uploaded.
HELP
}

c2_security_security_check() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_security_security_check_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 security security-check --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 security security-check --help" ;;
        esac
    done

    c2_require_repo
    c2_section "Security check"

    local problems=0 rc=0

    # 1. Secrets in tracked files (working tree; --history is not run here —
    #    it is slow, see c2 security secrets --history). Reuses the real op.
    c2_load_module security secrets
    rc=0
    (c2_security_secrets) || rc=$?
    ((rc != 0)) && problems=$((problems + 1))

    # 2. Sensitive filenames in the working tree. Reuses the real op, and
    #    loading it also makes _c2_security_is_sensitive_name available below.
    c2_load_module security sensitive-files
    rc=0
    (c2_security_sensitive_files) || rc=$?
    ((rc != 0)) && problems=$((problems + 1))

    if c2_has_commits; then
        # 3. Large tracked files (not its own action; plain git plumbing, no
        #    subprocess-per-file). Uses LARGE_FILE_THRESHOLD_MB (default 10).
        local limit_mb="${LARGE_FILE_THRESHOLD_MB:-10}"
        local limit_bytes=$((limit_mb * 1024 * 1024))
        c2_section "Large files (over ${limit_mb}MB)"
        local big=""
        big="$(
            git ls-tree -r -l --full-tree HEAD 2>/dev/null | awk -v lim="$limit_bytes" '
                {
                    n = index($0, "\t"); path = substr($0, n + 1); size = $4
                    if (size + 0 > lim) printf "%s\t%s\n", size, path
                }' | sort -t $'\t' -k1,1 -rn || true
        )"
        if [[ -z "$big" ]]; then
            c2_success "No tracked file is over ${limit_mb}MB."
        else
            local sz="" path="" human=""
            while IFS=$'\t' read -r sz path; do
                [[ -n "$path" ]] || continue
                human="$(awk -v b="$sz" 'BEGIN{
                    u="B"; if(b>=1073741824){b/=1073741824;u="GB"} else if(b>=1048576){b/=1048576;u="MB"} else if(b>=1024){b/=1024;u="KB"}
                    printf "%.1f %s", b, u}')"
                c2_display_escape "$path"
                c2_kv "$C2_DISPLAY_OUT" "$human"
            done <<<"$big"
            c2_warn "Large files slow clones and are hard to remove later. Consider Git LFS."
            problems=$((problems + 1))
        fi

        # 4. Sensitive filenames anywhere in history, even if since removed.
        c2_section "Sensitive files ever committed (history)"
        local -a flagged=()
        local path=""
        local -A seen=()
        while IFS= read -r -d '' path; do
            path="${path#$'\n'}"
            if [[ -z "$path" || -n "${seen["$path"]+x}" ]]; then continue; fi
            seen["$path"]=1
            _c2_security_is_sensitive_name "$path" && flagged+=("$path")
        done < <(git log --all --diff-filter=A --name-only -z --pretty=format: 2>/dev/null)

        if ((${#flagged[@]} == 0)); then
            c2_success "No sensitive filenames found in history."
        else
            local f=""
            for f in "${flagged[@]}"; do
                c2_display_escape "$f"
                c2_kv "In history" "$C2_DISPLAY_OUT"
            done
            c2_warn "${#flagged[@]} sensitive filename(s) appear somewhere in history, even if since removed."
            c2_warn "Removing the file now does not remove it from history (see: c2 security secrets --history)."
            problems=$((problems + 1))
        fi
    else
        c2_info "No commits yet; skipping the large-files and history checks."
    fi

    c2_section "Summary"
    if ((problems > 0)); then
        c2_die "$E_VALIDATION" "$problems of 4 security check(s) found something." \
            "" "Review the sections above."
    fi
    c2_success "All security checks passed."
}
