#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_DOCKER_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_DOCKER_LOADED=1
c2_load_module detectors common

_c2_detector_docker_run() {
    local has_docker=0 has_compose=0
    if _c2_detector_has_file Dockerfile || _c2_detector_has_glob "Dockerfile.*"; then
        has_docker=1
        c2_project_profile_add infrastructure "Docker"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_any_file compose.yml compose.yaml docker-compose.yml docker-compose.yaml; then
        has_compose=1
        c2_project_profile_add infrastructure "Docker Compose"
        c2_project_profile_bump_confidence 12
    fi
    if ((has_docker && has_compose)); then
        c2_project_profile_set docker "Dockerfile + Compose"
    elif ((has_compose)); then
        c2_project_profile_set docker "Compose"
    elif ((has_docker)); then
        c2_project_profile_set docker "Dockerfile"
    fi
    _c2_detector_has_file .dockerignore && c2_project_profile_bump_confidence 3
    return 0
}
