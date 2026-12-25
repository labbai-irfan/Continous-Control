#!/usr/bin/env bash
# ==============================================================================
# C2 — preferences group | c2 preferences (show / get / set)
# Router: c2 preferences → c2_preferences_preferences
#
# Global, machine-wide C2 user preferences. These live in the SAME settings
# file the tool already reads — ${XDG_CONFIG_HOME:-$HOME/.config}/c2/config —
# parsed, never sourced (lib/core/settings.sh). This command is a thin, safe
# editor for that file; it does not read or write .c2/config (that is c2 config)
# or Git settings (that is c2 git-config).
#
# Scope today: one preference, interaction.mode (auto | interactive | direct).
# Add a new row to _C2_PREFS_KEYS when another preference becomes configurable;
# do not grow this into a generic settings framework.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

# Public dotted name  ->  "SETTINGS_KEY validator-name". One row per preference.
_c2_prefs_var_for() {
    case "${1:-}" in
        interaction.mode) printf 'INTERACTION_MODE' ;;
        *) return 1 ;;
    esac
}

_c2_prefs_valid_value() {
    case "$1" in
        INTERACTION_MODE) [[ "$2" =~ ^(auto|interactive|direct)$ ]] ;;
        *) return 1 ;;
    esac
}

_c2_prefs_valid_hint() {
    case "$1" in
        INTERACTION_MODE) printf 'auto, interactive, direct' ;;
    esac
}

_c2_prefs_file() {
    printf '%s' "${XDG_CONFIG_HOME:-${HOME:-}/.config}/c2/config"
}

# Upsert KEY=VALUE into the user settings file, preserving every other line.
# Honours --dry-run. Written atomically (temp file, then mv).
_c2_prefs_write_key() {
    local key="$1" value="$2" file dir tmp line replaced=false failed=false
    file="$(_c2_prefs_file)"
    dir="${file%/*}"

    if c2_is_dry_run; then
        c2_info "[dry-run] would set ${key}=${value} in ${file}"
        return 0
    fi

    mkdir -p "$dir" || c2_die "$E_GENERAL" "Cannot create settings directory: $dir"
    if [[ -e "$file" ]] && [[ ! -f "$file" || ! -r "$file" ]]; then
        c2_die "$E_GENERAL" "Cannot read settings file: $file" "It was not changed."
    fi
    # Next to the real file, so the final mv is a rename, never a partial copy.
    tmp="$(mktemp "$dir/config.XXXXXX")" ||
        c2_die "$E_GENERAL" "Failed to write settings file: $file"
    _C2_TEMP_PATHS+=("$tmp")

    if [[ -f "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ "$line" =~ ^[[:space:]]*"$key"[[:space:]]*= ]]; then
                printf '%s=%s\n' "$key" "$value" >>"$tmp" || failed=true
                replaced=true
            else
                printf '%s\n' "$line" >>"$tmp" || failed=true
            fi
        done <"$file" || failed=true
    fi
    if [[ "$replaced" != true ]]; then
        printf '%s=%s\n' "$key" "$value" >>"$tmp" || failed=true
    fi
    [[ "$failed" != true ]] ||
        c2_die "$E_GENERAL" "Failed to write settings file: $file" "It was not changed."

    mv -- "$tmp" "$file" || c2_die "$E_GENERAL" "Failed to write settings file: $file"
}

c2_preferences_preferences_help() {
    cat <<'HELP'
Usage:
  c2 preferences [show]
  c2 preferences get KEY
  c2 preferences set KEY VALUE

Show or change your global C2 preferences. These are stored per machine in
${XDG_CONFIG_HOME:-$HOME/.config}/c2/config and apply to every repository.

Preferences:
  interaction.mode   auto | interactive | direct
                       auto         guide only when a terminal is present and a
                                    choice is actually needed (default)
                       interactive  proactively offer menus and prompts
                       direct       never open menus or prompts; require flags

A per-command flag overrides the stored preference for one run without changing
it: --interactive, --direct (alias --no-interactive). This is separate from
--yes, which only answers confirmations.

This command does not touch .c2/config (that is c2 config) or Git settings
(that is c2 git-config).

Options:
  -h, --help     Show this help

Examples:
  c2 preferences
  c2 preferences get interaction.mode
  c2 preferences set interaction.mode direct
  c2 --dry-run preferences set interaction.mode interactive
HELP
}

c2_preferences_preferences() {
    local action="show" key="" value="" var=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_preferences_preferences_help
                return 0
                ;;
            show | get | set)
                action="$1"
                shift
                ;;
            --)
                shift
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 preferences --help"
                ;;
            *)
                if [[ -z "$key" ]]; then
                    key="$1"
                elif [[ -z "$value" ]]; then
                    value="$1"
                else
                    c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 preferences --help"
                fi
                shift
                ;;
        esac
    done

    case "$action" in
        show)
            c2_section "C2 preferences"
            c2_kv "interaction.mode" "${INTERACTION_MODE:-auto}"
            c2_kv "effective now" "$(c2_interaction_mode)"
            c2_kv "settings file" "$(_c2_prefs_file)"
            # Offer to change it only where prompting is allowed; otherwise just
            # say how, so scripts and pipes get plain output.
            if c2_interaction_may_prompt; then
                local _pick=0
                local C2_MENU_ZERO="Leave unchanged"
                c2_menu _pick "Set interaction mode" \
                    "auto — guide only when needed (default)" \
                    "interactive — always offer menus and prompts" \
                    "direct — never prompt; require flags"
                case "$_pick" in
                    1) _c2_prefs_write_key INTERACTION_MODE auto;        c2_is_dry_run || c2_success "Set interaction.mode = auto" ;;
                    2) _c2_prefs_write_key INTERACTION_MODE interactive; c2_is_dry_run || c2_success "Set interaction.mode = interactive" ;;
                    3) _c2_prefs_write_key INTERACTION_MODE direct;      c2_is_dry_run || c2_success "Set interaction.mode = direct" ;;
                    *) c2_info "Left unchanged." ;;
                esac
            else
                c2_info "Change it with: c2 preferences set interaction.mode <auto|interactive|direct>"
            fi
            return 0
            ;;
        get)
            [[ -n "$key" ]] || c2_die "$E_USAGE" "Missing preference name." \
                "Use: c2 preferences get interaction.mode"
            var="$(_c2_prefs_var_for "$key")" || c2_die "$E_USAGE" \
                "Unknown preference: $key" "Known: interaction.mode"
            printf '%s\n' "${!var:-}"
            return 0
            ;;
        set)
            [[ -n "$key" ]] || c2_die "$E_USAGE" "Missing preference name." \
                "Use: c2 preferences set interaction.mode VALUE"
            [[ -n "$value" ]] || c2_die "$E_USAGE" "Missing value for $key." \
                "Use: c2 preferences set $key VALUE"
            var="$(_c2_prefs_var_for "$key")" || c2_die "$E_USAGE" \
                "Unknown preference: $key" "Known: interaction.mode"
            if ! _c2_prefs_valid_value "$var" "$value"; then
                c2_die "$E_VALIDATION" "Invalid value '$value' for $key." \
                    "Valid: $(_c2_prefs_valid_hint "$var")"
            fi
            _c2_prefs_write_key "$var" "$value"
            if ! c2_is_dry_run; then
                c2_success "Set $key = $value"
            fi
            return 0
            ;;
        *)
            c2_die "$E_USAGE" "Unknown preferences action: $action" "Run: c2 preferences --help"
            ;;
    esac
}
