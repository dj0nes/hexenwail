#!/usr/bin/env python3
"""Import audio tracks from a per-track BIN/CUE CD image as lossless FLAC."""
import argparse
import pathlib
import re
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('cue', type=pathlib.Path)
parser.add_argument('destination', type=pathlib.Path)
args = parser.parse_args()

# This import deliberately accepts one BINARY file per track. Reject other cue
# layouts rather than silently extracting incorrect boundaries.
file_name = None
track = None
tracks = []
for raw in args.cue.read_text(encoding='utf-8-sig').splitlines():
    line = raw.strip()
    match = re.fullmatch(r'FILE "([^"]+)" BINARY', line, re.IGNORECASE)
    if match:
        file_name = match.group(1)
        track = None
        continue
    match = re.fullmatch(r'TRACK (\d+) (\S+)', line, re.IGNORECASE)
    if match:
        if file_name is None or track is not None:
            parser.error('each track must have its own BINARY file')
        track = (int(match.group(1)), match.group(2).upper())
        continue
    match = re.fullmatch(r'INDEX 01 (\d+):(\d+):(\d+)', line, re.IGNORECASE)
    if match and track and track[1] == 'AUDIO':
        minutes, seconds, frames = map(int, match.groups())
        if seconds >= 60 or frames >= 75:
            parser.error('invalid INDEX 01 time')
        tracks.append((track[0], args.cue.parent / file_name,
                       ((minutes * 60 + seconds) * 75 + frames) * 2352))
if not tracks:
    parser.error('no audio tracks found')
if len({number for number, _, _ in tracks}) != len(tracks):
    parser.error('duplicate track numbers')
# Upstream scripts/cdrip_hexen2.sh maps the retail disc to the MIDI names
# used by the worldspawn music key, which the default bgmtype=midi probes.
names = ("casa1", "casa2", "casa3", "casa4", "egyp1", "egyp2", "egyp3",
         "meso1", "meso2", "meso3", "roma1", "roma2", "roma3", "casb1",
         "casb2", "casb3")
if sorted(number for number, _, _ in tracks) != list(range(2, 18)):
    parser.error('expected the retail Hexen II disc with audio tracks 02 through 17')
args.destination.mkdir(parents=True, exist_ok=True)
for number, source, skip in tracks:
    size = source.stat().st_size
    if size <= skip or size % 2352:
        parser.error(f'invalid CD audio length: {source}')
    output = args.destination / f'{names[number - 2]}.flac'
    if output.is_file() and output.stat().st_size and output.stat().st_mtime > max(
            source.stat().st_mtime, args.cue.stat().st_mtime, pathlib.Path(__file__).stat().st_mtime):
        continue
    with tempfile.TemporaryDirectory(dir=args.destination) as work:
        encoded = pathlib.Path(work) / output.name
        subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-f', 's16le', '-ar', '44100',
                        '-ac', '2', '-skip_initial_bytes', str(skip), '-i', str(source),
                        '-c:a', 'flac', str(encoded)], check=True)
        encoded.replace(output)
    print(f'{source.name} -> {output} (skip {skip} bytes)', flush=True)
