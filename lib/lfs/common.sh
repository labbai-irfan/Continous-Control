#!/usr/bin/env bash
# ==============================================================================
# C2 — lfs group | shared helpers (a library, not a command)
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

_c2_lfs_require() {
    git lfs version >/dev/null 2>&1 ||
        c2_die "$E_DEPENDENCY" "Git LFS (git-lfs) is not installed." \
            "" "  macOS:              brew install git-lfs" \
            "  Debian/Ubuntu/WSL:  sudo apt install git-lfs" \
            "  Arch:               sudo pacman -S git-lfs" \
            "  Windows:            comes with Git for Windows, or: winget install GitHub.GitLFS" \
            "" "Then run:  c2 lfs install"
}

# Without the filter, git add silently stores the full file in Git.
_c2_lfs_is_set_up() { [[ -n "$(git config --get filter.lfs.clean)" ]]; }

# Is there a pre-push hook that does not upload LFS files? Git LFS does not
# replace a hook that it did not write.
_c2_lfs_hook_in_the_way() {
    local hook=""
    hook="$(git rev-parse --git-path hooks/pre-push)"
    [[ -f "$hook" ]] && ! grep -q 'git lfs pre-push' "$hook"
}

_c2_lfs_warn_hook() {
    c2_warn "This repository's pre-push hook does not upload LFS files, so a push would leave them out."
    c2_warn "If it is C2's hook, update it:  c2 hooks install pre-push"
    c2_warn "Otherwise upload them before each push:  c2 lfs sync --push"
}
