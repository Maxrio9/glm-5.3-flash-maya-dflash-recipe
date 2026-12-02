#!/usr/bin/env bash
set -euo pipefail

# Launch Project Maya with the GLM-5.3-Flash EXL3 + DFlash2 optimization environment flags.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$REPO_ROOT/configs/recipe.env"

MAYA_DIR="${MAYA_DIR:-./project-maya}"
CONFIG_PATH="${MAYA_CONFIG:-}"
PORT="${PORT:-8080}"
PYTHON_BIN="${PYTHON_BIN:-}"
PROFILE="${MAYA_RECIPE_PROFILE:-single}"
CPU_LANE=""
RAM_RESIDENT_OVERRIDE=""
DRY_RUN=0
EXTRA_ARGS=()

usage() {
  cat <<'EOF'
Usage: ./scripts/start.sh --config PATH [options] [-- extra maya.py args]

Options:
  --config PATH       Path to Maya server config JSON (required; see configs/maya-config*.example.json)
  --profile NAME      Optimization profile: single (default, 9/9 lossless),
                      concur (--parallel 8 + DFlash2 + lossless balanced prefill),
                      concur-amx (concur + opt-in Intel AMX-BF16 on Xeon; pair with --cpu-lane 28),
                      prefill-fast (opt-in TF32/BF16 Tensor Core prefill up to 4.72K tok/s)
  --maya-dir PATH     Path to built project-maya fork checkout (default: ./project-maya)
  --python PATH       Python interpreter to use (default: <maya-dir>/.venv/bin/python or python3)
  --port PORT         HTTP API port (default: 8080)
  --cpu-lane N        Set MAYA_GLM_CPU_LANE=N (e.g. 52 AVX-512 / 28 AMX on 28c/56t Xeon; default: auto)
  --no-ram-resident   Set MAYA_GLM_RAM_RESIDENT=0 (required if host RAM cannot pin all non-VRAM experts)
  --dry-run           Print effective environment and command without starting the server
  -h, --help          Show this help text
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config)
      CONFIG_PATH="$2"
      shift 2
      ;;
    --profile)
      PROFILE="$2"
      shift 2
      ;;
    --maya-dir)
      MAYA_DIR="$2"
      shift 2
      ;;
    --python)
      PYTHON_BIN="$2"
      shift 2
      ;;
    --port)
      PORT="$2"
      shift 2
      ;;
    --cpu-lane)
      CPU_LANE="$2"
      shift 2
      ;;
    --no-ram-resident)
      RAM_RESIDENT_OVERRIDE="0"
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --)
      shift
      EXTRA_ARGS+=("$@")
      break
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

case "$PROFILE" in
  single)
    ENV_FILE="$REPO_ROOT/configs/recipe.env"
    ;;
  concur)
    ENV_FILE="$REPO_ROOT/configs/recipe-concur.env"
    ;;
  concur-amx)
    ENV_FILE="$REPO_ROOT/configs/recipe-concur.env"
    ;;
  prefill-fast)
    ENV_FILE="$REPO_ROOT/configs/recipe-prefill-optin.env"
    ;;
  *)
    echo "Error: unknown --profile '$PROFILE' (expected: single, concur, concur-amx, prefill-fast)" >&2
    exit 1
    ;;
esac

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Error: missing $ENV_FILE" >&2
  exit 1
fi

# shellcheck source=../configs/recipe.env
source "$ENV_FILE"

if [[ "$PROFILE" == "concur-amx" ]]; then
  export MAYA_EXL3_CPU_AMX=1
  if [[ -z "$CPU_LANE" && -z "${MAYA_GLM_CPU_LANE:-}" ]]; then
    echo "[start] Note: concur-amx enabled MAYA_EXL3_CPU_AMX=1; on 28c Xeon pair with '--cpu-lane 28' (physical cores) for best throughput." >&2
  fi
fi

if [[ -n "$CPU_LANE" ]]; then
  export MAYA_GLM_CPU_LANE="$CPU_LANE"
fi
if [[ -n "$RAM_RESIDENT_OVERRIDE" ]]; then
  export MAYA_GLM_RAM_RESIDENT="$RAM_RESIDENT_OVERRIDE"
fi

if [[ -z "$PYTHON_BIN" ]]; then
  if [[ -x "$MAYA_DIR/.venv/bin/python" ]]; then
    PYTHON_BIN="$MAYA_DIR/.venv/bin/python"
  else
    PYTHON_BIN="$(command -v python3 || echo python3)"
  fi
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[dry-run] MAYA_DIR=$MAYA_DIR"
  echo "[dry-run] PYTHON_BIN=$PYTHON_BIN"
  echo "[dry-run] CONFIG_PATH=${CONFIG_PATH:-<not set>}"
  echo "[dry-run] Active MAYA_* environment:"
  env | grep -E '^(MAYA_GLM_|MAYA_EXL3_)' | sort
  echo "[dry-run] Command:"
  echo "  $PYTHON_BIN $MAYA_DIR/maya.py --config ${CONFIG_PATH:-<your-config.json>} --port $PORT ${EXTRA_ARGS[*]}"
  exit 0
fi

if [[ -z "$CONFIG_PATH" ]]; then
  echo "Error: --config PATH is required (see configs/maya-config.example.json)." >&2
  exit 1
fi
if [[ ! -f "$CONFIG_PATH" ]]; then
  echo "Error: config file not found: $CONFIG_PATH" >&2
  exit 1
fi
if [[ ! -x "$MAYA_DIR/build/maya" ]]; then
  echo "Error: $MAYA_DIR/build/maya not found or not executable. Run ./scripts/build-engine.sh first." >&2
  exit 1
fi

cd "$MAYA_DIR"
exec "$PYTHON_BIN" "$MAYA_DIR/maya.py" --config "$CONFIG_PATH" --port "$PORT" "${EXTRA_ARGS[@]}"
