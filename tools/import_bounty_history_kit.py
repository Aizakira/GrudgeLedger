"""Import the owner's blank bounty-history art without changing its proportions.

Usage: python tools/import_bounty_history_kit.py PATH_TO/kit-historique-primes-v1 [--out DIR]

The kit keeps its original sources, normalized PNG/TGA exports and manifest. The addon
receives uncompressed 32-bit TGA files in Media/PrimesHistorique, or in --out.
Every export validates its transparent margins and its lossless TGA round trip.
"""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageOps

from import_art import corners_clear, read_tga, write_tga
from import_bounty_contract_kit import bled, clean

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "GrudgeLedger" / "Media" / "PrimesHistorique"
PAD = 2  # Clear pixels keep the texture's outer edge away from the visible art.
PIECES = (
    ("Papier1", "papier-archive-01.png", (1024, 128), (612, 76)),
    ("Papier2", "papier-archive-02.png", (1024, 128), (612, 76)),
    ("TamponCadre", "tampon-cadre.png", (256, 64), (160, 40)),
    ("Coche", "tampon-terminee.png", (64, 64), (16, 16)),
    ("Sablier", "tampon-expiree.png", (64, 64), (16, 16)),
    ("Croix", "tampon-annulee.png", (64, 64), (16, 16)),
    ("PieceOr", "piece-or.png", (64, 64), (12, 12)),
    ("PieceArgent", "piece-argent.png", (64, 64), (12, 12)),
    ("PieceCuivre", "piece-cuivre.png", (64, 64), (12, 12)),
)


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fitted(image, size):
    """Contain the alpha-cropped drawing; premultiplication excludes hidden RGB fringes."""
    inner = ImageOps.contain(image.convert("RGBa"), (size[0] - 2 * PAD, size[1] - 2 * PAD), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.paste(inner.convert("RGBA"), ((size[0] - inner.width) // 2, (size[1] - inner.height) // 2))
    return bled(clean(canvas))


def check(image, size, name):
    assert image.mode == "RGBA" and image.size == size, f"{name}: wrong mode or dimensions"
    alpha = image.getchannel("A")
    bounds = alpha.getbbox()
    assert bounds and alpha.getextrema()[1] > 8, f"{name}: empty drawing"
    assert corners_clear(image, limit=0), f"{name}: opaque corner"
    assert bounds[0] >= PAD and bounds[1] >= PAD, f"{name}: missing top/left padding"
    assert bounds[2] <= size[0] - PAD and bounds[3] <= size[1] - PAD, f"{name}: missing bottom/right padding"
    if name == "TamponCadre":
        # This blank central band holds the native status icon and localized label.
        center = alpha.crop((size[0] // 5, size[1] // 3, size[0] * 4 // 5, size[1] * 2 // 3))
        assert center.getextrema()[1] == 0, "TamponCadre: the text area must stay transparent"
    return bounds


def main(folder, out=OUT):
    folder = Path(folder).resolve()
    out = Path(out).resolve()
    prepared = []
    # ponytail: nine fixed assets fit in memory; validate the complete set before writing anything.
    for name, source, size, display in PIECES:
        path = folder / "sources" / source
        digest = sha256(path)
        with Image.open(path) as original:
            if original.mode != "RGBA":
                raise ValueError(f"{source}: an RGBA source is required")
            source_size = original.size
            image = clean(original.copy())
        bounds = image.getchannel("A").getbbox()
        if not bounds:
            raise ValueError(f"{source}: empty source after alpha cleanup")
        crop = image.crop(bounds)
        result = fitted(crop, size)
        visible = check(result, size, name)
        prepared.append((name, path, result, {
            "name": name,
            "source": "sources/" + source,
            "source_sha256": digest,
            "source_size_px": source_size,
            "source_alpha_gt_8_bbox_px": bounds,
            "source_visible_aspect_ratio": round(crop.width / crop.height, 6),
            "export_size_px": size,
            "export_alpha_bbox_px": visible,
            "display_box_hint_px": display,
            "visible_size_in_display_box_px": [
                round((visible[2] - visible[0]) * display[0] / size[0], 2),
                round((visible[3] - visible[1]) * display[1] / size[1], 2),
            ],
            "minimum_legibility_note": (
                "Paper row hint only; all text remains native, with UI layout controlling its minimum font size."
                if name.startswith("Papier") else
                "Suggested minimum display box; inspect in the receiving UI at 1x, not an in-game validation."
            ),
        }))
    for destination in (out, folder / "png", folder / "tga"):
        destination.mkdir(parents=True, exist_ok=True)
    manifest = {
        "kit": "kit-historique-primes-v1",
        "processing": "alpha <= 8 cleared; alpha crop; premultiplied RGBA Lanczos contain; 2px padding; neighbour RGB bleed",
        "art_changes": "none; no drawing, recoloring, stretching or source overwrites",
        "tga_format": "uncompressed true-color BGRA32, 8 alpha bits, top-left origin",
        "checks": "dimensions, nonempty alpha, clear corners/padding, transparent frame center, PNG/TGA roundtrip, unchanged sources",
        "provenance_files": [path.name for path in sorted(folder.glob("prompts-*.json"))],
        "assets": [],
    }
    for name, source, image, entry in prepared:
        png = folder / "png" / (name + ".png")
        tga = folder / "tga" / (name + ".tga")
        image.save(png)
        write_tga(tga, image)
        with Image.open(png) as saved:
            check(saved, image.size, name)
            assert saved.tobytes() == image.tobytes(), f"{name}: PNG roundtrip mismatch"
        assert read_tga(tga).tobytes() == image.tobytes(), f"{name}: TGA roundtrip mismatch"
        target = out / (name + ".tga")
        if target != tga:
            target.write_bytes(tga.read_bytes())
        assert sha256(source) == entry["source_sha256"], f"{name}: source changed"
        entry.update({"png": "png/" + png.name, "tga": "tga/" + tga.name, "png_sha256": sha256(png), "tga_sha256": sha256(tga)})
        assert sha256(target) == entry["tga_sha256"], f"{name}: installed copy mismatch"
        manifest["assets"].append(entry)
        print(f"{name}: {image.width}x{image.height}, visible at display hint {entry['visible_size_in_display_box_px']}")
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Checked {len(prepared)} PNG/TGA pairs; sources unchanged; TGA destination: {out}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args()
    main(args.folder, args.out)
