#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/ui.sh
#
# PURPOSE
#   Shared library used by every command module. Not dispatched from c2.sh directly.
#
# GROUP CONTEXT
#   Shared foundation (not a routed command group).
#
# WHEN EDITING CORE
#   - No business logic for a single command — only reusable primitives.
#   - Mutations: c2_run / c2_git. Reads: c2_run_read / c2_git_read.
#   - See BLUEPRINT.md section 3 (Core API contract).
#
# IMPLEMENTATION STATUS
#   Maintained core file — see inline HOW TO USE comments below.
# ==============================================================================
#
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_UI_LOADED:-}" ]]; then return 0; fi
_C2_UI_LOADED=1

# Default width of horizontal rules (matches the menu design).
readonly C2_RULE_WIDTH=36

# Label of the "0" entry in menus. The router sets it to "Exit" for the main
# menu and leaves "Back" for sub-menus.
C2_MENU_ZERO="${C2_MENU_ZERO:-Back}"

# Scratch array used by c2_table (shared, so no nameref is needed).
_C2_TABLE_FIELDS=()

# ==============================================================================
# INPUT
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_is_interactive
#   What:    Checks whether both stdin and stdout are terminals.
#   Why:     Menus, editors and interactive rebase need a real terminal.
#   Args:    None.
#   Returns: 0 if interactive, 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_interactive() {
    [[ -t 0 && -t 1 ]]
}

# ------------------------------------------------------------------------------
# c2_is_automation
#   What:    Checks whether a workflow must run without asking questions.
#   Why:     Scripts, CI and `--yes` all mean "use defaults, never prompt".
#            Every workflow used to repeat this test by hand.
#   Args:    None.
#   Returns: 0 if there is no terminal or --yes was given, 1 if prompts are OK.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_automation() {
    ! c2_is_interactive || c2_is_true "${ASSUME_YES:-false}"
}

# ==============================================================================
# INTERACTION MODE (the shared policy resolver)
# ==============================================================================
#
# One place decides interaction style, so commands never re-derive it. Three
# modes: auto (default — guided only when a terminal is present and a choice is
# actually needed), interactive (proactively guide), direct (never open menus
# or prompts; require explicit arguments). Precedence: a per-invocation flag
# (--interactive / --direct, via C2_INTERACTION_OVERRIDE) beats the stored
# INTERACTION_MODE setting, which beats the built-in default "auto".
#
# This controls interaction STYLE only. It never grants permission to perform a
# dangerous action: destructive and force confirmations still go through
# c2_confirm_destructive / c2_confirm_force (which look at --yes, not the mode),
# so direct mode without --yes still declines a destructive prompt on EOF.

# ------------------------------------------------------------------------------
# c2_interaction_mode
#   Returns (prints) the effective mode: auto | interactive | direct.
# ------------------------------------------------------------------------------
c2_interaction_mode() {
    local m="${C2_INTERACTION_OVERRIDE:-${INTERACTION_MODE:-auto}}"
    case "$m" in
        auto | interactive | direct) printf '%s' "$m" ;;
        *) printf '%s' "auto" ;;
    esac
}

# ------------------------------------------------------------------------------
# c2_interaction_may_prompt
#   0 when the command may ask the user something (prompt or menu): never in
#   direct mode, and never without a terminal (so automation never hangs).
# ------------------------------------------------------------------------------
c2_interaction_may_prompt() {
    [[ "$(c2_interaction_mode)" != "direct" ]] && c2_is_interactive
}

# ------------------------------------------------------------------------------
# c2_interaction_prefer_menu
#   0 when the command should proactively open a guided menu even if a choice is
#   not strictly required: only interactive mode with a terminal. In auto, a
#   command prompts only when a required value is missing (decide with
#   c2_interaction_may_prompt), so auto stays out of the way when given args.
# ------------------------------------------------------------------------------
c2_interaction_prefer_menu() {
    [[ "$(c2_interaction_mode)" == "interactive" ]] && c2_is_interactive
}

# ------------------------------------------------------------------------------
# c2_interaction_is_direct
#   0 for a strictly non-interactive run: direct mode, or no terminal at all.
#   Use it to decide whether a missing required value is an error (print the
#   flag to pass) instead of a prompt.
# ------------------------------------------------------------------------------
c2_interaction_is_direct() {
    [[ "$(c2_interaction_mode)" == "direct" ]] || ! c2_is_interactive
}

