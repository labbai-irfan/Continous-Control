#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/settings.sh
#
# PURPOSE
#   Install-wide SETTINGS (log level, colours, default remote, ...).
#   Loaded layer by layer: defaults, config/defaults.conf, user file, $C2_CONFIG,
#   C2_<KEY> environment variables.
#
# NOT THE SAME AS PROJECT CONFIGURATION
#   This file is about how the c2 tool behaves on this machine.
#   The per-repository project profile lives in .c2/config and is owned by
#   lib/config/ (c2 config) and lib/init/ (c2 init).
#
# LOADED BY
#   lib/core/common.sh (after the other core files). Not a routed command.
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# Every setting that config files / environment may set. Anything else is
# ignored with a warning. ASSUME_YES is deliberately NOT here: it can only be
# enabled with the --yes flag.
readonly -a C2_CONFIG_KEYS=(
    LOG_LEVEL LOG_FILE COLOR_ENABLED INTERACTION_MODE
    AUTO_PRUNE
    DEFAULT_REMOTE DEFAULT_BASE_BRANCH PROTECTED_BRANCHES
    CONFIRM_DESTRUCTIVE DRY_RUN
    GITHUB_ENABLED GITHUB_CLI_REQUIRED HOOKS_ENABLED
    SYNC_STRATEGY CONVENTIONAL_COMMITS
    LARGE_FILE_THRESHOLD_MB HISTORY_LIMIT
    RELEASE_CHECK_COMMAND SHOW_BANNER SHOW_SPINNER PROGRESS_STYLE
)

# Settings normalised to exactly "true" / "false" after loading.
readonly -a C2_BOOLEAN_KEYS=(
    AUTO_PRUNE CONFIRM_DESTRUCTIVE DRY_RUN GITHUB_ENABLED
    GITHUB_CLI_REQUIRED HOOKS_ENABLED CONVENTIONAL_COMMITS SHOW_BANNER SHOW_SPINNER
)

# Config files that were actually read (for doctor / --verbose).
C2_CONFIG_FILES_LOADED=()

# ==============================================================================
# SETTINGS LOADING
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_settings_defaults
#   What:    Sets every setting to its built-in default.
#   Why:     The tool must work even if config/defaults.conf is missing, and
#            stray environment variables named LOG_LEVEL etc. must not leak in.
#   Args:    None.
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  Overwrites the current values of the config variables.
# ------------------------------------------------------------------------------
c2_settings_defaults() {
    LOG_LEVEL="info"
    LOG_FILE=""
    COLOR_ENABLED="auto"
    INTERACTION_MODE="auto"
    AUTO_PRUNE="true"
    DEFAULT_REMOTE="origin"
    DEFAULT_BASE_BRANCH="main"
    PROTECTED_BRANCHES="main master develop"
    CONFIRM_DESTRUCTIVE="true"
    DRY_RUN="false"
    GITHUB_ENABLED="true"
    GITHUB_CLI_REQUIRED="false"
    HOOKS_ENABLED="true"
    SYNC_STRATEGY="ff-only"
    CONVENTIONAL_COMMITS="false"
    LARGE_FILE_THRESHOLD_MB="10"
    HISTORY_LIMIT="20"
    RELEASE_CHECK_COMMAND=""
    SHOW_BANNER="true"
    SHOW_SPINNER="true"
    PROGRESS_STYLE="spinner"
    # Runtime-only flag: set by --yes, never by configuration.
    ASSUME_YES="false"
    # Runtime-only override: set by --interactive / --direct, never by
    # configuration. Empty means "use INTERACTION_MODE".
    C2_INTERACTION_OVERRIDE=""
}

# ------------------------------------------------------------------------------
# c2_is_settings_key
#   What:    Checks a name against the C2_CONFIG_KEYS whitelist.
#   Why:     Only known settings may be assigned (printf -v on arbitrary names
#            could overwrite internal variables such as PATH).
#   Args:    $1 - key name
#   Returns: 0 if whitelisted, 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_settings_key() {
    local key
    for key in "${C2_CONFIG_KEYS[@]}"; do
        if [[ "$key" == "${1:-}" ]]; then return 0; fi
    done
    return 1
}

