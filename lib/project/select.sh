#!/usr/bin/env bash
# ==============================================================================
# C2 — project | select (let the user choose the project type)
# Load: c2_load_module project select
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_PROJECT_SELECT_LOADED:-}" ]]; then return 0; fi
_C2_PROJECT_SELECT_LOADED=1

c2_load_module project profile

c2_project_select_type() {
    local choice=0 pm=0 py=0
    c2_menu choice "Project type" \
        "Node.js" "React" "Next.js" "Vue" "Angular" \
        "Python" "Django" "FastAPI" "Flutter" "Java" "Go" "Rust" "Docker" "Other / Generic"
    case "$choice" in
        1)
            c2_project_profile_merge_manual node
            c2_project_profile_set runtime "Node.js"
            c2_menu pm "Package manager" "npm" "pnpm" "yarn" "bun"
            case "$pm" in
                1) c2_project_profile_set package_manager "npm" ;;
                2) c2_project_profile_set package_manager "pnpm" ;;
                3) c2_project_profile_set package_manager "yarn" ;;
                4) c2_project_profile_set package_manager "bun" ;;
                *) c2_project_profile_set package_manager "npm" ;;
            esac
            ;;
        2)
            c2_project_profile_merge_manual react
            c2_project_profile_set framework "React"
            c2_project_profile_set runtime "Node.js"
            ;;
        3)
            c2_project_profile_merge_manual next
            c2_project_profile_set framework "Next.js"
            c2_project_profile_set runtime "Node.js"
            ;;
        4)
            c2_project_profile_merge_manual vue
            c2_project_profile_set framework "Vue"
            ;;
        5)
            c2_project_profile_merge_manual angular
            c2_project_profile_set framework "Angular"
            ;;
        6)
            c2_project_profile_merge_manual python
            c2_project_profile_set language "Python"
            c2_menu py "Python project style" "FastAPI" "Django" "Flask" "Standard Python"
            case "$py" in
                1) c2_project_profile_set framework "FastAPI"; c2_project_profile_set type_id "fastapi" ;;
                2) c2_project_profile_set framework "Django"; c2_project_profile_set type_id "django" ;;
                3) c2_project_profile_set framework "Flask"; c2_project_profile_set type_id "flask" ;;
                *) c2_project_profile_set type_id "python" ;;
            esac
            ;;
        7)
            c2_project_profile_merge_manual django
            c2_project_profile_set framework "Django"
            c2_project_profile_set language "Python"
            ;;
        8)
            c2_project_profile_merge_manual fastapi
            c2_project_profile_set framework "FastAPI"
            c2_project_profile_set language "Python"
            ;;
        9)
            c2_project_profile_merge_manual flutter
            c2_project_profile_set framework "Flutter"
            ;;
        10)
            c2_project_profile_merge_manual java
            c2_project_profile_set language "Java"
            ;;
        11) c2_project_profile_merge_manual go; c2_project_profile_set language "Go" ;;
        12) c2_project_profile_merge_manual rust; c2_project_profile_set language "Rust" ;;
        13)
            c2_project_profile_merge_manual docker
            c2_project_profile_set docker "compose"
            ;;
        *)
            c2_project_profile_merge_manual generic
            ;;
    esac
}

