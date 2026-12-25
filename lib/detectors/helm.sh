#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_HELM_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_HELM_LOADED=1
c2_load_module detectors common

_c2_detector_helm_run() {
    if _c2_detector_has_file Chart.yaml && _c2_detector_has_dir templates; then
        c2_project_profile_add infrastructure "Helm"
        c2_project_profile_bump_confidence 12
    fi
    return 0
}
