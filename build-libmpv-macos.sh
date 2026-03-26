#!/usr/bin/env bash
# build-libmpv-macos.sh
#
# Builds a yauiclient-optimised libmpv SDK for macOS x86_64 / arm64.
#
# Output per tag:
#   libmpv-sdk-vX.X.X-macos-ARCH.tar.gz    headers + .dylib + pkgconfig
#   libmpv-runtime-vX.X.X-macos-ARCH.tar.gz libmpv.dylib + FFmpeg .dylib files
#
# Feature profile:
#   OpenGL render API, VideoToolbox hwdec, LuaJIT, Blu-ray,
#   teletext (libzvbi), network + local playback.
#   No Vulkan, no encoders, no capture devices.
#
# Prerequisites:
#   brew install cmake meson ninja pkg-config nasm autoconf automake \
#     libtool gettext luajit libbluray lcms2 libass freetype harfbuzz \
#     fribidi fontconfig jpeg-turbo zlib libpng
#
# Usage:
#   ./build-libmpv-macos.sh v0.41.0
#
# Environment overrides (all optional):
#   FFMPEG7_VERSION    FFmpeg 7.x version (default: 7.1.1)
#   ZVBI_VERSION       libzvbi version (default: 0.2.44)
#   LIBPLACEBO_VERSION libplacebo version (default: 7.351.0)
#   CUSTOM_PATCH_DIR   directory with ffmpeg/ and/or mpv/ patch subdirs
#   WORK_DIR           scratch space  (default: $PWD/work)
#   OUT_DIR            output tarballs (default: $PWD/out)
#   INSTALL_PREFIX     install prefix  (default: $HOME/.local)
#   JOBS               parallel jobs   (default: sysctl -n hw.logicalcpu)

set -euo pipefail

# ---------------------------------------------------------------------------
# Argument validation
# ---------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
  echo "Usage: $0 v0.41.0" >&2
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
FFMPEG7_VERSION="${FFMPEG7_VERSION:-7.1.1}"
ZVBI_VERSION="${ZVBI_VERSION:-0.2.44}"
LIBPLACEBO_VERSION="${LIBPLACEBO_VERSION:-7.351.0}"
CUSTOM_PATCH_DIR="${CUSTOM_PATCH_DIR:-}"
WORK_DIR="${WORK_DIR:-$PWD/work}"
SRC_DIR="$WORK_DIR/src"
BUILD_DIR="$WORK_DIR/build"
OUT_DIR="${OUT_DIR:-$PWD/out}"
INSTALL_PREFIX="${INSTALL_PREFIX:-$HOME/.local}"
JOBS="${JOBS:-$(sysctl -n hw.logicalcpu)}"
ARCH="$(uname -m)"

export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-13.0}"

BREW_PREFIX="$(brew --prefix)"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
log()          { printf "\n==> %s\n" "$*"; }
die()          { echo "ERROR: $*" >&2; exit 1; }
require_tool() { for t in "$@"; do command -v "$t" &>/dev/null || die "'$t' not found - install it first"; done; }

# ---------------------------------------------------------------------------
# Pre-flight
# ---------------------------------------------------------------------------
require_tool git meson ninja pkg-config tar brew

export PATH="$BREW_PREFIX/bin:$BREW_PREFIX/opt/gettext/bin:$PATH"
export PKG_CONFIG_PATH="$BREW_PREFIX/lib/pkgconfig:$BREW_PREFIX/opt/luajit/lib/pkgconfig:${PKG_CONFIG_PATH:-}"

if ! pkg-config --exists luajit 2>/dev/null; then
  log "WARNING: luajit not found via pkg-config - mpv will build without Lua support"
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
# build_libzvbi_if_needed
# ---------------------------------------------------------------------------
build_libzvbi_if_needed() {
  local deps_dir="$WORK_DIR/deps-zvbi"
  local stamp="$deps_dir/.zvbi-built-$ZVBI_VERSION"

  if [[ -f "$stamp" ]] && [[ -f "$deps_dir/lib/libzvbi.a" ]]; then
    log "libzvbi $ZVBI_VERSION already built - skipping"
    return 0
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
  ( cd "$src"
    [[ -f README ]]    || touch README
    [[ -f AUTHORS ]]   || touch AUTHORS
    [[ -f NEWS ]]      || touch NEWS
    [[ -f ChangeLog ]] || touch ChangeLog
    # Homebrew installs libtool as glibtool/glibtoolize
    if command -v glibtoolize &>/dev/null && ! command -v libtoolize &>/dev/null; then
      export LIBTOOLIZE="$(command -v glibtoolize)"
    fi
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
      CFLAGS="-O2 -fPIC -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET"
  )

  log "Building libzvbi $ZVBI_VERSION"
  make -C "$src" -j"$JOBS"
  make -C "$src" install

  rm -f "$deps_dir/lib/libzvbi.dylib"
  rm -f "$deps_dir/lib/libzvbi.la"

  [[ -f "$deps_dir/lib/libzvbi.a" ]] || die "libzvbi.a not found after build"
  log "libzvbi built: $deps_dir/lib/libzvbi.a"
  echo "$ZVBI_VERSION" > "$stamp"
}

