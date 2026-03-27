# Using the SDK

This page covers building yauiclient from source using the prebuilt libmpv SDK.

**Jump to your platform:**
- [Ubuntu / Debian](#ubuntu--debian)
- [Arch Linux](#arch-linux)
- [macOS](#macos)
- [Windows (MSVC)](#windows-msvc)
- [Windows (MinGW64 / MSYS2)](#windows-mingw64--msys2)

---

## Repo layout

After cloning you will have:

```
yauiclient/
├── CMakeLists.txt
├── src/                  # C++ sources
├── sdk/                  # empty - you extract the SDK tarball here
├── tools/                # build and setup scripts
├── build/                # gitignored - cmake build tree
└── bin/                  # gitignored - final executables and runtime libs
```

---

## Step 1 - Get the SDK

Download the SDK tarball for your platform from the [Building libmpv](Building-on-Linux) wiki page:

- **Windows x64:** `libmpv-sdk-vX.X.X-windows-x86_64.tar.gz`
- **Linux x86_64:** `libmpv-sdk-vX.X.X-linux-x86_64.tar.gz`
- **Linux aarch64:** `libmpv-sdk-vX.X.X-linux-aarch64.tar.gz`
- **macOS x86_64:** `libmpv-sdk-vX.X.X-macos-x86_64.tar.gz`

Also download the matching runtime tarball — you will need it to run yauiclient.

> **macOS alternative:** You can use the Homebrew system mpv instead of the SDK tarball — see [Using system libmpv](#using-system-libmpv-linux-and-macos) below. The SDK build includes teletext support; the Homebrew build may not.

The SDK tarball contains:

```
./include/mpv/client.h
./include/mpv/render.h
./include/mpv/render_gl.h
./include/mpv/stream_cb.h

Linux:
./lib/libmpv.so.2  ./lib/libmpv.so  ./lib/pkgconfig/libmpv.pc

macOS:
./lib/libmpv.2.dylib  ./lib/libmpv.dylib  ./lib/pkgconfig/libmpv.pc
```

### Linux

```bash
# Download SDK and runtime tarballs
curl -L -o /tmp/libmpv-sdk-v0.41.0-linux-x86_64.tar.gz \
  https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.41.0-linux-x86_64.tar.gz
curl -L -o /tmp/libmpv-runtime-v0.41.0-linux-x86_64.tar.gz \
  https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.41.0-linux-x86_64.tar.gz

# Extract SDK to sdk/
tar xzf /tmp/libmpv-sdk-v0.41.0-linux-x86_64.tar.gz -C sdk/
```

### macOS

```bash
# Download SDK and runtime tarballs
curl -L -o /tmp/libmpv-sdk-v0.41.0-macos-x86_64.tar.gz \
  https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.41.0-macos-x86_64.tar.gz
curl -L -o /tmp/libmpv-runtime-v0.41.0-macos-x86_64.tar.gz \
  https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.41.0-macos-x86_64.tar.gz

# Extract SDK to sdk/
tar xzf /tmp/libmpv-sdk-v0.41.0-macos-x86_64.tar.gz -C sdk/
```

### Windows

```bat
7z x libmpv-sdk-vX.X.X-windows-x86_64.tar.gz -o sdk\
```

---

## Step 2 - Install build prerequisites

### Ubuntu / Debian

```bash
sudo apt install -y \
  build-essential cmake ninja-build pkg-config git curl \
  libglfw3-dev libfmt-dev nlohmann-json3-dev zlib1g-dev \
  libcurl4-dev libluajit-5.1-dev libass-dev libbluray-dev \
  libjpeg62-turbo
```

> `cpr` is fetched automatically by CMake via FetchContent.

### Arch Linux

```bash
sudo pacman -S --needed \
  base-devel cmake ninja pkgconf git curl \
  glfw fmt nlohmann-json zlib \
  luajit libass libbluray libjpeg-turbo
```

> `cpr` is fetched automatically by CMake via FetchContent.

### macOS

```bash
brew install cmake ninja pkg-config curl glfw fmt nlohmann-json zlib
```

> `cpr` is fetched automatically by CMake via FetchContent.

### Windows (MSVC)

- Visual Studio 2022 with C++ workload
- [vcpkg](https://github.com/microsoft/vcpkg) with `VCPKG_ROOT` set
- [7-Zip](https://7-zip.org)

Run from the repo root:
```bat
tools\setup-yauiclient-msvc.bat
```

This installs `cpr`, `curl`, `glew`, `glfw3`, `nlohmann-json`, `fmt`, `zlib` via vcpkg.

### Windows (MinGW64 / MSYS2)

> **Note:** If the setup script is not executable after cloning, run from an MSYS2 MinGW64 shell:
> ```bash
> chmod +x tools/setup-yauiclient-mingw.sh
> ```

Run from an MSYS2 MinGW64 shell:
```bash
./tools/setup-yauiclient-mingw.sh
```

This installs dependencies via pacman.

---

## Step 3 - Build

### Ubuntu / Debian / Arch

> **Note:** If the build script is not executable after cloning, run:
> ```bash
> chmod +x tools/build-linux.sh
> ```

```bash
./tools/build-linux.sh Release
```

Or manually with CMake:

```bash
cmake -B build/linux-Release -S . \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBMPV_SDK_DIR=$PWD/sdk
cmake --build build/linux-Release --parallel
```

Output: `bin/Release/yauiclient`

### macOS

**Option A — SDK tarball (with teletext support):**

```bash
cmake -B build/macos-Release -S . \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBMPV_SDK_DIR=$PWD/sdk
cmake --build build/macos-Release --parallel $(sysctl -n hw.logicalcpu)
```

**Option B — Homebrew system mpv (simpler, no teletext):**

```bash
export PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig:$PKG_CONFIG_PATH"
cmake -B build/macos-Release -S . \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DYAUICLIENT_USE_SYSTEM_MPV=ON
cmake --build build/macos-Release --parallel $(sysctl -n hw.logicalcpu)
```

Output: `build/macos-Release/yauiclient`

### Windows (MSVC)

```bat
cmake -B build\windows ^
  -DCMAKE_TOOLCHAIN_FILE=%VCPKG_ROOT%\scripts\buildsystems\vcpkg.cmake ^
  -DLIBMPV_SDK_DIR=%CD%\sdk
cmake --build build\windows --config Release
```

Or open `yauiclient.sln` and build normally.

### Windows (MinGW64)

```bash
cmake -B build/windows -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBMPV_SDK_DIR=$PWD/sdk
cmake --build build/windows
```

---

## Step 4 - Install the runtime

The runtime tarball contains `libmpv` and its bundled FFmpeg and support libs.

### Linux

Place the runtime libs **next to the yauiclient executable** in `bin/Release/`
so the `$ORIGIN` rpath finds them at runtime — do not install them system-wide.

```bash
tar xzf libmpv-runtime-v0.41.0-linux-x86_64.tar.gz -C bin/Release/
```

### macOS

Place the runtime dylibs **next to the yauiclient binary** so the
`@executable_path` rpath finds them:

```bash
tar xzf /tmp/libmpv-runtime-v0.41.0-macos-x86_64.tar.gz -C build/macos-Release/
```

If using Option B (Homebrew system mpv) no runtime tarball is needed —
Homebrew manages the dylibs automatically.

### Windows

The setup scripts copy the runtime DLLs to `bin\Release\` and `bin\Debug\`
automatically.

---

## Using system libmpv (Linux and macOS)

If you prefer the distro/Homebrew-packaged libmpv (no teletext, may be an older version):

**Linux:**
```bash
YAUICLIENT_USE_SYSTEM_MPV=1 ./tools/build-linux.sh Release
```

Or with CMake:
```bash
cmake -B build/linux-Release -S . \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DYAUICLIENT_USE_SYSTEM_MPV=ON
cmake --build build/linux-Release --parallel
```

**macOS:**
```bash
export PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig:$PKG_CONFIG_PATH"
cmake -B build/macos-Release -S . \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DYAUICLIENT_USE_SYSTEM_MPV=ON
cmake --build build/macos-Release --parallel $(sysctl -n hw.logicalcpu)
```

No SDK or runtime tarballs needed — everything resolves through system paths.

---

## Packaging a distributable app bundle (macOS)

To create a self-contained `yauiclient.app` bundle with all dylibs included:

```bash
brew install dylibbundler
chmod +x tools/package-macos.sh
./tools/package-macos.sh Release
```

Output: `dist/yauiclient.app` and `dist/yauiclient-macos-x64.tar.gz`

> The app bundle is ad-hoc signed but not notarized. On first launch right-click
> → Open to bypass Gatekeeper, or run:
> ```bash
> xattr -dr com.apple.quarantine /Applications/yauiclient.app
> ```

---

## Rebuilding after updates

### Linux

```bash
./tools/build-linux.sh Release
```

Clean rebuild:
```bash
rm -rf build/linux-Release
./tools/build-linux.sh Release
```

### macOS

```bash
cmake --build build/macos-Release --parallel $(sysctl -n hw.logicalcpu)
```

Clean rebuild:
```bash
rm -rf build/macos-Release
# re-run cmake configure step, then build
```

### Windows (MSVC)

Open `yauiclient.sln` and rebuild, or:
```bat
cmake --build build\windows --config Release
```

Clean rebuild:
```bat
rmdir /S /Q build\windows
cmake -B build\windows ^
  -DCMAKE_TOOLCHAIN_FILE=%VCPKG_ROOT%\scripts\buildsystems\vcpkg.cmake ^
  -DLIBMPV_SDK_DIR=%CD%\sdk
cmake --build build\windows --config Release
```

### Windows (MinGW64)

```bash
cmake --build build/windows
```

Clean rebuild:
```bash
rm -rf build/windows
cmake -B build/windows -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBMPV_SDK_DIR=$PWD/sdk
cmake --build build/windows
```

---

## Self-signed certificates (NextPVR)

Many NextPVR installations use self-signed TLS certificates. Both the cpr HTTP
client and libmpv's FFmpeg streaming need to skip certificate verification for
those setups.

**libmpv** (set before `mpv_initialize`):

```cpp
if (!config.ssl_verify) {
    mpv_set_option_string(mpv_, "tls-verify", "no");
}
```

**cpr:**

```cpp
cpr::SslOptions sslOpts = cpr::Ssl(cpr::ssl::VerifyPeer{false},
                                    cpr::ssl::VerifyHost{false});
session.SetSslOptions(sslOpts);
```

A single `ssl_verify` flag in `yauiclient.conf` controls both. On Windows,
libmpv uses SChannel (`Secur32.dll`) — no OpenSSL involved regardless of the
TLS setting.