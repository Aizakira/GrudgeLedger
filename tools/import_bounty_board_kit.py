"""Imports the owner's kit for the bounties' board (kit-primes-tableau-bois-v1, 28/11/2026).

Usage: python tools/import_bounty_board_kit.py PATH_TO/kit-primes-tableau-bois-v1

Writes GrudgeLedger/Media/Primes:
  Bois.tga              the dark wood behind the whole page
  CadreFer.tga          the two riveted iron posts and their brackets (clear in the middle)
  Ornements.tga         the two gold strokes around the title (clear in the middle)
  CartoucheOr.tga       the gold cartouche under the amount
  CartoucheRouge.tga    the red cartouche of "Plus forte prime"
  MarqueRecherche.tga   the bordeaux smear under "RECHERCHÉ"
  ClouSimpleFace/Gauche/Droite.tga   three hammered nails
  PapierOrcGrand.tga, PapierHumainLarge.tga, PapierTaurenLarge.tga   the board's own papers
  Souvenir.tga          the souvenir's camera, the artist's (replaces the one drawn earlier)
Every drawing is cut to what can be seen, then fills its texture but for PAD clear pixels: the
addon draws it at its own width to height (printed below).
"""
import sys
from pathlib import Path

from PIL import Image

from import_art import write_tga
from import_bounty_contract_kit import bled, clean

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "GrudgeLedger" / "Media" / "Primes"
PAD = 2
PIECES = (
    ("Bois", "panneau/fond-bois-sombre.png", 1024, 512, False),
    ("CadreFer", "panneau/cadre-fer-forge.png", 1024, 1024, True),
    ("Ornements", "ornements/ornements-titre.png", 1024, 32, True),
    ("CartoucheOr", "cartouches/cartouche-prime-or.png", 512, 128, True),
    ("CartoucheRouge", "cartouches/cartouche-priorite-rouge.png", 512, 128, True),
    ("MarqueRecherche", "cartouches/marque-recherche-encre.png", 512, 128, True),
    ("ClouSimpleFace", "clous/clou-simple-face.png", 64, 64, True),
    ("ClouSimpleGauche", "clous/clou-simple-gauche.png", 64, 64, True),
    ("ClouSimpleDroite", "clous/clou-simple-droite.png", 64, 64, True),
    ("PapierOrcGrand", "papiers/papier-orc-grand.png", 512, 1024, True),
    ("PapierHumainLarge", "papiers/papier-humain-large.png", 1024, 512, True),
    ("PapierTaurenLarge", "papiers/papier-tauren-large.png", 1024, 512, True),
    ("Souvenir", "icones/icone-souvenir.png", 64, 64, True),
)


def main(folder):
    folder = Path(folder)
    OUT.mkdir(parents=True, exist_ok=True)
    print("-- The bounties' board: width to height of each drawing")
    for media, source, width, height, cut in PIECES:
        image = clean(Image.open(folder / source).convert("RGBA"))
        if cut:
            image = image.crop(image.getchannel("A").getbbox())
        else:
            image.putalpha(255)
        print(f"    {media} = {round(image.width / image.height, 3)},")
        pad = PAD if cut else 0
        inner = image.convert("RGBa").resize((width - 2 * pad, height - 2 * pad), Image.LANCZOS).convert("RGBA")
        out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        out.paste(inner, (pad, pad))
        write_tga(OUT / (media + ".tga"), bled(clean(out)) if cut else out)


if __name__ == "__main__":
    main(sys.argv[1])
