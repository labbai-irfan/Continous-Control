#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_ANSIBLE_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_ANSIBLE_LOADED=1
c2_load_module detectors common

_c2_detector_ansible_run() {
    if _c2_detector_has_file ansible.cfg || _c2_detector_has_dir roles \
        || _c2_detector_has_file playbook.yml || _c2_detector_has_dir playbooks; then
        c2_project_profile_add infrastructure "Ansible"
        c2_project_profile_bump_confidence 12
    fi
    return 0
}