# ------------------------------------------------------------------------------
# c2_read_line
#   What:    Reads one line from stdin into a variable.
#   Why:     The single place input is read: strips Windows \r and
#            surrounding spaces, and reports EOF so callers can treat it as
#            "no answer". Used by prompts, menus and confirmation.sh.
#   Args:    $1 - name of the variable that receives the text
#   Returns: 0 if a line was read, 1 on EOF (no input available).
#   Runs:    read (builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_read_line() {
    local __c2_var="$1" __c2_line=""
    if ! IFS= read -r __c2_line; then
        # A final line without a trailing newline is still input.
        if [[ -z "$__c2_line" ]]; then
            return 1
        fi
    fi
    __c2_line="${__c2_line%$'\r'}"
    __c2_line="${__c2_line#"${__c2_line%%[![:space:]]*}"}"
    __c2_line="${__c2_line%"${__c2_line##*[![:space:]]}"}"
    printf -v "$__c2_var" '%s' "$__c2_line"
}

# ------------------------------------------------------------------------------
# c2_prompt
#   What:    Asks a free-text question.
#   Why:     Commit messages, branch names, versions, ...
#   Args:    $1 - name of the variable that receives the answer
#            $2 - question text
#            $3 - optional default (shown in brackets, used on Enter/EOF)
#   Returns: 0 when an answer (or the default on Enter) was obtained;
#            1 on EOF (the variable is set to the default, possibly "").
#   Runs:    read (builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_prompt() {
    local __c2_var="$1" __c2_question="$2" __c2_default="${3:-}" __c2_answer=""

    if [[ -n "$__c2_default" ]]; then
        printf '%s%s%s %s[%s]%s: ' "$C_BOLD" "$__c2_question" "$C_RESET" \
            "$C_MUTED" "$__c2_default" "$C_RESET" >&2
    else
        printf '%s%s%s: ' "$C_BOLD" "$__c2_question" "$C_RESET" >&2
    fi

    if ! c2_read_line __c2_answer; then
        printf '\n' >&2
        printf -v "$__c2_var" '%s' "$__c2_default"
        return 1
    fi
    if [[ -z "$__c2_answer" ]]; then
        __c2_answer="$__c2_default"
    fi
    printf -v "$__c2_var" '%s' "$__c2_answer"
}

# ------------------------------------------------------------------------------
# c2_prompt_required
#   What:    Gets a required value: from the command line if given,
#            otherwise by asking.
#   Why:     Lets every command work both with arguments
#            (c2 branch create x) and from the interactive menu, where
#            arguments are missing and must be asked for.
#   Args:    $1 - name of the variable that receives the value
#            $2 - human label, e.g. "Branch name"
#            $3 - current value (usually the positional argument; may be "")
#   Returns: 0 with the variable set. If still empty after asking (or there
#            is no input): exits with E_USAGE.
#   Runs:    read (builtin).
#   Danger:  Terminates the command when the value is missing.
# ------------------------------------------------------------------------------
c2_prompt_required() {
    local __c2_var="$1" __c2_label="$2" __c2_current="${3:-}" __c2_value=""

    if [[ -n "$__c2_current" ]]; then
        printf -v "$__c2_var" '%s' "$__c2_current"
        return 0
    fi

    c2_prompt __c2_value "$__c2_label" || true
    if [[ -z "$__c2_value" ]]; then
        c2_die "$E_USAGE" "Missing required argument: $__c2_label" \
            "" "Pass it on the command line, or run the command interactively."
    fi
    printf -v "$__c2_var" '%s' "$__c2_value"
}

# ------------------------------------------------------------------------------
# c2_prompt_optional
#   What:    Like c2_prompt_required but empty answer is allowed (uses default).
#   Why:     Clone branch/dest prompts where Enter accepts a default.
#   Args:    $1 - variable name, $2 - label, $3 - current/default value
# ------------------------------------------------------------------------------
c2_prompt_optional() {
    local __c2_var="$1" __c2_label="$2" __c2_current="${3:-}" __c2_value=""

    if [[ -n "$__c2_current" ]]; then
        printf -v "$__c2_var" '%s' "$__c2_current"
        return 0
    fi

    c2_prompt __c2_value "$__c2_label" "$__c2_current"
    printf -v "$__c2_var" '%s' "$__c2_value"
}

