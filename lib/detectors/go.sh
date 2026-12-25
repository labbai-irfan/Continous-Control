#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_GO_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_GO_LOADED=1
c2_load_module detectors common

_c2_detector_go_run() {
    if ! _c2_detector_has_file go.mod; then
        return 0
    fi
    c2_project_profile_add language "Go"
    c2_project_profile_add runtime "Go"
    c2_project_profile_bump_confidence 25
    _c2_detector_has_file go.sum && c2_project_profile_bump_confidence 5
    return 0
}
