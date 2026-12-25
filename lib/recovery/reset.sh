#!/usr/bin/env bash
# ==============================================================================
# C2 — recovery group | c2 reset [--soft|--mixed|--hard] [TARGET]
# Router: c2 reset  ->  c2_recovery_reset
#
# Moves the current branch to another commit. --soft keeps changes staged,
# --mixed (default) keeps them unstaged, --hard discards commits AND uncommitted
# changes. --soft/--mixed confirm normally; --hard requires typing "yes". The
# command to undo the branch move (via the reflog) is printed first. Local only.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_recovery_reset_help() {
    cat <<'HELP'
Usage:
  c2 reset [--soft | --mixed | --keep | --hard] [TARGET]

Move the current branch to another commit (default: HEAD).
  --soft   keep the changes staged
  --mixed  keep the changes, unstaged (default)
  --keep   drop the commits, but keep changes you have not committed
  --hard   discard the changes
A command to undo the reset is printed before anything changes.

Options:
  --soft      Keep changes staged
  --mixed     Keep changes unstaged
  --keep      Drop commits; stops if your uncommitted changes would be lost
  --hard      Discard commits and uncommitted changes
  -h, --help  Show this help

Examples:
  c2 reset --soft HEAD~1       # undo the last commit, keep its changes
  c2 reset HEAD~1
  c2 reset --hard origin/main  # match the remote exactly

Warnings:
  --hard permanently discards commits and uncommitted changes:
  you must type "yes". --soft and --mixed ask first.
HELP
}

c2_recovery_reset() {
    local mode="" target=""
    _c2_reset_set_mode() {
        [[ -z "$mode" ]] || c2_die "$E_USAGE" "Choose only one of --soft, --mixed, --keep, --hard." "Run: c2 reset --help"
        mode="$1"
    }
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --soft) _c2_reset_set_mode soft; shift ;;
            --mixed) _c2_reset_set_mode mixed; shift ;;
            --keep) _c2_reset_set_mode keep; shift ;;
            --hard) _c2_reset_set_mode hard; shift ;;
            -h | --help) c2_recovery_reset_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { target="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "One target at a time: unexpected '$1'." "Run: c2 reset --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 reset --help" ;;
            *)
                if [[ -z "$target" ]]; then target="$1"
                else c2_die "$E_USAGE" "One target at a time: unexpected '$1'." "Run: c2 reset --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$mode" ]] || mode="mixed"
    [[ -n "$target" ]] || target="HEAD"

    c2_require_repo
    c2_require_no_operation
    c2_require_branch
    local current=""
    current="$(c2_current_branch)"

    git rev-parse -q --verify "$target^{commit}" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such commit: $target" "" "Name a branch, tag or commit, e.g. HEAD~1." \
            "To take a file out of the next commit:  c2 unstage $target"

    local before="" before_short="" tgt_short=""
    before="$(git rev-parse HEAD 2>/dev/null || true)"
    before_short="$(git rev-parse --short HEAD 2>/dev/null || true)"
    tgt_short="$(git rev-parse --short "$target" 2>/dev/null || true)"

    # The way back must not touch uncommitted work, whatever was done meanwhile.
    local undo="git reset --keep $before_short"
    case "$mode" in
        soft) undo="git reset --soft $before_short" ;;
        mixed) undo="git reset $before_short" ;;
    esac

    c2_section "Reset"
    c2_kv "Branch" "$current"
    c2_kv "Move to" "$tgt_short ($target)"
    c2_kv "Mode" "$mode"
    c2_kv "Undo the move" "$undo"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git reset --$mode $target"
        return 0
    fi

    if [[ "$mode" == "hard" ]]; then
        c2_confirm_force \
            "A hard reset discards commits after $tgt_short and ALL uncommitted changes. Committed work can be recovered from the reflog; uncommitted work cannot." \
            "$(c2_format_cmd git reset --hard "$target")" "yes"
    else
        c2_confirm_destructive "Move '$current' to $tgt_short (mode: $mode)." \
            "$(c2_format_cmd git reset "--$mode" "$target")"
    fi

    c2_git reset "--$mode" "$target"
    c2_success "Reset '$current' to $tgt_short ($mode).  Undo the branch move with:  $undo"
}
