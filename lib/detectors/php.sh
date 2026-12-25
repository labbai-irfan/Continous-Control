#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_PHP_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_PHP_LOADED=1
c2_load_module detectors common

_c2_detector_php_run() {
    if ! _c2_detector_has_file composer.json && ! _c2_detector_has_file wp-config.php; then
        return 0
    fi
    c2_project_profile_add language "PHP"
    c2_project_profile_bump_confidence 15
    if _c2_detector_has_file composer.json; then
        c2_project_profile_add build_tool "Composer"
        _c2_detector_json_dep composer.json laravel/framework && c2_project_profile_add framework "Laravel"
        _c2_detector_grep_file composer.json symfony && c2_project_profile_add framework "Symfony"
    fi
    if _c2_detector_has_file artisan; then
        c2_project_profile_add framework "Laravel"
        c2_project_profile_bump_confidence 10
    fi
    _c2_detector_has_file wp-config.php && c2_project_profile_add framework "WordPress"
    return 0
}