# ------------------------------------------------------------------------------
# c2_menu
#   What:    Shows a numbered menu and reads a choice.
#   Why:     Interactive mode (main menu, group menus, branch pickers).
#   Args:    $1 - name of the variable that receives the chosen number
#            $2 - menu title
#            $3.. - option labels (shown as 1..N)
#            The "0" entry is labelled with $C2_MENU_ZERO (Back / Exit).
#   Returns: 0 with the variable set to 1..N, or 0 for Back/Exit and on EOF.
#            Invalid input is rejected and asked again.
#   Runs:    read (builtin); stty size on a terminal.
#   Danger:  None.
#   Keys:    On a terminal the up and down arrows move a mark through the list and
#            Enter takes it. Nothing is marked at first, so Enter alone never
#            chooses. Typing a number and Enter works everywhere.
#   Example output:
#     C2
#     â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
#
#      1. Repository
#      2. Staging
#      0. Exit
#
#     Select an option:
# ------------------------------------------------------------------------------
c2_menu() {
    local __c2_var="$1" __c2_title="$2"
    shift 2
    local -a __c2_options=("$@")
    local __c2_count=${#__c2_options[@]}
    local __c2_width=${#__c2_count}
    local __c2_answer="" __c2_i __c2_keys=false __c2_hint=""
    if [[ -t 0 && -t 2 && "${TERM:-dumb}" != dumb ]]; then
        __c2_keys=true
        __c2_hint="  ${C_MUTED}(number or arrow keys, then Enter)${C_RESET}"
    fi

    {
        printf '\n%s%s%s%s\n' "$C_HEADING" "$__c2_title" "$C_RESET" "$__c2_hint"
        c2_rule
        printf '\n'
        for ((__c2_i = 0; __c2_i < __c2_count; __c2_i++)); do
            printf ' %*d. %s\n' "$__c2_width" "$((__c2_i + 1))" "${__c2_options[__c2_i]}"
        done
        printf ' %*d. %s%s%s\n' "$__c2_width" 0 "$C_MUTED" "$C2_MENU_ZERO" "$C_RESET"
    } >&2

    # Lines between the list and the prompt; an "invalid" message adds to it.
    _C2_MENU_GAP=2
    while true; do
        printf '\n%sSelect an option:%s ' "$C_BOLD" "$C_RESET" >&2
        if [[ "$__c2_keys" == true ]]; then
            _c2_menu_read_keys "$__c2_width" "${__c2_options[@]}" || __c2_answer="" __c2_keys=eof
            if [[ "$__c2_keys" != eof ]]; then __c2_answer="$_C2_MENU_TYPED"; fi
        fi
        if [[ "$__c2_keys" == eof ]] ||
            { [[ "$__c2_keys" == false ]] && ! c2_read_line __c2_answer; }; then
            printf '\n' >&2
            printf -v "$__c2_var" '%s' 0
            return 0
        fi
        # 10# forces base 10, so "08" is not read as an invalid octal number.
        if [[ "$__c2_answer" =~ ^[0-9]+$ ]] && ((10#$__c2_answer <= __c2_count)); then
            printf -v "$__c2_var" '%s' "$((10#$__c2_answer))"
            return 0
        fi
        printf '%sInvalid choice. Enter a number from 0 to %s.%s\n' \
            "$C_WARNING" "$__c2_count" "$C_RESET" >&2
        _C2_MENU_GAP=$((_C2_MENU_GAP + 3))
    done
}

# ------------------------------------------------------------------------------
# _c2_menu_read_keys
#   What:    Reads one answer for c2_menu key by key, with arrow keys.
#   Args:    $1 - width of the numbers; $2.. - option labels
#   Returns: 0 with the answer in _C2_MENU_TYPED; 1 at the end of the input.
#   The mark is drawn by moving the cursor up to the two lines that change, and
#   left out when the list does not fit the window. The number next to the prompt
#   always follows the arrows.
# ------------------------------------------------------------------------------
_C2_MENU_TYPED=""
_C2_MENU_GAP=2
_c2_menu_read_keys() {
    local width="$1" key="" seq="" ch="" typed="" marked=-1 before=-1 rows=0 cols=0 paint=true i
    shift
    local -a labels=("$@" "$C2_MENU_ZERO")
    local count=$#

    read -r rows cols < <(stty size 2>/dev/null) || true
    if [[ ! "$rows" =~ ^[1-9][0-9]*$ ]]; then rows=24; fi
    if [[ ! "$cols" =~ ^[1-9][0-9]*$ ]]; then cols=80; fi
    if ((count + _C2_MENU_GAP + 1 > rows)); then paint=false; fi
    for ((i = 0; i <= count; i++)); do
        if ((${#labels[i]} + width + 4 > cols)); then paint=false; fi
    done

    while true; do
        if ! IFS= read -rsn1 key; then
            _C2_MENU_TYPED="$typed"
            [[ -n "$typed" ]]
            return
        fi
        case "$key" in
            "" | $'\r' | $'\n')
                printf '\n' >&2
                typed="${typed#"${typed%%[![:space:]]*}"}"
                _C2_MENU_TYPED="${typed%"${typed##*[![:space:]]}"}"
                return 0
                ;;
            $'\004')
                if [[ -z "$typed" ]]; then return 1; fi
                continue
                ;;
            $'\e')
                # Up is ESC [ A or ESC O A. The rest of a longer key is read too.
                seq=""
                while IFS= read -rsn1 -t 0.1 ch; do
                    seq+="$ch"
                    if [[ "$seq" != [\[O] && "$ch" == [A-Za-z~] ]]; then break; fi
                done
                before=$marked
                case "$seq" in
                    '[A' | OA) marked=$((marked < 0 ? count : (marked + count) % (count + 1))) ;;
                    '[B' | OB) marked=$(((marked + 1) % (count + 1))) ;;
                    *) continue ;;
                esac
                typed=$((marked == count ? 0 : marked + 1))
                ;;
            $'\177' | $'\b')
                if ((marked >= 0)); then typed=""; else typed="${typed%?}"; fi
                before=$marked marked=-1
                ;;
            [[:cntrl:]]) continue ;;
            *)
                if ((marked >= 0)); then typed=""; fi
                before=$marked marked=-1
                typed+="$key"
                ;;
        esac
        if [[ "$paint" == true ]] && ((before != marked)); then
            _c2_menu_paint "$before" " "
            _c2_menu_paint "$marked" ">"
        fi
        printf '\r\033[K%sSelect an option:%s %s' "$C_BOLD" "$C_RESET" "$typed" >&2
    done
}

