#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_ANDROID_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_ANDROID_LOADED=1
c2_load_module detectors common

_c2_detector_android_run() {
    local evidence=0
    if _c2_detector_has_file gradlew; then
        evidence=$((evidence + 1))
    fi
    if _c2_detector_find_file AndroidManifest.xml 5; then
        evidence=$((evidence + 2))
    fi
    if _c2_detector_has_dir app/src/main; then
        evidence=$((evidence + 1))
    fi
    if ((evidence < 2)); then
        return 0
    fi
    c2_project_profile_add platform "Android"
    c2_project_profile_add framework "Android"
    c2_project_profile_bump_confidence 15
    return 0
}
