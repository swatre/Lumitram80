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

    # L'écran seul, en gris : les jeux n'ont pas d'autre couleur.
    for prefixe, nom, duree in (("jeu", "nuee", 67), ("cale", "cale", 67), ("frotte", "frotte", 67), ("grisou", "grisou", 67), ("monte", "monte", 67), ("meche", "meche", 67), ("oubli", "oubli", 67), ("verre", "verre", 67), ("tac", "tac", 67), ("loup", "loup", 67), ("phare", "phare", 400), ("vaches", "vaches", 67), ("chef", "chef", 67), ("lacets", "lacets", 67), ("rang", "rang", 333)):
        vues = []
        for fichier in sorted(source.glob(f"{prefixe}_*.png")):
            with Image.open(fichier) as image:
                vues.append(image.crop((82, 60, 636, 476)).convert("L").quantize(24))
        vues[0].save(SORTIE / f"{nom}.gif", save_all=True, append_images=vues[1:], duration=duree, loop=0, optimize=True)


if __name__ == "__main__":
    main()
