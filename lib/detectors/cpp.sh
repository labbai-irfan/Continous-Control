#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_CPP_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_CPP_LOADED=1
c2_load_module detectors common

_c2_detector_cpp_run() {
    if _c2_detector_has_file CMakeLists.txt; then
        c2_project_profile_add build_tool "CMake"
        c2_project_profile_add language "C++"
        c2_project_profile_bump_confidence 18
    fi
    if _c2_detector_has_file Makefile; then
        c2_project_profile_add build_tool "Make"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_file meson.build; then
        c2_project_profile_add build_tool "Meson"
        c2_project_profile_bump_confidence 10
    fi
    return 0
}
