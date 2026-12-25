# 2. Building & Tooling

This page covers how the build works, what tools the pipeline drives, and the
commands you will actually run.

## Toolchain at a glance

```
PNG / Tiled / YM / JSON
          |
       v6export ----> <name>_meta.asm + <name>.manifest.json
          |
      <NAME>.BIN
          |
        v6fdd <------ game.rom (optional)
          |
      <config>.fdd
```

| Tool | Role |
|------|------|
| **v6asm** | Assembles the engine library and each generated asset data-asm into a raw blob. |
| **zx0 (`salvador.exe`)** | Compresses data. Used *inside* some formats (music, levels) and, optionally, as a whole-blob transport step. |
| **v6fdd** | Packs assets and an optional boot program into a floppy image. |
| **v6export.py / build_assets.py** | The Python orchestration described below. |

The external binary paths are discovered automatically: the pipeline looks for a
tool given by a CLI flag first, then an environment variable (`V6ASM`, `V6FDD`,
`ZX0`), then the bundled `tools/<name>/` directory populated by
`install_tools.py`, and finally your system `PATH`. Override any tool explicitly
with `--asm`, `--packer`, or `--v6fdd` when your layout differs.

When a path comes from a CLI flag or environment variable the pipeline validates
that the executable actually exists before use. If it does not, the build stops
immediately with a clear error message indicating the source of the bad path
(e.g. `ZX0 environment variable`) rather than crashing inside a subprocess.

## Python environment

The pipeline's Python steps need `Pillow` and `lhafile` (plus `PyQt6` for the
font editor). The repository's Makefiles run every one of them — `v6export`,
`build_assets`, `clear`, `install_tools.py` and the sample asset
exports — through a project-local `.venv/`. Create it once from the repo root:

```sh
make venv
```

which is shorthand for `uv venv .venv` followed by `uv pip install -e .` (the
`-e .` installs the `v6gel` package and its dependencies). The
`python -m v6gel.cli.*` commands below assume that interpreter; `make` selects it
automatically (`.venv/Scripts/python` on Windows, `.venv/bin/python` on POSIX),
falling back to `python` on `PATH` when the virtualenv is absent.

## Building the engine library

The library compiles to a single object file you link with your game. Build it
with the engine Makefile (from the repo root or from `engine/`):

```sh
make -C engine V6_CHARS=1  # -> build/v6/v6.o
```

The engine Makefile runs `v6asm` on `engine/v6.asm` with this build's subsystem
feature flags (`V6_CONTROLS`, `V6_MUSIC`, `V6_INTERRUPTIONS`, `V6_FDD`,
`STACK_MAIN_PROGRAM_ADDR`) and writes `build/v6/v6.o`.

`v6.asm` `.include`s every subsystem (`common`, `controls`, `gfx`, `misc`, `os`,
`sound`) and supplies a custom crt0 startup (`_start`) that initializes the
stack, zeroes `.bss`, installs the interrupt vector, and calls your `main`.

## Building assets

### One asset at a time — `v6export`

```sh
python -m v6gel.cli.v6export <asset.json> -o <asm-dir> --manifest-dir <manifests-dir> --bin-dir <bin-dir> [--emit-asm]
```

`v6export` reads the asset's `asset_type`, dispatches to the matching exporter,
and produces three outputs. By default, ASM is written to an `asm` directory and
the manifest to its sibling `manifests` directory.

- `<NAME>.BIN` — the raw blob (already format-compressed where applicable).
- `<name>_meta.asm` — small assembly file linked into your program: the blob's
  CP/M filename, its length, and exporter-specific pointer/relative-label tables.
- `<name>.manifest.json` — machine-readable metadata about the exported blob.

`--emit-asm` additionally keeps the human-readable `<name>_data.asm` for
debugging.

`--emit-obj` assembles the blob into a linkable `<name>.o` object file — use
this when you want to link the asset data directly into a ROM instead of loading
it from an FDD. The `.o` is written to `--bin-dir` by default; override with
`--obj-dir`.

### Whole build — `build_assets`

The driver does everything for a config in one shot:

```sh
python -m v6gel.cli.build_assets <config.json> -o build/release [--boot game.rom]
```

For each asset listed in the config it runs `v6export`, optionally transport-
compresses the blob, then runs `v6fdd` to write `build/release/config.fdd`.
Omit `--boot` for a data-only disk, as the root `make assets` target does.
The game supplies its own load table and RAM-disk destinations.

Useful flags:

| Flag | Effect |
|------|--------|
| `-o, --out-dir` | Build output root (default `build/release`). |
| `--emit-asm` | Keep every `*_data.asm` for inspection/diffing. |
| `--transport` | Whole-blob ZX0 compress (`.bin`→`.com`) before storing on the FDD. **Off by default** — blobs are stored raw because their format-intrinsic compression is already applied. |
| `--asm`, `--packer`, `--v6fdd` | Override external tool paths. |
| `--boot` | Pack a flat executable linked at `$0100` for stock floppy boot. |

Output layout under the build root:

```
build/release/
  asm/     <name>_meta.asm + optional <name>_data.asm
  manifests/ <name>.manifest.json
  bin/     <NAME>.BIN  (the stored blobs)
  config.fdd
```

### Stock floppy boot

Sample 09 uses `V6_FDD=1` and the engine's read-only WD1793 loader. Its
`FDD_LOAD_PARAMS` entries specify an 11-byte MicroDOS filename, the destination,
an even byte length, and a bank selector (`RAM_DISK_S0`–`RAM_DISK_S3`, or
`RAM_DISK_OFF_CMD` for ordinary RAM). `fdd_load` and
`fdd_load_files` return carry on failure and leave interrupt enable unchanged.
The loader currently reads user 0 on drive A; it does not implement a general
CP/M syscall interface or file writes.

Use `v6fdd --boot game.rom` with the ordinary `-i` resource arguments.
`build_assets` accepts the same option. The executable must be a flat binary
linked at `$0100`.
The image uses 1 KiB sectors:

| Disk offset | Contents |
|---|---|
| `$0000` to `$007F` | Boot header: total sector count at `$04`, checksum at `$1F` |
| `$0080` onward | Game executable, zero-padded to the end of its last sector |
| `$A000` onward | MicroDOS directory and data clusters |

### Cleaning

```sh
python -m v6gel.cli.clear [path] [--all]
```

## Notes & gotchas

- **Even-length blobs.** Every exported blob is padded to an even byte length so
  the runtime can copy data in 16-bit words.
- **v6asm is case-insensitive** for labels and macro names; the exporters mangle
  potentially colliding names (e.g. font glyph labels) accordingly.
- **Text encoding** is handled by v6asm via the `.encoding
  "screencodecommodore"` / `.text` directives (wrapped in a `TEXT` macro) — see
  [Asset Pipeline → Text](03-asset-pipeline.md#text).
