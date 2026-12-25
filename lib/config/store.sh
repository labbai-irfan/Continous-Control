#!/usr/bin/env bash
# ==============================================================================
# C2 — config | store (.c2/config file format: parse, validate, atomic write)
#
# KEY=VALUE, never sourced. The in-memory side is lib/project/profile.sh:
# hydrate_profile reads the file into it, write_profile saves it back.
# Load: c2_load_module config store
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_CONFIG_STORE_LOADED:-}" ]]; then return 0; fi
_C2_CONFIG_STORE_LOADED=1

c2_load_module project profile

readonly C2_CONFIG_FILE_VERSION=2

c2_config_store_path() {
    local root="${1:-}"
    printf '%s/.c2/config' "$root"
}

_c2_config_store_file_keys() {
    printf '%s\n' \
        version initialized timestamp type_id confidence \
        runtimes languages frameworks package_managers \
        databases containers cicd infrastructure build_tools cloud structure \
        platform environment_file
}

_c2_config_store_profile_to_file_key() {
    case "${1:-}" in
        runtime) printf 'runtimes' ;;
        language) printf 'languages' ;;
        framework) printf 'frameworks' ;;
        package_manager) printf 'package_managers' ;;
        database) printf 'databases' ;;
        docker) printf 'containers' ;;
        build_tool) printf 'build_tools' ;;
        *) printf '%s' "${1:-}" ;;
    esac
}

# Profile key for a user-editable field (file key or profile key accepted).
# Fails for unknown keys and for version / initialized / timestamp.
c2_config_store_editable_profile_key() {
    local key="${1:-}" fk=""
    case "$key" in
        "" | version | initialized | timestamp) return 1 ;;
    esac
    fk="$(_c2_config_store_profile_to_file_key "$key")"
    # Not grep -q: it stops at the first match, and the broken pipe then counts as
    # a failure (pipefail), so a valid key was sometimes refused.
    _c2_config_store_file_keys | grep -x -- "$fk" >/dev/null || return 1
    _c2_config_store_file_to_profile_key "$fk"
}

_c2_config_store_file_to_profile_key() {
    case "${1:-}" in
        runtimes) printf 'runtime' ;;
        languages) printf 'language' ;;
        frameworks) printf 'framework' ;;
        package_managers) printf 'package_manager' ;;
        databases) printf 'database' ;;
        containers) printf 'docker' ;;
        build_tools) printf 'build_tool' ;;
        *) printf '%s' "${1:-}" ;;
    esac
}

_c2_config_store_allowed_key() {
    case "${1:-}" in
        version | initialized | timestamp | type_id | confidence \
            | runtimes | languages | frameworks | package_managers \
            | databases | containers | cicd | infrastructure | build_tools | cloud | structure \
            | platform | environment_file)
            return 0
            ;;
        C2_CONFIG_VERSION | C2_INITIALIZED | C2_INITIALIZED_AT | C2_PROFILE_TYPE_ID \
            | C2_PROFILE_RUNTIME | C2_PROFILE_LANGUAGE | C2_PROFILE_FRAMEWORK \
            | C2_PROFILE_PACKAGE_MANAGER | C2_PROFILE_CONFIDENCE | runtime | language \
            | framework | package_manager)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

_c2_config_store_canonical_key() {
    case "${1:-}" in
        C2_CONFIG_VERSION) printf 'version' ;;
        C2_INITIALIZED) printf 'initialized' ;;
        C2_INITIALIZED_AT) printf 'timestamp' ;;
        C2_PROFILE_TYPE_ID) printf 'type_id' ;;
        C2_PROFILE_RUNTIME | runtime) printf 'runtimes' ;;
        C2_PROFILE_LANGUAGE | language) printf 'languages' ;;
        C2_PROFILE_FRAMEWORK | framework) printf 'frameworks' ;;
        C2_PROFILE_PACKAGE_MANAGER | package_manager) printf 'package_managers' ;;
        C2_PROFILE_CONFIDENCE) printf 'confidence' ;;
        *) printf '%s' "${1:-}" ;;
    esac
}

_c2_config_store_is_list_key() {
    case "${1:-}" in
        runtimes | languages | frameworks | package_managers | databases | containers \
            | cicd | infrastructure | build_tools | cloud | structure | platform)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

