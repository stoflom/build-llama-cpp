#!/bin/bash

# ==============================================================================
# Script: build_llamacpp.sh
# Purpose: Build llama.cpp with HIP or Vulkan support.
# Dependencies: Requires ROCm/HIP or Vulkan platform and internet access for git.
# Usage: ./build_llamacpp.sh [OPTIONS] [hip|vulkan]
# Options:
#   -h, --help    Show this help message and exit
#   -o, --output  Set output directory (default: llama.cpp/build)
#   -k, --no-pull Skip git fetch/pull and build the existing source as-is
# ==============================================================================

set -euo pipefail

# Default options
GPU_BACKEND="vulkan"
NO_PULL=false

# -----------------------------------------------------------------------------
# Print Help Message
# -----------------------------------------------------------------------------
show_help() {
    cat << 'EOF'
Usage: build_llamacpp.sh [OPTIONS] [BACKEND]

Build llama.cpp with GPU acceleration support.

Arguments:
  BACKEND     Build backend to use (default: vulkan)
               hip      - Build with ROCm/HIP support
               vulkan   - Build with Vulkan support

Options:
  -h, --help              Show this help message and exit
  -o, --output DIR        Set the build output directory
                          (default: ./llama.cpp/build)
  -k, --no-pull           Skip git fetch/pull and recompile the existing
                          source as-is (no update to latest master)

Examples:
  # Build with Vulkan, output to ./llama.cpp/build
  ./build_llamacpp.sh

  # Build with HIP/ROCm
  ./build_llamacpp.sh hip

  # Output in ./llama.cpp/build-vulkan
  ./build_llamacpp.sh -o build-vulkan

Source Code:
  llama.cpp is cloned automatically if not present in ./llama.cpp,
  then always updated to the latest master before building.

Dependencies:
  See ./llama.cpp/README.md
EOF
}

# Parse command-line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            show_help
            exit 0
            ;;

        -o|--output)
            BUILD_DIR="$2"
            shift 2
            ;;
        -k|--no-pull)
            NO_PULL=true
            shift
            ;;
        hip|vulkan)
            GPU_BACKEND="$1"
            shift
            ;;
        *)
            echo "Error: Unknown option '$1'" >&2
            echo "Use --help for usage information." >&2
            exit 1
            ;;
    esac
done

# Set main directory and source directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
MAIN_DIR="$SCRIPT_DIR"
SOURCE_DIR="${MAIN_DIR}/llama.cpp"

# Default build directory if not specified
BUILD_DIR="${BUILD_DIR:-${MAIN_DIR}/llama.cpp/build}"

# CMake options based on backend
if [[ "$GPU_BACKEND" == "vulkan" ]]; then
	CMAKE_OPTIONS=(
		-DGGML_VULKAN=ON
	)
	echo "Configuring build for Vulkan..."
elif [[ "$GPU_BACKEND" == "hip" ]]; then
	# gfx1103 = AMD 780M
	CMAKE_OPTIONS=(
		-DGGML_HIP=ON
		-DAMDGPU_TARGETS=gfx1103
		-DCMAKE_CXX_FLAGS="-fpermissive"
		-DGGML_HIP_UMA=ON
		-DGGML_HIP_FLASH_ATTN=ON
	)
	echo "Configuring build for HIP/ROCm..."
fi

# -----------------------------------------------------------------------------
# Clone / Update Source
# -----------------------------------------------------------------------------
# Automatically clones llama.cpp into ./llama.cpp if not present,
# then updates to latest master before building (unless --no-pull is given).
if [ "$NO_PULL" = true ]; then
	if [ ! -d "$SOURCE_DIR" ]; then
		echo "Error: --no-pull given but source not found at $SOURCE_DIR."
		echo "Run without --no-pull to clone, or point SOURCE_DIR at an existing checkout."
		exit 1
	fi
	cd "$SOURCE_DIR"
	echo "Skipping git update (--no-pull); building existing source:"
	git log --oneline -1 2>/dev/null || echo "  (not a git checkout)"
else
	if [ ! -d "$SOURCE_DIR" ]; then
		echo "Cloning llama.cpp source into $SOURCE_DIR..."
		git clone https://github.com/ggerganov/llama.cpp.git
	fi

	cd "$SOURCE_DIR"

	echo "Updating source code..."
	if ! git fetch origin; then
		echo "Error: Failed to fetch from remote."
		exit 1
	fi
	if ! git pull --ff-only origin master; then
		echo "Error: Failed to pull. You likely have local changes or a merge conflict."
		exit 1
	fi
fi

# -----------------------------------------------------------------------------
# Clean and Build
# -----------------------------------------------------------------------------
echo "Cleaning build directory..."
rm -rf "${BUILD_DIR}"

echo "Running CMake configuration..."
cmake -B "${BUILD_DIR}" "${CMAKE_OPTIONS[@]}"

echo "Starting compilation..."
cmake --build "${BUILD_DIR}" --config Release -j$(nproc)

echo "Build completed successfully."
