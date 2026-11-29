"""Import ChatGPT's bounty-history kit v2 (one sheet, tabs, stamps, archives) as the addon's TGAs.

Usage: python tools/import_bounty_history_kit_v2.py PATH_TO/kit-historique-primes-v2 [--out DIR]

Reads the kit's sources/ PNGs (no text in them), checks their size and their transparent margin,
and writes uncompressed 32-bit TGAs in Media/PrimesHistorique under the project's names. The
three coins are the v1's, already in the addon: they are not imported again.
"""
import argparse
from pathlib import Path

from PIL import Image

from import_art import corners_clear, read_tga, write_tga

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "GrudgeLedger" / "Media" / "PrimesHistorique"
PIECES = (
    ("OngletRepos", "onglet-repos.png", (512, 64)),
    ("OngletChoisi", "onglet-choisi.png", (512, 64)),
    ("OngletSouligne", "onglet-souligne.png", (256, 16)),
    ("ChampRecherche", "champ-recherche.png", (1024, 64)),
    ("Loupe", "loupe.png", (64, 64)),
    ("Entonnoir", "entonnoir.png", (64, 64)),
    ("TriangleBas", "triangle-bas.png", (32, 32)),
    ("FleuronTitreGauche", "fleuron-titre-gauche.png", (512, 64)),
    ("FleuronTitreDroit", "fleuron-titre-droit.png", (512, 64)),
    ("FleuronPageGauche", "fleuron-page-gauche.png", (256, 32)),
    ("FleuronPageDroit", "fleuron-page-droit.png", (256, 32)),
    ("BandeEntetes", "bande-entetes.png", (1024, 64)),
    ("FiletLigne", "filet-ligne.png", (1024, 16)),
    ("LigneChoisie", "ligne-choisie.png", (1024, 128)),
    ("ChevronLigne", "chevron.png", (32, 64)),
    ("TamponPlein", "tampon-cadre-plein.png", (256, 64)),
    ("TamponFond", "tampon-fond.png", (256, 64)),
    ("MarqueCoche", "tampon-coche.png", (64, 64)),
    ("MarqueSablier", "tampon-sablier.png", (64, 64)),
    ("MarqueCroix", "tampon-croix.png", (64, 64)),
    ("SeparateurArchives", "separateur-archives.png", (256, 16)),
    ("ArchiveContrats", "archive-contrats.png", (64, 64)),
    ("ArchiveTerminees", "archive-terminees.png", (64, 64)),
    ("ArchiveExpirees", "archive-expirees.png", (64, 64)),
    ("ArchiveAnnulees", "archive-annulees.png", (64, 64)),
)
PAD = 2


def check(image, size, name):
    assert image.mode == "RGBA" and image.size == size, f"{name}: {image.mode} {image.size}, expected RGBA {size}"
    bounds = image.getchannel("A").getbbox()
    assert bounds, f"{name}: empty drawing"
    assert corners_clear(image, limit=0), f"{name}: opaque corner"
    assert bounds[0] >= PAD and bounds[1] >= PAD and bounds[2] <= size[0] - PAD and bounds[3] <= size[1] - PAD, \
        f"{name}: less than {PAD} transparent pixels on an edge"


def main(folder, out=OUT):
    sources = Path(folder).resolve() / "sources"
    out = Path(out).resolve()
    prepared = []
    # Every piece checked before anything is written.
    for name, source, size in PIECES:
        with Image.open(sources / source) as original:
            image = original.convert("RGBA") if original.mode != "RGBA" else original.copy()
        check(image, size, name)
        prepared.append((name, image))
    out.mkdir(parents=True, exist_ok=True)
    for name, image in prepared:
        target = out / f"{name}.tga"
        write_tga(target, image)
        assert read_tga(target).tobytes() == image.tobytes(), f"{name}: TGA round trip"
        print("wrote", target.name, image.size)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args()
    main(args.folder, args.out)
