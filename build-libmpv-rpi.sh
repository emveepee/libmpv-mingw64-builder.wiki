#!/usr/bin/env bash
# build-libmpv-rpi.sh
#
# Builds a yauiclient-optimised libmpv SDK for Raspberry Pi (aarch64).
# Targets RPi3/4/5 running RPiOS Bookworm 64-bit or LibreELEC-like systems.
#
# Output per tag:
#   libmpv-sdk-vX.X.X-linux-aarch64.tar.gz    headers + .so + pkgconfig
#   libmpv-runtime-vX.X.X-linux-aarch64.tar.gz libmpv.so + FFmpeg .so files
#
# Feature profile:
#   OpenGL ES 3.0 render API, V4L2M2M hwdec (H.264/HEVC/MPEG-2),
#   DRM/KMS + GBM output, LuaJIT, Blu-ray, teletext (libzvbi),
#   network (http + https/TLS via system GnuTLS, HLS, DASH via static libxml2) + local playback.
#   No Vulkan, no VAAPI, no encoders, no capture devices.
#
# Prerequisites - RPiOS Bookworm (64-bit):
#   sudo apt install -y \
#     build-essential nasm yasm pkg-config meson ninja-build cmake git \
#     autoconf automake libtool gettext autopoint \
#     libass-dev libfreetype6-dev libfribidi-dev libharfbuzz-dev \
#     libbluray-dev liblcms2-dev libluajit-5.1-dev \
#     libfontconfig-dev libjpeg-dev zlib1g-dev libpng-dev \
#     libdrm-dev libgbm-dev libegl1-mesa-dev libgles2-mesa-dev \
#     libv4l-dev v4l-utils \
#     libgnutls28-dev python3-pip python3-setuptools
#
# Usage:
#   ./build-libmpv-rpi.sh v0.41.0 [v0.40.0 ...]
#
# Environment overrides (all optional):
#   FFMPEG6_VERSION    FFmpeg 6.x version (default: 6.1.1) - mpv < v0.40.0
#   FFMPEG7_VERSION    FFmpeg 7.x version (default: 7.1.1) - mpv >= v0.40.0
#   FFMPEG_TLS         FFmpeg TLS backend for https: gnutls|openssl|none
#   LIBXML2_VERSION    libxml2 version, static into avformat for DASH
#                      (default: 2.15.4)
#                      (default: gnutls)
#   ZVBI_VERSION       libzvbi version (default: 0.2.44)
#   LIBPLACEBO_VERSION libplacebo version (default: 7.351.0)
#   CUSTOM_PATCH_DIR   directory with ffmpeg/ and/or mpv/ patch subdirs
#   WORK_DIR           scratch space  (default: $PWD/work)
#   OUT_DIR            output tarballs (default: $PWD/out)
#   INSTALL_PREFIX     install prefix  (default: $HOME/.local)
#   JOBS               parallel jobs   (default: nproc)

set -euo pipefail

# ---------------------------------------------------------------------------
# Platform guard
# ---------------------------------------------------------------------------
ARCH="$(uname -m)"
if [[ "$ARCH" != "aarch64" ]]; then
  echo "ERROR: this script is for aarch64 only (detected: $ARCH)" >&2
  echo "       Use build-libmpv-linux.sh for x86_64." >&2
  exit 2
fi

MULTIARCH="$(dpkg-architecture -qDEB_HOST_MULTIARCH 2>/dev/null || echo "aarch64-linux-gnu")"

# ---------------------------------------------------------------------------
# Argument validation
# ---------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
  echo "Usage: $0 v0.41.0 [v0.40.0 ...]" >&2
  exit 2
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
ZVBI_VERSION="${ZVBI_VERSION:-0.2.44}"
FFMPEG_TLS="${FFMPEG_TLS:-gnutls}"
LIBXML2_VERSION="${LIBXML2_VERSION:-2.15.4}"
LIBPLACEBO_VERSION="${LIBPLACEBO_VERSION:-7.351.0}"
CUSTOM_PATCH_DIR="${CUSTOM_PATCH_DIR:-}"
WORK_DIR="${WORK_DIR:-$PWD/work}"
SRC_DIR="$WORK_DIR/src"
BUILD_DIR="$WORK_DIR/build"
OUT_DIR="${OUT_DIR:-$PWD/out}"
INSTALL_PREFIX="${INSTALL_PREFIX:-$HOME/.local}"
JOBS="${JOBS:-$(nproc)}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
log()          { printf "\n==> %s\n" "$*"; }
die()          { echo "ERROR: $*" >&2; exit 1; }
require_tool() { for t in "$@"; do command -v "$t" &>/dev/null || die "'$t' not found - install it first"; done; }

