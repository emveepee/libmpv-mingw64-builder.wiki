# Building on Linux

libmpv SDK for Linux x86_64, built on Debian 11 (glibc 2.31) for broad compatibility.
Works on Ubuntu 20.04+, Debian 11+, Linux Mint 20+, and any Debian-based distro with glibc 2.31+.

---

## Feature Profile

- OpenGL render API (`mpv_render_context` / `MPV_RENDER_API_TYPE_OPENGL`)
- VAAPI hardware decoding (Intel/AMD)
- VDPAU hardware decoding (NVIDIA)
- ALSA, PulseAudio and PipeWire audio output
- LuaJIT scripting
- Blu-ray playback (`libbluray`)
- Teletext subtitles (`libzvbi` — statically linked into avcodec)
- Wayland + X11 display output
- Generic x86-64 CPU baseline (SSE2 minimum)
- No Vulkan, no encoders, no capture devices

## MPV Versions

| mpv tag | FFmpeg | libplacebo |
|---|---|---|
| v0.41.0 | 7.1.1 | source-built (no Vulkan) |
| v0.40.0 | 7.1.1 | source-built |
| v0.39.0 | 6.1.1 | source-built |
| v0.38.0 | 6.1.1 | source-built |
| v0.37.0 | 6.1.1 | source-built |

---

## Prebuilt Downloads

Built on Debian 11 — compatible with Ubuntu 20.04+, Debian 11+, Mint 20+.

### v0.41.0

| File | Link |
|---|---|
| SDK | [libmpv-sdk-v0.41.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.41.0-linux-x86_64.tar.gz) |
| SDK SHA256 | [libmpv-sdk-v0.41.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.41.0-linux-x86_64.sha256) |
| Runtime | [libmpv-runtime-v0.41.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.41.0-linux-x86_64.tar.gz) |
| Runtime SHA256 | [libmpv-runtime-v0.41.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.41.0-linux-x86_64.sha256) |

### v0.40.0

| File | Link |
|---|---|
| SDK | [libmpv-sdk-v0.40.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.40.0-linux-x86_64.tar.gz) |
| SDK SHA256 | [libmpv-sdk-v0.40.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.40.0-linux-x86_64.sha256) |
| Runtime | [libmpv-runtime-v0.40.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.40.0-linux-x86_64.tar.gz) |
| Runtime SHA256 | [libmpv-runtime-v0.40.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.40.0-linux-x86_64.sha256) |

### v0.39.0

| File | Link |
|---|---|
| SDK | [libmpv-sdk-v0.39.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.39.0-linux-x86_64.tar.gz) |
| SDK SHA256 | [libmpv-sdk-v0.39.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.39.0-linux-x86_64.sha256) |
| Runtime | [libmpv-runtime-v0.39.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.39.0-linux-x86_64.tar.gz) |
| Runtime SHA256 | [libmpv-runtime-v0.39.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.39.0-linux-x86_64.sha256) |

### v0.38.0

| File | Link |
|---|---|
| SDK | [libmpv-sdk-v0.38.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.38.0-linux-x86_64.tar.gz) |
| SDK SHA256 | [libmpv-sdk-v0.38.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.38.0-linux-x86_64.sha256) |
| Runtime | [libmpv-runtime-v0.38.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.38.0-linux-x86_64.tar.gz) |
| Runtime SHA256 | [libmpv-runtime-v0.38.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.38.0-linux-x86_64.sha256) |

### v0.37.0

| File | Link |
|---|---|
| SDK | [libmpv-sdk-v0.37.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.37.0-linux-x86_64.tar.gz) |
| SDK SHA256 | [libmpv-sdk-v0.37.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.37.0-linux-x86_64.sha256) |
| Runtime | [libmpv-runtime-v0.37.0-linux-x86_64.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.37.0-linux-x86_64.tar.gz) |
| Runtime SHA256 | [libmpv-runtime-v0.37.0-linux-x86_64.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.37.0-linux-x86_64.sha256) |

---

## Using the Prebuilt SDK

```bash
# Download and extract the SDK for your chosen mpv version
wget https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.41.0-linux-x86_64.tar.gz
mkdir -p ~/.local
tar xzf libmpv-sdk-v0.41.0-linux-x86_64.tar.gz -C ~/.local

# Download and extract the runtime
wget https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.41.0-linux-x86_64.tar.gz
sudo mkdir -p /usr/local/lib
sudo tar xzf libmpv-runtime-v0.41.0-linux-x86_64.tar.gz -C /usr/local/lib
sudo ldconfig
```

