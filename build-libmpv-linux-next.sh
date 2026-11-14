#!/usr/bin/env bash
# build-libmpv-linux-next.sh
#
# Builds a yauiclient-optimised libmpv SDK for Linux x86_64 / aarch64.
# Forward-looking build: FFmpeg 8.x, dual X11/Wayland display support,
# Debian 12 (bookworm) as the build base (glibc 2.36).
#
# For the legacy X11-only build (Debian 11 base, glibc 2.31, FFmpeg 6/7),
# use build-libmpv-linux.sh instead.
#
# Output per tag:
#   libmpv-sdk-vX.X.X-linux-ARCH-debian12.tar.gz      headers + .so + pkgconfig
#   libmpv-runtime-vX.X.X-linux-ARCH-debian12.tar.gz  libmpv.so + FFmpeg .so files
#
# Feature profile:
#   OpenGL render API, VAAPI hwdec (x86_64) / V4L2M2M hwdec (aarch64),
#   LuaJIT, software AV1 decode (libdav1d), teletext (libzvbi),
#   network (http + https/TLS via system GnuTLS, HLS, DASH via static libxml2) + local playback.
#   X11 AND Wayland display output (single SDK serves both).
#   ALSA, PulseAudio, PipeWire audio output.
#   No Vulkan, no encoders, no capture devices.
#
# Optional features (NOT built by default — flag set to 'disabled' in the
# meson invocation below; edit the script to enable for a developer build):
#   Blu-ray playback (libbluray) - explicitly disabled because Debian 12 and
#     Ubuntu 26.04 ship incompatible libbluray SONAMEs (.so.2 vs .so.3),
#     making bundling impractical, and because libbluray itself depends on
#     a libxml2 ABI version that isn't on Ubuntu 26.04. Developers wanting
#     Blu-ray support locally should change -Dlibbluray=disabled to enabled
#     in build_libmpv_tag() and ensure libbluray-dev is installed.
#
# Distribution model: the runtime tarball bundles libplacebo, libdisplay-info,
# libjpeg.so.62, libluajit-5.1.so.2 and libdav1d.so.6 alongside the FFmpeg
# .so files (the TLS library, libgnutls.so.30, is deliberately NOT bundled -
# it is present on every target distro and must track its security updates),
# so the same SDK works on Debian 12, Ubuntu 24.04, Ubuntu 26.04,
# Debian 13 and any other glibc-2.36+ distro without per-distro dependency
# tweaks. Users who need a different libmpv build (e.g. with Blu-ray support
# or extra features) can supply their own and skip the bundled runtime.
#
# Target mpv:  v0.41.0 (default when no tag given).
# Target FFmpeg: 8.1 (default). FFMPEG7_VERSION/FFMPEG6_VERSION retained
# as env overrides for legacy scenarios only.
#
# Compatibility envelope (binaries produced by this script will run on):
#   Debian 12 (bookworm) and newer       [glibc 2.36]
#   Ubuntu 24.04 LTS and newer           [glibc 2.39]
#   Ubuntu 26.04 LTS                     [glibc 2.42]
#   Fedora 38+, RHEL 9+, openSUSE 15.5+  [glibc >= 2.37 / 2.34]
# NOT compatible with Ubuntu 22.04 or earlier - use build-libmpv-linux.sh.
#
# Prerequisites - Debian 12 / Ubuntu 24.04+:
#   sudo apt install -y \
#     build-essential nasm yasm pkg-config meson ninja-build cmake git \
#     autoconf automake libtool gettext autopoint \
#     libass-dev libfreetype6-dev libfribidi-dev libharfbuzz-dev \
#     liblcms2-dev libluajit-5.1-dev \
#     libfontconfig-dev libjpeg-dev zlib1g-dev libpng-dev \
#     libdav1d-dev libgnutls28-dev \
#     libva-dev libvdpau-dev libegl1-mesa-dev libgl1-mesa-dev libgbm-dev libdrm-dev \
#     libwayland-dev wayland-protocols libxkbcommon-dev \
#     libx11-dev libxext-dev libxrandr-dev libxpresent-dev libxss-dev \
#     libpipewire-0.3-dev libpulse-dev libasound2-dev \
#     hwdata patchelf \
#     python3-pip
#   # Optional: libbluray-dev   (enables Blu-ray playback in mpv)
#
# Prerequisites - Arch (rolling, always recent enough):
#   sudo pacman -S --needed \
#     base-devel nasm yasm pkgconf meson ninja cmake git \
#     autoconf automake libtool gettext autopoint \
#     libass freetype2 fribidi harfbuzz \
#     lcms2 luajit \
#     fontconfig libjpeg-turbo zlib libpng \
#     dav1d gnutls \
#     libva libvdpau mesa libdrm \
#     wayland wayland-protocols libxkbcommon \
#     libx11 libxext libxrandr libxpresent libxss \
#     pipewire libpulse alsa-lib \
#     hwdata patchelf \
#     python
#   # Optional: libbluray   (enables Blu-ray playback in mpv)
#
# Usage:
#   ./build-libmpv-linux-next.sh                     # default: v0.41.0 + FFmpeg 8.1
#   ./build-libmpv-linux-next.sh v0.41.0
#   ./build-libmpv-linux-next.sh v0.41.0 v0.40.0     # build multiple tags
#   FFMPEG8_VERSION=8.0.1 ./build-libmpv-linux-next.sh
#
# Environment overrides (all optional):
#   FFMPEG8_VERSION    FFmpeg 8.x version (default: 8.1) - used by all tags
#   FFMPEG7_VERSION    FFmpeg 7.x version (default: 7.1.1) - legacy fallback
#   FFMPEG6_VERSION    FFmpeg 6.x version (default: 6.1.1) - legacy fallback
#   FFMPEG_TLS         FFmpeg TLS backend for https: gnutls|openssl|none
#   LIBXML2_VERSION    libxml2 version, static into avformat for DASH
#                      (default: 2.15.4)
#                      (default: gnutls)
#   ZVBI_VERSION       libzvbi version    (default: 0.2.44)
#   LIBPLACEBO_VERSION libplacebo version (default: 7.360.1)
#   LIBDISPLAY_INFO_VERSION libdisplay-info version (default: 0.2.0)
#   WAYLAND_PROTOCOLS_VERSION wayland-protocols version (default: 1.47)
#   CUSTOM_PATCH_DIR   directory with ffmpeg/ and/or mpv/ patch subdirs
#   WORK_DIR           scratch space      (default: $PWD/work)
#   OUT_DIR            output tarballs    (default: $PWD/out)
#   INSTALL_PREFIX     install prefix     (default: $HOME/.local)
#   JOBS               parallel jobs      (default: nproc)
#   TARBALL_SUFFIX     tarball name suffix (default: -debian12)