# Redraws list line $1 with $2 in front, for _c2_menu_read_keys (uses its locals).
_c2_menu_paint() {
    local row="$1" mark="$2" up=0 style="" number=0
    if ((row < 0)); then return 0; fi
    up=$((count - row + _C2_MENU_GAP))
    if ((row < count)); then number=$((row + 1)); else style="$C_MUTED"; fi
    if [[ "$mark" == ">" ]]; then style="$C_BOLD"; fi
    printf '\r\033[%dA\033[K%s%s%*d. %s%s\r\033[%dB' \
        "$up" "$style" "$mark" "$width" "$number" "${labels[row]}" "$C_RESET" "$up" >&2
}

# ------------------------------------------------------------------------------
# c2_pause
#   What:    Waits for Enter ("Press Enter to continue...").
#   Why:     Lets the user read command output before the menu redraws.
#   Args:    None.
#   Returns: 0. Does nothing when stdin is not a terminal.
#   Runs:    read (builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_pause() {
    local __c2_ignored=""
    if [[ ! -t 0 ]]; then return 0; fi
    printf '\n%sPress Enter to continue...%s' "$C_MUTED" "$C_RESET" >&2
    c2_read_line __c2_ignored || true
}

# ==============================================================================
# OUTPUT
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_rule
#   What:    Prints a horizontal line.
#   Args:    $1 - width (default C2_RULE_WIDTH = 36)
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_rule() {
    local width="${1:-$C2_RULE_WIDTH}" line
    printf -v line '%*s' "$width" ''
    printf '%s%s%s\n' "$C_MUTED" "${line// /$C2_SYM_RULE}" "$C_RESET"
}