# ------------------------------------------------------------------------------
# c2_settings_parse_file
#   What:    Reads KEY=VALUE settings from a file into shell variables.
#   Why:     Config files are PARSED, never sourced, so they cannot execute
#            code.
#   Args:    $1 - path to the config file
#   Returns: 0 (a missing file is not an error; bad lines are warned about
#            and skipped).
#   Runs:    Nothing external.
#   Danger:  None.
#   Format:  - blank lines and lines starting with # are ignored
#            - KEY=value | KEY="value" | KEY='value'
#            - unquoted values end at the first # (inline comment);
#              quote values that contain #
#            - Windows line endings (\r) are tolerated
# ------------------------------------------------------------------------------
c2_settings_parse_file() {
    local file="${1:-}"
    local line key value lineno=0
    # Regexes live in variables: quotes inside [[ =~ ]] are easy to get wrong.
    local re_blank='^[[:space:]]*(#.*)?$'
    local re_pair='^[[:space:]]*([A-Z_][A-Z0-9_]*)[[:space:]]*=(.*)$'
    local re_dquote='^"([^"]*)"[[:space:]]*(#.*)?$'
    local re_squote="^'([^']*)'[[:space:]]*(#.*)?\$"

    if [[ -z "$file" || ! -f "$file" ]]; then return 0; fi
    if [[ ! -r "$file" ]]; then
        c2_warn "Config file is not readable, skipping: $file"
        return 0
    fi

    # `|| [[ -n $line ]]` keeps a last line that has no trailing newline.
    while IFS= read -r line || [[ -n "$line" ]]; do
        lineno=$((lineno + 1))
        line="${line%$'\r'}"

        if [[ "$line" =~ $re_blank ]]; then continue; fi
        if [[ ! "$line" =~ $re_pair ]]; then
            c2_warn "Ignoring malformed config line ($file:$lineno)"
            continue
        fi
        key="${BASH_REMATCH[1]}"
        value="${BASH_REMATCH[2]}"

        # Trim leading whitespace, then handle quoting / inline comments.
        value="${value#"${value%%[![:space:]]*}"}"
        if [[ "$value" =~ $re_dquote || "$value" =~ $re_squote ]]; then
            value="${BASH_REMATCH[1]}"
        else
            value="${value%%#*}"
            value="${value%"${value##*[![:space:]]}"}"
        fi

        if ! c2_is_settings_key "$key"; then
            c2_warn "Ignoring unknown setting '$key' ($file:$lineno)"
            continue
        fi
        printf -v "$key" '%s' "$value"
    done <"$file"
}

# ------------------------------------------------------------------------------
# c2_settings_apply_env
#   What:    Applies C2_<KEY> environment overrides.
#   Why:     Lets CI and one-off runs change settings without editing files,
#            using a prefix so unrelated variables (e.g. LOG_LEVEL used by
#            other tools) are never picked up by accident.
#   Args:    None.
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_settings_apply_env() {
    local key env_name
    for key in "${C2_CONFIG_KEYS[@]}"; do
        env_name="C2_${key}"
        # ${!name+x} is non-empty when the variable is set (even to "").
        if [[ -n "${!env_name+x}" ]]; then
            printf -v "$key" '%s' "${!env_name}"
        fi
    done
}

# ------------------------------------------------------------------------------
# c2_settings_validate
#   What:    Normalises booleans and replaces invalid values with defaults.
#   Why:     Modules can then compare against exact values ("true") and never
#            crash on a typo in a config file.
#   Args:    None.
#   Returns: 0 (invalid values produce a warning, never an error).
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_settings_validate() {
    local key fallback=""

    for key in "${C2_BOOLEAN_KEYS[@]}"; do
        if c2_is_true "${!key}"; then
            printf -v "$key" '%s' "true"
        elif [[ "${!key,,}" =~ ^(false|no|n|0|off)$ ]]; then
            printf -v "$key" '%s' "false"
        else
            # The default, except that a mistyped DRY_RUN must not run things for real.
            if [[ "$key" == DRY_RUN ]]; then
                fallback=true
            else
                fallback="$(c2_settings_defaults; printf '%s' "${!key}")"
            fi
            c2_warn "Invalid value '${!key}' for $key (expected true/false); using $fallback."
            printf -v "$key" '%s' "$fallback"
        fi
    done

    case "${LOG_LEVEL,,}" in
        debug | info | warn | warning | error) LOG_LEVEL="${LOG_LEVEL,,}" ;;
        *)
            c2_warn "Invalid LOG_LEVEL '$LOG_LEVEL'; using info."
            LOG_LEVEL="info"
            ;;
    esac

    case "${COLOR_ENABLED,,}" in
        auto) COLOR_ENABLED="auto" ;;
        *)
            if c2_is_true "$COLOR_ENABLED"; then
                COLOR_ENABLED="true"
            elif [[ "${COLOR_ENABLED,,}" =~ ^(false|no|n|0|off)$ ]]; then
                COLOR_ENABLED="false"
            else
                c2_warn "Invalid COLOR_ENABLED '$COLOR_ENABLED' (auto|true|false); using auto."
                COLOR_ENABLED="auto"
            fi
            ;;
    esac

    case "${INTERACTION_MODE,,}" in
        auto | interactive | direct) INTERACTION_MODE="${INTERACTION_MODE,,}" ;;
        *)
            c2_warn "Invalid INTERACTION_MODE '$INTERACTION_MODE' (auto|interactive|direct); using auto."
            INTERACTION_MODE="auto"
            ;;
    esac

    case "${SYNC_STRATEGY,,}" in
        rebase | merge | ff-only) SYNC_STRATEGY="${SYNC_STRATEGY,,}" ;;
        *)
            c2_warn "Invalid SYNC_STRATEGY '$SYNC_STRATEGY' (rebase|merge|ff-only); using ff-only."
            SYNC_STRATEGY="ff-only"
            ;;
    esac

    if [[ ! "$LARGE_FILE_THRESHOLD_MB" =~ ^[1-9][0-9]*$ ]]; then
        c2_warn "Invalid LARGE_FILE_THRESHOLD_MB '$LARGE_FILE_THRESHOLD_MB'; using 10."
        LARGE_FILE_THRESHOLD_MB="10"
    fi
    if [[ ! "$HISTORY_LIMIT" =~ ^[1-9][0-9]*$ ]]; then
        c2_warn "Invalid HISTORY_LIMIT '$HISTORY_LIMIT'; using 20."
        HISTORY_LIMIT="20"
    fi
    if [[ -z "$DEFAULT_REMOTE" ]]; then DEFAULT_REMOTE="origin"; fi
}

