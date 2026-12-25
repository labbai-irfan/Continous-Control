#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/picker.sh
#
# PURPOSE
#   Interactive file/item lists: numbered multi-pick, optional arrow/fzf single-pick.
#
# GLOBAL STATE
#   _C2_PICKER_ITEMS[]    — primary line text (required)
#   _C2_PICKER_LABELS[]   — optional tags as [label]
#   _C2_PICKER_SELECTED[] — result of pick_* functions
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_PICKER_LOADED:-}" ]]; then return 0; fi
_C2_PICKER_LOADED=1

readonly C2_PICKER_LABEL_WIDTH=16
readonly C2_PICKER_LIST_MAX="${C2_PICKER_LIST_MAX:-40}"

_C2_PICKER_ITEMS=()
_C2_PICKER_LABELS=()
_C2_PICKER_SELECTED=()

c2_picker_reset() {
    _C2_PICKER_ITEMS=()
    _C2_PICKER_LABELS=()
    _C2_PICKER_SELECTED=()
}

# ------------------------------------------------------------------------------
# _c2_picker_use_labels
# ------------------------------------------------------------------------------
_c2_picker_use_labels() {
    ((${#_C2_PICKER_LABELS[@]} > 0))
}

# ------------------------------------------------------------------------------
# _c2_picker_format_line
#   Args: index (0-based), number width, highlight (0|1)
# ------------------------------------------------------------------------------
_c2_picker_format_line() {
    local i="$1" width="$2" highlight="${3:-0}" tag="" marker=" " item=""
    if ((highlight)); then
        marker=">"
    fi
    # Display only: the selected value stays the raw item.
    c2_display_escape "${_C2_PICKER_ITEMS[i]}"
    item="$C2_DISPLAY_OUT"
    if _c2_picker_use_labels; then
        tag="${_C2_PICKER_LABELS[i]:-}"
        if [[ -n "$tag" ]]; then
            tag="[$tag]"
        fi
        printf ' %s %*d. %-*s %s\n' "$marker" "$width" "$((i + 1))" \
            "$C2_PICKER_LABEL_WIDTH" "$tag" "$item"
    else
        printf ' %s %*d. %s\n' "$marker" "$width" "$((i + 1))" "$item"
    fi
}

# ------------------------------------------------------------------------------
# c2_print_numbered_list
#   Args: $1 empty message; $2 optional max rows (default C2_PICKER_LIST_MAX)
# ------------------------------------------------------------------------------
c2_print_numbered_list() {
    local empty_msg="${1:-No items in the list.}"
    local max="${2:-$C2_PICKER_LIST_MAX}"
    local i width n=${#_C2_PICKER_ITEMS[@]} show=0

    if ((n == 0)); then
        c2_info "$empty_msg"
        return 0
    fi
    width="${#n}"
    if ((max < 1)); then
        max=$n
    fi
    show=$n
    if ((show > max)); then
        show=$max
    fi
    printf '\n' >&2
    for ((i = 0; i < show; i++)); do
        _c2_picker_format_line "$i" "$width" 0 >&2
    done
    if ((n > show)); then
        c2_info "Showing $show of $n items. You can still enter any number from 1 to $n."
    fi
    printf '\n' >&2
}

# ------------------------------------------------------------------------------
# c2_pick_by_numbers
#   Empty input = all items. Prompt defaults to Enter-for-all wording.
# ------------------------------------------------------------------------------
c2_pick_by_numbers() {
    local prompt="${1:-Press Enter for all, or type numbers (example: 1 3)}"
    local input="" pick=() n token num idx
    _C2_PICKER_SELECTED=()
    n=${#_C2_PICKER_ITEMS[@]}
    if ((n == 0)); then
        return 1
    fi

    c2_prompt input "$prompt" || true
    input="${input#"${input%%[![:space:]]*}"}"
    input="${input%"${input##*[![:space:]]}"}"
    if [[ -z "$input" ]]; then
        _C2_PICKER_SELECTED=("${_C2_PICKER_ITEMS[@]}")
        return 0
    fi
    if [[ "${input,,}" == "all" ]]; then
        _C2_PICKER_SELECTED=("${_C2_PICKER_ITEMS[@]}")
        return 0
    fi
    read -r -a pick <<<"$input"
    for token in "${pick[@]}"; do
        if [[ ! "$token" =~ ^[0-9]+$ ]]; then
            c2_die "$E_VALIDATION" "Invalid number: $token" \
                "" "Use numbers from 1 to $n, type all, or press Enter for all."
        fi
        num=$((10#$token))
        if ((num < 1 || num > n)); then
            c2_die "$E_VALIDATION" "Number out of range: $token" \
                "" "Pick from 1 to $n."
        fi
        idx=$((num - 1))
        _C2_PICKER_SELECTED+=("${_C2_PICKER_ITEMS[idx]}")
    done
    if ((${#_C2_PICKER_SELECTED[@]} > 1)); then
        mapfile -t _C2_PICKER_SELECTED < <(
            printf '%s\n' "${_C2_PICKER_SELECTED[@]}" | sort -u
        )
    fi
    ((${#_C2_PICKER_SELECTED[@]} > 0))
}

# ------------------------------------------------------------------------------
# _c2_picker_fallback_one_by_number
# ------------------------------------------------------------------------------
_c2_picker_fallback_one_by_number() {
    local input="" n=${#_C2_PICKER_ITEMS[@]} num idx
    _C2_PICKER_SELECTED=()
    if ((n == 0)); then
        return 1
    fi
    c2_print_numbered_list
    c2_prompt input "Enter one number (1 to $n)" || true
    input="${input#"${input%%[![:space:]]*}"}"
    input="${input%"${input##*[![:space:]]}"}"
    if [[ -z "$input" ]] || [[ ! "$input" =~ ^[0-9]+$ ]]; then
        return 1
    fi
    num=$((10#$input))
    if ((num < 1 || num > n)); then
        c2_die "$E_VALIDATION" "Number out of range: $input" "" "Pick from 1 to $n."
    fi
    idx=$((num - 1))
    _C2_PICKER_SELECTED=("${_C2_PICKER_ITEMS[idx]}")
    return 0
}

# ------------------------------------------------------------------------------
# _c2_picker_select_one_fzf
# ------------------------------------------------------------------------------
_c2_picker_select_one_fzf() {
    local title="${1:-Select an item}" pick="" i=0 idx=""
    if ! c2_has_command fzf; then
        return 1
    fi
    # fzf gets "<index><TAB><escaped text>" per item and shows only the text, so a
    # name with a newline stays one line and the choice maps back to the real item.
    pick="$(
        for ((i = 0; i < ${#_C2_PICKER_ITEMS[@]}; i++)); do
            c2_display_escape "${_C2_PICKER_ITEMS[i]}"
            printf '%d\t%s\n' "$i" "$C2_DISPLAY_OUT"
        done | fzf --prompt="${title}: " --delimiter=$'\t' --with-nth=2.. \
            --height='~40%' --header='Enter to select, Esc to cancel' 2>/dev/null
    )" || true
    idx="${pick%%$'\t'*}"
    if [[ ! "$idx" =~ ^[0-9]+$ ]] || ((idx >= ${#_C2_PICKER_ITEMS[@]})); then
        return 1
    fi
    _C2_PICKER_SELECTED=("${_C2_PICKER_ITEMS[idx]}")
    return 0
}

# ------------------------------------------------------------------------------
# _c2_picker_select_one_arrows
#   Up/Down + Enter on a TTY. Returns 1 on cancel.
# ------------------------------------------------------------------------------
_c2_picker_select_one_arrows() {
    local title="${1:-Select an item}" idx=0 n=${#_C2_PICKER_ITEMS[@]}
    local key="" seq="" width="${#n}" i

    if ! c2_is_interactive || [[ ! -t 0 ]]; then
        return 1
    fi
    if ((n == 0)); then
        return 1
    fi
    if ! c2_has_command tput; then
        return 1
    fi

    while true; do
        printf '\033[2J\033[H' >&2
        printf '%s%s%s\n' "$C_HEADING" "$title" "$C_RESET" >&2
        c2_rule >&2
        printf '%sUp/Down move, Enter selects, q cancels%s\n\n' "$C_MUTED" "$C_RESET" >&2
        for ((i = 0; i < n; i++)); do
            if ((i == idx)); then
                printf '%s' "$C_BOLD" >&2
                _c2_picker_format_line "$i" "$width" 1 >&2
                printf '%s' "$C_RESET" >&2
            else
                _c2_picker_format_line "$i" "$width" 0 >&2
            fi
        done
        if IFS= read -rsn1 key 2>/dev/null; then
            :
        else
            return 1
        fi
        if [[ -z "$key" ]] || [[ "$key" == $'\n' ]] || [[ "$key" == $'\r' ]]; then
            _C2_PICKER_SELECTED=("${_C2_PICKER_ITEMS[idx]}")
            printf '\033[2J\033[H' >&2
            return 0
        fi
        case "$key" in
            q | Q)
                printf '\033[2J\033[H' >&2
                return 1
                ;;
            $'\e')
                if IFS= read -rsn2 seq 2>/dev/null; then
                    case "$seq" in
                        '[A' | '[Z')
                            if ((idx > 0)); then
                                idx=$((idx - 1))
                            fi
                            ;;
                        '[B')
                            if ((idx < n - 1)); then
                                idx=$((idx + 1))
                            fi
                            ;;
                    esac
                fi
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# c2_pick_one_interactive
#   fzf, then arrow list, then type-a-number fallback.
#   Args: $1 optional title
# ------------------------------------------------------------------------------
c2_pick_one_interactive() {
    local title="${1:-Select an item}"
    _C2_PICKER_SELECTED=()
    if ((${#_C2_PICKER_ITEMS[@]} == 0)); then
        return 1
    fi
    if c2_is_interactive && [[ -t 0 ]]; then
        if _c2_picker_select_one_fzf "$title"; then
            return 0
        fi
        if _c2_picker_select_one_arrows "$title"; then
            return 0
        fi
    fi
    _c2_picker_fallback_one_by_number
}

# ------------------------------------------------------------------------------
# c2_pick_files_interactive
#   Sub-menu: all | one (arrows) | several (numbers / Enter for all).
#   Args: $1 menu title (optional)
# ------------------------------------------------------------------------------
c2_pick_files_interactive() {
    local menu_title="${1:-How do you want to pick files?}"
    local skip_list="${2:-}"
    local choice=""
    _C2_PICKER_SELECTED=()
    if ((${#_C2_PICKER_ITEMS[@]} == 0)); then
        return 1
    fi
    if ! c2_is_interactive; then
        return 1
    fi

    if [[ "$skip_list" != "1" ]]; then
        c2_print_numbered_list
    fi

    c2_menu choice "$menu_title" \
        "All files in the list" \
        "One file (Up/Down + Enter)" \
        "Several files (Enter for all, or type numbers)"

    case "$choice" in
        1)
            _C2_PICKER_SELECTED=("${_C2_PICKER_ITEMS[@]}")
            return 0
            ;;
        2)
            c2_pick_one_interactive "Pick one file"
            return $?
            ;;
        3)
            c2_pick_by_numbers
            return $?
            ;;
        *)
            return 1
            ;;
    esac
}
