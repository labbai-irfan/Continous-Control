#!/usr/bin/env bash
# C2_TEST_SKIP — planned; no assertions yet.
exit 0
# ==============================================================================
# C2 - tests/github/test_github.sh
#
# Uses tests/helpers.sh (temporary sandbox only).
#
# TODO test cases:
#   - gh missing from PATH -> exit 3 with install hints
#   - routing: "github pr --help" reaches github/pull-request help (no network)
#   - integration tests (real GitHub account) only when RUN_INTEGRATION=1
#   - workflow routing: workflow --help, workflow feature --help, unknown command -> 2
#   - --dry-run workflow cleanup changes nothing (compare git for-each-ref before/after)
# ==============================================================================
