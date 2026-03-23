# Using the SDK

This page covers integrating the libmpv SDK from this wiki into yauiclient or other projects.

Download the SDK and runtime tarballs for your platform from [[Home]] (Windows) or [[Building-on-Linux]] (Linux).

---

## yauiclient on Windows (MSVC)

**Script:** `setup-yauiclient-msvc.bat`

**Prerequisites:**
- Visual Studio 2022 with C++ workload
- [vcpkg](https://github.com/microsoft/vcpkg) installed with `VCPKG_ROOT` set
- [7-Zip](https://7-zip.org) installed
- `libmpv-sdk-vX.X.X.tar.gz` and `libmpv-runtime-vX.X.X.tar.gz` in the project root

```bat
setup-yauiclient-msvc.bat C:\tools\vcpkg
```

What it does:
- Installs `cpr`, `curl`, `glew`, `glfw3`, `nlohmann-json`, `fmt`, `zlib` via vcpkg (x64-windows)
- Extracts SDK tar.gz → `deps\include\mpv\` and `deps\lib\x64\`
- Extracts runtime tar.gz → `bin\Debug\` and `bin\Release\`
- Copies vcpkg release DLLs to both configs, debug DLLs to Debug only

**Build:**

```bat
cmake -B build ^
  -DCMAKE_TOOLCHAIN_FILE=%VCPKG_ROOT%\scripts\buildsystems\vcpkg.cmake ^
  -DLIBMPV_SDK_DIR=%CD%\deps
cmake --build build --config Release
```

Or open `yauiclient.sln` in Visual Studio and build normally.

---

## yauiclient on Windows (MinGW64 / MSYS2)

**Script:** `setup-yauiclient-mingw.sh`

Run from an **MSYS2 MinGW64** shell with `libmpv-sdk-vX.X.X.tar.gz` and `libmpv-runtime-vX.X.X.tar.gz` in the project root:

```bash
./setup-yauiclient-mingw.sh
```

What it does:
- Installs `cpr`, `curl`, `glew`, `glfw`, `nlohmann-json`, `fmt`, `zlib` via pacman
- Extracts SDK tar.gz → `deps/include/mpv/` and `deps/lib/`
- Extracts runtime tar.gz → `bin/Debug/` and `bin/Release/`
- Copies MinGW runtime DLLs (`libcpr`, `libcurl`, `libglew32`, `libglfw3`, `libwinpthread`)

Note: `libgcc_s_seh-1.dll` and `libstdc++-6.dll` are **not** needed — libplacebo is built with `-static-libgcc -static-libstdc++` and is self-contained.

**Build:**

```bash
cmake -B build -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBMPV_SDK_DIR=$PWD/deps
cmake --build build
```

---

## yauiclient on Linux

**Prerequisites:** Download the SDK and runtime from [[Building-on-Linux]].

```bash
# Extract SDK to ~/.local
tar xzf libmpv-sdk-vX.X.X-linux-x86_64.tar.gz -C ~/.local

# Install runtime to /usr/local/lib and run ldconfig
sudo tar xzf libmpv-runtime-vX.X.X-linux-x86_64.tar.gz -C /usr/local/lib
sudo ldconfig

# Install runtime system dependencies
sudo apt install -y libluajit-5.1-2 libjpeg62-turbo libass9 libbluray2
```

Install yauiclient build dependencies (x64):

```bash
sudo apt install -y \
  build-essential cmake ninja-build pkg-config git \
  libglfw3-dev libfmt-dev \
  nlohmann-json3-dev zlib1g-dev \
  libcurl4-dev            # headers for whichever libcurl4 NextPVR installed
```

Note: `cpr` is fetched automatically via CMake FetchContent if not found as a system package.

**Build:**

```bash
cmake -B build -S /path/to/yauiclient \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBMPV_SDK_DIR=$HOME/.local
cmake --build build --parallel
```

The resulting binary links against the runtime in `/usr/local/lib` via ldconfig — no `LD_LIBRARY_PATH` needed.

Use `build-linux.sh` in the yauiclient repo to automate this:

```bash
LIBMPV_SDK_DIR=$HOME/.local ./build-linux.sh Release
```

### Using the system libmpv (optional)

If you prefer the distro-packaged mpv (no teletext, older version):

```bash
cmake -B build -S /path/to/yauiclient \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DYAUICLIENT_USE_SYSTEM_MPV=ON
cmake --build build --parallel
```

No extra `.so` files needed — everything resolves through standard system paths.

---

## Self-signed certificates (NextPVR)

Many NextPVR installations use self-signed TLS certificates. Both the cpr HTTP client and libmpv's FFmpeg streaming need to skip certificate verification for those setups.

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

A single `ssl_verify` flag in `yauiclient.conf` controls both. On Windows, libmpv uses SChannel (`Secur32.dll`) — no OpenSSL involved regardless of the TLS setting.

---

## Other projects

To use this SDK in another C++ project:

| Platform | Headers | Link | Runtime |
|---|---|---|---|
| MSVC | `deps\include` | `deps\lib\x64\libmpv.lib` | Copy runtime DLLs alongside exe |
| MinGW | `deps/include` | `-L deps/lib -lmpv` | Copy runtime DLLs alongside exe |
| Linux | `~/.local/include` | `-lmpv` (via pkg-config) | `/usr/local/lib` + ldconfig |

```bash
# Linux pkg-config usage
PKG_CONFIG_PATH=$HOME/.local/lib/pkgconfig pkg-config --libs --cflags libmpv
```