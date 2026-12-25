#!/usr/bin/env bash
# ==============================================================================
# C2 — project | health check (Git, .c2/config, runtime, deps, env, remote)
# Load: c2_load_module project health
#
# c2_project_health_check <root>        — titled report (used by init, clone)
# c2_project_health_run <root> [scope]  — the checks only, no title
#                                          scope: all (default) | project
#
# Returns non-zero only for blocking failures. Sets C2_HEALTH_PASSED / _WARN /
# _FAIL / _SKIP for summaries.
#
# Every check is read-only: it looks at files, the stored profile and Git
# metadata, and never runs project code.
#
# Reporting: each result goes through _c2_health_emit. By default that prints a
# c2_status line. A caller can set C2_HEALTH_REPORTER to the name of a function
#   reporter <ok|warn|fail|skip> <label> [detail] [remedy]
# to collect the results instead (c2 doctor does this).
#
# Scopes: "all" adds the repository and configuration-file checks that c2 doctor
# reports itself, with a stricter validation of the file.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_PROJECT_HEALTH_LOADED:-}" ]]; then return 0; fi
_C2_PROJECT_HEALTH_LOADED=1

c2_load_module project profile
c2_load_module project gitignore

C2_HEALTH_PASSED=0
C2_HEALTH_WARN=0
C2_HEALTH_FAIL=0
C2_HEALTH_SKIP=0

_c2_health_tally() {
    case "${1:-}" in
        ok) C2_HEALTH_PASSED=$((C2_HEALTH_PASSED + 1)) ;;
        warn) C2_HEALTH_WARN=$((C2_HEALTH_WARN + 1)) ;;
        fail) C2_HEALTH_FAIL=$((C2_HEALTH_FAIL + 1)) ;;
        skip) C2_HEALTH_SKIP=$((C2_HEALTH_SKIP + 1)) ;;
    esac
}

# _c2_health_emit <status> <label> [detail] [remedy]
_c2_health_emit() {
    local status="${1:-}" label="${2:-}" detail="${3:-}" remedy="${4:-}"
    _c2_health_tally "$status"
    "${C2_HEALTH_REPORTER:-c2_status}" "$status" "$label" "$detail" "$remedy"
}

_c2_project_health_deps_installed() {
    local root="${1:-}"
    if [[ -d "$root/node_modules" && -f "$root/package.json" ]]; then
        return 0
    fi
    if [[ -d "$root/.venv" || -d "$root/venv" ]] && [[ -f "$root/requirements.txt" || -f "$root/pyproject.toml" ]]; then
        return 0
    fi
    return 1
}

# Repository and configuration-file checks (scope "all" only).
_c2_health_repository() {
    local root="${1:-}"
    # .git is a directory in a normal clone and a file in worktrees/submodules.
    if [[ -e "$root/.git" ]]; then
        _c2_health_emit ok "Git repository"
    else
        _c2_health_emit fail "Git repository"
    fi
    if [[ -f "$root/.c2/config" ]]; then
        _c2_health_emit ok "C2 configuration"
    else
        _c2_health_emit warn "C2 configuration" "missing"
    fi
}

# Stack, remote, branch, dependency and environment checks.
_c2_health_project() {
    local root="${1:-}" branch="" remote="" value=""

    value="$(c2_project_profile_get runtime)"
    if [[ -n "$value" ]]; then
        _c2_health_emit ok "Runtime" "$value"
    else
        _c2_health_emit skip "Runtime" "n/a"
    fi
    value="$(c2_project_profile_get package_manager)"
    if [[ -n "$value" ]]; then
        _c2_health_emit ok "Package manager" "$value"
    else
        _c2_health_emit skip "Package manager" "n/a"
    fi

    remote="$(git -C "$root" remote get-url origin 2>/dev/null || true)"
    if [[ -n "$remote" ]]; then
        c2_display_escape "$(c2_redact_url "$remote")"
        _c2_health_emit ok "Remote" "$C2_DISPLAY_OUT"
    else
        _c2_health_emit warn "Remote" "no origin" \
            "Add one with: git remote add origin <url>"
    fi
    branch="$(c2_current_branch "$root")"
    if [[ -n "$branch" ]]; then
        c2_display_escape "$branch"
        _c2_health_emit ok "Branch" "$C2_DISPLAY_OUT"
    else
        _c2_health_emit warn "Branch" "unknown" \
            "HEAD is detached or has no commits. Check out a branch with: git switch <branch>"
    fi

    if [[ -f "$root/package.json" || -f "$root/requirements.txt" ]]; then
        if _c2_project_health_deps_installed "$root"; then
            _c2_health_emit ok "Dependencies" "installed"
        elif c2_is_true "${C2_SETUP_DEPS_ATTEMPTED:-false}"; then
            _c2_health_emit fail "Dependencies" "install did not complete" \
                "Run the install command for your package manager again and read its output."
        else
            _c2_health_emit warn "Dependencies" "not installed (setup not run)" \
                "Install them yourself, for example: npm install, or pip install -r requirements.txt"
        fi
    else
        _c2_health_emit skip "Dependencies" "n/a"
    fi

    if [[ -f "$root/.env" ]]; then
        if c2_project_gitignore_covers "$root" .env; then
            _c2_health_emit ok "Environment" ".env present (gitignored)"
        else
            _c2_health_emit warn "Environment" ".env present (not gitignored)" \
                "Add .env to .gitignore so secrets are not committed."
        fi
    elif [[ -n "$(c2_project_profile_get environment_file)" ]]; then
        _c2_health_emit warn "Environment" "template only" \
            "Create a local .env from the template and keep it out of Git."
    else
        _c2_health_emit skip "Environment" "n/a"
    fi

    if [[ -n "$(c2_project_profile_get framework)" || -n "$(c2_project_profile_get language)" ]]; then
        _c2_health_emit ok "Project structure" "$(c2_project_profile_display_label)"
    else
        _c2_health_emit warn "Project structure" "generic"
    fi
}

# c2_project_health_run <root> [scope]
#   Runs the checks without printing a title. Returns 1 if any check failed.
c2_project_health_run() {
    local root="${1:-}" scope="${2:-all}"
    c2_require_arg "Project root" "$root"
    root="$(c2_abs_dir "$root")"
    C2_HEALTH_PASSED=0
    C2_HEALTH_WARN=0
    C2_HEALTH_FAIL=0
    C2_HEALTH_SKIP=0

    case "$scope" in
        all)
            _c2_health_repository "$root"
            _c2_health_project "$root"
            ;;
        project) _c2_health_project "$root" ;;
        *) c2_die "$E_GENERAL" "Internal error: unknown health scope '$scope'." ;;
    esac
    ((C2_HEALTH_FAIL == 0))
}

c2_project_health_check() {
    local root="${1:-}"
    c2_require_arg "Project root" "$root"
    root="$(c2_abs_dir "$root")"
    c2_section "C2 health check"
    c2_project_health_run "$root" all
}
