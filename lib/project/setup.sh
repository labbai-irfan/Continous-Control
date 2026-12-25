#!/usr/bin/env bash
# ==============================================================================
# C2 — project | setup (.env from template, .gitignore audit, deps, Docker)
# Load: c2_load_module project setup
#
# Used by c2 clone and c2 init. C2_SETUP_DEPS_ATTEMPTED tells the health
# check whether a missing dependency install is a failure or only a warning.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_PROJECT_SETUP_LOADED:-}" ]]; then return 0; fi
_C2_PROJECT_SETUP_LOADED=1

c2_load_module project profile
c2_load_module project gitignore
c2_load_module project env

C2_SETUP_DEPS_ATTEMPTED=false
C2_SETUP_RESULT="skipped"

c2_project_setup_reset_flags() {
    C2_SETUP_DEPS_ATTEMPTED=false
    C2_SETUP_RESULT="skipped"
}

_c2_project_setup_gitignore_recommended_lines() {
    local root="${1:-}" rt="" line=""
    local -a out=(
        ".env"
        ".env.*"
        "!.env.example"
        "!.env.sample"
        "!.env.template"
    )
    rt="$(c2_project_profile_get runtime)"
    if [[ "$rt" == *"Node.js"* ]]; then
        out+=("node_modules/" "dist/" "build/")
    fi
    if [[ "$rt" == *"Python"* ]]; then
        out+=(".venv/" "venv/" "__pycache__/")
    fi
    for line in "${out[@]}"; do
        case "$line" in
            .env) c2_project_gitignore_covers "$root" .env && continue ;;
            node_modules/) c2_project_gitignore_covers "$root" node_modules && continue ;;
            .venv/) c2_project_gitignore_covers "$root" .venv && continue ;;
            venv/) c2_project_gitignore_covers "$root" venv && continue ;;
            .env.* | !*)
                c2_project_gitignore_covers "$root" .env && continue
                ;;
            *)
                ;;
        esac
        printf '%s\n' "$line"
    done
}

c2_project_setup_gitignore_audit() {
    local root="${1:-}" gi="" missing="" line=""
    root="$(c2_abs_dir "$root")"
    gi="$root/.gitignore"

    if [[ ! -f "$root/.env" ]]; then
        return 0
    fi

    if c2_project_gitignore_covers "$root" .env; then
        c2_success ".env is ignored by Git (.gitignore)"
        return 0
    fi

    c2_warn ".env exists but is not ignored — secrets could be committed accidentally."

    missing="$(_c2_project_setup_gitignore_recommended_lines "$root")"
    if [[ -z "$missing" ]]; then
        return 0
    fi
    if [[ -L "$gi" ]]; then
        c2_warn ".gitignore is a symbolic link, which Git does not follow. Replace it with a real file, then add: .env"
        return 0
    fi

    c2_confirm "Add recommended ignore rules to .gitignore?" || return 0

    local failed=false
    if [[ ! -f "$gi" ]]; then
        printf '%s\n' "# Added by C2 setup — local secrets and artifacts" "$missing" >>"$gi" || failed=true
    elif _c2_project_gitignore_has_c2_block "$gi"; then
        while IFS= read -r line; do
            [[ -n "$line" ]] || continue
            _c2_project_gitignore_line_present "$gi" "$line" && continue
            printf '%s\n' "$line" >>"$gi" || failed=true
        done <<<"$missing"
    else
        printf '%s\n' "" "# Added by C2 setup" "$missing" >>"$gi" || failed=true
    fi
    if [[ "$failed" == true ]]; then
        c2_error "Could not update .gitignore, so .env is still not ignored. Add this line yourself: .env"
        return 1
    fi
    c2_success "Updated .gitignore (review before commit)"
    return 0
}

c2_project_setup_env() {
    local root="${1:-}" tpl=""
    root="$(c2_abs_dir "$root")"
    tpl="$(c2_project_env_find_template "$root")" || return 0
    c2_project_profile_set environment_file "$tpl"
    c2_success "Environment template found ($tpl)"
    if [[ -f "$root/.env" ]]; then
        c2_project_setup_gitignore_audit "$root"
        return 0
    fi
    # A repository can bring links that lead to files outside it.
    if [[ -L "$root/$tpl" || -L "$root/.env" ]]; then
        c2_warn "$tpl or .env is a symbolic link, so .env was not created. Check where it points."
        return 0
    fi
    c2_confirm "Create local .env from $tpl?" || return 0
    if ! cp -- "$root/$tpl" "$root/.env"; then
        c2_error "Could not create .env from template."
        return 1
    fi
    c2_project_setup_gitignore_audit "$root"
    return 0
}

