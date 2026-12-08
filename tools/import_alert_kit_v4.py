"""Import ChatGPT's alert kit v4 (frames by relation, badges, seals, ornaments, buttons) as TGAs.

Usage: python tools/import_alert_kit_v4.py PATH_TO/kit-alertes-v4 [--out DIR]

Reads the kit's sources/ PNGs (no text in them), checks size and transparent margin, and writes
uncompressed 32-bit TGAs in Media/Alerte under the project's names. The frames keep the kit's
2048 x 512 (owner, 29/11: no loss on a 4K screen; the addon shows them at 560 x 120 units, about
1 600 pixels across in 4K, cropped to the kit's active rectangle by texture coordinates). Every
piece keeps the kit's size: the amount strip is cropped to 82 rows for 21 units high (about 60
pixels in 4K), the ornaments are drawn at 40 units (about 115 pixels).
"""
import argparse
from pathlib import Path

from PIL import Image

from import_art import corners_clear, read_tga, write_tga

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "GrudgeLedger" / "Media" / "Alerte"
FRAME = ((2048, 512), None)
PIECES = [
    ("CadreAmi", "cadre-ami", FRAME),
    ("CadreMefiance", "cadre-mefiance", FRAME),
    ("CadreEnnemi", "cadre-ennemi", FRAME),
    ("CadreNeutre", "cadre-neutre", FRAME),
    ("CadreMissive", "cadre-missive", FRAME),
    ("MasqueAmi", "masque-portrait-ami", ((256, 256), None)),
    ("MasqueMefiance", "masque-portrait-mefiance", ((256, 256), None)),
    ("MasqueEnnemi", "masque-portrait-ennemi", ((256, 256), None)),
    ("MasqueNeutre", "masque-portrait-neutre", ((256, 256), None)),
    ("MasqueMissive", "masque-portrait-missive", ((256, 256), None)),
    ("BadgeMefiance", "badge-mefiance", ((128, 128), None)),
    ("BadgeEnnemi", "badge-ennemi", ((128, 128), None)),
    ("BadgeNeutre", "badge-neutre", ((128, 128), None)),
    ("InsigneAlliance", "insigne-alliance", ((128, 128), None)),
    ("InsigneHorde", "insigne-horde", ((128, 128), None)),
    ("SceauPrime", "sceau-prime", ((128, 128), None)),
    ("SceauRevanche", "sceau-revanche", ((128, 128), None)),
    ("SceauCompteRegle", "sceau-compte-regle", ((128, 128), None)),
    ("SceauBonGroupe", "sceau-bon-groupe", ((128, 128), None)),
    ("SceauTueur", "sceau-tueur", ((128, 128), None)),
    ("OrnementPrime", "ornement-prime", ((256, 256), None)),
    ("OrnementRecherche", "ornement-recherche", ((256, 256), None)),
    ("OrnementMissive", "ornement-missive", ((256, 256), None)),
    ("EmblemePrimeGagnee", "embleme-prime-gagnee", ((256, 256), None)),
    ("EmblemePaiement", "embleme-paiement", ((256, 256), None)),
    ("EmblemeARegler", "embleme-a-regler", ((256, 256), None)),
    ("PortraitInconnu", "portrait-inconnu", ((256, 256), None)),
    ("BandeauMontant", "bandeau-montant", ((1024, 128), None)),
    ("BoutonRepos", "boutons-action-repos", ((512, 64), None)),
    ("BoutonSurvol", "boutons-action-survol", ((512, 64), None)),
    ("IconeFiche", "icone-fiche", ((64, 64), None)),
    ("CroixFermer", "croix-fermer", ((32, 32), None)),
    ("ReticuleCiblage", "reticule-ciblage", ((128, 128), None)),
]


def halve(image, size):
    return image.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def main(folder, out=OUT):
    sources = Path(folder).resolve() / "sources"
    out = Path(out).resolve()
    prepared = []
    for name, source, (size, target) in PIECES:
        with Image.open(sources / f"{source}.png") as original:
            image = original.convert("RGBA")
        assert image.size == size, f"{name}: {image.size}, expected {size}"
        bounds = image.getchannel("A").getbbox()
        assert bounds and corners_clear(image, limit=0), f"{name}: empty or opaque corner"
        assert min(bounds[0], bounds[1], size[0] - bounds[2], size[1] - bounds[3]) >= 2, f"{name}: margin"
        if target:
            image = halve(image, target)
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
