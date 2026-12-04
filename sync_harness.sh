#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HARNESS_DIR="$SCRIPT_DIR/harness"

usage() {
    cat <<'EOF'
Usage: sync_harness.sh <target_dir> [--chapter N.M] [--dry-run]

Copy or update the book's FPGA project harness in <target_dir> while preserving
any files and directories not managed by harness/ (such as custom RTL,
projects, testbenches, .git/, and build/).

Options:
  -c, --chapter N.M   Also copy Chapter N.M's tb_*.v files into <target_dir>/sim/
  -n, --dry-run       Print what would be copied without modifying the filesystem
  -h, --help          Show this help message and exit
EOF
}

TARGET=""
CHAPTER=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        -c|--chapter)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "Error: $1 requires a chapter number (e.g. 0.3)" >&2
                exit 1
            fi
            CHAPTER="$2"
            shift 2
            ;;
        -n|--dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Error: unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
        *)
            if [[ -n "$TARGET" ]]; then
                echo "Error: unexpected positional argument '$1'" >&2
                usage >&2
                exit 1
            fi
            TARGET="$1"
            shift
            ;;
    esac
done

if [[ -z "$TARGET" ]]; then
    echo "Error: target directory is required" >&2
    usage >&2
    exit 1
fi

if [[ ! -d "$HARNESS_DIR" ]]; then
    echo "Error: harness directory not found: $HARNESS_DIR" >&2
    exit 1
fi

if [[ -e "$TARGET" && ! -d "$TARGET" ]]; then
    echo "Error: target exists and is not a directory: $TARGET" >&2
    exit 1
fi

copy_file() {
    local src="$1"
    local dst="$2"
    if [[ "$DRY_RUN" -eq 0 ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -p "$src" "$dst"
    fi
}

# Copy harness files (excluding projects/* except projects/_template) while preserving any unmanaged files in TARGET
harness_count=0
while IFS= read -r -d '' src; do
    rel="${src#"$HARNESS_DIR"/}"
    case "$rel" in
        projects/_template/*) ;;
        projects/*) continue ;;
    esac
    dst="$TARGET/$rel"
    if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[dry-run] harness: $rel"
    fi
    copy_file "$src" "$dst"
    harness_count=$((harness_count + 1))
done < <(find "$HARNESS_DIR" -type f -print0 | LC_ALL=C sort -z)

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] Would copy $harness_count harness file(s) to $TARGET"
else
    TARGET_ABS="$(cd "$TARGET" && pwd)"
    echo "Copied $harness_count harness file(s) to $TARGET_ABS"
fi

# Optionally copy chapter tb_*.v files into TARGET/sim/
if [[ -n "$CHAPTER" ]]; then
    matches=()
    while IFS= read -r -d '' dir; do
        matches+=("$dir")
    done < <(find "$SCRIPT_DIR" -maxdepth 1 -type d -name "Chapter ${CHAPTER} - *" -print0 | LC_ALL=C sort -z)

    if [[ "${#matches[@]}" -eq 0 ]]; then
        echo "Error: no chapter directory found for '$CHAPTER'" >&2
        exit 1
    elif [[ "${#matches[@]}" -gt 1 ]]; then
        echo "Error: multiple chapter directories match '$CHAPTER'" >&2
        exit 1
    fi

    chapter_dir="${matches[0]}"
    chapter_name="$(basename "$chapter_dir")"
    sim_dir="$TARGET/sim"

    tb_names=()
    while IFS= read -r -d '' tb; do
        tb_name="$(basename "$tb")"
        dst="$sim_dir/$tb_name"
        if [[ "$DRY_RUN" -eq 1 ]]; then
            echo "[dry-run] sim/$tb_name <- $chapter_name/$tb_name"
        fi
        copy_file "$tb" "$dst"
        tb_names+=("$tb_name")
    done < <(find "$chapter_dir" -maxdepth 1 -type f -name 'tb_*.v' -print0 | LC_ALL=C sort -z)

    if [[ "${#tb_names[@]}" -gt 0 ]]; then
        joined="$(IFS=', '; echo "${tb_names[*]}")"
        if [[ "$DRY_RUN" -eq 1 ]]; then
            echo "[dry-run] Would copy ${#tb_names[@]} testbench(es) from '$chapter_name' to $sim_dir: $joined"
        else
            echo "Copied ${#tb_names[@]} testbench(es) from '$chapter_name' to $TARGET_ABS/sim: $joined"
        fi
    else
        echo "No tb_*.v files found in '$chapter_name'"
    fi
fi
