# OpenTUI for armv7

This fork builds OpenTUI's native library for 32-bit ARM hard-float Linux (`arm-linux-musleabihf`), which upstream
does not support. The `armv7` branch is upstream's `main` plus the patches below; `main` mirrors upstream.

## Releases

Each upstream release `vX.Y.Z` gets a release `vX.Y.Z-armv7` here with
`opentui-native-vX.Y.Z-linux-armv7-musl.zip`: `opentui.h`, `libopentui.a`, `libopentui.so` and the licenses.

The library targets ARMv7-A with VFPv3-D16 and no NEON, so it runs on every armv7 hard-float CPU (Cortex-A7, A8,
A9, A15, ...). The release workflow rejects a build that needs VFPv4 or NEON.

To build one locally (Zig per `packages/native/build.zig.zon`):

```sh
cd packages/native
sh scripts/prepare-zig-deps.sh
zig build -Doptimize=ReleaseFast -Dlibrary-target=arm-linux-musleabihf \
  -Dlibrary-cpu=generic+v7a+vfp3d16+thumb2-neon-d32
# -> lib/arm-linux-musleabihf/
```

## Patches

- `build.zig`: a `-Dlibrary-cpu` option; ghostty-vt allowed on 32-bit ARM; `bundle-libcxx` (ELF64 only) skipped for
  32-bit Linux archives, so the program linking the archive supplies libc++.
- `src/atomic64.zig`: 64-bit atomics through a spinlock where the target has no native ones, used by the audio
  counters, the paint clock and the context IDs.
- `src/context-abi.zig`: the C ABI allowed on 32-bit ARM. AAPCS aligns 64-bit fields to 8 like the 64-bit targets,
  and no record or prototype uses a pointer-sized type; the existing layout checks still run.
- `src/scene-record.zig`: command sizes computed in `u64`, so they cannot overflow on 32-bit.
- `src/clipboard/xcb.zig`: a bounded read size cast to `usize`.

NEON is disabled with `-neon` in the CPU string: with NEON on, libwebp's dispatch references NEON kernels that
`build.zig` compiles only for aarch64.

## Automation

- `armv7 sync` (nightly): disables upstream's workflows in this fork, mirrors upstream `main` and its tags, and
  rebases `armv7` onto it. If the patches stop applying, it opens an issue and fails.
- `armv7 release` (hourly tag poll, after each sync, or by hand with a tag): checks upstream's stable semver tags,
  builds the newest one with the patches if `<tag>-armv7` does not exist, then publishes that release.

The sync needs a `SYNC_TOKEN` secret: a token with Contents and Workflows write access to this fork, because the
mirrored commits change workflow files, which the default `GITHUB_TOKEN` may not push.