# ------------------------------------------------------------------------------
# c2_json_escape
#   What:    Escapes text for use inside a JSON string (without the quotes).
#   Why:     --json output (doctor, info) is plain Bash; one escaper keeps it
#            identical everywhere.
#   Args:    $1 - text
#   Returns: Prints the escaped text; returns 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_json_escape() {
    local s="${1-}" out="" ch="" i=0 hex=""
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\r'/\\r}"
    s="${s//$'\t'/\\t}"
    if [[ "$s" == *[[:cntrl:]]* ]]; then
        for ((i = 0; i < ${#s}; i++)); do
            ch="${s:i:1}"
            if [[ "$ch" == [[:cntrl:]] ]]; then
                printf -v hex '\\u%04x' "'$ch"
                out+="$hex"
            else
                out+="$ch"
            fi
        done
        s="$out"
    fi
    printf '%s' "$s"
}

# ------------------------------------------------------------------------------
# c2_display_escape
#   What:    Makes text safe to print on one terminal line: control characters
#            (newline, tab, ESC, ...) become \n, \t, \r, \xNN.
#   Why:     A file name can contain a newline or a terminal escape sequence.
#            Lists and reports must not break their layout or inject escapes.
#            Display only: the real value is never changed.
#   Args:    $1 - text
#   Returns: Sets C2_DISPLAY_OUT (no subshell: lists call this once per item);
#            returns 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
C2_DISPLAY_OUT=""
c2_display_escape() {
    local s="${1-}" out="" ch="" hex="" i=0
    C2_DISPLAY_OUT="$s"
    if [[ "$s" != *[[:cntrl:]]* ]]; then return 0; fi
    for ((i = 0; i < ${#s}; i++)); do
        ch="${s:i:1}"
        case "$ch" in
            $'\n') out+='\n' ;;
            $'\t') out+='\t' ;;
            $'\r') out+='\r' ;;
            *)
                if [[ "$ch" == [[:cntrl:]] ]]; then
                    printf -v hex '\\x%02x' "'$ch"
                    out+="$hex"
                else
                    out+="$ch"
                fi
                ;;
        esac
    done
    C2_DISPLAY_OUT="$out"
}

# ------------------------------------------------------------------------------
# c2_sanitize_stream
#   What:    Filter (stdin to stdout) for text that comes from the repository:
#            commit messages, author and file names, file content.
#   Why:     Such text can carry terminal escape sequences (title, clipboard,
#            clear line). ESC becomes \x1b, a CR inside a line \r, every other
#            C0 control, DEL and UTF-8 encoded C1 control "?". Newline, tab, a
#            CR at the end of a line and ordinary UTF-8 text are kept.
#   Args:    $1 - "colour" to also keep the colour codes Git uses. A colour code
#            in the text cannot be told apart from Git's, so it gets through
#            too (it can only colour); never on message lines of "git show".
#   Returns: sed's status.
#   Runs:    sed, on bytes (LC_ALL=C).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_sanitize_stream() {
    local esc=$'\033' cr=$'\r' held=$'\001' eol=$'\002'
    local fg='(3[0-7]|9[0-7]|38;5;[0-9]{1,3}|38;2;[0-9]{1,3};[0-9]{1,3};[0-9]{1,3})'
    local p="([012347]|2[2347]|39|41|$fg)"
    local -a script=(
        -e "s/[$held$eol]/?/g"
        -e "s/$cr\$/$eol/"
    )
    if [[ "${1:-}" == colour ]]; then
        script+=(-e "/^(    |Author: |Merge: )/!s/$esc\\[(($p(;$p)*)?m)/${held}[\\1/g")
    fi
    script+=(
        -e "s/$esc/\\\\x1b/g"
        -e "s/$cr/\\\\r/g"
        -e $'s/[\003-\010\013-\037\177]/?/g'
        -e $'s/\302[\200-\237]/?/g'
        -e "s/$held/$esc/g"
        -e "s/$eol/$cr/g"
    )
    LC_ALL=C sed -E "${script[@]}"
}

