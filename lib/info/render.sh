#!/usr/bin/env bash
# ==============================================================================
# C2 — info | render (text and JSON output)
# File: lib/info/render.sh
# Load: c2_load_module info render
#
# c2_info_print_text      the report (honours C2_INFO_OPT_VERBOSE)
# c2_info_print_json      one JSON object on stdout, nothing else
# c2_info_print_warnings  notes about unreadable details, on stderr
#
# Reads the result store filled by lib/info/collect.sh. It never runs Git.
# Unavailable values print as "(unavailable)" in text and null in JSON.
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_INFO_RENDER_LOADED:-}" ]]; then return 0; fi
_C2_INFO_RENDER_LOADED=1

# ==============================================================================
# TEXT OUTPUT
# ==============================================================================

_c2_info_type_label() {
    case "$_C2_INFO_TYPE" in
        working) printf '%s' "Working repository" ;;
        bare) printf '%s' "Bare repository" ;;
        git-dir) printf '%s' "Git directory (no working tree here)" ;;
        *) printf '%s' "Unknown" ;;
    esac
}

c2_info_print_text() {
    local verbose="${C2_INFO_OPT_VERBOSE:-false}" i=0 value="" label="" count=0

    # "C2 INFO" is the first section's heading: the repository-identity fields
    # follow it directly, so there is no second rule immediately under the title.
    c2_section "C2 INFO"
    c2_kv "Name" "${_C2_INFO_NAME:-(unavailable)}"
    case "$_C2_INFO_TYPE" in
        working) c2_kv "Root" "${_C2_INFO_ROOT:-(unavailable)}" ;;
        bare) c2_kv "Working tree" "none (bare repository)" ;;
        *) c2_kv "Working tree" "none (inside the Git directory)" ;;
    esac
    c2_kv "Git directory" "$_C2_INFO_GIT_DIR"
    c2_kv "Type" "$(_c2_info_type_label)"
    if [[ "$verbose" == true ]]; then
        if [[ "$_C2_INFO_TYPE" == working && -n "$_C2_INFO_WORKDIR" ]]; then
            c2_kv "Working directory" "$_C2_INFO_WORKDIR"
        fi
        case "$_C2_INFO_LINKED" in
            true) c2_kv "Linked worktree" "yes" ;;
            false) c2_kv "Linked worktree" "no" ;;
            *) c2_kv "Linked worktree" "(unavailable)" ;;
        esac
        if [[ "$_C2_INFO_LINKED" == true && -n "$_C2_INFO_COMMON_DIR" ]]; then
            c2_kv "Common Git dir" "$_C2_INFO_COMMON_DIR"
        fi
        c2_kv "Bare" "$([[ "$_C2_INFO_TYPE" == bare ]] && printf yes || printf no)"
        case "$_C2_INFO_SHALLOW" in
            true) c2_kv "Shallow history" "yes (only part of the history is present)" ;;
            false) c2_kv "Shallow history" "no" ;;
            *) c2_kv "Shallow history" "(unavailable)" ;;
        esac
    fi

    c2_section "Current revision"
    case "$_C2_INFO_HEAD_STATE" in
        commit)
            if [[ "$_C2_INFO_DETACHED" == true ]]; then
                c2_kv "Branch" "(detached HEAD)"
            else
                c2_display_escape "$_C2_INFO_BRANCH"
                c2_kv "Branch" "$C2_DISPLAY_OUT"
            fi
            c2_kv "HEAD" "${_C2_INFO_HEAD_SHORT:-(unavailable)}"
            if [[ -n "$_C2_INFO_COMMIT_SUBJECT" || -n "$_C2_INFO_COMMIT_AUTHOR" || -n "$_C2_INFO_COMMIT_DATE" ]]; then
                c2_display_escape "$_C2_INFO_COMMIT_SUBJECT"
                c2_kv "Latest commit" "$C2_DISPLAY_OUT"
                c2_display_escape "$_C2_INFO_COMMIT_AUTHOR"
                c2_kv "Author" "$C2_DISPLAY_OUT"
                c2_kv "Commit date" "${_C2_INFO_COMMIT_DATE%%T*}"
            else
                c2_kv "Latest commit" "(unavailable)"
            fi
            if [[ "$verbose" == true ]]; then
                c2_kv "Commit id" "${_C2_INFO_HEAD_FULL:-(unavailable)}"
                c2_kv "Commit time" "${_C2_INFO_COMMIT_DATE:-(unavailable)}"
                c2_kv "Detached HEAD" "$([[ "$_C2_INFO_DETACHED" == true ]] && printf yes || printf no)"
            fi
            ;;
        unborn)
            c2_display_escape "$_C2_INFO_BRANCH"
            c2_kv "Branch" "$C2_DISPLAY_OUT"
            c2_kv "HEAD" "(no commit yet)"
            c2_kv "Latest commit" "(none)"
            if [[ "$verbose" == true ]]; then
                c2_kv "Detached HEAD" "no"
            fi
            ;;
        *)
            c2_kv "Branch" "${_C2_INFO_BRANCH:-(unavailable)}"
            c2_kv "HEAD" "(unavailable)"
            c2_kv "Latest commit" "(unavailable)"
            ;;
    esac

    c2_section "Remotes"
    count=${#_C2_INFO_REMOTE_NAME[@]}
    if ((count == 0)); then
        printf '  %sNone configured%s\n' "$C_MUTED" "$C_RESET"
    else
        for ((i = 0; i < count; i++)); do
            c2_display_escape "${_C2_INFO_REMOTE_NAME[i]}"
            label="$C2_DISPLAY_OUT"
            value="${_C2_INFO_REMOTE_FETCH[i]:-(no URL configured)}"
            if [[ -n "${_C2_INFO_REMOTE_PUSH[i]}" ]]; then
                c2_kv "$label (fetch)" "$value"
                c2_kv "$label (push)" "${_C2_INFO_REMOTE_PUSH[i]}"
            else
                c2_kv "$label" "$value"
            fi
            if [[ "$verbose" == true && "${_C2_INFO_REMOTE_EXTRA[i]}" -gt 0 ]]; then
                c2_kv "$label (more)" "${_C2_INFO_REMOTE_EXTRA[i]} more fetch URL(s) configured"
            fi
        done
    fi

    c2_section "Statistics"
    value="${_C2_INFO_COMMITS:-(unavailable)}"
    if [[ -n "$_C2_INFO_COMMITS" && "$_C2_INFO_SHALLOW" == true ]]; then
        value+=" (shallow clone: local history only)"
    fi
    c2_kv "Commits" "$value"
    c2_kv "Tags" "${_C2_INFO_TAGS:-(unavailable)}"
    c2_kv "Stashes" "${_C2_INFO_STASHES:-(unavailable)}"
    if [[ "$verbose" == true ]]; then
        c2_kv "Commit count scope" "HEAD, local branches, tags, remote-tracking branches"
    fi
    c2_divider
}

