# Apple builds

macOS and tvOS builds of Hexenwail on SDL_GPU's Metal driver.

## macOS

```sh
apple/build-apple.sh mac
```

This produces `build/hexenwail-mac/Hexenwail.app`. `apple/check-mac.py` loads
Blackmarsh with `-gpu-offscreen` and dummy audio, then checks the renderer
status, the draw count and a screenshot.

## tvOS

```sh
apple/build-apple.sh tvos        # device
apple/build-apple.sh simulator   # Apple TV simulator
```

A device install also needs a provisioning profile, a signing identity and a
paired Apple TV:

```sh
TVOS_PROFILE=... TVOS_IDENTITY=... TVOS_DEVICE=... apple/install-tvos.sh
```

## Inputs

The game data is not in this repository. The script reads these, each with a
default you can override:

| Variable | Default | What |
|---|---|---|
| `HEXEN2_RETAIL_DATA` | `$BRENDER_ROOT/assets/ignore/hexen2/retail/data1` | retail `pak0.pak` and `pak1.pak`, patched to 1.11 by `h2patch` |
| `HEXEN2_MUSIC_CUE` | `~/local_docs/images/Hexen II (USA)/Hexen II (USA).cue` | optional CD image, imported as FLAC |
| `SDL_SOURCE_DIR` | `$BRENDER_ROOT/vendor/SDL` | SDL3 source for the static tvOS build |
| `SHADERCROSS` | built into `build/hexenwail-shadercross` | SDL_shadercross, turns SPIR-V into MSL |

`BRENDER_ROOT` defaults to `~/code/BRender`.

## How the build works

The engine build regenerates tracked files (`progs.dat`, `progdefs.h` and the
`hcc` binary), so `build-apple.sh` compiles a detached worktree of `HEAD` at
`build/src` instead of this checkout. Commit your changes before you build;
uncommitted edits are not included. Set `HEXENWAIL_SRC` to build a different
source tree.