_c2_config_store_list_value_ok() {
    local value="${1:-}" part=""
    [[ "$value" != *$'\n'* && "$value" != *$'\r'* ]] || return 1
    local IFS=','
    for part in $value; do
        part="${part#"${part%%[![:space:]]*}"}"
        part="${part%"${part##*[![:space:]]}"}"
        [[ -n "$part" ]] || return 1
    done
    return 0
}

# Exit: 0 valid, 1 invalid, 2 unsupported version, 3 unreadable.
# $2=quiet (true skips c2_error).
_c2_config_store_validate_path() {
    local file="${1:-}" quiet="${2:-false}"
    local line="" key="" canon="" val="" ver="" conf="" init_val=""
    local C2_DISPLAY_OUT=""
    declare -A _seen=()
    [[ -n "$file" && -e "$file" ]] || return 1
    if [[ ! -f "$file" ]]; then
        [[ "$quiet" == true ]] || c2_error "Configuration path is not a file: $file"
        return 1
    fi
    if [[ ! -r "$file" ]]; then
        [[ "$quiet" == true ]] || c2_error "Cannot read configuration file"
        return 3
    fi
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        if [[ "$line" =~ ^[[:space:]] ]]; then
            [[ "$quiet" == true ]] || c2_error "Invalid .c2/config line (unexpected leading whitespace)"
            return 1
        fi
        if [[ ! "$line" =~ ^([A-Za-z0-9_]+)=(.*)$ ]]; then
            [[ "$quiet" == true ]] || c2_error "Invalid .c2/config line (expected KEY=VALUE)"
            return 1
        fi
        key="${BASH_REMATCH[1]}"
        val="${BASH_REMATCH[2]}"
        if ! _c2_config_store_allowed_key "$key"; then
            [[ "$quiet" == true ]] || c2_error "Unknown configuration key: $key"
            return 1
        fi
        canon="$(_c2_config_store_canonical_key "$key")"
        if [[ -n "${_seen[$canon]:-}" ]]; then
            [[ "$quiet" == true ]] || c2_error "Duplicate configuration key: $key"
            return 1
        fi
        _seen[$canon]=1
        val="$(_c2_config_store_unquote "$val")"
        case "$canon" in
            version) ver="$val" ;;
            confidence) conf="$val" ;;
            initialized) init_val="$val" ;;
        esac
        if _c2_config_store_is_list_key "$canon" && [[ -n "$val" ]]; then
            if ! _c2_config_store_list_value_ok "$val"; then
                [[ "$quiet" == true ]] || c2_error "Invalid list value for $canon"
                return 1
            fi
        fi
    done <"$file" || {
        [[ "$quiet" == true ]] || c2_error "Failed to read configuration file"
        return 3
    }
    case "$ver" in
        1 | 2) ;;
        "")
            [[ "$quiet" == true ]] || c2_error "Missing configuration version"
            return 1
            ;;
        *)
            [[ "$quiet" == true ]] || { c2_display_escape "$ver"; c2_error "Unsupported configuration version: ${C2_DISPLAY_OUT}"; }
            return 2
            ;;
    esac
    if [[ -n "$conf" && "$conf" =~ ^[0-9]+$ ]]; then
        if ((conf < 0 || conf > 100)); then
            [[ "$quiet" == true ]] || c2_error "Invalid confidence value (0-100): $conf"
            return 1
        fi
    elif [[ -n "$conf" ]]; then
        [[ "$quiet" == true ]] || { c2_display_escape "$conf"; c2_error "Invalid confidence value: $C2_DISPLAY_OUT"; }
        return 1
    fi
    if [[ "$init_val" != "true" && "$init_val" != "1" ]]; then
        [[ "$quiet" == true ]] || c2_error "Invalid .c2/config: not initialized"
        return 1
    fi
    return 0
}

_c2_config_store_validate_file() {
    local root="${1:-}" quiet="${2:-false}"
    _c2_config_store_validate_path "$(c2_config_store_path "$root")" "$quiet"
}

_c2_config_store_legacy_keys() {
    case "${1:-}" in
        version) printf '%s\n' "C2_CONFIG_VERSION" ;;
        initialized) printf '%s\n' "C2_INITIALIZED" ;;
        timestamp) printf '%s\n' "C2_INITIALIZED_AT" ;;
        type_id) printf '%s\n' "C2_PROFILE_TYPE_ID" ;;
        runtimes) printf '%s\n' "C2_PROFILE_RUNTIME runtime" ;;
        languages) printf '%s\n' "C2_PROFILE_LANGUAGE language" ;;
        frameworks) printf '%s\n' "C2_PROFILE_FRAMEWORK framework" ;;
        package_managers) printf '%s\n' "C2_PROFILE_PACKAGE_MANAGER package_manager" ;;
        confidence) printf '%s\n' "C2_PROFILE_CONFIDENCE" ;;
        *) return 1 ;;
    esac
}

