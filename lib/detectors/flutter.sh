#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_FLUTTER_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_FLUTTER_LOADED=1
c2_load_module detectors common

_c2_detector_flutter_run() {
    if ! _c2_detector_has_file pubspec.yaml; then
        return 0
    fi
    c2_project_profile_add framework "Flutter"
    c2_project_profile_add language "Dart"
    c2_project_profile_bump_confidence 25
    _c2_detector_has_dir android && c2_project_profile_add platform "Android"
    _c2_detector_has_dir ios && c2_project_profile_add platform "iOS"
    _c2_detector_has_dir web && c2_project_profile_add platform "Web"
    return 0
}
