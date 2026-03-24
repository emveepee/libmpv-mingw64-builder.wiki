# Using the SDK

This page covers building yauiclient from source using the prebuilt libmpv SDK.

**Jump to your platform:**
- [Ubuntu / Debian](#ubuntu--debian)
- [Arch Linux](#arch-linux)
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

Download the SDK tarball for your platform from the wiki home page:

- **Windows x64:** `libmpv-sdk-vX.X.X-windows-x86_64.tar.gz`
- **Linux x86_64:** `libmpv-sdk-vX.X.X-linux-x86_64.tar.gz`
- **Linux aarch64:** `libmpv-sdk-vX.X.X-linux-aarch64.tar.gz`

Also download the matching runtime tarball — you will need it to run yauiclient.

The SDK tarball contains:

```
./lib/libmpv.so.2.x.x
./lib/libmpv.so.2
./lib/libmpv.so
./lib/pkgconfig/libmpv.pc
./include/mpv/client.h
./include/mpv/render.h
./include/mpv/render_gl.h
./include/mpv/stream_cb.h
```

Extract the SDK tarball to the `sdk/` directory in the repo root:

**Linux / macOS:**
```bash
tar xzf libmpv-sdk-vX.X.X-linux-x86_64.tar.gz -C sdk/
```

**Windows:**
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

### Linux / macOS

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

The runtime tarball contains `libmpv.so.2` and its bundled FFmpeg libs. These
must be placed **next to the yauiclient executable** in `bin/Release/` so the
`$ORIGIN` rpath finds them at runtime — do not install them system-wide.

**Linux:**
```bash
tar xzf libmpv-runtime-vX.X.X-linux-x86_64.tar.gz -C bin/Release/
```

**Windows:** The setup scripts copy the runtime DLLs to `bin\Release\` and
`bin\Debug\` automatically.

---

## Using system libmpv (Linux only)

If you prefer the distro-packaged libmpv (no teletext, may be an older version):

```bash
YAUICLIENT_USE_SYSTEM_MPV=1 ./tools/build-linux.sh Release
```

Or with CMake directly:

```bash
cmake -B build/linux-Release -S . \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DYAUICLIENT_USE_SYSTEM_MPV=ON
cmake --build build/linux-Release --parallel
```

No SDK or runtime tarballs needed — everything resolves through system paths.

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