Install runtime dependencies:

```bash
sudo apt install -y \
  libluajit-5.1-2 \
  libjpeg62-turbo \
  libass9 \
  libbluray2 \
  libfontconfig1 \
  libfreetype6 \
  libharfbuzz0b \
  liblcms2-2
```

Then build yauiclient:

```bash
cmake -B build -S /path/to/yauiclient \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBMPV_SDK_DIR=$HOME/.local
cmake --build build --parallel
sudo cp build/yauiclient /usr/local/bin/
```

---

## Building from Source

If the prebuilt SDK doesn't work on your distro, build it yourself:

[build-libmpv-linux.sh](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/build-libmpv-linux.sh)

```bash
chmod +x build-libmpv-linux.sh
./build-libmpv-linux.sh v0.41.0 v0.40.0 v0.39.0 v0.38.0 v0.37.0
```

### Prerequisites - Ubuntu/Debian

```bash
sudo apt-get install -y \
  build-essential nasm yasm pkg-config \
  meson ninja-build cmake git \
  autoconf automake libtool gettext \
  libass-dev libfreetype6-dev libfribidi-dev libharfbuzz-dev \
  libbluray-dev liblcms2-dev libluajit-5.1-dev \
  libfontconfig-dev libjpeg-dev zlib1g-dev libpng-dev \
  libva-dev libvdpau-dev
```

Remove these dev packages before building:

```bash
sudo apt-get remove -y libavdevice-dev libcdio-dev libcdio-paranoia-dev
```

**Note on libcurl:** If you see a conflict between `libcurl4-gnutls-dev` and `libcurl4-openssl-dev`, keep whichever is already installed and pin it:

```bash
sudo apt-mark hold libcurl4-gnutls-dev   # or libcurl4-openssl-dev
```

### Prerequisites - Arch Linux

```bash
sudo pacman -S --needed \
  base-devel nasm yasm pkgconf meson ninja cmake git \
  autoconf automake libtool gettext \
  libass freetype2 fribidi harfbuzz \
  libbluray lcms2 luajit \
  fontconfig libjpeg-turbo zlib libpng \
  libva libvdpau
```

### Environment Overrides

| Variable | Default | Purpose |
|---|---|---|
| `FFMPEG6_VERSION` | `6.1.1` | FFmpeg version for mpv < v0.40.0 |
| `FFMPEG7_VERSION` | `7.1.1` | FFmpeg version for mpv >= v0.40.0 |
| `LIBPLACEBO_VERSION` | `7.351.0` | libplacebo version (source-built, no Vulkan) |
| `ZVBI_VERSION` | `0.2.44` | libzvbi version (source-built, static) |
| `WORK_DIR` | `$PWD/work` | Scratch space for sources and builds |
| `OUT_DIR` | `$PWD/out` | Output directory for tarballs |
| `INSTALL_PREFIX` | `$HOME/.local` | Optional install prefix |
| `JOBS` | `nproc` | Parallel build jobs |

### Notes

- libplacebo is built from source with Vulkan disabled
- libzvbi is built from source and statically linked into `avcodec-NN.so`
- Remove `libavdevice-dev` and `libcdio-dev` before building
- The script auto-upgrades autoconf if the system version is too old for zvbi

### Proxmox VM Recommended Settings

| Setting | Value |
|---|---|
| CPU | 8 cores, type: `host` |
| RAM | 16 GB, balloon: disabled |
| Disk | 40 GB SSD/NVMe |
| Guest OS | Debian 11 for maximum compatibility |

---

## SDK Layout

```
include/
  mpv/
    client.h
    render.h
    render_gl.h
    stream_cb.h
lib/
  libmpv.so.2
  libmpv.so        -> symlink
  pkgconfig/
    libmpv.pc
```

## Runtime Layout

```
libmpv.so.2
libplacebo.so.351
libavcodec.so.NN
libavfilter.so.NN
libavformat.so.NN
libavutil.so.NN
libswresample.so.N
libswscale.so.N
```

Install runtime to `/usr/local/lib` and run `sudo ldconfig`. The source-built `libplacebo.so.351` coexists safely with any system libplacebo since the sonames differ.