c2_project_setup_deps() {
    local root="${1:-}" pm="" tool=""
    root="$(c2_abs_dir "$root")"
    if [[ -f "$root/package.json" ]]; then
        C2_SETUP_DEPS_ATTEMPTED=true
        pm="$(c2_project_profile_get package_manager)"
        case "$pm" in
            pnpm) tool=pnpm ;;
            yarn) tool=yarn ;;
            bun)  tool=bun ;;
            *)    tool=npm ;;
        esac
        if ! command -v "$tool" >/dev/null 2>&1; then
            c2_warn "$tool is not installed — dependencies were not installed."
            return 1
        fi
        case "$pm" in
            pnpm)
                c2_loader_run "Installing…" -- pnpm install --dir "$root" || return 1
                ;;
            yarn)
                c2_loader_run "Installing…" -- yarn --cwd "$root" install || return 1
                ;;
            bun)
                c2_loader_run "Installing…" -- bun install --cwd "$root" || return 1
                ;;
            *)
                c2_loader_run "Installing…" -- npm install --prefix "$root" || return 1
                ;;
        esac
        return 0
    fi
    if [[ -f "$root/requirements.txt" ]]; then
        C2_SETUP_DEPS_ATTEMPTED=true
        local -a pip=()
        if command -v pip >/dev/null 2>&1; then
            pip=(pip)
        elif command -v pip3 >/dev/null 2>&1; then
            pip=(pip3)
        elif python3 -m pip --version >/dev/null 2>&1; then
            pip=(python3 -m pip)
        else
            c2_warn "pip is not installed — Python dependencies were not installed."
            return 1
        fi
        c2_loader_run "Installing Python dependencies…" -- "${pip[@]}" install -r "$root/requirements.txt" || return 1
        return 0
    fi
    return 0
}

c2_project_setup_docker() {
    local root="${1:-}" choice=0 rc=0
    root="$(c2_abs_dir "$root")"
    [[ -f "$root/compose.yml" || -f "$root/docker-compose.yml" ]] || return 0
    if ! command -v docker >/dev/null 2>&1; then
        c2_warn "Docker not installed — skipped."
        return 0
    fi
    if ! c2_is_interactive; then
        c2_info "Docker Compose file found — start services manually when ready."
        return 0
    fi
    c2_menu choice "Start Docker services?" "Yes" "No"
    [[ "$choice" -eq 1 ]] || return 0
    if [[ -f "$root/compose.yml" ]]; then
        c2_loader_run "Starting Docker…" -- docker compose -f "$root/compose.yml" up -d || return 1
    else
        c2_loader_run "Starting Docker…" -- docker compose -f "$root/docker-compose.yml" up -d || return 1
    fi
    return 0
}

# Interactive setup menu. Sets C2_SETUP_RESULT: skipped | completed | failed.
c2_project_setup_interactive() {
    local root="${1:-}" mode=0 rc=0
    c2_require_arg "Project root" "$root"
    C2_SETUP_RESULT="skipped"
    c2_section "PROJECT SETUP"
    c2_info "Installing dependencies and starting Docker can run code from this project. Skip them if you do not trust it."
    c2_menu mode "Set up this project?" \
        "Run recommended setup" "Choose each step" "Skip setup"
    case "$mode" in
        1)
            c2_project_setup_env "$root" || rc=1
            c2_project_setup_deps "$root" || rc=1
            c2_project_setup_docker "$root" || rc=1
            ;;
        2)
            c2_confirm "Create .env from template?" && { c2_project_setup_env "$root" || rc=1; }
            c2_confirm "Install dependencies?" && { c2_project_setup_deps "$root" || rc=1; }
            c2_confirm "Start Docker?" && { c2_project_setup_docker "$root" || rc=1; }
            ;;
        *)
            c2_info "Setup skipped."
            return 0
            ;;
    esac
    if ((rc == 0)); then
        C2_SETUP_RESULT="completed"
        c2_success "Project setup complete"
    else
        C2_SETUP_RESULT="failed"
        c2_warn "Setup incomplete"
    fi
    return "$rc"
}

# Non-interactive basic setup: env template + .gitignore audit only (no installs).
c2_project_setup_basic() {
    local root="${1:-}" rc=0
    c2_section "PROJECT SETUP"
    if c2_project_setup_env "$root"; then
        c2_status ok "Environment" "checked"
    else
        c2_status fail "Environment" "failed"
        rc=1
    fi
    if c2_project_setup_gitignore_audit "$root"; then
        c2_status ok "Gitignore" "checked"
    else
        c2_status warn "Gitignore" "not updated"
    fi
    c2_status skip "Dependencies" "not installed automatically"
    c2_status skip "Containers" "not started"
    if ((rc == 0)); then
        C2_SETUP_RESULT="completed"
        c2_success "Project setup complete"
    else
        C2_SETUP_RESULT="failed"
        c2_warn "Setup incomplete"
    fi
    return "$rc"
}

