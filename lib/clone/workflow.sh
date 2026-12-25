#!/usr/bin/env bash
# ==============================================================================
# C2 - clone | workflow
#   URL -> destination -> git clone -> detect -> setup -> .c2/config -> health
# Load: c2_load_module clone workflow
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_CLONE_WORKFLOW_LOADED:-}" ]]; then return 0; fi
_C2_CLONE_WORKFLOW_LOADED=1

c2_load_module clone remote
c2_load_module clone git
c2_load_module clone ui
c2_load_module project profile
c2_load_module project detect
c2_load_module project select
c2_load_module project setup
c2_load_module project health
c2_load_module config store

_c2_clone_expand_path() {
    local p="${1:-}"
    # shellcheck disable=SC2088 # comparing with a literal ~ the user typed
    if [[ "$p" == "~/"* ]]; then
        p="${HOME:-}${p:1}"
    elif [[ "$p" == "~" ]]; then
        p="${HOME:-}"
    fi
    printf '%s' "$p"
}

# Exits 2 unless the option in $1 is followed by a value in $2.
c2_clone_require_value() {
    case "${2:-}" in
        --branch | --path | --depth | --type | --setup | --no-setup | --help | -h | --)
            c2_require_option_value "$1" "" "c2 clone --help"
            ;;
        *) c2_require_option_value "$1" "${2:-}" "c2 clone --help" ;;
    esac
}

_c2_clone_default_dest() {
    local url="${1:-}" base="${CLONE_PROJECTS_DIR:-${HOME:-}/Projects}" name=""
    name="$(c2_clone_remote_repo_name "$url")"
    [[ -n "$name" ]] || name="repository"
    printf '%s/%s' "$base" "$name"
}

