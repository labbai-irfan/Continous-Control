#!/usr/bin/env bash
# ==============================================================================
# C2 — git-config group | shared helpers for every `c2 git-config` action
# Load: c2_load_module git-config common
#
# `c2 git-config` is the Git side of configuration (user.name, user.email,
# init.defaultBranch, ...). It is NOT `c2 config`, which owns .c2/config.
#
# Rules this module enforces for all actions:
#   - Git's own `git config` does the reading, writing and scope handling.
#     C2 never parses ~/.gitconfig or .git/config itself, never uses eval, and
#     always passes arguments as arrays.
#   - Setting names are validated by shape only (section.name or
#     section.subsection.name). There is no allow-list of keys.
#   - Values of secret-looking settings are never printed, logged or shown in
#     dry-run output. URLs get their credentials masked.
#   - Writes default to the LOCAL scope. global and system writes are explained
#     and confirmed, and refuse to run without a terminal unless --yes is given.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_GIT_CONFIG_COMMON_LOADED:-}" ]]; then return 0; fi
_C2_GIT_CONFIG_COMMON_LOADED=1

# Oldest Git with `git config --show-scope` (used for provenance).
readonly C2_GIT_CONFIG_MIN_GIT_MAJOR=2
readonly C2_GIT_CONFIG_MIN_GIT_MINOR=26

# Parsed command line (set by c2_git_config_parse_args).
C2_GC_HELP=false
C2_GC_SCOPE=""      # "" | local | global | system  (what the user asked for)
C2_GC_DIR="."       # repository directory (--path); "." = current directory
C2_GC_PATH_GIVEN=false
C2_GC_ORIGIN=false  # --origin: also show the file each value comes from
C2_GC_ALL=false     # --all: every value of a multi-valued setting
C2_GC_ARGS=()       # positional arguments (key, value)

# Result of c2_git_config_exec / c2_git_config_collect.
C2_GC_RC=0
C2_GC_ERR=""
C2_GC_TMP=""
C2_GC_OUTFILE=""
C2_GC_SCOPES=()
C2_GC_ORIGINS=()
C2_GC_KEYS=()
C2_GC_VALUES=()

# ------------------------------------------------------------------------------
# c2_git_config_parse_args
#   What:    Parses the options shared by the git-config actions.
#   Why:     show/get/set/unset/list all take the same scope flags; one parser
#            keeps their behavior identical.
#   Args:    $1 - space-separated list of allowed options:
#                 scope path origin all yes
#            $2.. - the command line
#   Returns: 0. Sets C2_GC_HELP, C2_GC_SCOPE, C2_GC_DIR, C2_GC_ORIGIN,
#            C2_GC_ALL and C2_GC_ARGS. Exits E_USAGE on a bad command line.
#   Runs:    Nothing external.
#   Danger:  None. "--" ends the options, so keys or values may start with "-".
# ------------------------------------------------------------------------------
c2_git_config_parse_args() {
    local allowed=" ${1:-} "
    shift || true
    local help_cmd="c2 git-config --help"

    C2_GC_HELP=false
    C2_GC_SCOPE=""
    C2_GC_DIR="."
    C2_GC_PATH_GIVEN=false
    C2_GC_ORIGIN=false
    C2_GC_ALL=false
    C2_GC_ARGS=()

    while (($# > 0)); do
        case "$1" in
            -h | --help)
                C2_GC_HELP=true
                return 0
                ;;
            --local | --global | --system)
                [[ "$allowed" == *" scope "* ]] || c2_die_unknown_option "$1" "$help_cmd"
                if [[ -n "$C2_GC_SCOPE" && "$C2_GC_SCOPE" != "${1#--}" ]]; then
                    c2_die "$E_USAGE" "Choose one scope: --local, --global or --system." \
                        "You passed both --${C2_GC_SCOPE} and $1."
                fi
                C2_GC_SCOPE="${1#--}"
                shift
                ;;
            --path)
                [[ "$allowed" == *" path "* ]] || c2_die_unknown_option "$1" "$help_cmd"
                c2_require_option_value --path "${2:-}" "$help_cmd"
                C2_GC_DIR="$2"
                C2_GC_PATH_GIVEN=true
                shift 2
                ;;
            -y | --yes)
                [[ "$allowed" == *" yes "* ]] || c2_die_unknown_option "$1" "$help_cmd"
                ASSUME_YES=true
                shift
                ;;
            --origin)
                [[ "$allowed" == *" origin "* ]] || c2_die_unknown_option "$1" "$help_cmd"
                C2_GC_ORIGIN=true
                shift
                ;;
            --all)
                [[ "$allowed" == *" all "* ]] || c2_die_unknown_option "$1" "$help_cmd"
                C2_GC_ALL=true
                shift
                ;;
            --)
                shift
                while (($# > 0)); do
                    C2_GC_ARGS+=("$1")
                    shift
                done
                ;;
            -*)
                c2_die "$E_USAGE" "Unknown option: $1" \
                    "Run: $help_cmd" \
                    "If this is a value that starts with '-', put -- before it:  c2 git-config set KEY -- -value"
                ;;
            *)
                C2_GC_ARGS+=("$1")
                shift
                ;;
        esac
    done
    return 0
}

