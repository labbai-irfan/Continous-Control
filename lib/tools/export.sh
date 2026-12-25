#!/usr/bin/env bash
# ==============================================================================
# C2 — tools group | c2 export  (the project as a zip or tar file)
# Router: c2 tools export / c2 export  ->  c2_tools_export
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tools_export_help() {
    cat <<'HELP'
Usage:
  c2 export <file.zip | file.tar.gz | file.tar> [REF]

Save the committed files of one version as a single file, without the Git history.
(Git: git archive)

Options:
  --prefix NAME  Put everything in a folder called NAME inside the file
  -h, --help     Show this help

Examples:
  c2 export project.zip
  c2 export app-1.0.zip v1.0.0 --prefix app-1.0

Warnings:
  Only committed files are included. Asks before it replaces an existing file.
HELP
}

c2_tools_export() {
    local prefix=""
    local -a words=()
    while (($# > 0)); do
        case "$1" in
            --prefix)
                (($# >= 2)) || c2_die "$E_USAGE" "--prefix needs a name." "Run: c2 export --help"
                prefix="$2"
                shift 2
                ;;
            --prefix=*) prefix="${1#--prefix=}"; shift ;;
            -h | --help) c2_tools_export_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 export --help" ;;
            *) words+=("$1"); shift ;;
        esac
    done
    local file="${words[0]:-}" ref="${words[1]:-HEAD}" format=""
    [[ -n "$file" ]] || c2_die "$E_USAGE" "Name the file to make." "Use: c2 export project.zip"
    ((${#words[@]} <= 2)) || c2_die "$E_USAGE" "Unexpected argument: ${words[2]}" "Run: c2 export --help"
    case "$file" in
        *.zip) format=zip ;;
        *.tar.gz | *.tgz) format=tar.gz ;;
        *.tar) format=tar ;;
        *) c2_die "$E_USAGE" "The name must end in .zip, .tar.gz, .tgz or .tar: $file" ;;
    esac

    c2_require_repo
    c2_require_commits
    c2_require_ref_arg commit "$ref"
    git rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such branch, tag or commit: $ref"
    if [[ -d "$file" ]]; then c2_die "$E_VALIDATION" "This is a folder: $file"; fi
    if [[ ! -d "$(dirname -- "$file")" ]]; then
        c2_die "$E_VALIDATION" "This folder does not exist: $(dirname -- "$file")"
    fi
    if [[ -e "$file" ]]; then
        c2_confirm_destructive "$file already exists and is replaced." "$(c2_format_cmd git archive -o "$file" "$ref")"
    fi

    local -a gargs=(archive "--format=$format" "--output=$file")
    if [[ -n "$prefix" ]]; then gargs+=("--prefix=${prefix%/}/"); fi
    c2_git "${gargs[@]}" "$ref"
    if c2_is_dry_run; then return 0; fi
    c2_success "Saved $(git rev-parse --short "$ref^{commit}") as $file."
}
