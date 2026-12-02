"""Exercise Blackmarsh on Metal without presenting a window or playing audio."""
import os
from pathlib import Path
import re
import subprocess
import tempfile

from PIL import Image, ImageStat

root = Path(__file__).resolve().parents[1]
app = root / "build/hexenwail-mac/Hexenwail.app/Contents"
profile = Path(tempfile.mkdtemp(prefix="hexenwail-check-", dir=root / "build"))
game = profile / "data1"
game.mkdir()
commands = [
    "developer 1", "playerclass 1", "map demo1", *(["wait"] * 100),
    "freelook", "renderer_status", "screenshot", "wait", "quit",
]
(game / "check.cfg").write_text("\n".join(commands) + "\n")
log = profile / "run.log"
with log.open("w") as stream:
    subprocess.run(
        [str(app / "MacOS/hexenwail"), "-gpu-offscreen", "-window",
         "-width", "800", "-height", "600", "-basedir", str(app / "Resources"),
         "-userdir", str(profile), "-condebug", "+exec", "check.cfg"],
        env={**os.environ, "SDL_AUDIO_DRIVER": "dummy", "SDL_MAC_BACKGROUND_APP": "1"},
        stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT,
        check=True, timeout=45,
    )
output = log.read_text(errors="replace")
for marker in ["Blackmarsh", "player entered the game", '"freelook" is "1"',
               "driver=metal", "swapchain=none", "SDL audio driver: dummy"]:
    if marker not in output:
        raise SystemExit(f"Missing {marker!r} in {log}")
if (app / "Resources/data1/music/casa1.flac").exists() and "BGM: playing music/casa1.flac" not in output:
    raise SystemExit(f"Blackmarsh CD music did not start: {log}")
if not re.search(r"last frame [1-9]\d* draws .*0 draws dropped", output):
    raise SystemExit(f"Metal draw count check failed in {log}")
shot, = (game / "shots").glob("demo1_*.png")
with Image.open(shot) as frame:
    # Exclude HUD and notifications. A blank background with a HUD still fails.
    w, h = frame.size
    world = frame.crop((w // 4, h // 4, 3 * w // 4, 3 * h // 4)).convert("L")
    if ImageStat.Stat(world).stddev[0] < 8:
        raise SystemExit(f"Blackmarsh world capture lacks detail: {shot}")
print(f"Blackmarsh on Metal, dummy audio, freelook enabled.\n{shot}")
