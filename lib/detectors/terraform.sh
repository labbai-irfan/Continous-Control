#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_TERRAFORM_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_TERRAFORM_LOADED=1
c2_load_module detectors common

_c2_detector_terraform_run() {
    if _c2_detector_has_glob "*.tf" || _c2_detector_has_glob "*.tfvars"; then
        c2_project_profile_add infrastructure "Terraform"
        c2_project_profile_bump_confidence 15
    fi
    if _c2_detector_has_file main.tf && _c2_detector_grep_file main.tf 'opentofu|tofu'; then
        c2_project_profile_add infrastructure "OpenTofu"
    fi
    local f=""
    for f in main.tf providers.tf; do
        _c2_detector_grep_file "$f" 'provider "aws"' && c2_project_profile_add cloud "AWS"
        _c2_detector_grep_file "$f" 'provider "azurerm"' && c2_project_profile_add cloud "Azure"
        _c2_detector_grep_file "$f" 'provider "google"' && c2_project_profile_add cloud "GCP"
    done
    return 0
}
