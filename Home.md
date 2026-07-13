# libmpv-mingw64-builder

A set of build scripts that produce yauiclient-optimised libmpv SDKs for Windows x64 and Linux x86_64.

## Platforms

| Platform | Build Script | SDK Format |
|---|---|---|
| Windows x64 (MSYS2/MinGW64) | `build-libmpv-mingw64.sh` | `.tar.gz` + `.7z` |
| Linux x86_64 | `build-libmpv-linux.sh` | `.tar.gz` |
| macOS | `build-libmpv-macos.sh` | `.tar.gz` |

---

## Windows x64 Downloads

Each build produces three files per mpv version tag:

| File | Contents |
|---|---|
| `libmpv-sdk-vX.XX.X.tar.gz` | Headers, import libs (MSVC + MinGW), pkg-config |
| `libmpv-dll-vX.XX.X.7z` | `libmpv-2.dll` only — for installer DLL swap |
| `libmpv-runtime-vX.XX.X.tar.gz` | FFmpeg DLLs + `libplacebo-NNN.dll` (manual deploy reference) |

## Windows Feature Profile

- OpenGL render API (`mpv_render_context` / `MPV_RENDER_API_TYPE_OPENGL`)
- D3D11VA + DXVA2 hardware decoding (copy mode — compatible with OpenGL render path)
- WASAPI audio output
- LuaJIT scripting
- Blu-ray playback (`libbluray`)
- Teletext subtitles (`libzvbi` — statically linked into avcodec)
- HTTPS streaming via Windows SChannel
- Generic x86-64 CPU baseline (SSE2 minimum — runs on all x64 hardware including Intel Atom/Celeron J-series)
- No Vulkan, no encoders, no capture devices

## Windows MPV Versions

| mpv tag | FFmpeg | libplacebo |
|---|---|---|
| v0.41.0 | 7.1.1 | shared DLL (libplacebo-351.dll) — self-contained, Windows system DLLs only |
| v0.40.0 | 7.1.1 | shared DLL — self-contained |
| v0.39.0 | 6.1.1 | static (bundled into libmpv-2.dll) |
| v0.38.0 | 6.1.1 | static (bundled into libmpv-2.dll) |
| v0.37.0 | 6.1.1 | static (bundled into libmpv-2.dll) |

---

## Windows Downloads

### v0.41.0

| File | Link |
|---|---|
| Runtime | [libmpv-runtime-v0.41.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.41.0.tar.gz) |
| DLL only | [libmpv-dll-v0.41.0.7z](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.41.0.7z) |
| DLL SHA256 | [libmpv-dll-v0.41.0.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.41.0.sha256) |
| SDK | [libmpv-sdk-v0.41.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.41.0.tar.gz) |

### v0.40.0

| File | Link |
|---|---|
| Runtime | [libmpv-runtime-v0.40.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.40.0.tar.gz) |
| DLL only | [libmpv-dll-v0.40.0.7z](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.40.0.7z) |
| DLL SHA256 | [libmpv-dll-v0.40.0.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.40.0.sha256) |
| SDK | [libmpv-sdk-v0.40.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.40.0.tar.gz) |

### v0.39.0

| File | Link |
|---|---|
| Runtime | [libmpv-runtime-v0.39.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.39.0.tar.gz) |
| DLL only | [libmpv-dll-v0.39.0.7z](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.39.0.7z) |
| DLL SHA256 | [libmpv-dll-v0.39.0.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.39.0.sha256) |
| SDK | [libmpv-sdk-v0.39.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.39.0.tar.gz) |

### v0.38.0

| File | Link |
|---|---|
| Runtime | [libmpv-runtime-v0.38.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.38.0.tar.gz) |
| DLL only | [libmpv-dll-v0.38.0.7z](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.38.0.7z) |
| DLL SHA256 | [libmpv-dll-v0.38.0.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.38.0.sha256) |
| SDK | [libmpv-sdk-v0.38.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.38.0.tar.gz) |

### v0.37.0