set -euo pipefail

# ---------------------------------------------------------------------------
# Argument validation
# ---------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
  echo "No mpv tag specified - defaulting to v0.41.0" >&2
  set -- v0.41.0
fi

for tag in "$@"; do
  if ! [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "ERROR: tag '$tag' must be in v0.0.0 format" >&2
    exit 2
  fi
done

MPV_TAGS=("$@")

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
FFMPEG6_VERSION="${FFMPEG6_VERSION:-6.1.1}"
FFMPEG7_VERSION="${FFMPEG7_VERSION:-7.1.1}"
FFMPEG8_VERSION="${FFMPEG8_VERSION:-8.1}"
ZVBI_VERSION="${ZVBI_VERSION:-0.2.44}"
FFMPEG_TLS="${FFMPEG_TLS:-gnutls}"
LIBXML2_VERSION="${LIBXML2_VERSION:-2.15.4}"
LIBPLACEBO_VERSION="${LIBPLACEBO_VERSION:-7.360.1}"
LIBDISPLAY_INFO_VERSION="${LIBDISPLAY_INFO_VERSION:-0.2.0}"
WAYLAND_PROTOCOLS_VERSION="${WAYLAND_PROTOCOLS_VERSION:-1.47}"
CUSTOM_PATCH_DIR="${CUSTOM_PATCH_DIR:-}"
WORK_DIR="${WORK_DIR:-$PWD/work}"
SRC_DIR="$WORK_DIR/src"
BUILD_DIR="$WORK_DIR/build"
OUT_DIR="${OUT_DIR:-$PWD/out}"
INSTALL_PREFIX="${INSTALL_PREFIX:-$HOME/.local}"
JOBS="${JOBS:-$(nproc)}"
ARCH="$(uname -m)"
TARBALL_SUFFIX="${TARBALL_SUFFIX:--debian12}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
log()          { printf "\n==> %s\n" "$*"; }
die()          { echo "ERROR: $*" >&2; exit 1; }
require_tool() { for t in "$@"; do command -v "$t" &>/dev/null || die "'$t' not found - install it first"; done; }

# When running as root (e.g. in a CI container) sudo is not available/needed
maybe_sudo() { if [[ $EUID -eq 0 ]]; then "$@"; else sudo "$@"; fi; }

# Default FFmpeg version for a given mpv tag.
# All supported mpv tags (v0.37.0+) work with FFmpeg 8.x since mpv master
# has been FFmpeg-8-compatible for some time. The legacy 6.x/7.x paths are
# retained only for reproducing historical builds on demand.
ffmpeg_version_for_tag() {
  local _tag="$1"
  echo "$FFMPEG8_VERSION"
}

ffmpeg_deps_dir() {
  local major="${1%%.*}"
  echo "$WORK_DIR/deps-ffmpeg${major}"
}

# ---------------------------------------------------------------------------
# Pre-flight
# ---------------------------------------------------------------------------
require_tool git meson ninja pkg-config tar
if ! pkg-config --exists luajit 2>/dev/null; then
  log "WARNING: luajit not found - mpv will build without Lua support"
fi

mkdir -p "$SRC_DIR" "$BUILD_DIR" "$OUT_DIR"

# ---------------------------------------------------------------------------
# apply_patches
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# version_ge <a> <b> - true (0) if version a >= version b.
# Strips a leading 'v' from either argument. Uses sort -V (version sort)
# rather than string/numeric comparison, since naive comparison gets
# multi-digit version parts wrong (e.g. "0.9.0" vs "0.10.0" - lexically
# '9' > '1', which is the wrong answer for a version comparison).
# ---------------------------------------------------------------------------
version_ge() {
  local a="${1#v}" b="${2#v}"
  [[ "$a" == "$b" ]] && return 0
  local highest
  highest="$(printf '%s\n%s\n' "$a" "$b" | sort -V | tail -n1)"
  [[ "$highest" == "$a" ]]
}

apply_patches() {
  local repo="$1" subdir="$2" current_version="${3:-}"
  [[ -z "$CUSTOM_PATCH_DIR" ]] && return 0
  local patch_dir="$CUSTOM_PATCH_DIR/$subdir"
  if [[ ! -d "$patch_dir" ]]; then
    # CUSTOM_PATCH_DIR is set but this specific subdir (ffmpeg/ or mpv/)
    # doesn't exist under it - almost always means the patch file was
    # dropped directly in CUSTOM_PATCH_DIR instead of CUSTOM_PATCH_DIR/$subdir.
    # This used to fail silently (no log line at all, patches just never
    # applied); flag it loudly instead since a silently-unpatched build
    # is much worse than a noisy warning.
    if [[ -n "$(find "$CUSTOM_PATCH_DIR" -maxdepth 1 -name '*.patch' 2>/dev/null)" ]]; then
      log "WARNING: found *.patch file(s) directly in $CUSTOM_PATCH_DIR but"
      log "         expected them under $patch_dir - these will NOT be applied."
      log "         Move them into: $patch_dir"
    fi
    return 0
  fi
  log "Applying $subdir patches from $patch_dir"
  shopt -s nullglob
  local any_applied=0
  local any_failed=0
  for p in "$patch_dir"/*.patch; do
    # Optional gating: a patch file may declare a minimum version it
    # applies to via a header comment on one of its first few lines:
    #   # min-version: 0.40.0
    # Patches written against a specific FFmpeg/mpv source structure can
    # fail to apply - or in the worst case apply "successfully" against
    # coincidentally-similar-looking but structurally different older
    # code - if the same CUSTOM_PATCH_DIR is reused across builds
    # targeting different versions. This lets a patch opt in to being
    # skipped outright, loudly, rather than either failing to apply
    # (aborting the whole build, per the die below) or - worse -
    # silently applying somewhere it was never verified against.
    if [[ -n "$current_version" ]]; then
      local min_ver
      min_ver="$(grep -m1 -oE '^# *min-version: *[0-9][0-9.]*' "$p" 2>/dev/null | grep -oE '[0-9][0-9.]*$' || true)"
      if [[ -n "$min_ver" ]] && ! version_ge "$current_version" "$min_ver"; then
        log "  skipping $(basename "$p") - requires >= $min_ver, building $current_version"
        continue
      fi
    fi
    echo "  patch: $(basename "$p")"
    if ( cd "$repo" && patch -p1 -N --verbose < "$p" ); then
      any_applied=1
    else
      any_failed=1
      log "ERROR: patch failed to apply: $(basename "$p")"
    fi
  done
  shopt -u nullglob
  if [[ $any_failed -eq 1 ]]; then
    die "One or more $subdir patches failed to apply (see .rej files in $repo). Aborting build rather than silently compiling unpatched source."
  fi
  if [[ $any_applied -eq 0 ]]; then
    log "WARNING: $patch_dir exists but contained no *.patch files"
  fi
}

# ---------------------------------------------------------------------------
# build_libxml2_if_needed
#
# FFmpeg's DASH demuxer (.mpd manifests) only exists when FFmpeg is built
# with --enable-libxml2. Without it, libmpv reports "Failed to recognize file
# format" for every DASH URL. libxml2 is built static and linked into
# libavformat rather than taken from the system because its SONAME is not
# stable across target distros (libxml2.so.2 on Debian 11/12 and Ubuntu
# 22.04/24.04, libxml2.so.16 on Ubuntu 26.04). FFmpeg's linker version
# script keeps the xml* symbols local to libavformat, so it cannot clash
# with a system libxml2 loaded by GTK, libbluray etc. in the same process.
# Built minimal: no ICU, zlib, lzma, Python, programs or tests; iconv comes
# from glibc.
# ---------------------------------------------------------------------------
build_libxml2_if_needed() {
  local deps_dir="$WORK_DIR/deps-xml2"
  local stamp="$deps_dir/.xml2-built-$LIBXML2_VERSION"

  if [[ -f "$stamp" ]] && [[ -f "$deps_dir/lib/libxml2.a" ]]; then
    log "libxml2 $LIBXML2_VERSION already built - skipping"
    return 0
  fi

  require_tool cmake

  local src="$SRC_DIR/libxml2"
  log "Fetching libxml2 $LIBXML2_VERSION"
  if [[ ! -d "$src/.git" ]]; then
    git clone https://github.com/GNOME/libxml2.git "$src"
  fi
  ( cd "$src"
    git fetch --tags --prune || true
    git reset --hard HEAD
    git clean -fdx
    git checkout "v${LIBXML2_VERSION}"
  )

  log "Configuring libxml2 $LIBXML2_VERSION (static, PIC)"
  rm -rf "$src/build" "$deps_dir"
  mkdir -p "$deps_dir"
  cmake -S "$src" -B "$src/build"               \
    -DCMAKE_BUILD_TYPE=Release                  \
    -DCMAKE_INSTALL_PREFIX="$deps_dir"          \
    -DCMAKE_INSTALL_LIBDIR=lib                  \
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON        \
    -DBUILD_SHARED_LIBS=OFF                     \
    -DLIBXML2_WITH_ICONV=ON                     \
    -DLIBXML2_WITH_ICU=OFF                      \
    -DLIBXML2_WITH_ZLIB=OFF                     \
    -DLIBXML2_WITH_LZMA=OFF                     \
    -DLIBXML2_WITH_PYTHON=OFF                   \
    -DLIBXML2_WITH_PROGRAMS=OFF                 \
    -DLIBXML2_WITH_TESTS=OFF                    \
    -DLIBXML2_WITH_DOCS=OFF                     \
    || die "libxml2 configure failed"

  log "Building libxml2 $LIBXML2_VERSION"
  cmake --build "$src/build" -j"$JOBS" || die "libxml2 build failed"
  cmake --install "$src/build"         || die "libxml2 install failed"

  [[ -f "$deps_dir/lib/libxml2.a" ]] || die "libxml2.a not found after build"
  [[ -f "$deps_dir/lib/pkgconfig/libxml-2.0.pc" ]] || die "libxml-2.0.pc not found after build"
  rm -f "$deps_dir/lib/libxml2.so"*
  log "libxml2 built: $deps_dir/lib/libxml2.a"
  echo "$LIBXML2_VERSION" > "$stamp"
}

# ---------------------------------------------------------------------------
# build_libzvbi_if_needed
# ---------------------------------------------------------------------------
build_libzvbi_if_needed() {
  local deps_dir="$WORK_DIR/deps-zvbi"
  local stamp="$deps_dir/.zvbi-built-$ZVBI_VERSION"

  if [[ -f "$stamp" ]] && [[ -f "$deps_dir/lib/libzvbi.a" ]]; then
    log "libzvbi $ZVBI_VERSION already built - skipping"
    return 0
  fi

  # Ensure autopoint (gettext) is available
  if ! command -v autopoint &>/dev/null || ! command -v libtool &>/dev/null; then
    if command -v apt-get &>/dev/null; then
      maybe_sudo apt-get install -y autoconf automake libtool autopoint gettext
    elif command -v pacman &>/dev/null; then
      maybe_sudo pacman -S --needed --noconfirm autoconf automake libtool gettext
    else
      die "autoconf/automake/libtool not found - install them for your distro"
    fi
  fi
  require_tool autoconf automake
  # Debian installs libtoolize, other distros may have libtool
  command -v libtool &>/dev/null || command -v libtoolize &>/dev/null \
    || die "'libtool' not found - install libtool for your distro"

  mkdir -p "$deps_dir"
  local src="$SRC_DIR/zvbi"

  log "Fetching libzvbi $ZVBI_VERSION"
  if [[ ! -d "$src/.git" ]]; then
    git clone https://github.com/zapping-vbi/zvbi.git "$src"
  fi
  ( cd "$src"
    git fetch --tags --prune || true
    git reset --hard HEAD
    git clean -fd
    git checkout "v${ZVBI_VERSION}"
  )

  log "Bootstrapping libzvbi $ZVBI_VERSION"
  # zvbi 0.2.44+ requires autoconf 2.71 - check and upgrade if needed
  local ac_ver
  ac_ver=$(autoconf --version 2>/dev/null | head -1 | grep -oP '[0-9]+\.[0-9]+' | head -1)
  local ac_major ac_minor
  ac_major=$(echo "$ac_ver" | cut -d. -f1)
  ac_minor=$(echo "$ac_ver" | cut -d. -f2)
  if [[ "$ac_major" -lt 2 ]] || [[ "$ac_major" -eq 2 && "$ac_minor" -lt 71 ]]; then
    log "autoconf $ac_ver too old for zvbi (need 2.71+) - installing newer version"
    local ac_src="$WORK_DIR/src/autoconf-2.71"
    if [[ ! -d "$ac_src" ]]; then
      wget -q -P "$WORK_DIR/src" https://ftp.gnu.org/gnu/autoconf/autoconf-2.71.tar.gz
      tar xzf "$WORK_DIR/src/autoconf-2.71.tar.gz" -C "$WORK_DIR/src"
    fi
    ( cd "$ac_src" && ./configure --prefix=/usr/local && make -j"$JOBS" && maybe_sudo make install )
    log "autoconf upgraded: $(autoconf --version | head -1)"
  fi
  # Create missing files that automake requires but aren't in the git repo
  ( cd "$src"
    [[ -f README ]] || touch README
    [[ -f AUTHORS ]] || touch AUTHORS
    [[ -f NEWS ]]    || touch NEWS
    [[ -f ChangeLog ]] || touch ChangeLog
    [[ -f README ]]  || touch README
    ./autogen.sh
  )

  log "Configuring libzvbi $ZVBI_VERSION"
  ( cd "$src"
    ./configure                   \
      --prefix="$deps_dir"        \
      --enable-static             \
      --disable-shared            \
      --disable-dvb               \
      --disable-v4l               \
      --disable-bktr              \
      --disable-proxy             \
      --disable-nls               \
      --without-doxygen           \
      CFLAGS="-O2 -fPIC"
  )

  log "Building libzvbi $ZVBI_VERSION"
  make -C "$src" -j"$JOBS"
  make -C "$src" install

  # Remove any shared artefacts so FFmpeg picks up static .a only
  rm -f "$deps_dir/lib/libzvbi.so"*
  rm -f "$deps_dir/lib/libzvbi.la"

  [[ -f "$deps_dir/lib/libzvbi.a" ]] || die "libzvbi.a not found after build"
  log "libzvbi built: $deps_dir/lib/libzvbi.a"
  echo "$ZVBI_VERSION" > "$stamp"
}


# ---------------------------------------------------------------------------
# build_libplacebo_if_needed
#
# Builds libplacebo from source with Vulkan disabled so libmpv.so does not
# pull in vulkan, libavdevice and their dependency chains.
# Output: $WORK_DIR/deps-placebo/lib/libplacebo.so
# ---------------------------------------------------------------------------
build_libplacebo_if_needed() {
  local deps_dir="$WORK_DIR/deps-placebo"
  local stamp="$deps_dir/.placebo-built-$LIBPLACEBO_VERSION"

  if [[ -f "$stamp" ]] && find "$deps_dir/lib" -name "libplacebo.so*" 2>/dev/null | grep -q .; then
    log "libplacebo $LIBPLACEBO_VERSION already built - skipping"
    return 0
  fi

  mkdir -p "$deps_dir"
  local src="$SRC_DIR/libplacebo"

  log "Fetching libplacebo $LIBPLACEBO_VERSION"
  if [[ ! -d "$src/.git" ]]; then
    git clone https://code.videolan.org/videolan/libplacebo.git "$src"
  fi
  ( cd "$src"
    git fetch --tags --prune || true
    git reset --hard HEAD
    git clean -fd
    git checkout "v${LIBPLACEBO_VERSION}"
    git submodule update --init --recursive
  )

  log "Configuring libplacebo $LIBPLACEBO_VERSION (no Vulkan)"
  local build_dir="$BUILD_DIR/placebo-$LIBPLACEBO_VERSION"
  rm -rf "$build_dir"

  ( cd "$src"
    meson setup "$build_dir"             --prefix="$deps_dir"               --buildtype=release                --default-library=shared           --wrap-mode=nodownload             -Dvulkan=disabled                  -Dd3d11=disabled                   -Dopengl=enabled                   -Dglslang=disabled                 -Dshaderc=disabled                 -Dlcms=disabled                    -Ddovi=disabled                    -Dunwind=disabled                  -Dtests=false                      -Dbench=false                      -Dfuzz=false
  )

  log "Building libplacebo $LIBPLACEBO_VERSION"
  ninja -C "$build_dir" -j"$JOBS"
  ninja -C "$build_dir" install
  restore_system_libs
  trap - EXIT

  local so
  so="$(find "$deps_dir/lib" -name "libplacebo.so*" | head -1)"
  [[ -n "$so" ]] || die "libplacebo.so not found after build"

  log "libplacebo built: $(basename "$so")"
  log "Dependencies:"
  ldd "$so" | grep -v "linux-vdso\|ld-linux\|libc\.\|libm\.\|libstdc\+\+\|libgcc" || true

  echo "$LIBPLACEBO_VERSION" > "$stamp"
}

# ---------------------------------------------------------------------------
# build_libdisplay_info_if_needed
#
# Builds libdisplay-info from source. Required by mpv 0.41+ when wayland
# is enabled, used to parse EDIDs the compositor passes to clients.
# Debian 12 doesn't ship this in the main archive (only bookworm-backports),
# so we always build from source for portability.
# Output: $WORK_DIR/deps-displayinfo/lib/libdisplay-info.so
# ---------------------------------------------------------------------------
build_libdisplay_info_if_needed() {
  local deps_dir="$WORK_DIR/deps-displayinfo"
  local stamp="$deps_dir/.displayinfo-built-$LIBDISPLAY_INFO_VERSION"

  if [[ -f "$stamp" ]] && find "$deps_dir/lib" -name "libdisplay-info.so*" 2>/dev/null | grep -q .; then
    log "libdisplay-info $LIBDISPLAY_INFO_VERSION already built - skipping"
    return 0
  fi

  mkdir -p "$deps_dir"
  local src="$SRC_DIR/libdisplay-info"

  log "Fetching libdisplay-info $LIBDISPLAY_INFO_VERSION"
  if [[ ! -d "$src/.git" ]]; then
    git clone https://gitlab.freedesktop.org/emersion/libdisplay-info.git "$src"
  fi
  ( cd "$src"
    git fetch --tags --prune || true
    git reset --hard HEAD
    git clean -fd
    git checkout "$LIBDISPLAY_INFO_VERSION"
  )

  log "Configuring libdisplay-info $LIBDISPLAY_INFO_VERSION"
  local build_dir="$BUILD_DIR/displayinfo-$LIBDISPLAY_INFO_VERSION"
  rm -rf "$build_dir"

  ( cd "$src"
    meson setup "$build_dir"        \
      --prefix="$deps_dir"          \
      --libdir=lib                  \
      --buildtype=release           \
      --default-library=shared      \
      --wrap-mode=nodownload
  )

  log "Building libdisplay-info $LIBDISPLAY_INFO_VERSION"
  ninja -C "$build_dir" -j"$JOBS"
  ninja -C "$build_dir" install

  local so
  so="$(find "$deps_dir/lib" -name "libdisplay-info.so*" | head -1)"
  [[ -n "$so" ]] || die "libdisplay-info.so not found after build"

  log "libdisplay-info built: $(basename "$so")"

  echo "$LIBDISPLAY_INFO_VERSION" > "$stamp"
}

# ---------------------------------------------------------------------------
# build_wayland_protocols_if_needed
#
# Builds wayland-protocols from source. mpv 0.41+ unconditionally references
# symbols generated from color-management-v1.xml which arrived in
# wayland-protocols 1.41. Debian 12 ships 1.31, so we always build from source
# to stay distro-portable.
#
# wayland-protocols is XML-only: no compiled library, just protocol XML files
# and a pkg-config descriptor. The system wayland-scanner consumes these at
# build time and emits C glue. Backwards compatibility across wayland-scanner
# versions is total - older scanners handle newer XML fine.
#
# Output: $WORK_DIR/deps-wayland-protocols/share/pkgconfig/wayland-protocols.pc
# ---------------------------------------------------------------------------
build_wayland_protocols_if_needed() {
  local deps_dir="$WORK_DIR/deps-wayland-protocols"
  local stamp="$deps_dir/.wayland-protocols-built-$WAYLAND_PROTOCOLS_VERSION"

  if [[ -f "$stamp" ]] && [[ -f "$deps_dir/share/pkgconfig/wayland-protocols.pc" ]]; then
    log "wayland-protocols $WAYLAND_PROTOCOLS_VERSION already built - skipping"
    return 0
  fi

  mkdir -p "$deps_dir"
  local src="$SRC_DIR/wayland-protocols"

  log "Fetching wayland-protocols $WAYLAND_PROTOCOLS_VERSION"
  if [[ ! -d "$src/.git" ]]; then
    git clone https://gitlab.freedesktop.org/wayland/wayland-protocols.git "$src"
  fi
  ( cd "$src"
    git fetch --tags --prune || true
    git reset --hard HEAD
    git clean -fd
    git checkout "$WAYLAND_PROTOCOLS_VERSION"
  )

  log "Configuring wayland-protocols $WAYLAND_PROTOCOLS_VERSION"
  local build_dir="$BUILD_DIR/wayland-protocols-$WAYLAND_PROTOCOLS_VERSION"
  rm -rf "$build_dir"

  ( cd "$src"
    meson setup "$build_dir"        \
      --prefix="$deps_dir"          \
      --buildtype=release           \
      --wrap-mode=nodownload        \
      -Dtests=false
  )

  log "Installing wayland-protocols $WAYLAND_PROTOCOLS_VERSION"
  ninja -C "$build_dir" install

  [[ -f "$deps_dir/share/pkgconfig/wayland-protocols.pc" ]] \
    || die "wayland-protocols.pc not found after install"

  log "wayland-protocols $WAYLAND_PROTOCOLS_VERSION installed to $deps_dir"

  echo "$WAYLAND_PROTOCOLS_VERSION" > "$stamp"
}

# ---------------------------------------------------------------------------
# FFmpeg TLS backend (required for https:// and tls:// URLs)
#
# FFmpeg only autodetects a TLS library on Windows (schannel) and macOS
# (SecureTransport). On Linux one must be enabled explicitly, otherwise
# libavformat is built without the https/tls protocols and libmpv fails any
# https:// URL with "Protocol not found". mpv itself has no TLS code - its
# --tls-verify / --tls-ca-file options are passed straight through to FFmpeg.
#
# The TLS library is linked from the system, never bundled in the runtime
# tarball: it must follow distro security updates and the distro CA store.
# GnuTLS (default) is libgnutls.so.30 on every Debian/Ubuntu release from
# Debian 11 / Ubuntu 20.04 through Ubuntu 26.04, and uses the system trust
# store when no --tls-ca-file is given. OpenSSL 3 (libssl.so.3) is fine for
# glibc-2.36+ targets but does not exist on Debian 11 / Ubuntu 20.04.
# Both are LGPL-compatible here (no --enable-gpl, so no --enable-version3).
# ---------------------------------------------------------------------------
ffmpeg_tls_flags() {
  case "$FFMPEG_TLS" in
    gnutls)
      pkg-config --exists gnutls 2>/dev/null \
        || die "GnuTLS dev files not found (pkg-config gnutls) - apt install libgnutls28-dev / pacman -S gnutls"
      echo "--enable-gnutls" ;;
    openssl)
      pkg-config --exists 'openssl >= 3.0.0' 2>/dev/null \
        || die "OpenSSL 3 dev files not found (pkg-config openssl) - apt install libssl-dev / pacman -S openssl"
      echo "--enable-openssl" ;;
    none)
      echo "" ;;
    *)
      die "FFMPEG_TLS must be gnutls, openssl or none (got '$FFMPEG_TLS')" ;;
  esac
}

# verify_ffmpeg_tls_config <ffmpeg-src>   - run after configure
verify_ffmpeg_tls_config() {
  local mak="$1/ffbuild/config.mak"
  if [[ "$FFMPEG_TLS" == "none" ]]; then
    log "WARNING: FFMPEG_TLS=none - https:// URLs will NOT play"
    return 0
  fi
  grep -q '^CONFIG_TLS_PROTOCOL=yes'   "$mak" \
    && grep -q '^CONFIG_HTTPS_PROTOCOL=yes' "$mak" \
    || die "FFmpeg configured without tls/https protocols (FFMPEG_TLS=$FFMPEG_TLS) - see $1/ffbuild/config.log"
  log "FFmpeg TLS: $FFMPEG_TLS - tls + https protocols enabled"
}

# verify_ffmpeg_tls_linked <deps-dir>     - run after make install
verify_ffmpeg_tls_linked() {
  [[ "$FFMPEG_TLS" == "none" ]] && return 0
  local pat
  case "$FFMPEG_TLS" in
    gnutls)  pat='libgnutls\.so' ;;
    openssl) pat='libssl\.so' ;;
  esac
  local lavf
  lavf="$(find "$1/lib" -maxdepth 1 -name 'libavformat.so.*' -not -type l | head -1)"
  [[ -n "$lavf" ]] || die "libavformat.so not found in $1/lib"
  ldd "$lavf" | grep -q "$pat" \
    || die "$(basename "$lavf") is not linked against $FFMPEG_TLS - https support missing"
  log "Verified: $(basename "$lavf") links $(ldd "$lavf" | grep -o "${pat%\\.so}[^ ]*" | head -1)"
}

# ---------------------------------------------------------------------------
# build_ffmpeg_if_needed <version>
# ---------------------------------------------------------------------------
build_ffmpeg_if_needed() {
  local ver="$1"
  local deps_dir
  deps_dir="$(ffmpeg_deps_dir "$ver")"
  local stamp="$deps_dir/.ffmpeg-built-$ver-tls-$FFMPEG_TLS-xml2-$LIBXML2_VERSION"

  if [[ -f "$stamp" ]]; then
    log "FFmpeg $ver already built - skipping"
    return 0
  fi

  mkdir -p "$deps_dir"
  local ff_src="$SRC_DIR/ffmpeg"

  log "Fetching FFmpeg $ver"
  if [[ ! -d "$ff_src/.git" ]]; then
    git clone https://github.com/FFmpeg/FFmpeg.git "$ff_src"
  fi
  ( cd "$ff_src"
    git fetch --tags --prune
    git reset --hard HEAD
    git clean -fd
    git checkout "n${ver}"
  )

  apply_patches "$ff_src" "ffmpeg" "$ver"

  ( cd "$ff_src" && make distclean >/dev/null 2>&1 || true )

  local hwdec_flags="--enable-vaapi --enable-vdpau"
  [[ "$ARCH" == "aarch64" ]] && hwdec_flags="--enable-vaapi --enable-v4l2_m2m"

  local zvbi_deps="$WORK_DIR/deps-zvbi"
  local xml2_deps="$WORK_DIR/deps-xml2"
  export PKG_CONFIG_PATH="${zvbi_deps}/lib/pkgconfig:${xml2_deps}/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"

  local tls_flags
  tls_flags="$(ffmpeg_tls_flags)" || exit 1

  log "Configuring FFmpeg $ver ($ARCH)"
  ( cd "$ff_src"
    ./configure                                               \
      --prefix="$deps_dir"                                   \
      --enable-shared                                        \
      --disable-static                                       \
      --disable-programs                                     \
      --disable-doc                                          \
      --disable-debug                                        \
      --cpu=generic                                          \
      --enable-runtime-cpudetect                             \
      --disable-encoders                                     \
      --disable-decoder=png                                  \
      --disable-decoder=apng                                 \
      --disable-encoder=png                                  \
      --disable-encoder=apng                                 \
      --disable-parser=png                                   \
      --disable-demuxer=apng                                 \
      --disable-decoder=magicyuv                             \
      --disable-demuxer=image_png_pipe                       \
      --disable-muxer=apng                                   \
      --disable-muxer=image2                                 \
      --disable-avdevice                                     \
      --enable-pic                                           \
      --disable-lzma                                         \
      --disable-bzlib                                        \
      --enable-libzvbi                                       \
      --enable-libdav1d                                      \
      --enable-libxml2                                       \
      --extra-cflags="-I${zvbi_deps}/include -I${xml2_deps}/include" \
      --extra-ldflags="-L${zvbi_deps}/lib -Wl,-Bstatic -lzvbi -lpng -Wl,-Bdynamic" \
      --enable-swresample                                    \
      --enable-swscale                                       \
      $tls_flags                                             \
      $hwdec_flags                                           \
      || die "FFmpeg $ver configure failed"
  )
  verify_ffmpeg_tls_config "$ff_src"
  grep -q '^CONFIG_DASH_DEMUXER=yes' "$ff_src/ffbuild/config.mak" \
    || die "FFmpeg configured without the dash demuxer (libxml2 not found) - see $ff_src/ffbuild/config.log"
  log "FFmpeg DASH demuxer enabled (static libxml2 $LIBXML2_VERSION)"

  log "Building FFmpeg $ver"
  ( cd "$ff_src" && make -j"$JOBS" && make install ) || die "FFmpeg $ver build failed"
  verify_ffmpeg_tls_linked "$deps_dir"
  if readelf -d "$deps_dir"/lib/libavformat.so.* 2>/dev/null | grep -q "libxml2\.so"; then
    die "libavformat links a shared libxml2 - it must be the static build from $WORK_DIR/deps-xml2"
  fi

  find "$deps_dir/lib" -name "libavcodec.so*" | grep -q . \
    || die "FFmpeg $ver build produced no libavcodec.so"

  # Bake RUNPATH=$ORIGIN into each FFmpeg .so so that, e.g., libavcodec
  # finds libdav1d in the same directory it lives in. Threading the rpath
  # through configure --extra-ldflags is unreliable (shell-vs-Make-vs-libtool
  # expansion of the literal '$ORIGIN' string is fragile across versions);
  # using patchelf post-install is deterministic.
  command -v patchelf >/dev/null || die "patchelf not installed - apt install patchelf"
  for so in "$deps_dir/lib"/lib*.so.*; do
    [[ -f "$so" && ! -L "$so" ]] || continue
    patchelf --set-rpath '$ORIGIN' "$so" \
      || die "patchelf failed on $so"
  done
  log "FFmpeg $ver: patched RUNPATH=\$ORIGIN on $(find "$deps_dir/lib" -maxdepth 1 -name 'lib*.so.*' -not -type l | wc -l) library files"

  log "FFmpeg $ver built successfully"
  echo "$ver" > "$stamp"
}


# ---------------------------------------------------------------------------
# hide_system_libs / restore_system_libs
#
# Temporarily rename system .so symlinks that we don't want mpv to pick up.
# mpv's meson finds these by scanning /usr/lib directly, bypassing PKG_CONFIG_PATH.
# ---------------------------------------------------------------------------
HIDDEN_SYSTEM_LIBS=()

hide_system_libs() {
  local libs=(
    /usr/lib/x86_64-linux-gnu/libavdevice.so
    /usr/lib/x86_64-linux-gnu/libcdio.so
    /usr/lib/x86_64-linux-gnu/libcdio_paranoia.so
    /usr/lib/x86_64-linux-gnu/libcdio_cdda.so
  )
  HIDDEN_SYSTEM_LIBS=()
  for lib in "${libs[@]}"; do
    if [[ -f "$lib" ]]; then
      maybe_sudo mv "$lib" "${lib}.mpvbak"
      HIDDEN_SYSTEM_LIBS+=("$lib")
      log "Hidden: $lib"
    fi
  done
}

restore_system_libs() {
  for lib in "${HIDDEN_SYSTEM_LIBS[@]}"; do
    [[ -f "${lib}.mpvbak" ]] && maybe_sudo mv "${lib}.mpvbak" "$lib"
  done
  HIDDEN_SYSTEM_LIBS=()
}

# ---------------------------------------------------------------------------
# build_libmpv_tag <mpv-tag>
# ---------------------------------------------------------------------------
build_libmpv_tag() {
  local tag="$1"
  local ff_ver
  ff_ver="$(ffmpeg_version_for_tag "$tag")"
  local deps_dir
  deps_dir="$(ffmpeg_deps_dir "$ff_ver")"

  local mpv_src="$SRC_DIR/mpv"
  local build_dir="$BUILD_DIR/mpv-$tag"
  local stage_dir="$BUILD_DIR/stage-$tag"
  local sdk_dir="$OUT_DIR/sdk-$tag"
  local runtime_dir="$OUT_DIR/runtime-$tag"

  log "Building libmpv $tag (FFmpeg $ff_ver, $ARCH)"

  if [[ ! -d "$mpv_src/.git" ]]; then
    git clone https://github.com/mpv-player/mpv.git "$mpv_src"
  fi
  ( cd "$mpv_src"
    git fetch --tags --prune
    git reset --hard HEAD
    git clean -fd
    git checkout "$tag"
    git submodule update --init --recursive
  )

  apply_patches "$mpv_src" "mpv" "$tag"

  rm -rf "$build_dir" "$stage_dir"
  mkdir -p "$build_dir" "$stage_dir"

  local placebo_deps="$WORK_DIR/deps-placebo"
  local displayinfo_deps="$WORK_DIR/deps-displayinfo"
  local waylandprot_deps="$WORK_DIR/deps-wayland-protocols"
  export PKG_CONFIG_PATH="$deps_dir/lib/pkgconfig:$placebo_deps/lib/pkgconfig:$displayinfo_deps/lib/pkgconfig:$waylandprot_deps/share/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export LD_LIBRARY_PATH="$deps_dir/lib:$placebo_deps/lib:$placebo_deps/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  # Override system pkg-config so our FFmpeg and placebo take priority
  # Include multiarch path for Debian/Ubuntu where meson installs to lib/x86_64-linux-gnu
  local placebo_pc_dir
  if [[ -f "$placebo_deps/lib/x86_64-linux-gnu/pkgconfig/libplacebo.pc" ]]; then
    placebo_pc_dir="$placebo_deps/lib/x86_64-linux-gnu/pkgconfig"
  else
    placebo_pc_dir="$placebo_deps/lib/pkgconfig"
  fi
  export PKG_CONFIG_LIBDIR="$deps_dir/lib/pkgconfig:$placebo_pc_dir:/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig"

  local vaapi_flag="-Dvaapi=auto"
  local v4l2_flag=""
  if [[ "$ARCH" == "aarch64" ]]; then
    vaapi_flag="-Dvaapi=auto"
    v4l2_flag=""
  fi

  local version_suffix_flag=()
  grep -q "version-suffix" "$mpv_src/meson.build" 2>/dev/null \
    && version_suffix_flag=("-Dversion-suffix=-yauiclient")

  hide_system_libs
  trap "restore_system_libs" EXIT
  ( cd "$mpv_src"
    meson setup "$build_dir"          \
      --prefix="$stage_dir"           \
      --buildtype=release             \
      --default-library=shared        \
      --wrap-mode=nodownload          \
      -Dlibmpv=true                   \
      -Dcplayer=false                 \
      -Dgl=enabled                    \
      -Dlua=luajit                    \
      -Dlcms2=enabled                 \
      -Dlibbluray=disabled            \
      $vaapi_flag                     \
      $v4l2_flag                      \
      -Dx11=enabled                   \
      -Dwayland=enabled               \
      -Ddrm=enabled                   \
      -Degl=enabled                   \
      -Degl-x11=enabled               \
      -Degl-wayland=enabled           \
      -Degl-drm=enabled               \
      -Dalsa=enabled                  \
      -Dpulse=enabled                 \
      -Dpipewire=enabled              \
      -Dvulkan=disabled               \
      -Dd3d11=disabled                \
      -Djavascript=disabled           \
      -Dcaca=disabled                 \
      -Drubberband=disabled           \
      -Dzimg=disabled                 \
      -Dsdl2-audio=disabled           \
      -Dsdl2-video=disabled           \
      -Dvapoursynth=disabled          \
      -Dsndio=disabled                \
      -Dopenal=disabled               \
      -Djack=disabled                 \
      -Dsixel=disabled                \
      -Dc_link_args='-Wl,-rpath,$ORIGIN' \
      "${version_suffix_flag[@]}"
  )

  log "Compiling libmpv"
  ninja -C "$build_dir" -j"$JOBS"
  ninja -C "$build_dir" install

  local so
  so="$(find "$build_dir" -maxdepth 2 -name "libmpv.so*" | head -1)"
  [[ -n "$so" ]] || die "libmpv.so not found after build of $tag"

  log "Shared library dependencies:"
  ldd "$so" || true

  # Verify both display servers are linked - catches the case where a build
  # dep went missing in CI and meson silently dropped a feature.
  log "Verifying X11 and Wayland backends linked into libmpv"
  local ldd_output
  ldd_output="$(ldd "$so" 2>/dev/null || true)"
  if ! grep -q "libX11\.so" <<<"$ldd_output"; then
    die "libmpv.so is not linked against libX11 - X11 support missing. Install libx11-dev and rebuild."
  fi
  if ! grep -q "libwayland-client\.so" <<<"$ldd_output"; then
    die "libmpv.so is not linked against libwayland-client - Wayland support missing. Install libwayland-dev wayland-protocols libxkbcommon-dev and rebuild."
  fi
  if ! grep -q "libEGL\.so" <<<"$ldd_output"; then
    die "libmpv.so is not linked against libEGL - EGL support missing. Install libegl1-mesa-dev and rebuild."
  fi
  log "Verified: X11 + Wayland + EGL all present in libmpv.so"

  # SDK assembly
  rm -rf "$sdk_dir"
  mkdir -p "$sdk_dir/lib/pkgconfig" "$sdk_dir/include"
  find "$stage_dir/lib" -name "libmpv.so*" -exec cp -Pf {} "$sdk_dir/lib/" \;
  cp -R "$stage_dir/include/mpv" "$sdk_dir/include/"
  cat > "$sdk_dir/lib/pkgconfig/libmpv.pc" <<PC
prefix=\${pcfiledir}/../../..
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: mpv
Description: mpv media player (shared library) - yauiclient build
Version: $tag
Libs: -L\${libdir} -lmpv
Libs.private: -lavcodec -lavformat -lavutil -lavfilter -lswresample -lswscale
Cflags: -I\${includedir}
PC

  # Runtime assembly
  rm -rf "$runtime_dir"
  mkdir -p "$runtime_dir"
  find "$stage_dir/lib" -name "libmpv.so*" -exec cp -Pf {} "$runtime_dir/" \;

  # Include source-built libplacebo in runtime (handle Debian multiarch path)
  find "$WORK_DIR/deps-placebo/lib" -name "libplacebo.so*" -exec cp -Pf {} "$runtime_dir/" \;

  # Include source-built libdisplay-info in runtime
  find "$WORK_DIR/deps-displayinfo/lib" -name "libdisplay-info.so*" -exec cp -Pf {} "$runtime_dir/" \;

  # Bundle libraries with unstable SONAMEs across Debian/Ubuntu releases.
  # Debian 12 (the build container) has these at SONAMEs that may differ from
  # Ubuntu 26.04 / Debian 13 / future Ubuntu LTS:
  #   libjpeg.so.62        - Debian ships .62 (legacy IJG-API), Ubuntu 26.04 has .8
  #   libluajit-5.1.so.2   - Not installed by default on Ubuntu 26.04
  #   libdav1d.so.6        - Ubuntu 26.04 has libdav1d.so.7 (SONAME bumped)
  # libbluray is excluded entirely — explicitly -Dlibbluray=disabled in the
  # mpv meson setup above. Ubuntu 26.04 has libbluray.so.3 (SONAME bumped
  # from .2) and the libbluray.so.2 in Debian 12 has a libxml2 ABI dep that
  # Ubuntu 26.04 doesn't ship. Easier to just not link it.
  for sysso in libjpeg.so.62 libluajit-5.1.so.2 libdav1d.so.6; do
    found=""
    for libpath in /usr/lib/x86_64-linux-gnu /usr/lib/aarch64-linux-gnu /usr/lib64 /usr/lib; do
      if [[ -f "$libpath/$sysso" ]]; then
        log "Bundling $sysso from $libpath"
        find "$libpath" -maxdepth 1 -name "${sysso}*" -exec cp -Pf {} "$runtime_dir/" \;
        found=1
        break
      fi
    done
    [[ -z "$found" ]] && log "WARNING: $sysso not found in build container - runtime tarball will be incomplete"
  done

  # Also install libplacebo and libdisplay-info to INSTALL_PREFIX so yauiclient can find them
  if [[ -n "$INSTALL_PREFIX" ]]; then
    find "$WORK_DIR/deps-placebo/lib" -name "libplacebo.so*" -exec cp -Pf {} "$INSTALL_PREFIX/lib/" \;
    find "$WORK_DIR/deps-displayinfo/lib" -name "libdisplay-info.so*" -exec cp -Pf {} "$INSTALL_PREFIX/lib/" \;
  fi

  for f in "$deps_dir/lib"/libavcodec.so.* \
           "$deps_dir/lib"/libavformat.so.* \
           "$deps_dir/lib"/libavutil.so.*   \
           "$deps_dir/lib"/libavfilter.so.* \
           "$deps_dir/lib"/libswresample.so.* \
           "$deps_dir/lib"/libswscale.so.*; do
    [[ -f "$f" ]] && cp -Pf "$f" "$runtime_dir/"
  done

  # Optional install to prefix
  if [[ -n "$INSTALL_PREFIX" ]]; then
    log "Installing to $INSTALL_PREFIX"
    mkdir -p "$INSTALL_PREFIX/lib/pkgconfig" "$INSTALL_PREFIX/include"
    find "$stage_dir/lib" -name "libmpv.so*" -exec cp -Pf {} "$INSTALL_PREFIX/lib/" \;
    cp -R "$stage_dir/include/mpv" "$INSTALL_PREFIX/include/"
    cp -f "$sdk_dir/lib/pkgconfig/libmpv.pc" "$INSTALL_PREFIX/lib/pkgconfig/" 2>/dev/null || true
  fi

  # Tarballs
  ( cd "$runtime_dir" && tar czf "$OUT_DIR/libmpv-runtime-$tag-linux-$ARCH$TARBALL_SUFFIX.tar.gz" . )
  ( cd "$sdk_dir"     && tar czf "$OUT_DIR/libmpv-sdk-$tag-linux-$ARCH$TARBALL_SUFFIX.tar.gz" . )

  sha256sum "$OUT_DIR/libmpv-runtime-$tag-linux-$ARCH$TARBALL_SUFFIX.tar.gz" | awk '{print $1}' > "$OUT_DIR/libmpv-runtime-$tag-linux-$ARCH$TARBALL_SUFFIX.sha256"
  sha256sum "$OUT_DIR/libmpv-sdk-$tag-linux-$ARCH$TARBALL_SUFFIX.tar.gz"     | awk '{print $1}' > "$OUT_DIR/libmpv-sdk-$tag-linux-$ARCH$TARBALL_SUFFIX.sha256"

  log "Done: $tag"
  log "  SDK:     $OUT_DIR/libmpv-sdk-$tag-linux-$ARCH$TARBALL_SUFFIX.tar.gz"
  log "  SHA256:  $OUT_DIR/libmpv-sdk-$tag-linux-$ARCH$TARBALL_SUFFIX.sha256"
  log "  Runtime: $OUT_DIR/libmpv-runtime-$tag-linux-$ARCH$TARBALL_SUFFIX.tar.gz"
  log "  SHA256:  $OUT_DIR/libmpv-runtime-$tag-linux-$ARCH$TARBALL_SUFFIX.sha256"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
log "FFmpeg 8 version : $FFMPEG8_VERSION  (default for all mpv tags)"
log "FFmpeg 7 version : $FFMPEG7_VERSION  (legacy fallback)"
log "FFmpeg 6 version : $FFMPEG6_VERSION  (legacy fallback)"
log "FFmpeg TLS       : $FFMPEG_TLS"
log "libxml2 version  : $LIBXML2_VERSION (static, DASH)"
log "libzvbi version  : $ZVBI_VERSION"
log "libplacebo ver   : $LIBPLACEBO_VERSION"
log "libdisplay-info  : $LIBDISPLAY_INFO_VERSION"
log "wayland-protocols: $WAYLAND_PROTOCOLS_VERSION"
log "MPV tags         : ${MPV_TAGS[*]}"
log "Architecture     : $ARCH"
log "Tarball suffix   : $TARBALL_SUFFIX"

declare -A ff_versions_needed
for tag in "${MPV_TAGS[@]}"; do
  ff_versions_needed["$(ffmpeg_version_for_tag "$tag")"]=1
done

build_libzvbi_if_needed
build_libxml2_if_needed
build_libplacebo_if_needed
build_libdisplay_info_if_needed
build_wayland_protocols_if_needed

for ver in "${!ff_versions_needed[@]}"; do
  build_ffmpeg_if_needed "$ver"
done

for tag in "${MPV_TAGS[@]}"; do
  build_libmpv_tag "$tag"
done

log "All builds complete. Output in: $OUT_DIR"