"""Imports the owner's kit for the Guildes page (kit-guildes-registre-v1, 28/11/2026).

Usage: python tools/import_guild_register_kit.py PATH_TO/kit-guildes-registre-v1

Writes GrudgeLedger/Media/Guildes:
  Fiche.tga, FicheSelection.tga  the card and its gold outline, cut the same way so they lie
                                 exactly over each other, and brought to the card's shape in game
                                 (CARD) by nine slices: the corners and their curls keep their size
  Pointe.tga                     the gold pointer at the card's left
  Champ.tga                      the parchment field of the search and of the choices
  Etiquette.tga                  the state's label, in grey: the game tints it with the state's colour
                                 (the kit gives one colour only, bordeaux)
Each drawing fills its texture but for PAD clear pixels around it.
"""
import sys
from pathlib import Path

from PIL import Image, ImageFilter

from import_art import write_tga

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "GrudgeLedger" / "Media" / "Guildes"
PAD = 2
# The crop shared by the card and its outline (the kit's manifest), and the card in game.
CROP = (40, 40, 2140, 690)
CARD = (327, 112)
CORNER = 150


def clean(image):
    image.putalpha(image.getchannel("A").point(lambda a: 0 if a <= 8 else a))
    return image


def bled(image):
    """The clear pixels take the colour of their neighbours, so that the game's smoothing of the
    edge mixes in the drawing's own colour and not black."""
    alpha = image.getchannel("A")
    rgb = image.convert("RGB")
    solid = Image.composite(rgb, Image.new("RGB", image.size, (0, 0, 0)), alpha.point(lambda a: 255 if a > 0 else 0))
    spread = solid
    for _ in range(3):
        spread = spread.filter(ImageFilter.MaxFilter(3))
    rgb = Image.composite(solid, spread, alpha.point(lambda a: 255 if a > 0 else 0))
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    return out


def fitted(image, width, height):
    # Premultiplied while it is resized: a clear pixel's colour never leaks into the edge.
    inner = image.convert("RGBa").resize((width - 2 * PAD, height - 2 * PAD), Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    out.paste(inner, (PAD, PAD))
    return bled(clean(out))


def card(image):
    """The kit's card (2100 x 650, 3.23 to 1) at the game's shape: the middle band alone is stretched."""
    image = clean(image.convert("RGBA")).crop(CROP)
    width, height = image.size
    tall = round(width * CARD[1] / CARD[0])
    out = Image.new("RGBA", (width, tall), (0, 0, 0, 0))
    out.paste(image.crop((0, 0, width, CORNER)), (0, 0))
    out.paste(image.crop((0, height - CORNER, width, height)), (0, tall - CORNER))
    middle = image.crop((0, CORNER, width, height - CORNER)).convert("RGBa")
    out.paste(middle.resize((width, tall - 2 * CORNER), Image.LANCZOS).convert("RGBA"), (0, CORNER))
    return out


def piece(folder, name):
    image = clean(Image.open(folder / name).convert("RGBA"))
    return image.crop(image.getchannel("A").getbbox())


def main(folder):
    folder = Path(folder)
    OUT.mkdir(parents=True, exist_ok=True)
    write_tga(OUT / "Fiche.tga", fitted(card(Image.open(folder / "fiche-parchemin.png")), 512, 256))
    write_tga(OUT / "FicheSelection.tga", fitted(card(Image.open(folder / "fiche-selection.png")), 512, 256))
    print("-- The guild register's kit: width to height of each drawing")
    for media, source, width, height in (("Pointe", "pointe-selection.png", 32, 64), ("Champ", "champ-parchemin.png", 256, 32),
                                         ("Etiquette", "etiquette-relation.png", 128, 32)):
        image = piece(folder, source)
        print(f"    {media} = {round(image.width / image.height, 3)},")
        if media == "Etiquette":
            # In grey, as light as its texture allows: the game multiplies it by the state's colour.
            alpha = image.getchannel("A")
            grey = image.convert("L")
            mean = sum(i * n for i, n in enumerate(grey.histogram(alpha.point(lambda a: 255 if a > 240 else 0)))) / max(
                1, sum(grey.histogram(alpha.point(lambda a: 255 if a > 240 else 0))))
            grey = grey.point(lambda v: max(0, min(255, round(v * 215 / max(1.0, mean)))))
            image = Image.merge("RGBA", (grey, grey, grey, alpha))
        write_tga(OUT / (media + ".tga"), fitted(image, width, height))


if __name__ == "__main__":
    main(sys.argv[1])
