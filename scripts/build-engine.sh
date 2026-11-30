#!/usr/bin/env bash
set -euo pipefail

# Clone and build the pinned Project Maya fork (tag: glm53-dflash-opt-v1, commit 96d04e27).
# Tested on Linux with NVIDIA CUDA 13.1 and RTX PRO 6000 Blackwell (sm_120).

REPO_URL="https://github.com/Maxrio9/project-maya.git"
PINNED_REF="glm53-dflash-opt-v1"
PINNED_COMMIT="96d04e27381fb1c8c2f7e3b24c01a0a4f9b9ea96"

TARGET_DIR="./project-maya"
CUDA_ARCH="native"
JOBS="$(nproc 2>/dev/null || echo 16)"
CUDA_ROOT="${CUDAToolkit_ROOT:-}"
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: ./scripts/build-engine.sh [options]

Options:
  --dir PATH        Destination directory for the cloned Maya fork (default: ./project-maya)
  --cuda-arch ARCH  CMAKE_CUDA_ARCHITECTURES value (default: native; e.g. 120 for RTX 50/PRO 6000)
  --cuda-root PATH  CUDA toolkit root if nvcc is not on PATH (e.g. /usr/local/cuda-13.1)
  --jobs N          Parallel build jobs (default: nproc)
  --dry-run         Print commands without cloning or compiling
  -h, --help        Show this help text
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      TARGET_DIR="$2"
      shift 2
      ;;
    --cuda-arch)
      CUDA_ARCH="$2"
      shift 2
      ;;
    --cuda-root)
      CUDA_ROOT="$2"
      shift 2
      ;;
    --jobs)
      JOBS="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

# Auto-detect CUDA toolkit root if nvcc is not already in PATH.
if [[ -z "$CUDA_ROOT" ]] && ! command -v nvcc >/dev/null 2>&1; then
  for cand in /usr/local/cuda-13.1 /usr/local/cuda-13.0 /usr/local/cuda; do
    if [[ -x "$cand/bin/nvcc" ]]; then
      CUDA_ROOT="$cand"
      break
    fi
  done
fi

CMAKE_EXTRA=()
if command -v ninja >/dev/null 2>&1; then
  CMAKE_EXTRA+=(-G Ninja)
fi
if [[ -n "$CUDA_ROOT" ]]; then
  CMAKE_EXTRA+=(-DCUDAToolkit_ROOT="$CUDA_ROOT")
  if [[ -x "$CUDA_ROOT/bin/nvcc" ]]; then
    CMAKE_EXTRA+=(-DCMAKE_CUDA_COMPILER="$CUDA_ROOT/bin/nvcc")
  fi
fi

cat <<EOF
[build-engine] Repo:          $REPO_URL
[build-engine] Pinned ref:    $PINNED_REF ($PINNED_COMMIT)
[build-engine] Target dir:    $TARGET_DIR
[build-engine] CUDA arch:     $CUDA_ARCH
[build-engine] CUDA root:     ${CUDA_ROOT:-<from PATH>}
[build-engine] Build jobs:    $JOBS
EOF

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[dry-run] git clone --branch $PINNED_REF --depth 1 $REPO_URL $TARGET_DIR"
  echo "[dry-run] git -C $TARGET_DIR rev-parse HEAD  # must equal $PINNED_COMMIT"
  echo "[dry-run] cmake -S $TARGET_DIR -B $TARGET_DIR/build ${CMAKE_EXTRA[*]} -DCMAKE_BUILD_TYPE=Release -DMAYA_ENABLE_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=$CUDA_ARCH -DMAYA_BUILD_TESTS=OFF"
  echo "[dry-run] cmake --build $TARGET_DIR/build --target maya -j $JOBS"
  exit 0
fi

if [[ -d "$TARGET_DIR/.git" ]]; then
  echo "[build-engine] Updating existing checkout in $TARGET_DIR..."
  git -C "$TARGET_DIR" fetch --tags --depth 1 origin "$PINNED_REF"
  git -C "$TARGET_DIR" checkout -f "$PINNED_COMMIT"
else
  if [[ -e "$TARGET_DIR" ]]; then
    echo "Error: $TARGET_DIR exists and is not a git repo." >&2
    exit 1
  fi
  git clone --branch "$PINNED_REF" --depth 1 "$REPO_URL" "$TARGET_DIR"
fi

ACTUAL_COMMIT="$(git -C "$TARGET_DIR" rev-parse HEAD)"
if [[ "$ACTUAL_COMMIT" != "$PINNED_COMMIT" ]]; then
  echo "Error: expected commit $PINNED_COMMIT, got $ACTUAL_COMMIT" >&2
  exit 1
fi

cmake -S "$TARGET_DIR" -B "$TARGET_DIR/build" \
  "${CMAKE_EXTRA[@]}" \
  -DCMAKE_BUILD_TYPE=Release \
  -DMAYA_ENABLE_CUDA=ON \
  -DCMAKE_CUDA_ARCHITECTURES="$CUDA_ARCH" \
  -DMAYA_BUILD_TESTS=OFF

cmake --build "$TARGET_DIR/build" --target maya -j "$JOBS"

echo
echo "[build-engine] Built: $TARGET_DIR/build/maya"
echo "[build-engine] Note: If your checkout does not already have a Python .venv with Project Maya's dependencies,"
echo "[build-engine] run 'cd $TARGET_DIR && ./maya.sh --help' or install Maya's Python dependencies inside .venv."
