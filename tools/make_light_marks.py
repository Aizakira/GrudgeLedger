"""Light copies of the bounty archives' ink marks, for the dark left column.

Usage: python tools/make_light_marks.py

ChatGPT's marks (Media/PrimesHistorique/Coche, Sablier, Croix) are drawn in dark ink for the
paper. The left column is dark leather: the same drawings, same alpha, in a light ink that the
addon tints (brass) at run time. Output: CocheClaire, SablierClaire, CroixClaire (64 x 64 TGA).
"""
from pathlib import Path

from PIL import Image

from import_art import read_tga, write_tga

MEDIA = Path(__file__).resolve().parent.parent / "GrudgeLedger" / "Media" / "PrimesHistorique"
LIGHT = (255, 244, 222)


def main():
    for name in ("Coche", "Sablier", "Croix"):
        source = read_tga(MEDIA / f"{name}.tga").convert("RGBA")
        alpha = source.getchannel("A")
        light = Image.new("RGBA", source.size, LIGHT + (0,))
        light.putalpha(alpha)
        target = MEDIA / f"{name}Claire.tga"
        write_tga(target, light)
        again = read_tga(target).convert("RGBA")
        assert again.tobytes() == light.tobytes(), f"{name}: TGA round trip"
        print("wrote", target.name, light.size)


if __name__ == "__main__":
    main()
