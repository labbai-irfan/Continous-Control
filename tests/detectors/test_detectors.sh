#!/usr/bin/env bash
# ==============================================================================
# C2 — tests/detectors/test_detectors.sh
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FIX="$ROOT/tests/detectors/fixtures"

_pass=0
_fail=0

assert_ok() {
    local msg="${1:-}" code="${2:-0}"
    if ((code == 0)); then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (exit $code)" >&2
    ((_fail++)) || true
    return 1
}

assert_contains() {
    local hay="${1:-}" needle="${2:-}" msg="${3:-}"
    if [[ "$hay" == *"$needle"* ]]; then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (expected substring '$needle' in '$hay')" >&2
    ((_fail++)) || true
    return 1
}

assert_not_contains() {
    local hay="${1:-}" needle="${2:-}" msg="${3:-}"
    if [[ "$hay" != *"$needle"* ]]; then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (unexpected '$needle' in '$hay')" >&2
    ((_fail++)) || true
    return 1
}

_c2_detect_in() {
    local dir="${1:-}" key="${2:-}"
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module detectors common
        c2_detector_run_all '$dir'
        c2_project_profile_get '$key'
    "
}

test_react_ts_vite_pnpm() {
    local dir="$FIX/react-vite"
    mkdir -p "$dir"
    printf '{"dependencies":{"react":"18","vite":"5"}}' >"$dir/package.json"
    printf 'lockfileVersion: 6\n' >"$dir/pnpm-lock.yaml"
    printf '{}' >"$dir/tsconfig.json"
    printf 'import {} from "vite"\n' >"$dir/vite.config.ts"

    local fw pm rt
    fw="$(_c2_detect_in "$dir" framework)"
    pm="$(_c2_detect_in "$dir" package_manager)"
    rt="$(_c2_detect_in "$dir" runtime)"
    assert_contains "$fw" "React" "react framework"
    assert_contains "$rt" "Node.js" "node runtime"
    assert_ok "pnpm lock" "$([[ "$pm" == pnpm ]] && echo 0 || echo 1)"
    rm -rf "$dir"
}

test_next_express() {
    local dir="$FIX/next-app"
    mkdir -p "$dir"
    printf '{"dependencies":{"next":"14","express":"4"}}' >"$dir/package.json"
    local fw
    fw="$(_c2_detect_in "$dir" framework)"
    assert_contains "$fw" "Next.js" "next"
    assert_contains "$fw" "Express" "express multi-framework"
    rm -rf "$dir"
}

test_python_fastapi() {
    local dir="$FIX/fastapi"
    mkdir -p "$dir"
    printf '[project]\nname = "x"\n' >"$dir/pyproject.toml"
    printf 'fastapi\n' >>"$dir/pyproject.toml"
    local fw rt
    fw="$(_c2_detect_in "$dir" framework)"
    rt="$(_c2_detect_in "$dir" runtime)"
    assert_contains "$rt" "Python" "python runtime"
    assert_contains "$fw" "FastAPI" "fastapi"
    rm -rf "$dir"
}

test_docker_compose_both() {
    local dir="$FIX/docker-full"
    mkdir -p "$dir"
    printf 'FROM alpine\n' >"$dir/Dockerfile"
    printf 'services:\n  web:\n    image: alpine\n' >"$dir/compose.yml"
    local infra docker
    infra="$(_c2_detect_in "$dir" infrastructure)"
    docker="$(_c2_detect_in "$dir" docker)"
    assert_contains "$infra" "Docker" "docker infra"
    assert_contains "$infra" "Docker Compose" "compose infra"
    assert_contains "$docker" "Dockerfile + Compose" "docker field"
    rm -rf "$dir"
}

test_cicd_github() {
    local dir="$FIX/gh-actions"
    mkdir -p "$dir/.github/workflows"
    printf 'name: ci\non: push\n' >"$dir/.github/workflows/ci.yml"
    local cicd
    cicd="$(_c2_detect_in "$dir" cicd)"
    assert_contains "$cicd" "GitHub Actions" "github actions"
    rm -rf "$dir"
}

test_database_postgres_env() {
    local dir="$FIX/db-env"
    mkdir -p "$dir"
    printf 'DATABASE_URL=postgresql://user:secret@localhost/db\n' >"$dir/.env.example"
    local db
    db="$(_c2_detect_in "$dir" database)"
    assert_contains "$db" "PostgreSQL" "postgres from env example"
    rm -rf "$dir"
}

test_false_positive_readme() {
    local dir="$FIX/readme-only"
    mkdir -p "$dir"
    printf '# Demo\n\nWe use React and Docker on AWS in docs only.\n' >"$dir/README.md"
    printf 'key: value\n' >"$dir/random.yaml"
    local fw infra cloud
    fw="$(_c2_detect_in "$dir" framework)"
    infra="$(_c2_detect_in "$dir" infrastructure)"
    cloud="$(_c2_detect_in "$dir" cloud)"
    assert_not_contains "$fw" "React" "no react from readme"
    assert_not_contains "$infra" "Docker" "no docker from readme"
    assert_not_contains "$cloud" "AWS" "no aws from readme"
    rm -rf "$dir"
}

test_fullstack_example() {
    local dir="$FIX/my-app"
    mkdir -p "$dir/.github/workflows" "$dir/prisma"
    printf '{"dependencies":{"react":"18","@prisma/client":"5"}}' >"$dir/package.json"
    printf 'lockfileVersion: 6\n' >"$dir/pnpm-lock.yaml"
    printf '{}' >"$dir/tsconfig.json"
    printf 'export default {}\n' >"$dir/vite.config.ts"
    printf 'FROM node\n' >"$dir/Dockerfile"
    printf 'services:\n  db:\n    image: postgres\n' >"$dir/compose.yml"
    printf 'POSTGRES_URL=postgresql://localhost/x\n' >"$dir/.env.example"
    printf 'name: deploy\non: push\n' >"$dir/.github/workflows/deploy.yml"
    touch "$dir/prisma/schema.prisma"

    local rt fw pm cicd db
    rt="$(_c2_detect_in "$dir" runtime)"
    fw="$(_c2_detect_in "$dir" framework)"
    pm="$(_c2_detect_in "$dir" package_manager)"
    cicd="$(_c2_detect_in "$dir" cicd)"
    db="$(_c2_detect_in "$dir" database)"
    assert_contains "$rt" "Node.js" "example runtime"
    assert_contains "$fw" "React" "example react"
    assert_ok "example pnpm" "$([[ "$pm" == pnpm ]] && echo 0 || echo 1)"
    assert_contains "$cicd" "GitHub Actions" "example cicd"
    assert_contains "$db" "PostgreSQL" "example db"
    rm -rf "$dir"
}

test_react_ts_vite_pnpm
test_next_express
test_python_fastapi
test_docker_compose_both
test_cicd_github
test_database_postgres_env
test_false_positive_readme
test_fullstack_example

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