c2_config_store_get() {
    local root="${1:-}" key="${2:-}" file="" line="" canon="" legacy="" part=""
    canon="$(_c2_config_store_profile_to_file_key "$key")"
    [[ "$key" == version || "$key" == initialized || "$key" == timestamp || "$key" == type_id || "$key" == confidence ]] && canon="$key"
    file="$(c2_config_store_path "$root")"
    [[ -f "$file" && -n "$canon" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        if [[ "$line" =~ ^([A-Za-z0-9_]+)=(.*)$ ]]; then
            if [[ "${BASH_REMATCH[1]}" == "$canon" ]]; then
                printf '%s' "${BASH_REMATCH[2]}"
                return 0
            fi
        fi
    done <"$file"
    legacy="$(_c2_config_store_legacy_keys "$canon" 2>/dev/null || true)"
    for part in $legacy; do
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            [[ "$line" =~ ^[[:space:]]*# ]] && continue
            if [[ "$line" =~ ^([A-Za-z0-9_]+)=(.*)$ ]]; then
                if [[ "${BASH_REMATCH[1]}" == "$part" ]]; then
                    printf '%s' "${BASH_REMATCH[2]}"
                    return 0
                fi
            fi
        done <"$file"
    done
    return 1
}

_c2_config_store_unquote() {
    local v="${1:-}"
    if [[ ${#v} -ge 2 && "$v" == \"*\" && "$v" == *\" ]]; then
        v="${v#\"}"
        v="${v%\"}"
        v="${v//\\\"/\"}"
        v="${v//\\\\/\\}"
    fi
    v="${v#"${v%%[![:space:]]*}"}"
    v="${v%"${v##*[![:space:]]}"}"
    printf '%s' "$v"
}

c2_config_store_is_initialized() {
    local root="${1:-}" v=""
    v="$(c2_config_store_get "$root" initialized)" || return 1
    v="$(_c2_config_store_unquote "$v")"
    [[ "$v" == "true" || "$v" == "1" ]]
}

c2_config_store_hydrate_profile() {
    local root="${1:-}" v="" fk="" pk=""
    [[ -n "$root" ]] || return 1
    c2_project_profile_reset
    v="$(c2_config_store_get "$root" type_id)" && \
        c2_project_profile_set type_id "$(_c2_config_store_unquote "$v")"
    for pk in runtime language framework package_manager database docker cicd infrastructure build_tool cloud structure platform environment_file; do
        v="$(c2_config_store_get "$root" "$pk")" || continue
        v="$(_c2_config_store_unquote "$v")"
        [[ -n "$v" ]] && c2_project_profile_set "$pk" "$v"
    done
    v="$(c2_config_store_get "$root" confidence)" && \
        c2_project_profile_set confidence "$(_c2_config_store_unquote "$v")"
    c2_project_profile_set source stored
    return 0
}

_c2_config_store_escape_value() {
    local v="${1:-}"
    if [[ "$v" =~ ^[A-Za-z0-9._+,[:space:]/:-]+$ ]]; then
        printf '%s' "$v"
        return 0
    fi
    v="${v//\\/\\\\}"
    v="${v//\"/\\\"}"
    printf '"%s"' "$v"
}

c2_config_store_write_profile() {
    local root="${1:-}" tmp="" dest="" ts="" fk="" pk="" val="" c2dir="" rc=0
    [[ -n "$root" ]] || return 1
    c2dir="$root/.c2"
    if [[ -L "$c2dir" ]]; then
        c2_error "Refusing to use a symlinked .c2 directory"
        return 1
    fi
    if [[ -e "$c2dir" && ! -d "$c2dir" ]]; then
        c2_error "Cannot write configuration: .c2 is not a directory"
        return 1
    fi
    mkdir -p "$c2dir" 2>/dev/null || return 1
    dest="$(c2_config_store_path "$root")"
    if [[ -L "$dest" ]]; then
        c2_error "Refusing to write through symlink: $dest"
        return 1
    fi
    if [[ -e "$dest" && ! -f "$dest" ]]; then
        c2_error "Cannot write configuration: .c2/config is not a file"
        return 1
    fi
    tmp="$(mktemp "$c2dir/config.XXXXXX")" || return 1
    # Start from a copy of the old file so the new one keeps its mode (BSD chmod
    # has no --reference). The contents are overwritten below.
    if [[ -f "$dest" ]]; then
        if ! cp -P -p -- "$dest" "$tmp" || [[ -L "$tmp" ]] || ! chmod u+w "$tmp"; then
            rm -f -- "$tmp"
            return 1
        fi
    else
        chmod 0644 "$tmp" 2>/dev/null || true
    fi
    ts="$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u +%Y-%m-%dT%H:%M:%SZ)"
    local failed=false
    {
        printf '%s\n' "# C2 project configuration (KEY=VALUE — parse only; do not source)" || failed=true
        printf 'version=%s\n' "$C2_CONFIG_FILE_VERSION" || failed=true
        printf 'initialized=true\n' || failed=true
        printf 'timestamp=%s\n' "$ts" || failed=true
        printf 'type_id=%s\n' "$(_c2_config_store_escape_value "$(c2_project_profile_get type_id)")" || failed=true
        printf 'confidence=%s\n' "$(c2_project_profile_get confidence)" || failed=true
        while IFS= read -r fk; do
            [[ "$fk" == version || "$fk" == initialized || "$fk" == timestamp \
                || "$fk" == type_id || "$fk" == confidence ]] && continue
            pk="$(_c2_config_store_file_to_profile_key "$fk")"
            val="$(c2_project_profile_get "$pk")"
            if [[ -n "$val" ]]; then
                printf '%s=%s\n' "$fk" "$(_c2_config_store_escape_value "$val")" || failed=true
            fi
        done < <(_c2_config_store_file_keys)
    } >"$tmp" || failed=true
    if [[ "$failed" == true ]]; then
        c2_error "Could not write the new configuration"
        rm -f -- "$tmp"
        return 1
    fi
    if ! _c2_config_store_validate_path "$tmp" true; then
        c2_error "Configuration failed validation before save"
        rm -f -- "$tmp"
        return 1
    fi
    if [[ -f "$dest" && ! -w "$dest" ]]; then
        chmod u-w "$tmp" 2>/dev/null || true
    fi
    local backup=""
    if [[ -f "$dest" ]]; then
        backup="$(mktemp "$c2dir/config.bak.XXXXXX")" || {
            rm -f -- "$tmp"
            return 1
        }
        if ! cp -p -- "$dest" "$backup"; then
            rm -f -- "$tmp" "$backup"
            return 1
        fi
    fi
    if ! mv -- "$tmp" "$dest"; then
        rm -f -- "$tmp"
        [[ -n "$backup" ]] && rm -f -- "$backup"
        c2_error "Failed to replace .c2/config"
        return 1
    fi
    c2_config_store_verify_written "$root" || rc=$?
    if ((rc != 0)); then
        if [[ -n "$backup" && -f "$backup" ]]; then
            mv -- "$backup" "$dest" 2>/dev/null || cp -p -- "$backup" "$dest" 2>/dev/null || true
        elif [[ -z "$backup" ]]; then
            rm -f -- "$dest"
        fi
        [[ -n "$backup" ]] && rm -f -- "$backup"
        return "$rc"
    fi
    [[ -n "$backup" ]] && rm -f -- "$backup"
    C2_CONFIG_LOADED_ROOT=""
    return 0
}

c2_config_store_verify_written() {
    local root="${1:-}" rc=0
    [[ -n "$root" ]] || return 1
    _c2_config_store_validate_file "$root" true || rc=$?
    if ((rc == 2)); then
        c2_error "Saved configuration has unsupported version"
        return "$E_VALIDATION"
    fi
    if ((rc != 0)); then
        c2_error "Configuration verification failed after write"
        return "$E_GENERAL"
    fi
    return 0
}
c2_config_store_validate() {
    local root="${1:-}" rc=0
    [[ -n "$root" ]] || return 1
    if [[ ! -f "$(c2_config_store_path "$root")" ]]; then
        c2_error "Missing .c2/config"
        return "$E_VALIDATION"
    fi
    _c2_config_store_validate_file "$root" false || rc=$?
    case "$rc" in
        0) return 0 ;;
        2) return "$E_VALIDATION" ;;
        *) return "$E_VALIDATION" ;;
    esac
}

c2_config_store_print() {
    local root="${1:-}" file=""
    file="$(c2_config_store_path "$root")"
    if [[ ! -f "$file" ]]; then
        c2_warn "No .c2/config at $root"
        return "$E_VALIDATION"
    fi
    c2_section "Configuration"
    # The file is often committed, so treat it as untrusted on the terminal.
    local line=""
    while IFS= read -r line || [[ -n "$line" ]]; do
        c2_display_escape "${line%$'\r'}"
        printf '%s\n' "$C2_DISPLAY_OUT"
    done <"$file" || return "$E_GENERAL"
    return 0
}

c2_config_store_status_label() {
    local root="${1:-}" ver=""
    if ! c2_config_store_is_initialized "$root"; then
        printf 'Not configured'
        return 0
    fi
    ver="$(c2_config_store_get "$root" version)" || ver="?"
    ver="$(_c2_config_store_unquote "$ver")"
    printf 'Configured · v%s' "$ver"
}
