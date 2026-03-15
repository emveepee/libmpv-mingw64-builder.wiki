# Using the SDK

This page covers integrating the libmpv SDK built by [build-libmpv-mingw64.sh](Home#build-script) into projects that depend on libmpv.

---

## yauiclient

[yauiclient](https://github.com/emveepee/yauiclient) is a C++17 NextPVR media player client using libmpv for playback and OpenGL overlays. Two setup scripts are provided in the yauiclient repository root — one for each toolchain.

### Prerequisites

- A built SDK zip and runtime zip from this wiki (see [[Home]])
- Copy both zips into the yauiclient project root before running the setup script

---

### MSVC / Visual Studio

**Script:** `setup-yauiclient-msvc.bat`

**Additional requirement:** [vcpkg](https://github.com/microsoft/vcpkg) with `VCPKG_ROOT` set.

```bat
setup-yauiclient-msvc.bat C:\tools\vcpkg
```

What it does:

- Installs `cpr`, `curl`, `glew`, `glfw3`, `nlohmann-json`, `fmt`, `zlib` via vcpkg (x64-windows)
- Runs `vcpkg integrate install` for MSBuild / Visual Studio
- Extracts SDK zip → `deps\include\mpv\` and `deps\lib\x64\` (`libmpv.lib`, `mpv.lib`, `libmpv.def`, `libmpv.dll.a`)
- Extracts runtime zip → `bin\Debug\` and `bin\Release\`
- Copies vcpkg release DLLs to both configs, debug DLLs to Debug only

**Expected layout after setup:**

```
deps\
  include\mpv\
    client.h  render.h  render_gl.h  stream_cb.h
  lib\x64\
    libmpv.lib   mpv.lib   libmpv.def   libmpv.dll.a
bin\
  Debug\
    libmpv-2.dll  avcodec-NN.dll  ...  cpr.dll  fmt.dll  glew32.dll  ...
  Release\
    libmpv-2.dll  avcodec-NN.dll  ...  cpr.dll  fmt.dll  glew32.dll  ...
```

**Build:**

```
# Visual Studio — open yauiclient.sln and build normally

# CMake
cmake -B build -DCMAKE_TOOLCHAIN_FILE=%VCPKG_ROOT%\scripts\buildsystems\vcpkg.cmake
cmake --build build --config Release
```

---

### MinGW64 / MSYS2

**Script:** `setup-yauiclient-mingw.sh`

Run from an **MSYS2 MinGW64** shell:

```bash
./setup-yauiclient-mingw.sh
```

What it does:

- Installs `cpr`, `curl`, `glew`, `glfw`, `nlohmann-json`, `fmt`, `openssl`, `zlib` and build tools via `pacman --needed`
- Extracts SDK zip → `deps/include/mpv/` and `deps/lib/` (`libmpv.dll.a`, `libmpv.def`, `libmpv.pc`)
- Extracts runtime zip → `bin/Debug/` and `bin/Release/`
- Copies required MinGW runtime DLLs (`libgcc`, `libstdc++`, `libwinpthread`, `libssl`, etc.) to both config dirs
- Generates `mingw-toolchain-hint.cmake` pointing at the local deps

**Build:**

```bash
# Ninja (recommended)
cmake -B build -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DPKG_CONFIG_PATH=$PWD/deps/lib/pkgconfig
cmake --build build

# MinGW Makefiles
cmake -B build -G "MinGW Makefiles" \
      -DCMAKE_BUILD_TYPE=Release \
      -DPKG_CONFIG_PATH=$PWD/deps/lib/pkgconfig
cmake --build build
```

**Note on OpenSSL:** The MinGW `curl` package links against OpenSSL, so `libssl` and `libcrypto` DLLs are required at runtime. On MSVC, `curl:x64-windows` uses Windows SChannel instead — no OpenSSL needed.

---

### Self-signed certificates (NextPVR)

Many NextPVR installations use self-signed TLS certificates on the LAN. Both the cpr HTTP client and libmpv's FFmpeg-based streaming need to be told to skip certificate verification for those setups.

**libmpv** (set before `mpv_initialize`):

```cpp
// In UserConfig, add: ssl_verify = true  (default)
// Then in LibmpvPlayer::init():
if (!config.ssl_verify) {
    mpv_set_option_string(mpv, "tls-verify", "no");
}
```

**cpr** (future session-based path):

```cpp
cpr::SslOptions sslOpts = cpr::Ssl(cpr::ssl::VerifyPeer{false},
                                    cpr::ssl::VerifyHost{false});
session.SetSslOptions(sslOpts);
```

A single `ssl_verify` flag in `yauiclient.conf` controls both. The libmpv path uses Windows SChannel (`Secur32.dll`) — no OpenSSL involved regardless of the TLS setting.

---

## Other projects

To use this SDK in another C++ project, point your build system at:

- **Headers:** `deps/include` (or `deps\include` on Windows)
- **MSVC link:** `deps\lib\x64\libmpv.lib`
- **MinGW link:** `-L deps/lib -lmpv` (or `pkg-config --libs libmpv` with `PKG_CONFIG_PATH=deps/lib/pkgconfig`)
- **Runtime:** copy all DLLs from the runtime zip alongside your executable