# ==============================================================================
# JSON OUTPUT (plain Bash; stdout carries nothing else)
# ==============================================================================

c2_info_print_json() {
    local i=0 count=${#_C2_INFO_REMOTE_NAME[@]} sep="," has_commit="" workdir=""

    case "$_C2_INFO_HEAD_STATE" in
        commit) has_commit="true" ;;
        unborn) has_commit="false" ;;
    esac
    if [[ "$_C2_INFO_TYPE" == working ]]; then
        workdir="$_C2_INFO_WORKDIR"
    fi

    printf '{\n'
    printf '  "schema_version": 1,\n'
    printf '  "repository": {\n'
    printf '    "name": %s,\n' "$(c2_json_str "$_C2_INFO_NAME")"
    printf '    "root": %s,\n' "$(c2_json_str "$_C2_INFO_ROOT")"
    printf '    "working_directory": %s,\n' "$(c2_json_str "$workdir")"
    printf '    "git_dir": %s,\n' "$(c2_json_str "$_C2_INFO_GIT_DIR")"
    printf '    "common_git_dir": %s,\n' "$(c2_json_str "$_C2_INFO_COMMON_DIR")"
    printf '    "type": %s,\n' "$(c2_json_str "$_C2_INFO_TYPE")"
    printf '    "linked_worktree": %s,\n' "$(c2_json_bool "$_C2_INFO_LINKED")"
    printf '    "shallow": %s,\n' "$(c2_json_bool "$_C2_INFO_SHALLOW")"
    printf '    "branch": %s,\n' "$(c2_json_str "$_C2_INFO_BRANCH")"
    printf '    "head": %s,\n' "$(c2_json_str "$_C2_INFO_HEAD_SHORT")"
    printf '    "head_full": %s,\n' "$(c2_json_str "$_C2_INFO_HEAD_FULL")"
    printf '    "detached": %s,\n' "$(c2_json_bool "$_C2_INFO_DETACHED")"
    printf '    "has_initial_commit": %s\n' "$(c2_json_bool "$has_commit")"
    printf '  },\n'

    if [[ "$_C2_INFO_HEAD_STATE" == "commit" && -n "$_C2_INFO_COMMIT_DATE" ]]; then
        printf '  "latest_commit": {\n'
        printf '    "id": %s,\n' "$(c2_json_str "$_C2_INFO_HEAD_SHORT")"
        printf '    "id_full": %s,\n' "$(c2_json_str "$_C2_INFO_HEAD_FULL")"
        printf '    "subject": %s,\n' "$(c2_json_str "$_C2_INFO_COMMIT_SUBJECT")"
        printf '    "author": %s,\n' "$(c2_json_str "$_C2_INFO_COMMIT_AUTHOR")"
        printf '    "date": %s\n' "$(c2_json_str "$_C2_INFO_COMMIT_DATE")"
        printf '  },\n'
    else
        printf '  "latest_commit": null,\n'
    fi

    if ((count == 0)); then
        printf '  "remotes": [],\n'
    else
        printf '  "remotes": [\n'
        for ((i = 0; i < count; i++)); do
            sep=","
            if ((i == count - 1)); then sep=""; fi
            printf '    {"name": %s, "fetch_url": %s, "push_url": %s, "additional_fetch_urls": %s}%s\n' \
                "$(c2_json_str "${_C2_INFO_REMOTE_NAME[i]}")" \
                "$(c2_json_str "${_C2_INFO_REMOTE_FETCH[i]}")" \
                "$(c2_json_str "${_C2_INFO_REMOTE_PUSH[i]:-${_C2_INFO_REMOTE_FETCH[i]}}")" \
                "$(c2_json_num "${_C2_INFO_REMOTE_EXTRA[i]}")" \
                "$sep"
        done
        printf '  ],\n'
    fi

    printf '  "statistics": {\n'
    printf '    "commits": %s,\n' "$(c2_json_num "$_C2_INFO_COMMITS")"
    printf '    "tags": %s,\n' "$(c2_json_num "$_C2_INFO_TAGS")"
    printf '    "stashes": %s\n' "$(c2_json_num "$_C2_INFO_STASHES")"
    printf '  }\n'
    printf '}\n'
}


c2_info_print_warnings() {
    local i=0
    for ((i = 0; i < ${#_C2_INFO_WARNINGS[@]}; i++)); do
        c2_warn "${_C2_INFO_WARNINGS[i]}"
    done
    return 0
}
