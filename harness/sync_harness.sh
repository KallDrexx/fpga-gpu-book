#!/usr/bin/env bash
set -euo pipefail

TARGET_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    cat <<'EOF'
Usage: sync_harness.sh <source_dir> [--chapter N.M] [--dry-run]

Copy or update the book's FPGA project harness from <source_dir> (the
fpga-gpu-book repository) into this repository while preserving any files and
directories not managed by harness/ (such as custom RTL, projects, testbenches,
.git/, and build/).

Options:
  -c, --chapter N.M   Also copy Chapter N.M's tb_*.v into sim/ and ref_*.py into sim/py/
  -n, --dry-run       Print what would be copied without modifying the filesystem
  -h, --help          Show this help message and exit
EOF
}

SOURCE=""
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
            if [[ -n "$SOURCE" ]]; then
                echo "Error: unexpected positional argument '$1'" >&2
                usage >&2
                exit 1
            fi
            SOURCE="$1"
            shift
            ;;
    esac
done

if [[ -z "$SOURCE" ]]; then
    echo "Error: source directory is required" >&2
    usage >&2
    exit 1
fi

if [[ ! -d "$SOURCE" ]]; then
    echo "Error: source directory not found: $SOURCE" >&2
    exit 1
fi

SOURCE_ABS="$(cd "$SOURCE" && pwd)"
HARNESS_DIR="$SOURCE_ABS/harness"

if [[ ! -d "$HARNESS_DIR" ]]; then
    echo "Error: harness directory not found in source: $HARNESS_DIR" >&2
    exit 1
fi

if [[ "$TARGET_DIR" == "$HARNESS_DIR" ]]; then
    echo "Error: target directory cannot be the source harness directory itself: $TARGET_DIR" >&2
    exit 1
fi

copy_file() {
    local src="$1"
    local dst="$2"
    if [[ "$DRY_RUN" -eq 0 ]]; then
        local dst_dir tmp
        dst_dir="$(dirname "$dst")"
        mkdir -p "$dst_dir"
        tmp="$(mktemp "$dst_dir/.sync_harness.XXXXXX")"
        cp -p "$src" "$tmp"
        mv -f "$tmp" "$dst"
    fi
}

# Copy harness files (excluding projects/* except projects/_template) while preserving any unmanaged files in TARGET_DIR
harness_count=0
while IFS= read -r -d '' src; do
    rel="${src#"$HARNESS_DIR"/}"
    case "$rel" in
        projects/_template/*) ;;
        projects/*) continue ;;
    esac
    dst="$TARGET_DIR/$rel"
    if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[dry-run] harness: $rel"
    fi
    copy_file "$src" "$dst"
    harness_count=$((harness_count + 1))
done < <(find "$HARNESS_DIR" -type f -print0 | LC_ALL=C sort -z)

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] Would copy $harness_count harness file(s) from $SOURCE_ABS to $TARGET_DIR"
else
    echo "Copied $harness_count harness file(s) from $SOURCE_ABS to $TARGET_DIR"
fi

# Always copy Chapter 1.2 frame-dump harness files so `make frame` and `frame_dump` work out of the box
frame_dir="$SOURCE_ABS/Chapter 1.2 - Frame-Dump Harness"
for pair in "frame.mk:frame.mk" "frame_dump.v:sim/frame_dump.v" "ppm.py:sim/py/ppm.py" "compare.py:sim/py/compare.py"; do
    src_name="${pair%%:*}"
    dst_rel="${pair#*:}"
    src="$frame_dir/$src_name"
    dst="$TARGET_DIR/$dst_rel"
    if [[ ! -f "$src" ]]; then
        echo "Error: required Chapter 1.2 file not found: $src" >&2
        exit 1
    fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[dry-run] $dst_rel <- Chapter 1.2 - Frame-Dump Harness/$src_name"
    fi
    copy_file "$src" "$dst"
done

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] Would copy frame harness files (frame.mk, sim/frame_dump.v, sim/py/ppm.py, sim/py/compare.py) from $SOURCE_ABS to $TARGET_DIR"
else
    echo "Copied frame harness files (frame.mk, sim/frame_dump.v, sim/py/ppm.py, sim/py/compare.py) from $SOURCE_ABS to $TARGET_DIR"
fi

# Optionally copy chapter tb_*.v files into TARGET_DIR/sim/
if [[ -n "$CHAPTER" ]]; then
    matches=()
    while IFS= read -r -d '' dir; do
        matches+=("$dir")
    done < <(find "$SOURCE_ABS" -maxdepth 1 -type d -name "Chapter ${CHAPTER} - *" -print0 | LC_ALL=C sort -z)

    if [[ "${#matches[@]}" -eq 0 ]]; then
        echo "Error: no chapter directory found for '$CHAPTER'" >&2
        exit 1
    elif [[ "${#matches[@]}" -gt 1 ]]; then
        echo "Error: multiple chapter directories match '$CHAPTER'" >&2
        exit 1
    fi

    chapter_dir="${matches[0]}"
    chapter_name="$(basename "$chapter_dir")"
    sim_dir="$TARGET_DIR/sim"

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
            echo "Copied ${#tb_names[@]} testbench(es) from '$chapter_name' to $TARGET_DIR/sim: $joined"
        fi
    else
        echo "No tb_*.v files found in '$chapter_name'"
    fi

    py_dir="$TARGET_DIR/sim/py"
    ref_names=()
    while IFS= read -r -d '' ref; do
        ref_name="$(basename "$ref")"
        dst="$py_dir/$ref_name"
        if [[ "$DRY_RUN" -eq 1 ]]; then
            echo "[dry-run] sim/py/$ref_name <- $chapter_name/$ref_name"
        fi
        copy_file "$ref" "$dst"
        ref_names+=("$ref_name")
    done < <(find "$chapter_dir" -maxdepth 1 -type f -name 'ref_*.py' -print0 | LC_ALL=C sort -z)

    if [[ "${#ref_names[@]}" -gt 0 ]]; then
        joined="$(IFS=', '; echo "${ref_names[*]}")"
        if [[ "$DRY_RUN" -eq 1 ]]; then
            echo "[dry-run] Would copy ${#ref_names[@]} reference script(s) from '$chapter_name' to $py_dir: $joined"
        else
            echo "Copied ${#ref_names[@]} reference script(s) from '$chapter_name' to $TARGET_DIR/sim/py: $joined"
        fi
    else
        echo "No ref_*.py files found in '$chapter_name'"
    fi
fi