# ------------------------------------------------------------------------------
# c2_run_sanitized
#   What:    Runs a command with its stdout and stderr both passed through
#            c2_sanitize_stream, each staying on its own stream.
#   Why:     Git itself prints commit subjects (cherry-pick, revert, bisect).
#   Args:    $@ - command or function. It runs in a subshell and must not need
#            the terminal for its output (no editor, no pager).
#   Returns: The command's status (needs pipefail).
#   Danger:  Whatever the command does.
# ------------------------------------------------------------------------------
c2_run_sanitized() {
    local status=0
    { { "$@" 2>&3 3>&- 4>&- | c2_sanitize_stream >&4 3>&-; } 3>&1 |
        c2_sanitize_stream >&2 4>&-; } 4>&1 || status=$?
    return "$status"
}

# ------------------------------------------------------------------------------
# c2_json_str / c2_json_bool / c2_json_num
#   What:    Print one JSON value: a quoted string, a boolean, or a number.
#   Why:     "Unavailable" must be null, never "" or 0, in every --json output.
#   Args:    $1 - value
#   Returns: Prints the value; returns 0.
#            c2_json_str   ""            -> null, otherwise "escaped text"
#            c2_json_bool  true|false    -> as is, otherwise null
#            c2_json_num   digits only   -> as is, otherwise null
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_json_str() {
    if [[ -z "${1:-}" ]]; then
        printf 'null'
    else
        printf '"%s"' "$(c2_json_escape "$1")"
    fi
}

c2_json_bool() {
    case "${1:-}" in
        true | false) printf '%s' "$1" ;;
        *) printf 'null' ;;
    esac
}

c2_json_num() {
    if [[ "${1:-}" =~ ^[0-9]+$ ]]; then
        printf '%s' "$1"
    else
        printf 'null'
    fi
}

# ------------------------------------------------------------------------------
# c2_banner
#   What:    Prints the application banner ("C2  v0.1.0" + rule).
#   Why:     Shown at the top of interactive mode.
#   Args:    None.
#   Returns: 0. Prints nothing when SHOW_BANNER=false.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_banner() {
    if ! c2_is_true "${SHOW_BANNER:-true}"; then return 0; fi
    printf '%sC2%s  %sv%s  Git + GitHub automation%s\n' \
        "$C_HEADING" "$C_RESET" "$C_MUTED" "${C2_VERSION:-?}" "$C_RESET"
    c2_rule
}

