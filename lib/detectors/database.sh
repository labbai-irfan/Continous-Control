#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_DATABASE_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_DATABASE_LOADED=1
c2_load_module detectors common

_c2_detector_database_scan_text() {
    local file="${1:-}" pattern="${2:-}" label="${3:-}"
    if _c2_detector_grep_file "$file" "$pattern"; then
        c2_project_profile_add database "$label"
        c2_project_profile_bump_confidence 8
    fi
}

_c2_detector_database_run() {
    local f=""
    for f in .env.example docker-compose.yml compose.yml compose.yaml; do
        [[ -f "$(_c2_detector_path "$f")" ]] || continue
        _c2_detector_database_scan_text "$f" 'postgres(ql)?://|POSTGRES' "PostgreSQL"
        _c2_detector_database_scan_text "$f" 'mysql://|MYSQL' "MySQL"
        _c2_detector_database_scan_text "$f" 'mariadb://|MARIADB' "MariaDB"
        _c2_detector_database_scan_text "$f" 'mongodb(\+srv)?://|MONGO' "MongoDB"
        _c2_detector_database_scan_text "$f" 'redis://|REDIS' "Redis"
        _c2_detector_database_scan_text "$f" 'sqlite:|SQLITE' "SQLite"
    done
    if _c2_detector_has_dir prisma || _c2_detector_json_dep package.json '@prisma/client'; then
        c2_project_profile_add database "PostgreSQL"
        c2_project_profile_add database "Prisma"
        c2_project_profile_bump_confidence 10
    fi
    _c2_detector_json_dep package.json firebase && c2_project_profile_add database "Firebase"
    _c2_detector_json_dep package.json '@supabase/supabase-js' && c2_project_profile_add database "Supabase"
    return 0
}
