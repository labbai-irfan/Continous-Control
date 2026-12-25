#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_DOTNET_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_DOTNET_LOADED=1
c2_load_module detectors common

_c2_detector_dotnet_run() {
    if ! _c2_detector_has_glob "*.csproj" && ! _c2_detector_has_glob "*.fsproj" \
        && ! _c2_detector_has_glob "*.sln" && ! _c2_detector_has_glob "*.slnx"; then
        return 0
    fi
    c2_project_profile_add runtime ".NET"
    c2_project_profile_bump_confidence 20
    _c2_detector_has_glob "*.csproj" && c2_project_profile_add language "C#"
    _c2_detector_has_glob "*.fsproj" && c2_project_profile_add language "F#"
    if _c2_detector_has_file Directory.Build.props \
        && _c2_detector_grep_file Directory.Build.props 'Microsoft.AspNetCore|AspNetCore'; then
        c2_project_profile_add framework "ASP.NET Core"
        c2_project_profile_bump_confidence 8
    elif _c2_detector_find_file Program.cs 3; then
        c2_project_profile_add framework "ASP.NET Core"
        c2_project_profile_bump_confidence 8
    fi
    return 0
}
