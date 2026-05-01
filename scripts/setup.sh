#!/usr/bin/env bash
# setup.sh — one-shot setup for the esp-embeddedproto component.
#
# 1. Initialises the EmbeddedProto git submodule.
# 2. Installs the generator Python package (pip install -e), which also
#    compiles embedded_proto_options_pb2.py via protoc.
#
# Usage:
#   bash scripts/setup.sh [--python <python-executable>]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMPONENT_DIR="$(dirname "$SCRIPT_DIR")"
EMBEDDEDPROTO_DIR="${COMPONENT_DIR}/EmbeddedProto"
GENERATOR_DIR="${EMBEDDEDPROTO_DIR}/generator"

# ---- Colours ----------------------------------------------------------------
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
info()  { echo -e "${GREEN}[setup]${NC} $*"; }
warn()  { echo -e "${YELLOW}[setup]${NC} $*"; }
error() { echo -e "${RED}[setup]${NC} $*" >&2; exit 1; }

# ---- Parse arguments --------------------------------------------------------
PYTHON="python3"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --python) PYTHON="$2"; shift 2 ;;
        *) error "Unknown argument: $1" ;;
    esac
done

# ---- Check protoc (needed by setup.py to generate _pb2.py) ------------------
if ! command -v protoc &>/dev/null; then
    error "protoc is required before running setup.\n" \
          "  macOS : brew install protobuf\n" \
          "  Ubuntu: sudo apt install -y protobuf-compiler"
fi
info "protoc: $(protoc --version)"

# ---- Submodule --------------------------------------------------------------
if [[ ! -f "${EMBEDDEDPROTO_DIR}/src/MessageInterface.h" ]]; then
    info "Initialising EmbeddedProto submodule…"
    git -C "${COMPONENT_DIR}" submodule update --init --recursive
else
    info "EmbeddedProto submodule already present."
fi

# ---- Install generator Python package ---------------------------------------
# This runs setup.py which calls protoc to build embedded_proto_options_pb2.py,
# then installs the package (including the protoc-gen-eams entry-point script).
info "Installing EmbeddedProto generator (pip install -e)…"
"${PYTHON}" -m pip install -e "${GENERATOR_DIR}"

# ---- Verify -----------------------------------------------------------------
if command -v protoc-gen-eams &>/dev/null; then
    info "protoc-gen-eams installed at: $(command -v protoc-gen-eams)"
else
    warn "protoc-gen-eams not found on PATH after install."
    warn "You may need to add your pip bin directory to PATH:"
    warn "  export PATH=\"\$(\${PYTHON} -m site --user-base)/bin:\$PATH\""
fi

info "Setup complete."
