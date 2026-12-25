#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_RUST_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_RUST_LOADED=1
c2_load_module detectors common

_c2_detector_rust_run() {
    if ! _c2_detector_has_file Cargo.toml; then
        return 0
    fi
    c2_project_profile_add language "Rust"
    c2_project_profile_add build_tool "Cargo"
    c2_project_profile_bump_confidence 25
    _c2_detector_grep_file Cargo.toml '\[workspace\]' && c2_project_profile_add structure "workspace"
    return 0
}
