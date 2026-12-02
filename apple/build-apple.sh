#!/usr/bin/env bash
# Build the Hexenwail Apple port from this checkout's HEAD and stage retail data.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
brender=${BRENDER_ROOT:-$HOME/code/BRender}
platform=${1:-mac}
case "$platform" in mac|tvos|simulator) ;; *) echo "Usage: $0 {mac|tvos|simulator}" >&2; exit 2 ;; esac

checkout() {
    local dir=$1 url=$2 revision=$3
    if ! git -C "$dir" rev-parse --verify "$revision^{commit}" >/dev/null 2>&1; then
        mkdir -p "$dir"
        test -d "$dir/.git" || git -C "$dir" init -q
        git -C "$dir" fetch --depth=1 "$url" "$revision"
        if ! git -C "$dir" rev-parse --verify HEAD >/dev/null 2>&1; then
            git -C "$dir" checkout -q --detach FETCH_HEAD
        fi
    fi
    if [[ $(git -C "$dir" rev-parse HEAD) != "$revision" ]]; then
        echo "Expected $revision in $dir. Use a separate checkout for this build." >&2
        return 1
    fi
}

# The build regenerates tracked files (progs.dat, progdefs.h, the hcc binary),
# so it compiles a detached worktree of HEAD rather than this checkout.
# Uncommitted edits are not built.
if [[ -z ${HEXENWAIL_SRC:-} ]]; then
    HEXENWAIL_SRC="$root/build/src"
    revision=$(git -C "$root" rev-parse HEAD)
    if [[ -n $(git -C "$root" status --porcelain --untracked-files=no) ]]; then
        echo "Note: uncommitted changes in $root are not part of this build." >&2
    fi
    if [[ ! -e "$HEXENWAIL_SRC/.git" ]]; then
        git -C "$root" worktree add -q --detach "$HEXENWAIL_SRC" "$revision"
    else
        git -C "$HEXENWAIL_SRC" checkout -q --force --detach "$revision"
    fi
fi
export HEXENWAIL_SRC

if [[ -z ${SHADERCROSS:-} ]]; then
    cross_src="$root/build/hexenwail-shadercross-src"
    cross_bin="$root/build/hexenwail-shadercross"
    checkout "$cross_src" https://github.com/libsdl-org/SDL_shadercross.git 1ff05bec573988a98ef9e0260b4da44f512b8367
    cmake -S "$cross_src" -B "$cross_bin" -G Ninja -DSDLSHADERCROSS_DXC=OFF -DSDLSHADERCROSS_TESTS=OFF -DSDLSHADERCROSS_SPIRVCROSS_SHARED=OFF
    cmake --build "$cross_bin" --target shadercross --parallel 8
    SHADERCROSS="$cross_bin/shadercross"
fi
export SHADERCROSS
export RUSTUP_TOOLCHAIN="${RUSTUP_TOOLCHAIN:-stable}"
export HEXENWAIL_DATA="$root/build/hexenwail-play/data1"
retail="${HEXEN2_RETAIL_DATA:-$brender/assets/ignore/hexen2/retail/data1}"
mkdir -p "$HEXENWAIL_DATA"
# h2patch modifies files in its working directory. Give it private copies.
if [[ $(md5 -q "$HEXENWAIL_DATA/pak0.pak" 2>/dev/null || :) != c9675191e75dd25a3b9ed81ee7e05eff ||
      $(md5 -q "$HEXENWAIL_DATA/pak1.pak" 2>/dev/null || :) != c2ac5b0640773eed9ebe1cda2eca2ad0 ]]; then
    stage=$(mktemp -d "$root/build/hexenwail-paks.XXXXXX")
    mkdir "$stage/data1"
    cp "$retail"/pak{0,1}.pak "$stage/data1/"
    ln -s "$HEXENWAIL_SRC/gamecode/patch111/patchdat" "$stage/patchdat"
    make -C "$HEXENWAIL_SRC/h2patch" -j8
    (cd "$stage" && "$HEXENWAIL_SRC/h2patch/h2patch")
    [[ $(md5 -q "$stage/data1/pak0.pak") == c9675191e75dd25a3b9ed81ee7e05eff ]]
    [[ $(md5 -q "$stage/data1/pak1.pak") == c2ac5b0640773eed9ebe1cda2eca2ad0 ]]
    mv "$stage"/data1/pak{0,1}.pak "$HEXENWAIL_DATA/"
    unlink "$stage/patchdat"
    rmdir "$stage/data1" "$stage"
fi
make -C "$HEXENWAIL_SRC/utils/hcc" -j8
(cd "$HEXENWAIL_SRC" && utils/hcc/hcc -src gamecode/hc/h2 -os &&
    utils/hcc/hcc -src gamecode/hc/h2 -os -name progs2.src)
cp "$HEXENWAIL_SRC"/gamecode/hc/h2/progs{,2}.dat "$HEXENWAIL_SRC"/gamecode/res/h2/{default.cfg,hexen.rc,strings.txt} "$HEXENWAIL_DATA/"
cue=${HEXEN2_MUSIC_CUE:-"$HOME/local_docs/images/Hexen II (USA)/Hexen II (USA).cue"}
if [[ -f "$cue" ]]; then
    python3 "$here/import-cd-music.py" "$cue" "$HEXENWAIL_DATA/music"
elif [[ -n ${HEXEN2_MUSIC_CUE:-} ]]; then
    echo "Cannot read soundtrack cue: $cue" >&2
    exit 1
fi
if [[ ! -s "$HEXENWAIL_DATA/soundfont.sf2" ]]; then
    "$HEXENWAIL_SRC/scripts/fetch-soundfont.sh" "$HEXENWAIL_DATA/soundfont.sf2"
fi
if [[ $platform != mac ]]; then
    exec "$here/build-tvos.sh" "$platform"
fi

out="$root/build/hexenwail-mac"
cmake -S "$HEXENWAIL_SRC/engine" -B "$out" -DSHADERCROSS="$SHADERCROSS" -DBUILD_TESTING=OFF -DBUILD_DEDICATED=OFF -DUSE_SDL_GPU=ON
cmake --build "$out" --target hexenwail --parallel 8
app="$out/Hexenwail.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/data1"
cp "$out/bin/hexenwail" "$here/mac-launch" "$app/Contents/MacOS/"
cp "$HEXENWAIL_DATA"/{pak0.pak,pak1.pak,progs.dat,progs2.dat,default.cfg,hexen.rc,strings.txt,soundfont.sf2} "$app/Contents/Resources/data1/"
if [[ -d "$HEXENWAIL_DATA/music" ]]; then
    mkdir -p "$app/Contents/Resources/data1/music"
    cp "$HEXENWAIL_DATA/music/"*.flac "$app/Contents/Resources/data1/music/"
fi
cp "$here/Mac-Info.plist" "$app/Contents/Info.plist"
cp "$HEXENWAIL_SRC/engine/resource/hexen2.icns" "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