# ------------------------------------------------------------------------------
# c2_git_config_valid_key
#   What:    Checks that a setting name has Git's shape.
#   Why:     Gives a clear usage error for "foo" or "user email". It does not
#            limit WHICH settings exist; any section.name is accepted.
#   Args:    $1 - candidate name
#   Returns: 0 if it looks like section.name or section.subsection.name.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_git_config_valid_key() {
    local key="${1:-}"
    [[ -n "$key" && "$key" != *$'\n'* ]] || return 1
    [[ "$key" =~ ^[A-Za-z][A-Za-z0-9-]*\.(.+\.)?[A-Za-z][A-Za-z0-9-]*$ ]]
}

# c2_git_config_require_key  <key>  — exits E_USAGE when the name is malformed.
c2_git_config_require_key() {
    local key="${1:-}"
    if ! c2_git_config_valid_key "$key"; then
        c2_die "$E_USAGE" "Invalid Git setting name: ${key:-<empty>}" \
            "" "A name is section.name or section.subsection.name, for example:" \
            "  user.email     init.defaultBranch     remote.origin.url"
    fi
}

# ------------------------------------------------------------------------------
# c2_git_config_is_sensitive_key
#   What:    Decides whether a setting's value must never be shown.
#   Why:     Git settings can carry credentials (tokens, passwords, auth
#            headers). Matching is on the NAME, so it works for any key.
#   Args:    $1 - setting name
#   Returns: 0 when the value is secret-looking.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_git_config_is_sensitive_key() {
    local key="${1,,}"
    [[ "$key" =~ (password|passwd|secret|token|apikey|api-key|api_key|authorization|bearer|extraheader|cookie|privatekey|private-key) ]]
}

# ------------------------------------------------------------------------------
# c2_git_config_display_value
#   What:    Prints a setting value in a form that is safe to show or log.
#   Why:     One place decides redaction for show, get, list and the messages.
#   Args:    $1 - setting name, $2 - value
#   Returns: Prints "***" for secret-looking names; otherwise the value with
#            URL credentials and known token shapes masked.
#   Runs:    sed (only through c2_redact, only for token-shaped text).
#   Danger:  None. The stored value is never modified.
# ------------------------------------------------------------------------------
c2_git_config_display_value() {
    local key="${1:-}" value="${2-}"
    if c2_git_config_is_sensitive_key "$key"; then
        printf '***'
        return 0
    fi
    c2_redact_url "$value"
}

# ------------------------------------------------------------------------------
# Environment / repository checks
# ------------------------------------------------------------------------------

# c2_git_config_require_git — Git must exist and support --show-scope.
c2_git_config_require_git() {
    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"
    # Git for Windows reads its configuration even for --version, so a broken
    # config file stops Git from running at all. Report that as the Git failure
    # it is, not as "Git is too old".
    local probe="" probe_rc=0
    probe="$(LC_ALL=C git --version 2>&1)" || probe_rc=$?
    if ((probe_rc != 0)); then
        c2_die "$E_GIT" "Git could not start." \
            "" "$(c2_redact_url "$probe")" "Git exit code: $probe_rc"
    fi
    if ! c2_git_version_ge "$C2_GIT_CONFIG_MIN_GIT_MAJOR" "$C2_GIT_CONFIG_MIN_GIT_MINOR"; then
        c2_die "$E_DEPENDENCY" \
            "c2 git-config needs Git ${C2_GIT_CONFIG_MIN_GIT_MAJOR}.${C2_GIT_CONFIG_MIN_GIT_MINOR} or newer." \
            "" "Update Git, then try again."
    fi
}

