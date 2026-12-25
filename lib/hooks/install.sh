#!/usr/bin/env bash
# ==============================================================================
# C2 — hooks group | c2 hooks install [NAME | --all]
# Router: c2 hooks install  ->  c2_hooks_install
#
# Copies example hooks from templates/hooks into .git/hooks and marks them
# executable. A c2-managed hook is updated in place; a different existing hook is
# backed up first (asks). Refused when HOOKS_ENABLED=false.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

_C2_HOOK_NAMES="pre-commit commit-msg pre-push"

c2_hooks_install_help() {
    cat <<'HELP'
Usage:
  c2 hooks install [NAME | --all]

Install example hooks from templates/hooks:
  pre-commit  blocks sensitive files, secrets and conflict markers
  commit-msg  rejects empty (or non-conventional) messages
  pre-push    basic checks before pushing

Options:
  --all       Install all example hooks
  -h, --help  Show this help

Examples:
  c2 hooks install --all
  c2 hooks install pre-commit

Warnings:
  An existing different hook is backed up first (asks).
  Skip hooks once with: git commit --no-verify
  Not available when HOOKS_ENABLED=false.
HELP
}

c2_hooks_install() {
    local all=false name=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all) all=true; shift ;;
            -h | --help) c2_hooks_install_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { name="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Install one hook at a time, or use --all: unexpected '$1'." "Run: c2 hooks install --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 hooks install --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                else c2_die "$E_USAGE" "Install one hook at a time, or use --all: unexpected '$1'." "Run: c2 hooks install --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    c2_is_true "${HOOKS_ENABLED:-true}" ||
        c2_die "$E_USAGE" "Hooks are disabled (HOOKS_ENABLED=false)." \
            "" "Set HOOKS_ENABLED=true in ${XDG_CONFIG_HOME:-~/.config}/c2/config (or unset C2_HOOKS_ENABLED), then try again."

    local tmpl_dir="$C2_ROOT/templates/hooks"
    local hooksdir=""
    hooksdir="$(git rev-parse --git-path hooks 2>/dev/null)"

    local -a names=()
    if [[ "$all" == true ]]; then
        read -ra names <<<"$_C2_HOOK_NAMES"
    else
        [[ -n "$name" ]] || c2_die "$E_USAGE" "Name a hook to install, or use --all." \
            "" "Available: $_C2_HOOK_NAMES"
        [[ -f "$tmpl_dir/$name" ]] || c2_die "$E_VALIDATION" "No template for hook: $name" \
            "" "Available: $_C2_HOOK_NAMES"
        names=("$name")
    fi

    if [[ ! -d "$hooksdir" ]] && ! c2_is_dry_run; then
        mkdir -p "$hooksdir" || c2_die "$E_GENERAL" "Cannot create the hooks folder: $hooksdir"
    fi

    c2_section "Install hooks"
    local n="" src="" dst="" bak="" installed=0
    for n in "${names[@]}"; do
        src="$tmpl_dir/$n"
        dst="$hooksdir/$n"

        # cp would put the file inside a folder and look like it had worked.
        [[ ! -d "$dst" ]] || c2_die "$E_GENERAL" "$n: not installed, $dst is a folder."

        if [[ -f "$dst" ]]; then
            if cmp -s "$src" "$dst"; then
                c2_info "$n: already up to date."
                continue
            fi
            if ! grep -q 'managed-by: c2' "$dst" 2>/dev/null; then
                # Someone else's hook — offer to back it up and replace it.
                if ! c2_confirm "A different '$n' hook exists. Back it up and replace it?" "Y"; then
                    c2_info "$n: left as-is (skipped)."
                    continue
                fi
                if ! c2_is_dry_run; then
                    bak="$dst.bak.$(date +%s)"
                    cp "$dst" "$bak" || c2_die "$E_GENERAL" "$n: could not back up the existing hook." \
                        "Your hook was not changed: $dst"
                    c2_info "$n: backed up existing hook to $(basename "$bak")"
                fi
            fi
        fi

        if c2_is_dry_run; then
            c2_info "[dry-run] Would install $n to $dst"
            continue
        fi
        cp "$src" "$dst" || c2_die "$E_GENERAL" "$n: not installed, could not write $dst"
        chmod +x "$dst" || c2_die "$E_GENERAL" "$n: copied, but could not make it executable, so Git will not run it." \
            "File: $dst"
        c2_info "$n: installed."
        installed=$((installed + 1))
    done

    c2_is_dry_run || c2_success "Done. $installed hook(s) installed/updated.  Check them:  c2 hooks status"
}
