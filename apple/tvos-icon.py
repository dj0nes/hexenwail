"""Package the upstream Hexen II emblem as layered tvOS artwork."""
import json
from pathlib import Path
import sys

from PIL import Image

source, catalog = map(Path, sys.argv[1:])
emblem = Image.open(source).convert("RGBA")
brand = catalog / "AppIcon.brandassets"


def manifest(directory, **contents):
    directory.mkdir(parents=True, exist_ok=True)
    metadata = {"info": {"author": "xcode", "version": 1}, **contents}
    (directory / "Contents.json").write_text(json.dumps(metadata, indent=2))


def artwork(size, layer):
    width, height = size
    background = Image.new("RGB", size, (31, 22, 19))
    if layer == "Back":
        return background
    side = round(height * 0.77)
    mark = emblem.resize((side, side), Image.Resampling.LANCZOS)
    front = Image.new("RGBA", size)
    front.alpha_composite(mark, ((width - side) // 2, (height - side) // 2))
    if layer == "Front":
        return front
    background.paste(front, mask=front.getchannel("A"))
    return background


def imageset(directory, width, height, scales, layer):
    images = []
    directory.mkdir(parents=True, exist_ok=True)
    for scale in scales:
        filename = f"{layer}@{scale}x.png"
        artwork((width * scale, height * scale), layer).save(directory / filename)
        images.append({"filename": filename, "idiom": "tv", "scale": f"{scale}x"})
    manifest(directory, images=images)


assets = []
for name, role, width, height, scales in [
    ("Home.imagestack", "primary-app-icon", 400, 240, (1, 2)),
    ("Store.imagestack", "primary-app-icon", 1280, 768, (1,)),
    ("Shelf.imageset", "top-shelf-image", 1920, 720, (1, 2)),
    ("ShelfWide.imageset", "top-shelf-image-wide", 2320, 720, (1, 2)),
]:
    directory = brand / name
    if role == "primary-app-icon":
        layers = []
        for layer in ("Front", "Back"):
            child = directory / f"{layer}.imagestacklayer"
            imageset(child / "Content.imageset", width, height, scales, layer)
            manifest(child)
            layers.append({"filename": child.name})
        manifest(directory, layers=layers)
    else:
        imageset(directory, width, height, scales, "Shelf")
    assets.append({"filename": name, "idiom": "tv", "role": role, "size": f"{width}x{height}"})
manifest(brand, assets=assets)
manifest(catalog)