# c2_git_config_in_repo — 0 when C2_GC_DIR is inside a Git repository.
c2_git_config_in_repo() {
    git -C "$C2_GC_DIR" rev-parse --git-dir >/dev/null 2>&1
}

# c2_git_config_require_dir — --path must be an existing directory.
c2_git_config_require_dir() {
    if [[ ! -d "$C2_GC_DIR" ]]; then
        c2_die "$E_USAGE" "Not a directory: $C2_GC_DIR" "Run: c2 git-config --help"
    fi
}

# c2_git_config_require_repo_for_local — local scope only exists in a repository.
c2_git_config_require_repo_for_local() {
    local scope="${1:-}"
    [[ "$scope" == local ]] || return 0
    if ! c2_git_config_in_repo; then
        c2_die "$E_REPO_STATE" "This is not a Git repository, so there is no local Git configuration." \
            "" "Options:" \
            "  - Run the command inside a repository, or pass --path DIR" \
            "  - Use --global to work with your user-wide Git settings" \
            "  - Create a repository first: c2 git-init"
    fi
}

# c2_git_config_prepare <read|write> — common start of every action.
#   Validates Git, --path and (for local scope) the repository.
#   Write actions default to local scope; reads default to "all scopes".
c2_git_config_prepare() {
    local mode="${1:-read}"
    c2_git_config_require_git
    c2_git_config_require_dir
    if [[ "$mode" == write && -z "$C2_GC_SCOPE" ]]; then
        C2_GC_SCOPE="local"
    fi
    c2_git_config_require_repo_for_local "$C2_GC_SCOPE"
}

# c2_git_config_scope_flag — prints "--local" | "--global" | "--system" | "".
c2_git_config_scope_flag() {
    if [[ -n "${C2_GC_SCOPE:-}" ]]; then
        printf '%s' "--${C2_GC_SCOPE}"
    fi
}

# c2_git_config_scope_target <scope> — human description of the file a scope uses.
c2_git_config_scope_target() {
    local scope="${1:-}" xdg=""
    case "$scope" in
        local)
            printf '%s' "$(c2_display_path "$C2_GC_DIR")/.git/config"
            ;;
        global)
            xdg="${XDG_CONFIG_HOME:-${HOME:-}/.config}/git/config"
            if [[ -n "${GIT_CONFIG_GLOBAL:-}" ]]; then
                c2_display_path "$GIT_CONFIG_GLOBAL"
            elif [[ -f "${HOME:-}/.gitconfig" || ! -f "$xdg" ]]; then
                c2_display_path "${HOME:-}/.gitconfig"
            else
                c2_display_path "$xdg"
            fi
            ;;
        system)
            if [[ -n "${GIT_CONFIG_SYSTEM:-}" ]]; then
                c2_display_path "$GIT_CONFIG_SYSTEM"
            else
                printf '%s' "the system-wide Git config file"
            fi
            ;;
        *)
            printf '%s' "$scope"
            ;;
    esac
}

# ------------------------------------------------------------------------------
# Reading through `git config`
# ------------------------------------------------------------------------------

# c2_git_config_exec_done — removes the temporary files of the last exec.
c2_git_config_exec_done() {
    if [[ -n "${C2_GC_TMP:-}" ]]; then
        rm -rf "$C2_GC_TMP"
    fi
    C2_GC_TMP=""
    C2_GC_OUTFILE=""
}

