"""Compare lossless 1078px-wide Windows client captures aligned at the Home panel."""
from pathlib import Path
import sys
from PIL import Image, ImageChops

# Coordinates relative to the client left and rounded panel top. Omit live artwork.
regions = {
    "search": (270, -52, 840, -2),
    "rail": (0, 0, 101, 305),
    "filters": (115, 14, 945, 72),
    "heading": (115, 76, 945, 144),
    "dice": (127, 150, 297, 320),
}
reference, *candidates = map(Path, sys.argv[1:])
for candidate in candidates:
    with Image.open(reference) as target, Image.open(candidate) as actual:
        if target.size != actual.size or target.width != 1078:
            raise ValueError("Capture matching 1078px clients with 54px above panel")
        diff = ImageChops.difference(target.convert("RGB"), actual.convert("RGB"))
        print(candidate.name)
        for name, (x, y, right, bottom) in regions.items():
            delta = diff.crop((x, y + 54, right, bottom + 54))
            count = sum(rgb != (0, 0, 0) for rgb in delta.getdata())
            print(name, count, "of", delta.width * delta.height)
        diff.save(candidate.with_suffix(".diff.png"))