# ---------------------------------------------------------------------------
# build_libplacebo_if_needed
# ---------------------------------------------------------------------------
build_libplacebo_if_needed() {
  local deps_dir="$WORK_DIR/deps-placebo"
  local stamp="$deps_dir/.placebo-built-$LIBPLACEBO_VERSION"

  if [[ -f "$stamp" ]] && find "$deps_dir/lib" -name "libplacebo.dylib" 2>/dev/null | grep -q .; then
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
    meson setup "$build_dir"        \
      --prefix="$deps_dir"          \
      --buildtype=release           \
      --default-library=shared      \
      --wrap-mode=nodownload        \
      -Dvulkan=disabled             \
      -Dd3d11=disabled              \
      -Dopengl=enabled              \
      -Dglslang=disabled            \
      -Dshaderc=disabled            \
      -Dlcms=disabled               \
      -Ddovi=disabled               \
      -Dunwind=disabled             \
      -Dtests=false                 \
      -Dbench=false                 \
      -Dfuzz=false
  )

  log "Building libplacebo $LIBPLACEBO_VERSION"
  ninja -C "$build_dir" -j"$JOBS"
  ninja -C "$build_dir" install

  local dylib
  dylib="$(find "$deps_dir/lib" -name "libplacebo.dylib" | head -1)"
  [[ -n "$dylib" ]] || die "libplacebo.dylib not found after build"

  log "libplacebo built: $(basename "$dylib")"
  log "Dependencies:"
  otool -L "$dylib" | grep -v "/System\|/usr/lib" || true

  echo "$LIBPLACEBO_VERSION" > "$stamp"
}

# ---------------------------------------------------------------------------
# build_ffmpeg_if_needed <version>
# ---------------------------------------------------------------------------
build_ffmpeg_if_needed() {
  local ver="$1"
  local deps_dir="$WORK_DIR/deps-ffmpeg7"
  local stamp="$deps_dir/.ffmpeg-built-$ver"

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
  export PKG_CONFIG_PATH="${zvbi_deps}/lib/pkgconfig:$BREW_PREFIX/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"

  log "Configuring FFmpeg $ver ($ARCH, macOS $MACOSX_DEPLOYMENT_TARGET)"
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
      --enable-pic                                           \
      --disable-lzma                                         \
      --disable-bzlib                                        \
      --enable-libzvbi                                       \
      --enable-videotoolbox                                  \
      --enable-audiotoolbox                                  \
      --enable-swresample                                    \
      --enable-swscale                                       \
      --extra-cflags="-I${zvbi_deps}/include -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
      --extra-ldflags="-L${zvbi_deps}/lib -lzvbi -lpng -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
      --cc=clang                                             \
      --host-cc=clang                                        \
      || die "FFmpeg $ver configure failed"
  )

  log "Building FFmpeg $ver"
  ( cd "$ff_src" && make -j"$JOBS" && make install ) || die "FFmpeg $ver build failed"

  find "$deps_dir/lib" -name "libavcodec.*.dylib" | grep -q . \
    || die "FFmpeg $ver build produced no libavcodec dylib"

  log "FFmpeg $ver built successfully"
  echo "$ver" > "$stamp"
}

