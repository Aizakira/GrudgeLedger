"""Imports the owner's kit for the bounties page (kit-primes-contrats-v1, 28/11/2026).

Usage: python tools/import_bounty_contract_kit.py PATH_TO/kit-primes-contrats-v1

Writes GrudgeLedger/Media/Primes:
  Contrat.tga    the contract's paper, 512 x 1024 so that its orange rims survive the game's scaling
                 (owner, 28/11: they were lost at 256), with a clear margin of 16 x 24 pixels around
                 the paper: the game turns the paper a little inside a frame that much larger
  Plaque.tga     the reward's gold plaque (2.63 to 1), 512 x 256
  Echeance.tga   the deadline's calendar, in the kit's brown ink
  Souvenir.tga   a camera for the souvenir asked, drawn here in the same ink: the kit has none
                 (to be replaced by the owner's artist's own)
The portrait's frame, the victories' swords and the group's figures already exist in the addon.
Each drawing fills its texture but for PAD clear pixels around it.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

from import_art import write_tga

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "GrudgeLedger" / "Media" / "Primes"
PAD = 2
INK = (107, 58, 24)


def clean(image):
    image.putalpha(image.getchannel("A").point(lambda a: 0 if a <= 8 else a))
    return image


def bled(image):
    """Clear pixels take their neighbours' colour: the game's smoothing mixes the drawing's colour, not
    the kit's red fringes (alpha 1 to 8 around its drawings)."""
    alpha = image.getchannel("A")
    solid_mask = alpha.point(lambda a: 255 if a > 0 else 0)
    rgb = Image.composite(image.convert("RGB"), Image.new("RGB", image.size, (0, 0, 0)), solid_mask)
    spread = rgb
    for _ in range(3):
        spread = spread.filter(ImageFilter.MaxFilter(3))
    out = Image.composite(rgb, spread, solid_mask).convert("RGBA")
    out.putalpha(alpha)
    return out


def fitted(image, width, height):
    inner = image.convert("RGBa").resize((width - 2 * PAD, height - 2 * PAD), Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    out.paste(inner, (PAD, PAD))
    return bled(clean(out))


def margined(image, width, height, mx, my):
    """The drawing in the middle of a clear frame mx, my pixels wide."""
    inner = image.convert("RGBa").resize((width - 2 * mx, height - 2 * my), Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    out.paste(inner, (mx, my))
    return bled(clean(out))


def piece(path):
    image = clean(Image.open(path).convert("RGBA"))
    return image.crop(image.getchannel("A").getbbox())


def camera():
    """A plain camera in the calendar's thick brown stroke, on a square."""
    size, stroke = 512, 44
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    d.rounded_rectangle((40, 150, 472, 440), radius=60, outline=INK + (255,), width=stroke)
    d.rounded_rectangle((170, 92, 300, 170), radius=24, fill=INK + (255,))
    d.ellipse((176, 196, 336, 356), outline=INK + (255,), width=stroke)
    d.ellipse((370, 196, 420, 246), fill=INK + (255,))
    return image.crop(image.getchannel("A").getbbox())


def main(folder):
    folder = Path(folder)
    OUT.mkdir(parents=True, exist_ok=True)
    print("-- The bounty contracts' kit: width to height of each drawing")
    paper = piece(folder / "papier-contrat.png")
    print(f"    Contrat = {round(paper.width / paper.height, 3)},")
    write_tga(OUT / "Contrat.tga", margined(paper, 512, 1024, 16, 24))
    for media, source, width, height in (("Plaque", "plaque-recompense.png", 512, 256), ("Echeance", "icone-echeance.png", 64, 64)):
        image = piece(folder / source)
        print(f"    {media} = {round(image.width / image.height, 3)},")
        write_tga(OUT / (media + ".tga"), fitted(image, width, height))
    image = camera()
    print(f"    Souvenir = {round(image.width / image.height, 3)},")
    write_tga(OUT / "Souvenir.tga", fitted(image, 64, 64))


if __name__ == "__main__":
    main(sys.argv[1])
