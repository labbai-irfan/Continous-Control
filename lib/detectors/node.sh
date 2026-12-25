#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_NODE_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_NODE_LOADED=1
c2_load_module detectors common

_c2_detector_node_run() {
    if ! _c2_detector_has_file package.json; then
        return 0
    fi
    c2_project_profile_add runtime "Node.js"
    c2_project_profile_add language "JavaScript"
    c2_project_profile_bump_confidence 25

    if _c2_detector_has_any_file .nvmrc .node-version; then
        c2_project_profile_bump_confidence 5
    fi

    if _c2_detector_has_file pnpm-lock.yaml; then
        c2_project_profile_set package_manager "pnpm"
    elif _c2_detector_has_file yarn.lock; then
        c2_project_profile_set package_manager "yarn"
    elif _c2_detector_has_any_file bun.lock bun.lockb; then
        c2_project_profile_set package_manager "bun"
    elif _c2_detector_has_file package-lock.json; then
        c2_project_profile_set package_manager "npm"
    else
        c2_project_profile_set package_manager "npm"
    fi

    if _c2_detector_has_file tsconfig.json || _c2_detector_json_dep package.json typescript; then
        c2_project_profile_add language "TypeScript"
        c2_project_profile_bump_confidence 10
    fi

    local -a fw_deps=(
        "react:React"
        "next:Next.js"
        "vue:Vue"
        "nuxt:Nuxt"
        "@angular/core:Angular"
        "svelte:Svelte"
        "express:Express"
        "@nestjs/core:NestJS"
    )
    local pair="" dep="" label=""
    for pair in "${fw_deps[@]}"; do
        dep="${pair%%:*}"
        label="${pair#*:}"
        if _c2_detector_json_dep package.json "$dep"; then
            c2_project_profile_add framework "$label"
            c2_project_profile_bump_confidence 12
        fi
    done

    if _c2_detector_has_glob "vite.config.*"; then
        c2_project_profile_add build_tool "Vite"
        c2_project_profile_bump_confidence 10
    fi
    _c2_detector_grep_file package.json webpack && c2_project_profile_add build_tool "Webpack"
    _c2_detector_grep_file package.json rollup && c2_project_profile_add build_tool "Rollup"
    _c2_detector_grep_file package.json parcel && c2_project_profile_add build_tool "Parcel"

    return 0
}
