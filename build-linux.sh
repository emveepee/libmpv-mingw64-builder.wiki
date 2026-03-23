#!/usr/bin/env bash
# build-linux.sh
# Builds yauiclient on Linux (Ubuntu/Debian or Arch)
#
# Prebuilt libmpv SDK available at:
#   https://github.com/emveepee/libmpv-mingw64-builder/wiki/Building-on-Linux
#   Download and extract SDK + runtime, then set LIBMPV_SDK_DIR below.
#
# Prerequisites - Ubuntu/Debian:
#   sudo apt install -y \
#     build-essential cmake ninja-build pkg-config git \
#     libglfw3-dev libfmt-dev \
#     nlohmann-json3-dev zlib1g-dev \
#     libcurl4-dev            # headers for whichever libcurl4 NextPVR installed
#
#   Runtime deps (needed to run yauiclient):
#     sudo apt install -y libluajit-5.1-2 libjpeg62-turbo libass9 libbluray2
#
# Prerequisites - Arch:
#   sudo pacman -S --needed \
#     base-devel cmake ninja pkgconf git \
#     glfw-x11 fmt nlohmann-json zlib curl luajit libjpeg-turbo libass libbluray
#
# Note: cpr is fetched automatically via FetchContent if not found as
#       a system package.
#
# Usage:
#   ./build-linux.sh [Release|Debug]
#
# Environment:
#   LIBMPV_SDK_DIR  path to libmpv SDK (default: ../out/sdk-v0.41.0-linux-x86_64)
#                   or set YAUICLIENT_USE_SYSTEM_MPV=1 to use system libmpv
#   BUILD_TYPE      Release or Debug (default: Release)

set -euo pipefail

BUILD_TYPE="${1:-Release}"
LIBMPV_SDK_DIR="${LIBMPV_SDK_DIR:-}"
USE_SYSTEM_MPV="${YAUICLIENT_USE_SYSTEM_MPV:-0}"
BUILD_DIR="build-linux-${BUILD_TYPE}"
OUT_DIR="bin/${BUILD_TYPE}"
ARCH="$(uname -m)"
JOBS="${JOBS:-$(nproc)}"

log() { printf "\n==> %s\n" "$*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Detect distro
# ---------------------------------------------------------------------------
if command -v apt-get &>/dev/null; then
  DISTRO="debian"
elif command -v pacman &>/dev/null; then
  DISTRO="arch"
else
  DISTRO="unknown"
fi
log "Distro: $DISTRO, Arch: $ARCH"

# ---------------------------------------------------------------------------
# Validate
# ---------------------------------------------------------------------------
command -v cmake &>/dev/null || die "cmake not found - install build tools first"
command -v ninja &>/dev/null || die "ninja not found - install ninja-build"

# Determine MPV flags
if [[ "$USE_SYSTEM_MPV" == "1" ]]; then
  pkg-config --exists mpv 2>/dev/null || die "system libmpv not found via pkg-config"
  MPV_FLAGS="-DYAUICLIENT_USE_SYSTEM_MPV=ON"
  log "Using system libmpv"
elif [[ -n "$LIBMPV_SDK_DIR" ]]; then
  [[ -f "$LIBMPV_SDK_DIR/include/mpv/client.h" ]] \
    || die "libmpv SDK not found at $LIBMPV_SDK_DIR"
  MPV_FLAGS="-DLIBMPV_SDK_DIR=$LIBMPV_SDK_DIR"
  log "Using SDK libmpv: $LIBMPV_SDK_DIR"
else
  # Try to auto-detect SDK
  ARCH_TAG="linux-$ARCH"
  for candidate in \
    "../out/sdk-v0.41.0-$ARCH_TAG" \
    "../out/sdk-v0.40.0-$ARCH_TAG" \
    "$HOME/.local"; do
    if [[ -f "$candidate/include/mpv/client.h" ]]; then
      LIBMPV_SDK_DIR="$candidate"
      MPV_FLAGS="-DLIBMPV_SDK_DIR=$LIBMPV_SDK_DIR"
      log "Auto-detected libmpv SDK: $LIBMPV_SDK_DIR"
      break
    fi
  done
  if [[ -z "$LIBMPV_SDK_DIR" ]]; then
    die "libmpv not found. Set LIBMPV_SDK_DIR or YAUICLIENT_USE_SYSTEM_MPV=1\n  Run build-libmpv-linux.sh first"
  fi
fi

# ---------------------------------------------------------------------------
# Configure
# ---------------------------------------------------------------------------
log "Configuring yauiclient ($BUILD_TYPE)"
mkdir -p "$BUILD_DIR"

cmake -B "$BUILD_DIR" -S . \
  -G "Ninja" \
  -DCMAKE_BUILD_TYPE="$BUILD_TYPE" \
  $MPV_FLAGS

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
log "Building yauiclient"
cmake --build "$BUILD_DIR" --parallel "$JOBS"

# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------
mkdir -p "$OUT_DIR"
cp -f "$BUILD_DIR/yauiclient" "$OUT_DIR/"

# Copy libmpv .so files if using SDK
if [[ -n "$LIBMPV_SDK_DIR" ]] && [[ "$USE_SYSTEM_MPV" != "1" ]]; then
  find "$LIBMPV_SDK_DIR/lib" -name "libmpv.so*" -exec cp -Pf {} "$OUT_DIR/" \;
fi

# Copy libplacebo - search common locations
for placebo_search in \
    "${LIBMPV_SDK_DIR%/*}/deps-placebo/lib" \
    "$HOME/claude/work/deps-placebo/lib" \
    "$HOME/.local/lib" \
    "/usr/local/lib" \
    "/usr/lib/x86_64-linux-gnu"; do
  if find "$placebo_search" -name "libplacebo.so*" 2>/dev/null | grep -q .; then
    find "$placebo_search" -name "libplacebo.so*" -exec cp -Pf {} "$OUT_DIR/" \; 2>/dev/null || true
    log "Copied libplacebo from $placebo_search"
    break
  fi
done
if ! ls "$OUT_DIR"/libplacebo.so* &>/dev/null; then
  log "WARNING: libplacebo.so not found - yauiclient will fail to start"
  log "  Copy libplacebo.so.* to $OUT_DIR/ or run build-libmpv-linux.sh first"
fi

# Patch rpath to include $ORIGIN so .so files in same dir are found
# without needing LD_LIBRARY_PATH
if command -v patchelf &>/dev/null; then
  patchelf --add-rpath '$ORIGIN' "$OUT_DIR/yauiclient"
  log "Patched rpath: added \$ORIGIN to $OUT_DIR/yauiclient"
else
  log "WARNING: patchelf not found - install it to avoid needing LD_LIBRARY_PATH"
  log "  sudo apt install patchelf   # Debian/Ubuntu"
  log "  sudo pacman -S patchelf     # Arch"
fi

log "Build complete: $OUT_DIR/yauiclient"

# ---------------------------------------------------------------------------
# Runtime library path hint
# ---------------------------------------------------------------------------
if [[ "$USE_SYSTEM_MPV" != "1" ]] && [[ -n "$LIBMPV_SDK_DIR" ]]; then
  log "To install runtime libs and run without LD_LIBRARY_PATH:"
  log "  sudo cp $OUT_DIR/lib*.so* /usr/local/lib/"
  log "  sudo ldconfig"
  log "  $OUT_DIR/yauiclient"
fi