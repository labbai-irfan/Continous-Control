#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_KUBERNETES_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_KUBERNETES_LOADED=1
c2_load_module detectors common

_c2_detector_kubernetes_manifest() {
    local file="${1:-}"
    _c2_detector_grep_file "$file" '^kind:[[:space:]]*(Deployment|Service|Ingress|ConfigMap|Secret|StatefulSet|DaemonSet)' \
        && return 0
    _c2_detector_grep_file "$file" 'apiVersion:[[:space:]]*apps/' && return 0
    return 1
}

_c2_detector_kubernetes_run() {
    if _c2_detector_has_file kustomization.yaml; then
        c2_project_profile_add infrastructure "Kubernetes"
        c2_project_profile_add infrastructure "Kustomize"
        c2_project_profile_bump_confidence 12
    fi
    local f=""
    for f in deployment.yaml service.yaml ingress.yaml k8s.yaml; do
        if _c2_detector_has_file "$f" && _c2_detector_kubernetes_manifest "$f"; then
            c2_project_profile_add infrastructure "Kubernetes"
            c2_project_profile_bump_confidence 10
            return 0
        fi
    done
    if _c2_detector_has_dir k8s || _c2_detector_has_dir kubernetes; then
        c2_project_profile_add infrastructure "Kubernetes"
        c2_project_profile_bump_confidence 6
    fi
    return 0
}
