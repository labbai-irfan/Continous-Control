#!/usr/bin/env bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTOR_PYTHON_LOADED:-}" ]]; then return 0; fi
_C2_DETECTOR_PYTHON_LOADED=1
c2_load_module detectors common

_c2_detector_python_run() {
    if ! _c2_detector_has_any_file requirements.txt pyproject.toml Pipfile setup.py setup.cfg manage.py; then
        return 0
    fi
    c2_project_profile_add runtime "Python"
    c2_project_profile_add language "Python"
    c2_project_profile_bump_confidence 20

    if _c2_detector_has_file manage.py; then
        c2_project_profile_add framework "Django"
        c2_project_profile_bump_confidence 15
    fi
    if _c2_detector_grep_file pyproject.toml 'fastapi|FastAPI'; then
        c2_project_profile_add framework "FastAPI"
        c2_project_profile_bump_confidence 12
    fi
    if _c2_detector_grep_file requirements.txt '[Ff]lask' || _c2_detector_grep_file pyproject.toml '[Ff]lask'; then
        c2_project_profile_add framework "Flask"
        c2_project_profile_bump_confidence 10
    fi

    if _c2_detector_has_file poetry.lock || _c2_detector_grep_file pyproject.toml '\[tool\.poetry\]'; then
        c2_project_profile_add build_tool "Poetry"
    fi
    if _c2_detector_grep_file pyproject.toml '\[tool\.uv\]|uv lock'; then
        c2_project_profile_add build_tool "uv"
    fi
    if _c2_detector_has_file Pipfile; then
        c2_project_profile_add build_tool "Pipenv"
    fi
    if _c2_detector_has_any_file .python-version; then
        c2_project_profile_bump_confidence 5
    fi
    return 0
}
