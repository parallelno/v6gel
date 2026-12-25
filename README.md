# v6gel — V6 Game Engine Library for the Vector-06c

> A practical, performance-focused engine library that helps newcomers build
> fast games for the **Vector-06c** 8-bit computer in classic 8080/Z80-style
> assembly — and in **C** via the V6CLANG toolchain.

v6gel bundles a hand-tuned runtime library, a complete asset pipeline that turns
artist-facing source files into compact runtime blobs, and sample projects to
get you started quickly.

## Features

- **Graphics** — pre-shifted, plane-packed sprites, 16×16 tiles, backgrounds,
  decals, tiled images, and both monospaced and proportional text.
- **Sound** — an AY-3-8910 music player ("GigaChad") with per-channel ZX0
  streaming, plus 8253-timer sound effects.
- **Input** — keyboard and joystick reading with edge detection.
- **OS & memory** — CP/M-style file I/O, RAM-disk asset streaming, palette
  fades, RNG, and ZX0 decompression.
- **Asset pipeline** — one command converts every asset of a build config and
  packs them into a floppy image with an optional boot program.

## Documentation

📚 **Full documentation lives in the [Documentation Hub](docs/README.md).**

| Guide | What's inside |
|-------|---------------|
| [Project Overview](docs/01-overview.md) | Goals, repository structure, prerequisites. |
| [Building & Tooling](docs/02-building.md) | Build commands and the tools the pipeline needs. |
| [Asset Pipeline & Data Layout](docs/03-asset-pipeline.md) | Source and exported formats, per asset type. |
| [v6gel Library Reference](docs/04-engine-library.md) | The engine's public API. |
| [Font Editor](docs/05-font-editor.md) | GUI tool for creating and editing font assets. |

## Quick start

Prerequisites: **[uv](https://docs.astral.sh/uv/)** (used to create the project's
Python environment). Everything else (the **v6asm**/**v6fdd** toolchain, the
**zx0** compressor, the **V6CLANG** compiler, and the emulators) is fetched for you
by the bundled installer.

The Makefiles use a project-local `.venv/` (created by `make venv`); every Python
step they run — `v6export`, `build_assets`, `install_tools.py` and the sample
asset exports — goes through that interpreter. Without `make`, the equivalent is
`uv venv .venv` followed by `uv pip install -e .`.

```sh
# 0. Create .venv/ with the Python deps and install the external tools.
make venv
make tools

# 1. Build the engine library (engine/Makefile -> build/v6/v6.o).
make -C engine

# 2. Build all assets and pack them into a floppy image.
make assets

# 3. Build a sample ROM (each samples/<name>/ has its own Makefile).
make -C samples/03_music
```

The tools land in `tools/` (gitignored) and are discovered automatically — no
`PATH` or environment setup required. Run `python install_tools.py --list` to
see what is available and what is already installed, or pass tool names (e.g.
`python install_tools.py v6asm zx0`) to install a subset.

The result is `build/release/config.fdd`, ready to boot in a Vector-06c
emulator. For iterating on a single asset, use `v6export` directly — see
[Building & Tooling](docs/02-building.md#one-asset-at-a-time--v6export).

## Arcade sample

[10_arcade](samples/10_arcade/README.md) is **Signal Shift**, an original
ladder-and-platform game for the Vector-06c. Catch falling signal packets,
avoid the maintenance drones, and clear three stages to a looping, single-chip
AY-3-8910 soundtrack.

```sh
make -C samples/10_arcade run
```

Omit `run` to build the bootable `build/10_arcade/10_arcade.fdd` without
launching the emulator. The disk includes the title screen, three themed
stages, and the animated sprites.


## Repository layout

```
engine/    Runtime engine library (assembly).
scripts/   Asset pipeline (Python): v6export, build_assets, exporters.
assets/    Source assets (PNG art, Tiled maps, YM music, JSON metadata).
samples/   Minimal example projects.
tools/     External tools (AY emulator, FDD tool, ZX0 compressor).
docs/       Documentation hub.
```

## License

See [LICENSE](LICENSE).
