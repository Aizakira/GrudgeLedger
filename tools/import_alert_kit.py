"""Import ChatGPT's proximity-alert kit v1 (Alliance and Horde frames, portrait masks) as TGAs.

Usage: python tools/import_alert_kit.py PATH_TO/kit-alerte-proximite-v1 [--out DIR]

Reads the kit's sources/ PNGs (no text in them), checks size and transparent margin, and writes
uncompressed 32-bit TGAs in Media/Alerte under the project's names.
"""
import argparse
from pathlib import Path

from PIL import Image

from import_art import corners_clear, read_tga, write_tga

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "GrudgeLedger" / "Media" / "Alerte"
PIECES = (
    ("CadreAlliance", "cadre-alliance.png", (1024, 256)),
    ("CadreHorde", "cadre-horde.png", (1024, 256)),
    ("MasqueAlliance", "masque-portrait-alliance.png", (256, 256)),
    ("MasqueHorde", "masque-portrait-horde.png", (256, 256)),
)


def main(folder, out=OUT):
    sources = Path(folder).resolve() / "sources"
    out = Path(out).resolve()
    prepared = []
    for name, source, size in PIECES:
        with Image.open(sources / source) as original:
            image = original.convert("RGBA")
        assert image.size == size, f"{name}: {image.size}, expected {size}"
        bounds = image.getchannel("A").getbbox()
        assert bounds and corners_clear(image, limit=0), f"{name}: empty or opaque corner"
        assert min(bounds[0], bounds[1], size[0] - bounds[2], size[1] - bounds[3]) >= 2, f"{name}: margin"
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
