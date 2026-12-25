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
#   5. optionally publish it via c2_tags_push;
#   6. optionally create the GitHub release via c2_github_releases. Offered on a
#      terminal when gh is ready and the remote is GitHub. --yes alone never
#      publishes one; --draft asks for a draft explicitly.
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
  --draft     Also create a draft GitHub release (needs gh; notes are generated)
  -h, --help  Show this help

Examples:
  c2 workflow release
  c2 workflow release v1.3.0

Warnings:
  Requires a clean working tree. Nothing is pushed or published without
  asking. RELEASE_CHECK_COMMAND (if configured) runs first.
  With --yes the tag is pushed, but a GitHub release is only created with --draft.
HELP
}

# _c2_workflows_release_on_github REMOTE: is the host a GitHub one? Only the host
# counts, not a folder that happens to be called github. Both the configured address
# and the one after url.*.insteadOf are looked at.
_c2_workflows_release_on_github() {
    local url="" host_re='^([a-z+]+://)?([^/@]*@)?[^/:@]*github[^/:]*[:/]'
    for url in "$(git config --get "remote.$1.url")" "$(git remote get-url "$1" 2>/dev/null)"; do
        if [[ "$url" =~ $host_re ]]; then return 0; fi
    done
    return 1
}

# _c2_workflows_release_github VERSION REMOTE DRAFT: the GitHub release for a tag
# that has just been pushed.
_c2_workflows_release_github() {
    local version="$1" remote="$2" draft="$3" rc=0
    local -a opts=(--generate-notes)
    if [[ "$draft" == true ]]; then
        opts+=(--draft)
    else
        if c2_is_true "${ASSUME_YES:-false}" || ! c2_interaction_may_prompt; then return 0; fi
        c2_is_true "${GITHUB_ENABLED:-true}" || return 0
        _c2_workflows_release_on_github "$remote" || return 0
        c2_command_exists gh && gh auth status >/dev/null 2>&1 || return 0
        if ! c2_confirm "Also publish a GitHub release for $version? Everyone who can see the repository will see it." "N"; then
            c2_info "Later:  c2 github releases create $version --generate-notes"
            return 0
        fi
    fi
    c2_load_module github releases
    (export ASSUME_YES=true; c2_github_releases create "$version" "${opts[@]}") || rc=$?
    if ((rc != 0)); then
        c2_warn "The tag $version is published, but the GitHub release was not created."
        c2_warn "Retry with:  c2 github releases create $version ${opts[*]}"
    fi
    return "$rc"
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
        # Only plain vX.Y.Z: pre-releases and other tags do not count.
        latest="$(git tag --sort=-v:refname --list 'v*' 2>/dev/null |
            grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -n1 || true)"
        if [[ "$latest" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
            suggested="v${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((10#${BASH_REMATCH[3]} + 1))"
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
    if [[ "$draft" == true ]]; then
        c2_kv "GitHub" "draft release"
        # Find out now, not after the tag exists.
        [[ -n "$(git remote)" ]] || c2_die "$E_REPO_STATE" "--draft needs a GitHub remote, and there is no remote." \
            "" "Create one with:  c2 github repo create --push"
        if ! c2_is_dry_run; then c2_gh_require; fi
    fi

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
        c2_info "[dry-run] Would offer to publish $version to a remote$([[ "$draft" == true ]] && echo ', then create a draft GitHub release')."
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
            _c2_workflows_release_github "$version" "$remote" "$draft"
            return $?
        fi
        c2_warn "Tag $version was created locally, but publishing failed (see above)."
        c2_warn "Retry when ready:  c2 tag push $version $remote"
        return "$E_GIT"
    fi

    [[ "$draft" == false ]] || c2_warn "No GitHub release was created, because the tag is not published."
    c2_info "Tag $version created locally. Publish later with:  c2 tag push $version"
    c2_success "Release $version is tagged locally."
}
