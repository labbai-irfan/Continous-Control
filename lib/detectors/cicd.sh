#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_CICD_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_CICD_LOADED=1
c2_load_module detectors common

_c2_detector_cicd_run() {
    if _c2_detector_has_dir .github/workflows; then
        c2_project_profile_add cicd "GitHub Actions"
        c2_project_profile_bump_confidence 12
    fi
    if _c2_detector_has_file .gitlab-ci.yml; then
        c2_project_profile_add cicd "GitLab CI"
        c2_project_profile_bump_confidence 12
    fi
    if _c2_detector_has_file Jenkinsfile; then
        c2_project_profile_add cicd "Jenkins"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_file .circleci/config.yml || _c2_detector_has_dir .circleci; then
        c2_project_profile_add cicd "CircleCI"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_file azure-pipelines.yml; then
        c2_project_profile_add cicd "Azure Pipelines"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_file bitbucket-pipelines.yml; then
        c2_project_profile_add cicd "Bitbucket Pipelines"
        c2_project_profile_bump_confidence 10
    fi
    return 0
}
