#!/usr/bin/env bash
# ==============================================================================
# C2 — hooks group | c2 hooks manage enable|disable|remove|show <NAME>
# Router: c2 hooks manage  ->  c2_hooks_manage
#
# enable/disable flip a hook on or off by renaming it to/from <name>.disabled.
# show prints the hook. remove deletes it after confirmation, keeping a backup.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_hooks_manage_help() {
    cat <<'HELP'
Usage:
  c2 hooks manage enable|disable|remove|show <NAME>

Enable, disable, remove or display an installed hook.

Options:
  -h, --help  Show this help

Examples:
  c2 hooks manage disable pre-push
  c2 hooks manage enable pre-push
  c2 hooks manage show pre-commit

Warnings:
  remove deletes the hook (a backup is kept; asks first).
HELP
}

c2_hooks_manage() {
    local action="" name=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_hooks_manage_help; return 0 ;;
            --) shift
                while [[ $# -gt 0 ]]; do
                    if [[ -z "$action" ]]; then action="$1"
                    elif [[ -z "$name" ]]; then name="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 hooks manage --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 hooks manage --help" ;;
            *)
                if [[ -z "$action" ]]; then action="$1"
                elif [[ -z "$name" ]]; then name="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 hooks manage --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$action" ]] || c2_die "$E_USAGE" "Choose enable, disable, remove or show." "Run: c2 hooks manage --help"
    case "$action" in
        enable | disable | remove | show) ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "" "Use: enable | disable | remove | show" ;;
    esac
    [[ -n "$name" ]] || c2_die "$E_USAGE" "Name the hook." "Example:  c2 hooks manage $action pre-commit"

    c2_require_repo
    local hooksdir=""
    hooksdir="$(git rev-parse --git-path hooks 2>/dev/null)"
    local active="$hooksdir/$name" disabled="$hooksdir/$name.disabled"

    case "$action" in
        show)
            local file=""
            if [[ -f "$active" ]]; then file="$active"
            elif [[ -f "$disabled" ]]; then file="$disabled"
            else c2_die "$E_VALIDATION" "Hook not installed: $name" "" "See installed hooks:  c2 hooks status"; fi
            c2_section "Hook: $name"
            cat "$file"
            ;;
        enable)
            if [[ -f "$active" ]]; then c2_info "'$name' is already enabled."; return 0; fi
            [[ -f "$disabled" ]] || c2_die "$E_VALIDATION" "No disabled hook named '$name'." "" "See:  c2 hooks status"
            if c2_is_dry_run; then c2_info "[dry-run] Would enable $name"; return 0; fi
            mv "$disabled" "$active" || c2_die "$E_GENERAL" "Could not enable '$name'."
            chmod +x "$active" || c2_die "$E_GENERAL" "Could not make '$name' executable, so Git will not run it." \
                "File: $active"
            c2_success "Enabled '$name'."
            ;;
        disable)
            if [[ ! -f "$active" ]]; then
                [[ -f "$disabled" ]] && { c2_info "'$name' is already disabled."; return 0; }
                c2_die "$E_VALIDATION" "Hook not installed: $name" "" "See:  c2 hooks status"
            fi
            if c2_is_dry_run; then c2_info "[dry-run] Would disable $name"; return 0; fi
            if [[ -e "$disabled" ]] && ! cmp -s "$active" "$disabled"; then
                c2_die "$E_GENERAL" "A different $name.disabled already exists; nothing was changed." \
                    "" "Move or delete it first: $disabled"
            fi
            mv "$active" "$disabled" || c2_die "$E_GENERAL" "Could not disable '$name'; it is still enabled."
            c2_success "Disabled '$name' (kept as $name.disabled)."
            ;;
        remove)
            local target=""
            if [[ -f "$active" ]]; then target="$active"
            elif [[ -f "$disabled" ]]; then target="$disabled"
            else c2_die "$E_VALIDATION" "Hook not installed: $name" "" "See:  c2 hooks status"; fi
            c2_section "Remove hook"
            c2_kv "Hook" "$name"
            c2_confirm_destructive "Remove the '$name' hook (a backup is kept)." \
                "$(c2_format_cmd rm "$target")"
            if c2_is_dry_run; then c2_info "[dry-run] Would remove $target"; return 0; fi
            local bak=""
            bak="$target.removed.$(date +%s)"
            mv "$target" "$bak" || c2_die "$E_GENERAL" "Could not remove '$name'; it is still in place."
            c2_success "Removed '$name'.  Backup kept at $(basename "$bak")."
            ;;
    esac
}