# ------------------------------------------------------------------------------
# c2_section
#   What:    Prints a section header (blank line, title, rule).
#   Args:    $1 - title
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_section() {
    local title="${1:-}" width=$C2_RULE_WIDTH
    if ((${#title} > width)); then width=${#title}; fi
    printf '\n%s%s%s\n' "$C_HEADING" "$title" "$C_RESET"
    c2_rule "$width"
}

# ------------------------------------------------------------------------------
# c2_kv
#   What:    Prints an aligned "key   value" line.
#   Why:     Status headers, info pages, summaries.
#   Args:    $1 - key, $2 - value (empty prints a muted "-")
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_kv() {
    local key="${1:-}" value="${2:-}"
    if [[ -z "$value" ]]; then
        value="${C_MUTED}-${C_RESET}"
    fi
    printf '  %s%-20s%s %s\n' "$C_MUTED" "$key" "$C_RESET" "$value"
}

# ------------------------------------------------------------------------------
# c2_panel
#   Major summary block: section title + key/value rows.
#   Args: $1 title, then pairs of key value ...
# ------------------------------------------------------------------------------
c2_panel() {
    local title="${1:-}"
    shift || true
    c2_section "$title"
    while ((${#@} >= 2)); do
        c2_kv "$1" "$2"
        shift 2
    done
}

# ------------------------------------------------------------------------------
# c2_divider
#   Full-width subtle separator (wider than c2_rule).
# ------------------------------------------------------------------------------
c2_divider() {
    local width="${1:-60}" line=""
    printf -v line '%*s' "$width" ''
    printf '\n%s%s%s\n' "$C_MUTED" "${line// /─}" "$C_RESET"
}

# ------------------------------------------------------------------------------
# c2_status
#   What:    Prints one status line with a colored indicator.
#   Why:     Diagnostic reports (doctor, health, security-check).
#   Args:    $1 - kind: ok | warn | fail | info | skip
#            $2 - label, $3 - optional detail
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
#   Example: "  OK Git installed          2.55.0"
# ------------------------------------------------------------------------------
c2_status() {
    local kind="${1:-info}" label="${2:-}" detail="${3:-}" symbol color
    case "$kind" in
        ok) symbol="$C2_SYM_OK" color="$C_SUCCESS" ;;
        warn) symbol="$C2_SYM_WARN" color="$C_WARNING" ;;
        fail) symbol="$C2_SYM_FAIL" color="$C_ERROR" ;;
        skip) symbol="$C2_SYM_SKIP" color="$C_MUTED" ;;
        *) symbol="$C2_SYM_INFO" color="$C_INFO" ;;
    esac
    printf '  %s%s%s %-24s %s%s%s\n' "$color" "$symbol" "$C_RESET" "$label" \
        "$C_MUTED" "$detail" "$C_RESET"
}

# ------------------------------------------------------------------------------
# c2_step
#   What:    Prints a progress step: "[2/7] Staging changes".
#   Why:     Multi-step workflows show where they are. This is the default
#            step printer; c2_progress_step (progress.sh) wraps it and adds
#            a bar, so never reimplement the "[n/total]" line elsewhere.
#   Args:    $1 - step number, $2 - total steps, $3 - description
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_step() {
    printf '\n%s[%s/%s]%s %s%s%s\n' "$C_INFO" "${1:-?}" "${2:-?}" "$C_RESET" \
        "$C_BOLD" "${3:-}" "$C_RESET"
}

# ------------------------------------------------------------------------------
# _c2_split_tabs
#   What:    Splits a string on TAB characters into _C2_TABLE_FIELDS.
#   Why:     `IFS=$'\t' read -a` merges consecutive tabs (TAB counts as
#            whitespace), which would drop empty cells and shift columns.
#   Args:    $1 - text
#   Returns: 0.
# ------------------------------------------------------------------------------
_c2_split_tabs() {
    local rest="$1"
    _C2_TABLE_FIELDS=()
    while [[ "$rest" == *$'\t'* ]]; do
        _C2_TABLE_FIELDS+=("${rest%%$'\t'*}")
        rest="${rest#*$'\t'}"
    done
    _C2_TABLE_FIELDS+=("$rest")
}

# ------------------------------------------------------------------------------
# c2_table
#   What:    Prints rows as an aligned table with a bold header.
#   Why:     Branch lists, tag lists, stash lists, summaries.
#   Args:    $1 - header row, $2.. - data rows; cells separated by TAB
#            Example: c2_table $'NAME\tUPSTREAM' $'main\torigin/main'
#   Returns: 0. Prints nothing when called without arguments.
#   Runs:    Nothing external.
#   Danger:  None.
#   Note:    Cells should not contain color codes (they break alignment).
# ------------------------------------------------------------------------------
c2_table() {
    if (($# == 0)); then return 0; fi
    local -a widths=()
    local row i cell line total=0 is_header=1 last

    # Pass 1: width of every column.
    for row in "$@"; do
        _c2_split_tabs "$row"
        for i in "${!_C2_TABLE_FIELDS[@]}"; do
            if ((${#_C2_TABLE_FIELDS[i]} > ${widths[i]:-0})); then
                widths[i]=${#_C2_TABLE_FIELDS[i]}
            fi
        done
    done
    for i in "${!widths[@]}"; do
        total=$((total + widths[i] + 2))
    done
    total=$((total - 2))

    # Pass 2: print, padding every column except the last.
    for row in "$@"; do
        _c2_split_tabs "$row"
        last=$((${#_C2_TABLE_FIELDS[@]} - 1))
        line=""
        for i in "${!_C2_TABLE_FIELDS[@]}"; do
            if ((i < last)); then
                printf -v cell '%-*s  ' "${widths[i]}" "${_C2_TABLE_FIELDS[i]}"
            else
                cell="${_C2_TABLE_FIELDS[i]}"
            fi
            line+="$cell"
        done
        if ((is_header)); then
            printf '%s%s%s\n' "$C_BOLD" "$line" "$C_RESET"
            c2_rule "$total"
            is_header=0
        else
            printf '%s\n' "$line"
        fi
    done
}
