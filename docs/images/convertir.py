"""Allège les captures du README : python docs/images/convertir.py DOSSIER

Demande Pillow. Les captures viennent de l'exemple `captures`.
"""

import sys
from pathlib import Path

from PIL import Image

SORTIE = Path(__file__).parent


def main():
    source = Path(sys.argv[1])
    for nom in ("accueil", "basic", "dessin", "aide", "carte"):
        with Image.open(source / f"{nom}.png") as image:
            image.save(SORTIE / f"{nom}.jpg", quality=88, optimize=True, subsampling=0)

    # L'écran seul, en gris : le jeu n'a pas d'autre couleur.
    vues = []
    for fichier in sorted(source.glob("jeu_*.png")):
        with Image.open(fichier) as image:
            vues.append(image.crop((82, 60, 636, 476)).convert("L").quantize(24))
    vues[0].save(SORTIE / "nuee.gif", save_all=True, append_images=vues[1:], duration=67, loop=0, optimize=True)


if __name__ == "__main__":
    main()