maybe_sudo() { if [[ $EUID -eq 0 ]]; then "$@"; else sudo "$@"; fi; }

ffmpeg_version_for_tag() {
  local minor
  minor="$(echo "$1" | sed 's/^v[0-9]*\.\([0-9]*\)\..*/\1/')"
  [[ "$minor" -ge 40 ]] && echo "$FFMPEG7_VERSION" || echo "$FFMPEG6_VERSION"
}

ffmpeg_deps_dir() {
  local major="${1%%.*}"
  echo "$WORK_DIR/deps-ffmpeg${major}"
}

# ---------------------------------------------------------------------------
# Pre-flight
# ---------------------------------------------------------------------------
require_tool git meson ninja pkg-config tar dpkg-architecture

if ! pkg-config --exists luajit 2>/dev/null; then
  log "WARNING: luajit not found - mpv will build without Lua support"
fi

mkdir -p "$SRC_DIR" "$BUILD_DIR" "$OUT_DIR"

# ---------------------------------------------------------------------------
# apply_patches
# ---------------------------------------------------------------------------
apply_patches() {
  local repo="$1" subdir="$2"
  [[ -z "$CUSTOM_PATCH_DIR" ]] && return 0
  local patch_dir="$CUSTOM_PATCH_DIR/$subdir"
  [[ -d "$patch_dir" ]] || return 0
  log "Applying $subdir patches from $patch_dir"
  shopt -s nullglob
  for p in "$patch_dir"/*.patch; do
    echo "  patch: $(basename "$p")"
    ( cd "$repo" && patch -p1 < "$p" )
  done
  shopt -u nullglob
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

  if ! command -v autopoint &>/dev/null || ! command -v libtool &>/dev/null; then
    maybe_sudo apt-get install -y autoconf automake libtool autopoint gettext
  fi
  require_tool autoconf automake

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

  ( cd "$src"
    [[ -f README ]]    || touch README
    [[ -f AUTHORS ]]   || touch AUTHORS
    [[ -f NEWS ]]      || touch NEWS
    [[ -f ChangeLog ]] || touch ChangeLog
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

  rm -f "$deps_dir/lib/libzvbi.so"*
  rm -f "$deps_dir/lib/libzvbi.la"

  [[ -f "$deps_dir/lib/libzvbi.a" ]] || die "libzvbi.a not found after build"
  log "libzvbi built: $deps_dir/lib/libzvbi.a"
  echo "$ZVBI_VERSION" > "$stamp"
}

# ---------------------------------------------------------------------------
# build_libplacebo_if_needed
#
# No Vulkan, no glslang, no shaderc — OpenGL ES only.
# Uses aarch64-correct pkgconfig paths.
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

  log "Configuring libplacebo $LIBPLACEBO_VERSION (OpenGL ES, no Vulkan)"
  local build_dir="$BUILD_DIR/placebo-$LIBPLACEBO_VERSION"
  rm -rf "$build_dir"

  ( cd "$src"
    meson setup "$build_dir"          \
      --prefix="$deps_dir"            \
      --buildtype=release             \
      --default-library=shared        \
      --wrap-mode=nodownload          \
      -Dvulkan=disabled               \
      -Dd3d11=disabled                \
      -Dopengl=enabled                \
      -Dglslang=disabled              \
      -Dshaderc=disabled              \
      -Dlcms=disabled                 \
      -Ddovi=disabled                 \
      -Dunwind=disabled               \
      -Dtests=false                   \
      -Dbench=false                   \
      -Dfuzz=false
  )

  log "Building libplacebo $LIBPLACEBO_VERSION"
  ninja -C "$build_dir" -j"$JOBS"
  ninja -C "$build_dir" install

  local so
  so="$(find "$deps_dir/lib" -name "libplacebo.so*" | head -1)"
  [[ -n "$so" ]] || die "libplacebo.so not found after build"
  log "libplacebo built: $(basename "$so")"
  log "Dependencies:"
  ldd "$so" | grep -v "linux-vdso\|ld-linux\|libc\.\|libm\.\|libstdc\+\+\|libgcc" || true

  echo "$LIBPLACEBO_VERSION" > "$stamp"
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
#
# aarch64-specific:
#   - v4l2_m2m enabled (H.264/HEVC/MPEG-2 hwdec)
#   - vaapi/vdpau disabled (not available on RPi)
#   - libdrm enabled (required for v4l2m2m DRM prime)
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

  apply_patches "$ff_src" "ffmpeg"
  ( cd "$ff_src" && make distclean >/dev/null 2>&1 || true )

  local zvbi_deps="$WORK_DIR/deps-zvbi"
  local xml2_deps="$WORK_DIR/deps-xml2"
  export PKG_CONFIG_PATH="${zvbi_deps}/lib/pkgconfig:${xml2_deps}/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"

  local tls_flags
  tls_flags="$(ffmpeg_tls_flags)" || exit 1

  log "Configuring FFmpeg $ver (aarch64 / RPi)"
  ( cd "$ff_src"
    ./configure                                               \
      --prefix="$deps_dir"                                   \
      --enable-shared                                        \
      --disable-static                                       \
      --disable-programs                                     \
      --disable-doc                                          \
      --disable-debug                                        \
      --disable-encoders                                     \
      --disable-decoder=png                                  \
      --disable-decoder=apng                                 \
      --disable-encoder=png                                  \
      --disable-encoder=apng                                 \
      --disable-parser=png                                   \
      --disable-demuxer=apng                                 \
      --disable-demuxer=image_png_pipe                       \
      --disable-muxer=apng                                   \
      --disable-muxer=image2                                 \
      --disable-avdevice                                     \
      --disable-vaapi                                        \
      --disable-vdpau                                        \
      --enable-v4l2_m2m                                      \
      --enable-libdrm                                        \
      --enable-pic                                           \
      --disable-lzma                                         \
      --disable-bzlib                                        \
      --enable-libzvbi                                       \
      --enable-libxml2                                       \
      --extra-cflags="-I${zvbi_deps}/include -I${xml2_deps}/include" \
      --extra-ldflags="-L${zvbi_deps}/lib -Wl,-Bstatic -lzvbi -lpng -Wl,-Bdynamic" \
      --enable-swresample                                    \
      --enable-swscale                                       \
      $tls_flags                                             \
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

  log "FFmpeg $ver built successfully"
  echo "$ver" > "$stamp"
}

# ---------------------------------------------------------------------------
# hide_system_libs / restore_system_libs
#
# Uses $MULTIARCH so paths are correct on aarch64-linux-gnu.
# ---------------------------------------------------------------------------
HIDDEN_SYSTEM_LIBS=()

hide_system_libs() {
  local libs=(
    /usr/lib/${MULTIARCH}/libavdevice.so
    /usr/lib/${MULTIARCH}/libcdio.so
    /usr/lib/${MULTIARCH}/libcdio_paranoia.so
    /usr/lib/${MULTIARCH}/libcdio_cdda.so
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
#
# aarch64-specific meson flags:
#   -Dvaapi=disabled      no VAAPI on RPi
#   -Dv4l2=enabled        V4L2M2M hwdec
#   -Ddrm=enabled         KMS/DRM output (needed for LE headless target)
#   -Dgbm=enabled         GBM surface support
#   -Dopenal=disabled     no OpenAL on RPi typically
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

  log "Building libmpv $tag (FFmpeg $ff_ver, aarch64)"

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

  apply_patches "$mpv_src" "mpv"

  rm -rf "$build_dir" "$stage_dir"
  mkdir -p "$build_dir" "$stage_dir"

  local placebo_deps="$WORK_DIR/deps-placebo"

  # Resolve placebo pkgconfig path — meson installs to lib/ on aarch64
  # (no multiarch subdir unlike Debian x86_64)
  local placebo_pc_dir="$placebo_deps/lib/pkgconfig"
  if [[ -f "$placebo_deps/lib/${MULTIARCH}/pkgconfig/libplacebo.pc" ]]; then
    placebo_pc_dir="$placebo_deps/lib/${MULTIARCH}/pkgconfig"
  fi

  export PKG_CONFIG_PATH="$deps_dir/lib/pkgconfig:$placebo_pc_dir${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export PKG_CONFIG_LIBDIR="$deps_dir/lib/pkgconfig:$placebo_pc_dir:/usr/lib/${MULTIARCH}/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig"
  export LD_LIBRARY_PATH="$deps_dir/lib:$placebo_deps/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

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
        -Dlibbluray=enabled             \
        -Dvaapi=disabled                \
        -Ddrm=enabled                   \
        -Dgbm=enabled                   \
        -Degl-drm=enabled               \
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
        "${version_suffix_flag[@]}"
  )

  log "Compiling libmpv $tag"
  ninja -C "$build_dir" -j"$JOBS"
  ninja -C "$build_dir" install
  restore_system_libs
  trap - EXIT

  local so
  so="$(find "$build_dir" -maxdepth 2 -name "libmpv.so*" | head -1)"
  [[ -n "$so" ]] || die "libmpv.so not found after build of $tag"

  log "Shared library dependencies:"
  ldd "$so" || true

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
Description: mpv media player (shared library) - yauiclient RPi build
Version: $tag
Libs: -L\${libdir} -lmpv
Libs.private: -lavcodec -lavformat -lavutil -lavfilter -lswresample -lswscale
Cflags: -I\${includedir}
PC

  # Runtime assembly
  rm -rf "$runtime_dir"
  mkdir -p "$runtime_dir"
  find "$stage_dir/lib" -name "libmpv.so*" -exec cp -Pf {} "$runtime_dir/" \;
  find "$placebo_deps/lib" -name "libplacebo.so*" -exec cp -Pf {} "$runtime_dir/" \;

  for f in "$deps_dir/lib"/libavcodec.so.*   \
           "$deps_dir/lib"/libavformat.so.*  \
           "$deps_dir/lib"/libavutil.so.*    \
           "$deps_dir/lib"/libavfilter.so.*  \
           "$deps_dir/lib"/libswresample.so.* \
           "$deps_dir/lib"/libswscale.so.*; do
    [[ -f "$f" ]] && cp -Pf "$f" "$runtime_dir/"
  done

  # Optional install to prefix
  if [[ -n "$INSTALL_PREFIX" ]]; then
    log "Installing to $INSTALL_PREFIX"
    mkdir -p "$INSTALL_PREFIX/lib/pkgconfig" "$INSTALL_PREFIX/include"
    find "$stage_dir/lib" -name "libmpv.so*" -exec cp -Pf {} "$INSTALL_PREFIX/lib/" \;
    find "$placebo_deps/lib" -name "libplacebo.so*" -exec cp -Pf {} "$INSTALL_PREFIX/lib/" \;
    cp -R "$stage_dir/include/mpv" "$INSTALL_PREFIX/include/"
    cp -f "$sdk_dir/lib/pkgconfig/libmpv.pc" "$INSTALL_PREFIX/lib/pkgconfig/" 2>/dev/null || true
  fi

  # Tarballs
  ( cd "$runtime_dir" && tar czf "$OUT_DIR/libmpv-runtime-$tag-linux-aarch64.tar.gz" . )
  ( cd "$sdk_dir"     && tar czf "$OUT_DIR/libmpv-sdk-$tag-linux-aarch64.tar.gz" . )

  sha256sum "$OUT_DIR/libmpv-runtime-$tag-linux-aarch64.tar.gz" \
    | awk '{print $1}' > "$OUT_DIR/libmpv-runtime-$tag-linux-aarch64.sha256"
  sha256sum "$OUT_DIR/libmpv-sdk-$tag-linux-aarch64.tar.gz" \
    | awk '{print $1}' > "$OUT_DIR/libmpv-sdk-$tag-linux-aarch64.sha256"

  log "Done: $tag"
  log "  SDK:     $OUT_DIR/libmpv-sdk-$tag-linux-aarch64.tar.gz"
  log "  SHA256:  $OUT_DIR/libmpv-sdk-$tag-linux-aarch64.sha256"
  log "  Runtime: $OUT_DIR/libmpv-runtime-$tag-linux-aarch64.tar.gz"
  log "  SHA256:  $OUT_DIR/libmpv-runtime-$tag-linux-aarch64.sha256"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
log "FFmpeg 6 version : $FFMPEG6_VERSION  (mpv < v0.40.0)"
log "FFmpeg 7 version : $FFMPEG7_VERSION  (mpv >= v0.40.0)"
log "FFmpeg TLS       : $FFMPEG_TLS"
log "libxml2 version  : $LIBXML2_VERSION (static, DASH)"
log "libzvbi version  : $ZVBI_VERSION"
log "libplacebo ver   : $LIBPLACEBO_VERSION"
log "MPV tags         : ${MPV_TAGS[*]}"
log "Architecture     : $ARCH ($MULTIARCH)"

declare -A ff_versions_needed
for tag in "${MPV_TAGS[@]}"; do
  ff_versions_needed["$(ffmpeg_version_for_tag "$tag")"]=1
done

build_libzvbi_if_needed
build_libxml2_if_needed
build_libplacebo_if_needed

for ver in "${!ff_versions_needed[@]}"; do
  build_ffmpeg_if_needed "$ver"
done

for tag in "${MPV_TAGS[@]}"; do
  build_libmpv_tag "$tag"
done

log "All builds complete. Output in: $OUT_DIR"