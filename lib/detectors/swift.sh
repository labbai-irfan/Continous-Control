#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_SWIFT_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_SWIFT_LOADED=1
c2_load_module detectors common

_c2_detector_swift_run() {
    if _c2_detector_has_file Package.swift; then
        c2_project_profile_add language "Swift"
        c2_project_profile_add build_tool "Swift Package Manager"
        c2_project_profile_bump_confidence 20
    fi
    if _c2_detector_has_glob "*.xcodeproj" || _c2_detector_has_glob "*.xcworkspace"; then
        c2_project_profile_add platform "Apple"
        c2_project_profile_bump_confidence 8
    fi
    return 0
}