# ------------------------------------------------------------------------------
# c2_git_config_exec
#   What:    Runs a READ-ONLY `git config ...` and keeps its output.
#   Why:     NUL-separated output (-z) cannot live in a shell variable, so
#            stdout goes to a temp file the caller parses; stderr is kept as
#            text so failures can be explained.
#   Args:    $@ - arguments after "git -C DIR config"
#   Returns: 0 always; the Git exit code is in C2_GC_RC, stdout path in
#            C2_GC_OUTFILE, Git's error text in C2_GC_ERR.
#            The caller MUST call c2_git_config_exec_done afterwards.
#   Runs:    git config (read-only arguments only; never put a secret value in
#            these arguments).
#   Danger:  None. Runs with LC_ALL=C so Git's messages are stable.
# ------------------------------------------------------------------------------
c2_git_config_exec() {
    local tmp=""
    c2_git_config_exec_done
    C2_GC_RC=0
    C2_GC_ERR=""
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/c2-gitconfig.XXXXXX")" ||
        c2_die "$E_GENERAL" "Could not create a temporary directory."
    C2_GC_TMP="$tmp"
    c2_log_cmd git -C "$C2_GC_DIR" config "$@"
    LC_ALL=C git -C "$C2_GC_DIR" config "$@" >"$tmp/out" 2>"$tmp/err" || C2_GC_RC=$?
    C2_GC_ERR="$(<"$tmp/err")"
    C2_GC_OUTFILE="$tmp/out"
    return 0
}

# ------------------------------------------------------------------------------
# c2_git_config_collect
#   What:    Reads every setting (optionally from one scope) with provenance.
#   Why:     show and list need key, value, scope and file for each entry.
#            `git config --list -z --show-scope --show-origin` provides that
#            without C2 reading any config file itself.
#   Args:    $1 - optional scope flag (--local | --global | --system)
#   Returns: 0 on success (entries in C2_GC_SCOPES/ORIGINS/KEYS/VALUES in
#            Git's precedence order, later entries win). A scope whose file
#            does not exist yet is an empty list, not an error. Any other
#            Git failure exits E_GIT.
#   Runs:    git config --list
#   Danger:  None. Values are stored raw; always print them through
#            c2_git_config_display_value.
# ------------------------------------------------------------------------------
c2_git_config_collect() {
    local scope_flag="${1:-}" scope="" origin="" entry="" key="" value=""
    local -a args=()
    C2_GC_SCOPES=()
    C2_GC_ORIGINS=()
    C2_GC_KEYS=()
    C2_GC_VALUES=()

    if [[ -n "$scope_flag" ]]; then
        args+=("$scope_flag")
    fi
    args+=(--list -z --show-scope --show-origin)
    c2_git_config_exec "${args[@]}"

    if ((C2_GC_RC != 0)); then
        if [[ "$C2_GC_ERR" == *"unable to read config file"* && "$C2_GC_ERR" == *"No such file"* ]]; then
            c2_git_config_exec_done
            return 0
        fi
        local err="$C2_GC_ERR" rc="$C2_GC_RC"
        c2_git_config_exec_done
        c2_die "$E_GIT" "Git could not read its configuration." \
            "" "$(c2_redact_url "$err")" "Exit code: $rc"
    fi

    while IFS= read -r -d '' scope && IFS= read -r -d '' origin && IFS= read -r -d '' entry; do
        key="${entry%%$'\n'*}"
        value=""
        if [[ "$entry" == *$'\n'* ]]; then
            value="${entry#*$'\n'}"
        fi
        origin="${origin#file:}"
        C2_GC_SCOPES+=("$scope")
        C2_GC_ORIGINS+=("$origin")
        C2_GC_KEYS+=("$key")
        C2_GC_VALUES+=("$value")
    done <"$C2_GC_OUTFILE"
    c2_git_config_exec_done
    return 0
}

# ------------------------------------------------------------------------------
# c2_git_config_scope_of <key>
#   What:    Prints the scope of the value Git would use for KEY in this
#            directory (local/global/system/...), or nothing when unset.
#   Why:     Lets "not set here" messages say where the value really lives.
#   Args:    $1 - setting name
#   Returns: 0; empty output when KEY is not set anywhere.
#   Runs:    git config --get --show-scope
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_git_config_scope_of() {
    local key="${1:-}" scope="" rest=""
    c2_git_config_exec --show-scope --get -- "$key"
    if ((C2_GC_RC == 0)); then
        IFS=$'\t' read -r scope rest <"$C2_GC_OUTFILE" || true
        printf '%s' "$scope"
    fi
    c2_git_config_exec_done
}

# ------------------------------------------------------------------------------
# Writing through `git config`
# ------------------------------------------------------------------------------

