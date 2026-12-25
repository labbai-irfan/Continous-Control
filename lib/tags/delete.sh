#!/usr/bin/env bash
# ==============================================================================
# C2 — tags group | c2 tag delete <name> [--remote[=REMOTE]]  (DESTRUCTIVE)
# Router: c2 tag delete  ->  c2_tags_delete
#
# Deletes a tag locally, and optionally on a remote. Always confirms first
# (c2_confirm_destructive). Deleting a published tag affects everyone who uses
# it. The single confirmation also authorizes the network delete; with no
# terminal pass --yes.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tags_delete_help() {
    cat <<'HELP'
Usage:
  c2 tag delete <name> [--remote | --remote=REMOTE]

Delete a tag locally and, with --remote, on the remote too.

Options:
  --remote          Also delete it on DEFAULT_REMOTE (origin)
  --remote=REMOTE   Also delete it on REMOTE
  -h, --help        Show this help

Examples:
  c2 tag delete v1.2.0
  c2 tag delete v1.2.0 --remote
  c2 tag delete v1.2.0 --remote=upstream

Warnings:
  DESTRUCTIVE: deleting a published tag breaks anyone who uses it. Asks first.
HELP
}

c2_tags_delete() {
    local name="" do_remote=false remote=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --remote) do_remote=true; shift ;;
            --remote=*) do_remote=true; remote="${1#--remote=}"; shift ;;
            -h | --help) c2_tags_delete_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$name" ]]; then name="$1"
                    else c2_die "$E_USAGE" "Delete one tag at a time: unexpected '$1'." "Run: c2 tag delete --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 tag delete --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                else c2_die "$E_USAGE" "Delete one tag at a time: unexpected '$1'." "Run: c2 tag delete --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$name" ]] || c2_die "$E_USAGE" "A tag name is required." "Use: c2 tag delete <name>"
    c2_require_repo
    git rev-parse -q --verify "refs/tags/$name" >/dev/null 2>&1 || \
        c2_die "$E_VALIDATION" "No such tag: $name" "" "List tags with:  c2 tag list"
    [[ "$do_remote" == true && -z "$remote" ]] && remote="${DEFAULT_REMOTE:-origin}"
    # Before anything is deleted: a mistyped remote must not cost the local tag.
    if [[ "$do_remote" == true ]] && ! git remote get-url "$remote" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "Unknown remote: $remote. Nothing was deleted." \
            "" "List remotes with:  c2 remote list"
    fi

    local sha=""
    sha="$(git rev-parse --short "refs/tags/$name" 2>/dev/null || true)"

    c2_section "Delete tag"
    c2_kv "Tag" "$name"
    [[ -n "$sha" ]] && c2_kv "Points at" "$sha"
    [[ "$do_remote" == true ]] && c2_kv "Also on remote" "$remote"

    local msg="Delete tag '$name' locally."
    [[ "$do_remote" == true ]] && msg="Delete tag '$name' locally AND on '$remote' (affects everyone who uses it)."
    c2_confirm_destructive "$msg" "$(c2_format_cmd git tag -d "$name")"

    if c2_is_dry_run; then
        if [[ "$do_remote" == true ]]; then
            c2_info "[dry-run] Would delete tag '$name' locally and on '$remote'."
        else
            c2_info "[dry-run] Would delete tag '$name'."
        fi
        return 0
    fi

    c2_git tag -d "$name"

    if [[ "$do_remote" != true ]]; then
        c2_success "Deleted tag '$name'.${sha:+  Recreate it with:  c2 tag create $name $sha}"
        return 0
    fi

    local rc=0
    c2_git_non_interactive push "$remote" ":refs/tags/$name" || rc=$?
    if ((rc == 0)); then
        c2_success "Deleted '$name' locally and on '$remote'.${sha:+  Recreate it with:  c2 tag create $name $sha}"
        return 0
    fi
    c2_warn "Deleted '$name' locally, but removing it from '$remote' failed (git exit $rc)."
    c2_warn "Check the remote URL, your network, and your access, then retry:  c2 tag delete $name --remote=$remote"
    return "$E_GIT"
}
