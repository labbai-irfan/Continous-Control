#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows | c2 workflow release [version]  (also: c2 release)
# Router: c2_workflows_release
#
# Prepares a release by composing existing operations (no git reimplemented):
#   1. require a clean working tree and at least one commit;
#   2. decide the version (argument, or a suggested bump prompted on a TTY);
#   3. run RELEASE_CHECK_COMMAND if configured — shown and CONFIRMED first,
#      because it is an arbitrary shell command;
#   4. create an annotated tag via c2_tags_create;
#   5. optionally publish it via c2_tags_push.
# The GitHub release step is intentionally not built yet (the github group is a
# skeleton); --draft is accepted but has no effect until it ships.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_workflows_release_help() {
    cat <<'HELP'
Usage:
  c2 workflow release [version] [--draft]

Prepare a release: checks, version suggestion, annotated tag, optional
push and optional GitHub release.

Options:
  --draft     Create the GitHub release as a draft
  -h, --help  Show this help

Examples:
  c2 workflow release
  c2 workflow release v1.3.0

Warnings:
  Requires a clean working tree. Nothing is pushed or published without
  asking. RELEASE_CHECK_COMMAND (if configured) runs first.
HELP
}

c2_workflows_release() {
    local version="" draft=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --draft) draft=true; shift ;;
            -h | --help) c2_workflows_release_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { version="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 workflow release --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 workflow release --help" ;;
            *)
                if [[ -z "$version" ]]; then version="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 workflow release --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    c2_require_no_operation
    c2_has_commits || c2_die "$E_REPO_STATE" "There are no commits to release yet." \
        "" "Make a commit first:  c2 commit -m \"...\""

    if [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
        c2_die "$E_REPO_STATE" "Your working tree has uncommitted changes." \
            "" "A release tags a clean commit. Commit or set aside your changes first:" \
            "  c2 save -m \"...\"   |   c2 stash create"
    fi

    # Decide the version.
    if [[ -z "$version" ]]; then
        local latest="" suggested=""
        latest="$(git tag --sort=-v:refname --list 'v*' 2>/dev/null | head -n1 || true)"
        if [[ "$latest" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
            suggested="v${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))"
        else
            suggested="v0.1.0"
        fi
        if c2_interaction_may_prompt; then
            [[ -n "$latest" ]] && c2_info "Latest tag: $latest"
            c2_prompt version "New version" "$suggested" || true
            [[ -n "$version" ]] || version="$suggested"
        else
            c2_die "$E_USAGE" "Name the version to release." "" "Example:  c2 workflow release $suggested"
        fi
    fi

    c2_is_valid_tag_name "$version" ||
        c2_die "$E_VALIDATION" "Invalid version/tag name: '$version'" "" "Example: v1.3.0"
    if git rev-parse -q --verify "refs/tags/$version" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "A tag named '$version' already exists." \
            "" "Pick another version, or remove it:  c2 tag delete $version"
    fi

    c2_section "Release"
    c2_kv "Version" "$version"
    c2_kv "Commit" "$(git rev-parse --short HEAD 2>/dev/null || true)"
    [[ "$draft" == true ]] && c2_warn "GitHub releases are not built in this version; --draft has no effect yet."

    # Optional configured check — shown and confirmed because it is an arbitrary
    # shell command (from the user's C2 settings, never the project's .c2/config).
    if [[ -n "${RELEASE_CHECK_COMMAND:-}" ]]; then
        c2_section "Release check"
        c2_kv "Command" "$RELEASE_CHECK_COMMAND"
        if c2_is_dry_run; then
            c2_info "[dry-run] Would run the release check."
        elif c2_confirm "Run this configured release check now?" "Y"; then
            local crc=0
            bash -c "$RELEASE_CHECK_COMMAND" || crc=$?
            ((crc == 0)) || c2_die "$E_VALIDATION" "Release check failed (exit $crc); nothing was tagged."
        else
            c2_cancelled "Release cancelled before the check; nothing was tagged."
        fi
    fi

    # Create the annotated tag (reuse the real operation).
    c2_load_module tags create
    c2_tags_create "$version" -m "Release $version"

    # Offer to publish. Skip the whole step under dry-run (nothing was tagged).
    if c2_is_dry_run; then
        c2_info "[dry-run] Would offer to publish $version to a remote."
        return 0
    fi

    if [[ -z "$(git remote)" ]]; then
        c2_info "No remote configured; tag $version is local. Add one with:  c2 remote add origin <url>"
        c2_success "Release $version is tagged locally."
        return 0
    fi

    local remote="${DEFAULT_REMOTE:-origin}"
    git remote get-url "$remote" >/dev/null 2>&1 || remote="$(git remote | head -n1)"
    if c2_confirm "Publish tag $version to $remote now?" "Y"; then
        c2_load_module tags push
        local prc=0
        (export ASSUME_YES=true; c2_tags_push "$version" "$remote") || prc=$?
        if ((prc == 0)); then
            c2_success "Released $version and published it to $remote."
            return 0
        fi
        c2_warn "Tag $version was created locally, but publishing failed (see above)."
        c2_warn "Retry when ready:  c2 tag push $version $remote"
        return "$E_GIT"
    fi

    c2_info "Tag $version created locally. Publish later with:  c2 tag push $version"
    c2_success "Release $version is tagged locally."
}