# ------------------------------------------------------------------------------
# c2_load_settings
#   What:    Loads all configuration layers in order (later wins):
#              1. built-in defaults (c2_settings_defaults)
#              2. <root>/config/defaults.conf
#              3. ${XDG_CONFIG_HOME:-$HOME/.config}/c2/config
#              4. the file named by $C2_CONFIG
#              5. C2_<KEY> environment variables
#            Command-line flags are applied afterwards by c2.sh.
#   Why:     Predictable, documented precedence.
#            A per-repository config file is deliberately NOT supported: a
#            cloned repository could otherwise set RELEASE_CHECK_COMMAND and
#            run arbitrary code.
#   Args:    None.
#   Returns: 0. Records the files read in C2_CONFIG_FILES_LOADED.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_load_settings() {
    local user_config file
    user_config="${XDG_CONFIG_HOME:-${HOME:-}/.config}/c2/config"

    c2_settings_defaults
    C2_CONFIG_FILES_LOADED=()

    for file in "$C2_CONFIG_DIR/defaults.conf" "$user_config" "${C2_CONFIG:-}"; do
        if [[ -n "$file" && -f "$file" ]]; then
            c2_settings_parse_file "$file"
            C2_CONFIG_FILES_LOADED+=("$file")
        fi
    done

    if [[ -n "${C2_CONFIG:-}" && ! -f "$C2_CONFIG" ]]; then
        c2_warn "C2_CONFIG points to a missing file: $C2_CONFIG"
    fi

    c2_settings_apply_env
    c2_settings_validate
}
