#!/usr/bin/env bash
# setup-yauiclient-mingw.sh
#
# Sets up the yauiclient build environment for MinGW64 (MSYS2).
#
# What this script does:
#   1. Installs all dependencies via pacman (everything except libmpv)
#   2. Unpacks the libmpv SDK tar.gz into deps/
#   3. Copies libmpv runtime DLLs into bin/Debug and bin/Release
#   4. Copies required MinGW runtime DLLs into bin/Debug and bin/Release
#
# Prerequisites:
#   - MSYS2 MinGW64 shell  (https://www.msys2.org)
#   - libmpv SDK tar.gz in the same directory as this script:
#       libmpv-sdk-vX.XX.X.tar.gz     (from build-libmpv-mingw64.sh or wiki)
#   - libmpv runtime tar.gz in the same directory as this script:
#       libmpv-runtime-vX.XX.X.tar.gz
#
# Usage:
#   ./setup-yauiclient-mingw.sh
#
# Run from the yauiclient project root directory.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MINGW_PREFIX="${MINGW_PREFIX:-/mingw64}"
MINGW_BIN="$MINGW_PREFIX/bin"

log()  { printf "\n==> %s\n" "$*"; }
warn() { printf "WARNING: %s\n" "$*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Sanity checks
# ---------------------------------------------------------------------------
[[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* ]] \
    || die "Run this script from an MSYS2 MinGW64 shell"

command -v pacman &>/dev/null || die "pacman not found - run from MSYS2 MinGW64 shell"
command -v tar    &>/dev/null || die "tar not found"

log "yauiclient MinGW64 setup"
echo "  Project dir : $SCRIPT_DIR"
echo "  MinGW prefix: $MINGW_PREFIX"

# ---------------------------------------------------------------------------
# [1/4] Install dependencies via pacman
# ---------------------------------------------------------------------------
log "[1/4] Installing dependencies via pacman..."

PACKAGES=(
    mingw-w64-x86_64-cmake
    mingw-w64-x86_64-ninja
    mingw-w64-x86_64-gcc
    mingw-w64-x86_64-pkg-config
    mingw-w64-x86_64-cpr
    mingw-w64-x86_64-curl
    mingw-w64-x86_64-glew
    mingw-w64-x86_64-glfw
    mingw-w64-x86_64-nlohmann-json
    mingw-w64-x86_64-fmt
    mingw-w64-x86_64-zlib
)

pacman -S --needed --noconfirm "${PACKAGES[@]}"
log "[1/4] pacman dependencies installed OK."

# ---------------------------------------------------------------------------
# [2/4] Locate and unpack libmpv SDK tar.gz -> deps/
# ---------------------------------------------------------------------------
log "[2/4] Installing libmpv SDK into deps/..."

MPV_SDK_TGZ="$(find "$SCRIPT_DIR" -maxdepth 1 -name "libmpv-sdk-v*.tar.gz" | sort -V | tail -1)"
MPV_RT_TGZ="$(find "$SCRIPT_DIR" -maxdepth 1 -name "libmpv-runtime-v*.tar.gz" | sort -V | tail -1)"

[[ -n "$MPV_SDK_TGZ" ]] \
    || die "No libmpv-sdk-vX.X.X.tar.gz found in $SCRIPT_DIR\n  Download from https://github.com/emveepee/libmpv-mingw64-builder/wiki"
[[ -n "$MPV_RT_TGZ" ]] \
    || die "No libmpv-runtime-vX.X.X.tar.gz found in $SCRIPT_DIR\n  Download from https://github.com/emveepee/libmpv-mingw64-builder/wiki"

echo "  SDK     : $MPV_SDK_TGZ"
echo "  Runtime : $MPV_RT_TGZ"

mkdir -p "$SCRIPT_DIR/deps/include/mpv"
mkdir -p "$SCRIPT_DIR/deps/lib/pkgconfig"

TMP_SDK="$(mktemp -d /tmp/mpv-sdk.XXXXXX)"
trap 'rm -rf "$TMP_SDK"' EXIT

tar xzf "$MPV_SDK_TGZ" -C "$TMP_SDK"

# Headers
if [[ -d "$TMP_SDK/include/mpv" ]]; then
    cp -f "$TMP_SDK/include/mpv/"*.h "$SCRIPT_DIR/deps/include/mpv/"
    echo "  Headers -> deps/include/mpv/"
else
    warn "include/mpv not found in SDK tar.gz - check structure"
fi

# Import libs
for f in libmpv.dll.a libmpv.def; do
    [[ -f "$TMP_SDK/lib/$f" ]] && cp -f "$TMP_SDK/lib/$f" "$SCRIPT_DIR/deps/lib/$f" && echo "  + $f"
done

# pkg-config
if [[ -f "$TMP_SDK/lib/pkgconfig/libmpv.pc" ]]; then
    cp -f "$TMP_SDK/lib/pkgconfig/libmpv.pc" "$SCRIPT_DIR/deps/lib/pkgconfig/"
    echo "  + lib/pkgconfig/libmpv.pc"
fi

rm -rf "$TMP_SDK"
trap - EXIT
log "[2/4] libmpv SDK installed to deps/"

# ---------------------------------------------------------------------------
# [3/4] Copy runtime DLLs into bin/Debug and bin/Release
# ---------------------------------------------------------------------------
log "[3/4] Copying runtime DLLs to bin/Debug and bin/Release..."

mkdir -p "$SCRIPT_DIR/bin/Debug"
mkdir -p "$SCRIPT_DIR/bin/Release"

TMP_RT="$(mktemp -d /tmp/mpv-rt.XXXXXX)"
trap 'rm -rf "$TMP_RT"' EXIT

tar xzf "$MPV_RT_TGZ" -C "$TMP_RT"

copied=0
for f in "$TMP_RT"/*.dll; do
    [[ -f "$f" ]] || continue
    cp -f "$f" "$SCRIPT_DIR/bin/Debug/"
    cp -f "$f" "$SCRIPT_DIR/bin/Release/"
    echo "  + $(basename "$f")"
    copied=$(( copied + 1 ))
done
(( copied > 0 )) || warn "No DLLs found in runtime tar.gz"

rm -rf "$TMP_RT"
trap - EXIT

# ---------------------------------------------------------------------------
# [4/4] Copy MinGW runtime DLLs
# ---------------------------------------------------------------------------
log "[4/4] Copying MinGW runtime DLLs..."

# Note: libgcc_s_seh-1.dll and libstdc++-6.dll are NOT needed since
# libplacebo is now self-contained (built with -static-libgcc -static-libstdc++)
RUNTIME_DLLS=(
    libcpr-1.dll
    libcurl-4.dll
    libglew32.dll
    libglfw3.dll
    libfmt-*.dll
    zlib1.dll
    libwinpthread-1.dll
)

copied=0
for pattern in "${RUNTIME_DLLS[@]}"; do
    for f in "$MINGW_BIN"/$pattern; do
        [[ -f "$f" ]] || continue
        cp -f "$f" "$SCRIPT_DIR/bin/Debug/"
        cp -f "$f" "$SCRIPT_DIR/bin/Release/"
        echo "  + $(basename "$f")"
        copied=$(( copied + 1 ))
    done
done
log "Copied $copied MinGW runtime DLLs"

# ---------------------------------------------------------------------------
# Done
# ---------------------------------------------------------------------------
echo ""
echo "============================================================"
echo " Setup complete."
echo ""
echo " deps/include/mpv/     - libmpv headers"
echo " deps/lib/             - libmpv.dll.a + libmpv.def + libmpv.pc"
echo " bin/Debug/            - all runtime DLLs"
echo " bin/Release/          - all runtime DLLs"
echo ""
echo " To build with Ninja:"
echo "   cmake -B build -G Ninja \\"
echo "         -DCMAKE_BUILD_TYPE=Release \\"
echo "         -DLIBMPV_SDK_DIR=\$PWD/deps"
echo "   cmake --build build"
echo "============================================================"