# ------------------------------------------------------------------------------
# c2_git_config_apply
#   What:    Runs one MUTATING `git config ...` command.
#   Why:     c2_git writes the full command (including the value) to logs and
#            dry-run output. For Git settings that could leak a secret, so
#            this wrapper prints and logs a caller-supplied SAFE description
#            and still honors --dry-run.
#   Args:    $1 - safe, already-redacted text describing the command
#            $2.. - arguments after "git -C DIR config" (real values)
#   Returns: 0 on success (or in dry-run). Otherwise Git's exit code, with
#            the redacted Git message in C2_GC_ERR.
#   Runs:    git config <scope flag> ...
#   Danger:  Changes a Git configuration file. Callers confirm global/system
#            scopes before calling this.
# ------------------------------------------------------------------------------
c2_git_config_apply() {
    local safe_text="${1:-}"
    shift || true
    local rc=0 out=""
    C2_GC_ERR=""

    c2_log_file_write "CMD" "$safe_text"
    c2_debug "\$ $safe_text"
    if c2_is_dry_run; then
        printf '[dry-run] would run: %s\n' "$safe_text"
        return 0
    fi
    out="$(LC_ALL=C git -C "$C2_GC_DIR" config "$@" 2>&1)" || rc=$?
    if ((rc != 0)); then
        C2_GC_ERR="$(c2_redact_url "$out")"
    fi
    return "$rc"
}

# ------------------------------------------------------------------------------
# c2_git_config_confirm_write
#   What:    Guards global and system writes.
#   Why:     These files affect every repository (global) or every user
#            (system); the user must see what changes and agree. Local
#            writes stay frictionless.
#   Args:    $1 - scope, $2 - one-line description of the change (already
#            redacted, e.g. "set user.name = Alice")
#   Returns: 0 when the change may proceed. Exits E_USAGE when there is no
#            terminal and --yes was not given (never hangs on a prompt), or
#            E_CANCELLED when the user answers no.
#   Runs:    read (through c2_confirm). Nothing external.
#   Danger:  None itself; it is the safety gate for the write.
# ------------------------------------------------------------------------------
c2_git_config_confirm_write() {
    local scope="${1:-}" change="${2:-}"
    [[ "$scope" == local ]] && return 0

    {
        printf '\n%sThis changes your %s Git configuration.%s\n' "${C_WARNING:-}" "$scope" "${C_RESET:-}"
        case "$scope" in
            global)
                printf '  Affects:  every repository on this computer for your user account\n'
                ;;
            system)
                printf '  Affects:  every user and repository on this computer (may need administrator rights)\n'
                ;;
            *)
                printf '  Affects:  the %s scope\n' "$scope"
                ;;
        esac
        printf '  File:     %s\n' "$(c2_git_config_scope_target "$scope")"
        printf '  Change:   %s\n\n' "$change"
    } >&2

    if ! c2_is_true "${ASSUME_YES:-false}" && ! c2_is_dry_run && ! c2_is_interactive; then
        c2_die "$E_USAGE" "Refusing to change the $scope Git configuration without confirmation." \
            "There is no terminal to ask on." \
            "" "To confirm in advance, add --yes:" \
            "  c2 git-config set --${scope} KEY VALUE --yes" \
            "Or change only this repository (the default):  c2 git-config set KEY VALUE"
    fi
    if ! c2_confirm "Apply this change to the $scope Git configuration?" N; then
        c2_cancelled "Cancelled. The $scope Git configuration was not changed."
    fi
    return 0
}

# c2_git_config_fail_write <what> <rc> — explains a failed git config write and exits.
c2_git_config_fail_write() {
    local what="${1:-change the setting}" rc="${2:-1}"
    local -a detail=()
    if [[ -n "$C2_GC_ERR" ]]; then
        detail+=("" "$C2_GC_ERR")
    fi
    case "$C2_GC_ERR" in
        *"multiple values"*)
            detail+=("" "This setting has several values in this scope; Git cannot pick one to replace."
                "Use 'git config --replace-all' or remove them first: c2 git-config unset --all KEY")
            ;;
        *"Permission denied"* | *"could not lock"* | *"Operation not permitted"*)
            detail+=("" "The configuration file is not writable. System scope usually needs administrator rights.")
            ;;
    esac
    detail+=("" "Git exit code: $rc")
    c2_die "$E_GIT" "Git could not $what." "${detail[@]}"
}
