#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_CLOUD_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_CLOUD_LOADED=1
c2_load_module detectors common

_c2_detector_cloud_run() {
    if _c2_detector_has_dir .aws; then
        c2_project_profile_add cloud "AWS"
        c2_project_profile_bump_confidence 8
    fi
    if _c2_detector_has_any_file wrangler.toml wrangler.json; then
        c2_project_profile_add cloud "Cloudflare"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_file vercel.json; then
        c2_project_profile_add cloud "Vercel"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_file netlify.toml; then
        c2_project_profile_add cloud "Netlify"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_any_file railway.json railway.toml; then
        c2_project_profile_add cloud "Railway"
        c2_project_profile_bump_confidence 10
    fi
    _c2_detector_json_dep package.json '@aws-sdk/client-s3' && c2_project_profile_add cloud "AWS"
    return 0
}
