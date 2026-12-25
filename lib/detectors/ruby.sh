#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_RUBY_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_RUBY_LOADED=1
c2_load_module detectors common

_c2_detector_ruby_run() {
    if ! _c2_detector_has_any_file Gemfile Gemfile.lock; then
        return 0
    fi
    c2_project_profile_add language "Ruby"
    c2_project_profile_add build_tool "Bundler"
    c2_project_profile_bump_confidence 20
    if _c2_detector_has_file bin/rails || _c2_detector_grep_file Gemfile 'rails'; then
        c2_project_profile_add framework "Rails"
        c2_project_profile_bump_confidence 12
    fi
    return 0
}
