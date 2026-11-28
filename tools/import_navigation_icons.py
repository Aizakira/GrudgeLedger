"""Import the owner's seven gold sidebar icons, preserving their proportions.

Usage: python tools/import_navigation_icons.py PATH_TO/kit-navigation-guilde-primes-v1
"""
import sys
from pathlib import Path

from PIL import Image

from import_art import corners_clear, fit, write_tga
from import_bounty_contract_kit import bled, clean

NAMES = ("journal-guilde", "ennemis-guilde", "guildes", "membres-actifs", "a-chasser", "historique", "nouvelle-prime")
OUT = Path(__file__).resolve().parent.parent / "GrudgeLedger" / "Media" / "RelationsCarte"


def main(folder):
    OUT.mkdir(parents=True, exist_ok=True)
    for name in NAMES:
        source = clean(Image.open(Path(folder) / "sources" / (name + ".png")).convert("RGBA"))
        # ponytail: the existing Relations icons fill 54 of 64 pixels; keep this same visual size.
        drawing = fit(source, 54, 54, "contain")
        image = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        image.paste(drawing, (5, 5))
        image = bled(clean(image))
        assert corners_clear(image, 0) and image.getchannel("A").getbbox(), name
        write_tga(OUT / (name + ".tga"), image)
        print(name, image.size)


if __name__ == "__main__":
    main(sys.argv[1])
