#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_JAVA_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_JAVA_LOADED=1
c2_load_module detectors common

_c2_detector_java_run() {
    if _c2_detector_has_file pom.xml; then
        c2_project_profile_add language "Java"
        c2_project_profile_add build_tool "Maven"
        c2_project_profile_bump_confidence 20
    fi
    if _c2_detector_has_glob "build.gradle*" || _c2_detector_has_any_file settings.gradle settings.gradle.kts; then
        c2_project_profile_add language "Java"
        c2_project_profile_add build_tool "Gradle"
        c2_project_profile_bump_confidence 20
    fi
    if _c2_detector_grep_file pom.xml 'kotlin' || _c2_detector_grep_file build.gradle 'kotlin'; then
        c2_project_profile_add language "Kotlin"
        c2_project_profile_bump_confidence 8
    fi
    if _c2_detector_grep_file pom.xml 'spring-boot|springframework' \
        || _c2_detector_grep_file build.gradle 'spring-boot'; then
        c2_project_profile_add framework "Spring Boot"
        c2_project_profile_bump_confidence 12
    fi
    return 0
}