c2_clone_validate_directory() {
    local path="${1:-}" parent=""
    local -a entries=()
    path="$(_c2_clone_expand_path "$path")"
    if [[ ! -e "$path" ]]; then
        # git clone creates missing parent folders, for example ~/Projects.
        parent="$(dirname -- "$path")"
        while [[ ! -e "$parent" && ! -L "$parent" ]]; do
            parent="$(dirname -- "$parent")"
        done
        if [[ ! -d "$parent" ]]; then
            printf 'missing_parent'
            return 0
        fi
        [[ -w "$parent" ]] || { printf 'not_writable'; return 0; }
        printf 'ok_new'
        return 0
    fi
    if [[ ! -d "$path" ]]; then
        printf 'not_dir'
        return 0
    fi
    if [[ -d "$path/.git" ]]; then
        printf 'is_git'
        return 0
    fi
    shopt -s nullglob dotglob
    entries=("$path"/*)
    shopt -u nullglob dotglob
    if ((${#entries[@]} > 0)); then
        printf 'not_empty'
        return 0
    fi
    printf 'ok_empty'
}

c2_clone_validate_url_soft() {
    local url="${1:-}"
    url="$(c2_clone_remote_normalize_url "$url")"
    if [[ -z "$url" ]]; then
        printf 'empty_url'
        return 1
    fi
    if ! c2_is_valid_url "$url"; then
        printf 'invalid_url'
        return 1
    fi
    printf '%s' "$url"
    return 0
}

c2_clone_validate_branch_soft() {
    local url="${1:-}" branch="${2:-}"
    [[ -z "$branch" ]] && return 0
    c2_clone_remote_has_branch "$url" "$branch"
}

_c2_clone_remote_checklist() {
    local url="${1:-}" owner=""
    c2_section "Checking repository"
    if ! c2_clone_remote_probe "$url"; then
        return 1
    fi
    c2_status ok "Repository URL accepted"
    c2_status ok "Remote accessible"
    if [[ -n "${C2_CLONE_REMOTE_BRANCH:-}" ]]; then
        c2_status ok "Repository metadata available"
        c2_display_escape "$(c2_clone_remote_repo_name "$url")"
        c2_kv "Name" "$C2_DISPLAY_OUT"
        owner="$(c2_clone_remote_repo_owner "$url")"
        if [[ -n "$owner" ]]; then
            c2_display_escape "$owner"
            c2_kv "Owner" "$C2_DISPLAY_OUT"
        fi
        c2_display_escape "$C2_CLONE_REMOTE_BRANCH"
        c2_kv "Default branch" "$C2_DISPLAY_OUT"
    else
        c2_status skip "Repository metadata" "default branch unknown"
    fi
    return 0
}

# Returns 0 ok (prints dest), 2 use existing repo / skip clone (prints dest), 1 cancelled/error.
_c2_clone_resolve_destination() {
    local url="${1:-}" dest="${2:-}"
    local state="" choice=0

    while true; do
        dest="$(_c2_clone_expand_path "$dest")"
        # Git and other tools must not read a directory name as an option.
        [[ "$dest" == -* ]] && dest="./$dest"
        state="$(c2_clone_validate_directory "$dest")"
        case "$state" in
            ok_new | ok_empty)
                printf '%s' "$dest"
                return 0
                ;;
            is_git)
                if c2_is_interactive; then
                    c2_warn "Directory is already a Git repository: $dest"
                    c2_menu choice "What would you like to do?" \
                        "Choose another location" "Use this repository (skip clone)" "Cancel"
                    case "$choice" in
                        1)
                            c2_prompt dest "Clone location" "$(_c2_clone_default_dest "$url")"
                            continue
                            ;;
                        2)
                            printf '%s' "$dest"
                            return 2
                            ;;
                        *) return 1 ;;
                    esac
                else
                    c2_clone_error "dest_not_empty" "$state"
                    return 1
                fi
                ;;
            not_empty | not_dir | missing_parent | not_writable)
                if c2_is_interactive; then
                    c2_warn "Destination: $dest ($state)"
                    c2_menu choice "What would you like to do?" \
                        "Choose another location" "Cancel"
                    case "$choice" in
                        1)
                            c2_prompt dest "Clone location" "$(_c2_clone_default_dest "$url")"
                            continue
                            ;;
                        *) return 1 ;;
                    esac
                else
                    c2_clone_error "dest_not_empty" "$state"
                    return 1
                fi
                ;;
            *)
                c2_clone_error "dest_not_empty" "$state"
                return 1
                ;;
        esac
    done
}

# setup_mode: interactive | skip | auto (non-interactive install)
c2_clone_execute_plan() {
    local url="${1:-}" dest="${2:-}" branch="${3:-}" depth="${4:-}" \
        identify_mode="${5:-auto}" setup_mode="${6:-interactive}"

    local skip_clone=false dest_res="" label="" confirm=0 dest_code=0 setup_rc=0 health_rc=0 config_rc=0

    # Only a branch the user asked for is passed to Git. Without one, Git
    # follows the remote's HEAD itself, whatever that points at.
    [[ -z "$branch" ]] || c2_require_ref_arg branch "$branch"

    c2_clone_remote_reset_cache
    c2_project_setup_reset_flags
    c2_require_dependencies

    if ! _c2_clone_remote_checklist "$url"; then
        c2_clone_remote_error_text "$C2_CLONE_REMOTE_ERROR_TEXT"
        c2_clone_error "${C2_CLONE_REMOTE_ERROR:-remote_unreachable}"
        return "$E_GIT"
    fi
    dest_res="$(_c2_clone_resolve_destination "$url" "$dest")"
    dest_code=$?
    if ((dest_code == 1)); then
        return "$E_CANCELLED"
    fi
    if ((dest_code == 2)); then
        skip_clone=true
        dest="$dest_res"
    else
        dest="$dest_res"
    fi

    if [[ -n "$branch" && "$skip_clone" != true ]]; then
        if ! c2_clone_validate_branch_soft "$url" "$branch"; then
            c2_clone_error "branch_missing"
            return "$E_VALIDATION"
        fi
    fi

    label="$(c2_project_profile_display_label)"
    c2_clone_summary "$url" "$dest" "${branch:-${C2_CLONE_REMOTE_BRANCH:-}}" "$label"
    if c2_is_true "${ASSUME_YES:-false}"; then
        c2_info "Continuing (--yes)."
    elif ! c2_confirm_or_cancel "Clone with these settings?"; then
        return "$E_CANCELLED"
    fi

    if [[ "$skip_clone" != true ]]; then
        if ! c2_clone_git "$url" "$dest" "$branch" "$depth"; then
            c2_clone_error "clone_failed"
            return "$E_GIT"
        fi
        c2_success "Repository cloned"
        if ! c2_is_true "${DRY_RUN:-false}" && ! git -C "$dest" rev-parse -q --verify HEAD >/dev/null 2>&1; then
            c2_warn "Nothing was checked out: the remote has no commit on its default branch."
        fi
    else
        c2_display_escape "$dest"
        c2_info "Using existing repository at $C2_DISPLAY_OUT"
    fi

    if [[ "$identify_mode" == auto ]]; then
        c2_project_detect_checklist "$dest"
        c2_project_profile_panel "$dest"
        if ! c2_is_automation; then
            c2_menu confirm "Is this correct?" "Yes, continue" "Change project type"
            if [[ "$confirm" -eq 2 ]]; then
                c2_project_select_type
            elif [[ "$confirm" -eq 0 ]]; then
                return "$E_CANCELLED"
            fi
        fi
    fi

    case "$setup_mode" in
        interactive)
            c2_project_setup_interactive "$dest" || setup_rc=1
            ;;
        auto)
            c2_project_setup_env "$dest" || setup_rc=1
            c2_project_setup_deps "$dest" || setup_rc=1
            ;;
        skip) ;;
        *)
            c2_die "$E_GENERAL" "Internal error: unknown setup_mode '$setup_mode'"
            ;;
    esac

    if c2_config_store_write_profile "$dest"; then
        c2_success "Configuration saved"
    else
        c2_error "Failed to save .c2/config"
        config_rc=1
    fi

    c2_project_health_check "$dest" || health_rc=1

    if ((setup_rc != 0)); then
        c2_warn "Some setup steps did not complete successfully."
    fi
    if ((config_rc != 0 || health_rc != 0)); then
        c2_error "Clone finished, but C2 is not ready."
        return "$E_GENERAL"
    fi
    if ((setup_rc != 0)); then
        c2_warn "Setup did not complete. Review the messages above."
        if [[ "$setup_mode" == auto ]]; then
            return "$E_GENERAL"
        fi
    fi

    c2_clone_success \
        "$(c2_clone_remote_repo_name "$url")" \
        "$(c2_project_profile_display_label)" \
        "$dest" \
        "$(c2_current_branch "$dest")"
    return 0
}

c2_clone_workflow_interactive() {
    local url="" dest="" branch="" shown="" choice=0 id_mode=auto

    c2_section "Clone repository"
    c2_project_profile_reset

    while true; do
        c2_prompt url "Repository URL" "" || return "$E_CANCELLED"
        if ! url="$(c2_clone_validate_url_soft "$url")"; then
            c2_clone_error "$url" || true
            continue
        fi
        break
    done

    c2_menu choice "How should C2 identify this project?" \
        "Auto detect (after clone)" "I'll specify the project type"
    if [[ "$choice" -eq 2 ]]; then
        id_mode=manual
        c2_project_select_type
    else
        c2_info "C2 will analyze the project after cloning."
    fi

    dest="$(_c2_clone_default_dest "$url")"
    c2_prompt dest "Clone location" "$dest"

    if ! c2_clone_remote_probe "$url"; then
        c2_clone_remote_error_text "$C2_CLONE_REMOTE_ERROR_TEXT"
        c2_clone_error "${C2_CLONE_REMOTE_ERROR:-remote_unreachable}"
        return "$E_GIT"
    fi
    c2_display_escape "${C2_CLONE_REMOTE_BRANCH:-}"
    shown="$C2_DISPLAY_OUT"
    c2_prompt branch "Branch" "$shown"
    # Keeping the default means: let Git follow the remote's HEAD.
    [[ "$branch" == "$shown" ]] && branch=""

    c2_clone_execute_plan "$url" "$(_c2_clone_expand_path "$dest")" "$branch" "" "$id_mode" interactive
}

c2_clone_workflow_cli() {
    C2_CLONE_GIT_OPTIONS=()
    local url="${1:-}" dest="" branch="" depth="" setup_mode="skip" type_id=""
    shift || true

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --branch)
                c2_clone_require_value "$1" "${2:-}"
                branch="$2"
                shift 2
                ;;
            --path)
                c2_clone_require_value "$1" "${2:-}"
                dest="$2"
                shift 2
                ;;
            --depth)
                c2_clone_require_value "$1" "${2:-}"
                depth="$2"
                c2_validate_positive_int "--depth" "$depth"
                shift 2
                ;;
            --type)
                c2_clone_require_value "$1" "${2:-}"
                type_id="$2"
                shift 2
                ;;
            --single-branch | --recurse-submodules)
                C2_CLONE_GIT_OPTIONS+=("$1")
                shift
                ;;
            --setup)
                setup_mode="auto"
                shift
                ;;
            --no-setup)
                setup_mode="skip"
                shift
                ;;
            -h | --help)
                return 0
                ;;
            --)
                shift
                if [[ $# -gt 0 && -z "$dest" ]]; then
                    dest="$1"
                    shift
                fi
                [[ $# -eq 0 ]] || c2_die "$E_USAGE" "Unexpected argument: $1"
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 clone --help"
                ;;
            *)
                if [[ -z "$dest" ]]; then
                    dest="$1"
                else
                    c2_die "$E_USAGE" "Unexpected argument: $1"
                fi
                shift
                ;;
        esac
    done

    c2_prompt_required url "Repository URL" "$url"
    url="$(c2_clone_remote_normalize_url "$url")"
    c2_is_valid_url "$url" || c2_validate_url "$url"

    [[ -z "$dest" ]] && dest="$(_c2_clone_default_dest "$url")"

    c2_project_profile_reset
    [[ -n "$type_id" ]] && c2_project_profile_merge_manual "$type_id"

    local id_mode=auto
    [[ -n "$type_id" ]] && id_mode=manual

    c2_clone_execute_plan "$url" "$dest" "$branch" "$depth" "$id_mode" "$setup_mode"
}
