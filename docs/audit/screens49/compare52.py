"""Compare the top 620 px of matching 968 px content panels on Windows."""
from pathlib import Path

from PIL import Image, ImageChops

root = Path(__file__).parent
for screen in ("library", "history", "stats"):
    with Image.open(root / f"{screen}-v14.png") as ref, Image.open(
        root / f"{screen}-52.png"
    ) as actual:
        assert ref.size == actual.size == (968, 620)
        diff = ImageChops.difference(ref.convert("RGB"), actual.convert("RGB"))
        r, g, b = diff.split()
        maximum = ImageChops.lighter(r, ImageChops.lighter(g, b))
        total = ref.width * ref.height
        print(screen, total - maximum.histogram()[0], "of", total)
