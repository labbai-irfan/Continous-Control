#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | c2 github releases [list | view | create]
# Router: c2 github releases [list | view | create]  ->  c2_github_releases
#
# A layer over `gh release`. create always passes --verify-tag: without it gh would
# create a missing tag by itself, on the default branch. Also used by c2 release.
#
# Exit codes: 0; 2 usage, or a change without a terminal and --yes; 3 gh missing;
# 6 not logged in, or gh failed; 7 declined; 8 not a repository, or wrong state.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module github common

c2_github_releases_help() {
    cat <<'HELP'
Usage:
  c2 github releases [list]
  c2 github releases view <TAG>
  c2 github releases create <TAG> [--notes TEXT] [--draft] [--prerelease] [--generate-notes]

List, view and create GitHub releases.

Options:
  --notes TEXT      Release notes
  --generate-notes  Let GitHub write notes from merged pull requests
  --draft           Save as a draft
  --prerelease      Mark as a pre-release
  -h, --help        Show this help

Examples:
  c2 github releases
  c2 github releases create v1.2.0 --generate-notes
  c2 github releases view v1.2.0

Warnings:
  Requires gh. create publishes a release (public for public repositories);
  the tag must be pushed first. Asks first.
HELP
}

c2_github_releases() {
    local action="" tag="" notes="" have_notes=false generate=false draft=false pre=false create_opt=""
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_github_releases_help; return 0 ;;
            --notes)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 github releases --help"
                notes="$2"
                have_notes=true
                create_opt="$1"
                shift 2
                ;;
            --generate-notes) generate=true; create_opt="$1"; shift ;;
            --draft) draft=true; create_opt="$1"; shift ;;
            --prerelease) pre=true; create_opt="$1"; shift ;;
            -*) c2_die_unknown_option "$1" "c2 github releases --help" ;;
            *)
                if [[ -z "$action" ]]; then action="$1"
                elif [[ -z "$tag" && "$action" != list ]]; then tag="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 github releases --help"; fi
                shift
                ;;
        esac
    done
    case "${action:=list}" in
        list) ;;
        view | create)
            [[ -n "$tag" ]] || c2_die "$E_USAGE" "Which tag?" "Example: c2 github releases $action v1.2.0"
            c2_is_valid_tag_name "$tag" || c2_die "$E_USAGE" "Not a valid tag name: $tag"
            ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "Use: list, view or create" ;;
    esac
    if [[ -n "$create_opt" && "$action" != create ]]; then
        c2_die "$E_USAGE" "$create_opt only works with: c2 github releases create"
    fi

    c2_require_repo
    case "$action" in
        list) _c2_github_show release list; return 0 ;;
        view) _c2_github_show release view "$tag"; return 0 ;;
    esac

    _c2_github_ready "c2 --yes github releases create $tag"
    local -a gargs=(release create "$tag" --verify-tag --title "$tag")
    if [[ "$generate" == true ]]; then gargs+=(--generate-notes); fi
    # gh needs notes, even empty ones, unless GitHub writes them.
    if [[ "$have_notes" == true || "$generate" == false ]]; then gargs+=(--notes "$notes"); fi
    if [[ "$draft" == true ]]; then gargs+=(--draft); fi
    if [[ "$pre" == true ]]; then gargs+=(--prerelease); fi

    c2_section "New GitHub release"
    c2_kv "Tag" "$tag (must already be on GitHub: c2 tag push $tag)"
    c2_kv "Draft" "$([[ "$draft" == true ]] && echo 'yes, only visible to maintainers' || echo no)"
    if [[ "$draft" == true ]]; then
        _c2_github_change "Create this draft release on GitHub?" "Y" "${gargs[@]}"
    else
        _c2_github_change "Publish this release on GitHub now? Everyone who can see the repository will see it." "N" "${gargs[@]}"
    fi
    if ! c2_is_dry_run; then c2_success "$([[ "$draft" == true ]] && echo 'Draft release created' || echo 'Release published'): $tag"; fi
}