| File | Link |
|---|---|
| Runtime | [libmpv-runtime-v0.37.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-runtime-v0.37.0.tar.gz) |
| DLL only | [libmpv-dll-v0.37.0.7z](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.37.0.7z) |
| DLL SHA256 | [libmpv-dll-v0.37.0.sha256](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-dll-v0.37.0.sha256) |
| SDK | [libmpv-sdk-v0.37.0.tar.gz](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/libmpv-sdk-v0.37.0.tar.gz) |

---

## Windows Build Script

[build-libmpv-mingw64.sh](https://raw.githubusercontent.com/wiki/emveepee/libmpv-mingw64-builder/build-libmpv-mingw64.sh)

Run from an **MSYS2 MinGW64** shell:

```bash
chmod +x build-libmpv-mingw64.sh
./build-libmpv-mingw64.sh v0.41.0 v0.40.0 v0.39.0 v0.38.0 v0.37.0
```

### Prerequisites (MSYS2 MinGW64)

```bash
pacman -S --needed \
  mingw-w64-x86_64-libass          \
  mingw-w64-x86_64-libplacebo      \
  mingw-w64-x86_64-freetype        \
  mingw-w64-x86_64-harfbuzz        \
  mingw-w64-x86_64-lcms2           \
  mingw-w64-x86_64-luajit          \
  mingw-w64-x86_64-libjpeg-turbo   \
  mingw-w64-x86_64-libbluray       \
  mingw-w64-x86_64-spirv-cross     \
  mingw-w64-x86_64-llvm            \
  mingw-w64-x86_64-tools-git
```

Note: libzvbi has no MSYS2 package — built from source automatically.

### Environment Overrides

| Variable | Default | Purpose |
|---|---|---|
| `FFMPEG6_VERSION` | `6.1.1` | FFmpeg version for mpv < v0.40.0 |
| `FFMPEG7_VERSION` | `7.1.1` | FFmpeg version for mpv ≥ v0.40.0 |
| `LIBPLACEBO_VERSION` | `7.351.0` | libplacebo version (source-built, no Vulkan) |
| `ZVBI_VERSION` | `0.2.44` | libzvbi version (source-built, static) |
| `WORK_DIR` | `$PWD/work` | Scratch space for sources and builds |
| `OUT_DIR` | `$PWD/out` | Output directory for tarballs and 7z files |
| `JOBS` | `nproc` | Parallel build jobs |
| `CUSTOM_PATCH_DIR` | _(none)_ | Directory with `ffmpeg/` and `mpv/` patch subdirs |
| `DEBUG_SYMBOLS`      | `0`         | Keep debug info + generate PDBs via cv2pdb (see Windows Memory Diagnostics) |
| `NO_INLINE`          | `0`         | Disable inlining for accurate profiler symbols (requires `DEBUG_SYMBOLS=1`) |

### Notes

- Always launch MSYS2 from a **Windows Explorer shortcut**, not from JP Software TCC/LE
- The script is fully **resumable** — stamp files prevent redundant rebuilds
- `libplacebo` is built from source with Vulkan disabled and all deps statically linked
- `libzvbi` is built from source and statically linked into `avcodec-NN.dll`
- Patches placed in `CUSTOM_PATCH_DIR` can declare a minimum mpv
  version via a `# min-version:` header — see
  [Custom Patches](https://github.com/emveepee/libmpv-mingw64-builder/wiki/Custom-Patches)
  for the patches shipped with this project and how version gating
  works.
- For memory/leak investigation with Visual Studio, see
  [Windows Memory Diagnostics](https://github.com/emveepee/libmpv-mingw64-builder/wiki/Windows-Memory-Diagnostics)
  for the `DEBUG_SYMBOLS`/`NO_INLINE` workflow and how to get `cv2pdb`.

---

## Linux

See [[Building-on-Linux]] for the Linux build guide, feature profile and downloads.

## Using this SDK

See [[Using-the-SDK]] for integration guides for specific projects.

## Licenses

See [[Licenses]] for the open source license information for all distributed binaries.