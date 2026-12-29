"""Builds app/assets/ui/dim-globe.jpg: the still, dim globe behind My cities
and League. One opaque image, so the lists pay for no blur and no blend.

The source is a clean capture of the live globe. The crop, the 26% over
#0B101A and the slight blur are the Paper boards G4 and G5.
Run from app/: python3 test/game/tool/build-dim-globe.py <capture.jpg>
"""
import sys
from PIL import Image, ImageFilter

GROUND = (0x0B, 0x10, 0x1A)
SHOWN = 0.26
BLUR = 3  # points, on the 390-point board

source = Image.open(sys.argv[1]).convert("RGB")
# The board draws the capture 1100 wide at (-112, -581) on a 390 x 844 phone.
scale = source.width / 1100
box = tuple(round(v * scale) for v in (112, 581, 112 + 390, 581 + 844))
globe = source.crop(box).resize((780, 1688), Image.LANCZOS)
globe = globe.filter(ImageFilter.GaussianBlur(BLUR * 2))
Image.blend(Image.new("RGB", globe.size, GROUND), globe, SHOWN).save(
    "assets/ui/dim-globe.jpg", quality=84, optimize=True
)