# ---------------------------------------------------------------------------
# build_libmpv_tag <mpv-tag>
# ---------------------------------------------------------------------------
build_libmpv_tag() {
  local tag="$1"
  local deps_dir="$WORK_DIR/deps-ffmpeg7"

  local mpv_src="$SRC_DIR/mpv"
  local build_dir="$BUILD_DIR/mpv-$tag"
  local stage_dir="$BUILD_DIR/stage-$tag"
  local sdk_dir="$OUT_DIR/sdk-$tag"
  local runtime_dir="$OUT_DIR/runtime-$tag"

  log "Building libmpv $tag (FFmpeg $FFMPEG7_VERSION, $ARCH, macOS $MACOSX_DEPLOYMENT_TARGET)"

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
  export PKG_CONFIG_PATH="$deps_dir/lib/pkgconfig:$placebo_deps/lib/pkgconfig:$BREW_PREFIX/lib/pkgconfig:$BREW_PREFIX/opt/luajit/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"

  # Use a plain string not an array - macOS ships bash 3.2 which has
  # quirks with empty array expansion under set -u
  local version_suffix_flag=""
  grep -q "version-suffix" "$mpv_src/meson.build" 2>/dev/null \
    && version_suffix_flag="-Dversion-suffix=-yauiclient" || true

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
      ${version_suffix_flag}
  )

  log "Compiling libmpv"
  ninja -C "$build_dir" -j"$JOBS"
  ninja -C "$build_dir" install

  local dylib
  dylib="$(find "$build_dir" -maxdepth 3 -name "libmpv.*.dylib" | head -1)"
  [[ -n "$dylib" ]] || die "libmpv.dylib not found after build of $tag"

  log "Shared library dependencies:"
  otool -L "$dylib" || true

  # SDK assembly
  rm -rf "$sdk_dir"
  mkdir -p "$sdk_dir/lib/pkgconfig" "$sdk_dir/include"
  find "$stage_dir/lib" -name "libmpv*.dylib" -exec cp -f {} "$sdk_dir/lib/" \;
  ( cd "$sdk_dir/lib"
    [[ -f libmpv.dylib ]] || ln -sf libmpv.*.dylib libmpv.dylib 2>/dev/null || true
  )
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
  find "$stage_dir/lib" -name "libmpv*.dylib" -exec cp -f {} "$runtime_dir/" \;

  # libplacebo
  find "$placebo_deps/lib" -name "libplacebo*.dylib" -exec cp -f {} "$runtime_dir/" \; 2>/dev/null || true

  # Homebrew runtime deps (libass, lcms2, libbluray, luajit, uchardet, libjpeg-turbo)
  for formula in libass little-cms2 libbluray luajit uchardet jpeg-turbo; do
    local formula_lib="$BREW_PREFIX/opt/$formula/lib"
    if [[ -d "$formula_lib" ]]; then
      find "$formula_lib" -maxdepth 1 -name "*.dylib" -exec cp -f {} "$runtime_dir/" \; 2>/dev/null || true
    fi
  done

  # FFmpeg dylibs
  for lib in "$deps_dir/lib"/libavcodec.*.dylib \
             "$deps_dir/lib"/libavformat.*.dylib \
             "$deps_dir/lib"/libavutil.*.dylib   \
             "$deps_dir/lib"/libavfilter.*.dylib \
             "$deps_dir/lib"/libswresample.*.dylib \
             "$deps_dir/lib"/libswscale.*.dylib; do
    [[ -f "$lib" ]] && cp -f "$lib" "$runtime_dir/"
  done

  # Fix install names to use @rpath so dylibbundler can relocate them
  for lib in "$runtime_dir"/*.dylib; do
    local libname
    libname="$(basename "$lib")"
    install_name_tool -id "@rpath/$libname" "$lib" 2>/dev/null || true
  done

  # Optional install to prefix
  if [[ -n "$INSTALL_PREFIX" ]]; then
    log "Installing to $INSTALL_PREFIX"
    mkdir -p "$INSTALL_PREFIX/lib/pkgconfig" "$INSTALL_PREFIX/include"
    find "$stage_dir/lib" -name "libmpv*.dylib" -exec cp -f {} "$INSTALL_PREFIX/lib/" \;
    cp -R "$stage_dir/include/mpv" "$INSTALL_PREFIX/include/"
    cp -f "$sdk_dir/lib/pkgconfig/libmpv.pc" "$INSTALL_PREFIX/lib/pkgconfig/" 2>/dev/null || true
  fi

  # Tarballs
  ( cd "$runtime_dir" && tar czf "$OUT_DIR/libmpv-runtime-$tag-macos-$ARCH.tar.gz" . )
  ( cd "$sdk_dir"     && tar czf "$OUT_DIR/libmpv-sdk-$tag-macos-$ARCH.tar.gz" . )

  shasum -a 256 "$OUT_DIR/libmpv-runtime-$tag-macos-$ARCH.tar.gz" | awk '{print $1}' > "$OUT_DIR/libmpv-runtime-$tag-macos-$ARCH.sha256"
  shasum -a 256 "$OUT_DIR/libmpv-sdk-$tag-macos-$ARCH.tar.gz"     | awk '{print $1}' > "$OUT_DIR/libmpv-sdk-$tag-macos-$ARCH.sha256"

  log "Done: $tag"
  log "  SDK:     $OUT_DIR/libmpv-sdk-$tag-macos-$ARCH.tar.gz"
  log "  SHA256:  $OUT_DIR/libmpv-sdk-$tag-macos-$ARCH.sha256"
  log "  Runtime: $OUT_DIR/libmpv-runtime-$tag-macos-$ARCH.tar.gz"
  log "  SHA256:  $OUT_DIR/libmpv-runtime-$tag-macos-$ARCH.sha256"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
log "FFmpeg 7 version : $FFMPEG7_VERSION"
log "libzvbi version  : $ZVBI_VERSION"
log "libplacebo ver   : $LIBPLACEBO_VERSION"
log "MPV tags         : ${MPV_TAGS[*]}"
log "Architecture     : $ARCH"
log "Deployment target: macOS $MACOSX_DEPLOYMENT_TARGET"

build_libzvbi_if_needed
build_libplacebo_if_needed
build_ffmpeg_if_needed "$FFMPEG7_VERSION"

for tag in "${MPV_TAGS[@]}"; do
  build_libmpv_tag "$tag"
done

log "All builds complete. Output in: $OUT_DIR"