#!/usr/bin/env bash
# ==============================================================================
# C2 — tags group | c2 tag create <name> [ref]  (local)
# Router: c2 tag create  ->  c2_tags_create
#
# Creates a tag on HEAD (or REF). Annotated (with a message) by default; a
# message is prompted when a terminal is available, otherwise -m or --lightweight
# is required. Refuses an invalid or duplicate name. Local only — publish with
# c2 tag push.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tags_create_help() {
    cat <<'HELP'
Usage:
  c2 tag create <name> [ref] [-m MSG] [--lightweight] [--sign]

Create a tag on HEAD or REF. Tags are annotated (with a message) by default.

Options:
  -m, --message MSG  Tag message
  -a, --annotate     With a message (the default)
  -l, --lightweight  Just a name, no message
  -s, --sign         GPG-signed tag
  -h, --help         Show this help

Examples:
  c2 tag create v1.2.0 -m "Release 1.2.0"
  c2 tag create v1.1.1 a1b2c3              # tag an older commit

Warnings:
  None. Publish with c2 tag push.
HELP
}

c2_tags_create() {
    local name="" ref="" msg="" have_msg=false lightweight=false sign=false

    _c2_tags_create_positional() {
        if [[ -z "$name" ]]; then name="$1"
        elif [[ -z "$ref" ]]; then ref="$1"
        else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 tag create --help"; fi
    }

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -m | --message) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "-m needs a message." "Run: c2 tag create --help"
                msg="$1"; have_msg=true; shift ;;
            -m*) msg="${1#-m}"; have_msg=true; shift ;;
            --message=*) msg="${1#--message=}"; have_msg=true; shift ;;
            --lightweight | -l) lightweight=true; shift ;;
            --sign | -s) sign=true; shift ;;
            -a | --annotate) shift ;; # already the default
            -h | --help) c2_tags_create_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do _c2_tags_create_positional "$1"; shift; done; break ;;
            -*) c2_die_unknown_option "$1" "c2 tag create --help" ;;
            *) _c2_tags_create_positional "$1"; shift ;;
        esac
    done

    [[ -n "$name" ]] || c2_die "$E_USAGE" "A tag name is required." \
        "Use: c2 tag create <name> [ref] -m \"message\""

    c2_require_repo
    c2_has_commits || c2_die "$E_REPO_STATE" "There are no commits to tag yet." \
        "" "Make a commit first:  c2 commit -m \"...\""

    if ! c2_is_valid_tag_name "$name"; then
        c2_die "$E_VALIDATION" "Invalid tag name: '$name'" \
            "" "Tag names follow the same rules as branches:" \
            "  no spaces or ~ ^ : ? * [ \\, no '..', not ending in '/' '.' or '.lock'" \
            "" "Example: v1.2.0"
    fi
    if git rev-parse -q --verify "refs/tags/$name" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "A tag named '$name' already exists." \
            "" "Remove it first:  c2 tag delete $name"
    fi
    if [[ -n "$ref" ]] && ! git rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "No such commit or ref: $ref"
    fi

    local -a gargs=(tag)
    if [[ "$sign" == true ]]; then gargs+=(-s)
    elif [[ "$lightweight" != true ]]; then gargs+=(-a); fi

    # Annotated and signed tags carry a message; lightweight tags do not.
    if [[ "$lightweight" != true ]]; then
        if [[ "$have_msg" != true ]]; then
            if c2_interaction_may_prompt; then
                c2_prompt msg "Tag message for $name" "" || true
            else
                c2_die "$E_USAGE" "An annotated tag needs a message." \
                    "" "Add one:                c2 tag create $name -m \"...\"" \
                    "Or make a lightweight tag:  c2 tag create $name --lightweight"
            fi
        fi
        if [[ -z "${msg//[[:space:]]/}" ]]; then
            c2_cancelled "No tag message; nothing was created."
        fi
        gargs+=(-m "$msg")
    fi

    gargs+=("$name")
    [[ -n "$ref" ]] && gargs+=("$ref")

    local kind="annotated"
    [[ "$lightweight" == true ]] && kind="lightweight"
    [[ "$sign" == true ]] && kind="signed"

    c2_section "Create tag"
    c2_kv "Tag" "$name"
    c2_kv "Type" "$kind"
    c2_kv "At" "${ref:-HEAD}"

    c2_git "${gargs[@]}"
    c2_is_dry_run || c2_success "Created tag '$name'.  Publish it with:  c2 tag push $name"
}
