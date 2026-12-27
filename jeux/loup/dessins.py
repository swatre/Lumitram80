"""Tables de la vue en 3D et dessins de A PAS DE LOUP.

    python jeux/loup/dessins.py

Cree tables.asm (pages de 256 octets, au debut du programme) et dessins.asm, a
cote de ce fichier. Demande Pillow. A relancer apres tout changement, avant
d'assembler loup.asm.
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw

ICI = Path(__file__).parent
FOCALE = 98.0  # en points de large ; un point est deux fois plus haut
HORIZON = 23  # ligne des yeux, sur 45
CIEL, HAIE = 0xC0, 0xE0  # place de SKY et de WALL dans la page de KTOP
HAUT, BAS = 0.56 * 49, 0.44 * 49  # haie au-dessus et au-dessous des yeux, a une case


def distance(i):
    """Distance en cases d'un indice : 32 par octave, 160 pour une case."""
    return 2 ** (i / 32) / 32


def octets(valeurs):
    lignes = []
    for k in range(0, len(valeurs), 16):
        lignes.append("        DB " + ",".join(str(int(v) & 255) for v in valeurs[k : k + 16]))
    return "\n".join(lignes) + "\n"


def demi(q):
    return (q + 0.5) * math.pi / 512


def tables():
    t = "; Cree par dessins.py : ne pas modifier a la main.\n"
    t += "; Sinus d'un quart de tour, 256 pas, decales d'un demi-pas.\nSINT:\n"
    t += octets([max(1, round(255 * math.sin(demi(q)))) for q in range(256)])
    t += "; 32 x log2(1 / cos) des memes angles.\nSECT:\n"
    t += octets([min(255, round(-32 * math.log2(math.cos(demi(q))))) for q in range(256)])
    t += "; 32 x log2(n), au plus 254 : 255 est le noir.\nLOGT:\n"
    t += octets([0] + [min(254, round(32 * math.log2(n))) for n in range(1, 256)])
    t += "; Haut puis bas de la haie selon la distance : rangee x 4 + ligne.\nTOPT:\n"
    emballe = lambda y: y // 3 * 4 + y % 3
    t += octets([emballe(HORIZON - min(HORIZON, round(HAUT / distance(i)))) for i in range(256)])
    t += "BOTT:\n"
    t += octets([emballe(HORIZON + min(45 - HORIZON, round(BAS / distance(i)))) for i in range(256)])
    t += "; Penombre selon la distance, en huitiemes de ton.\nSHBT:\n"
    t += octets([min(43, int(distance(i) * 0.8 * 8)) for i in range(256)])
    t += "; Colonnes d'ecart au centre : 49 x 2^((n - 128) / 32).\nXOFT:\n"
    t += octets([min(120, round(49 * 2 ** ((n - 128) / 32))) for n in range(169)])
    t += "        INCLUDE petites.asm\n        ORG XOFT+0C0H\n"
    t += "; Angle des 64 colonnes, puis la correction de leur distance.\nCOLA:\n"
    t += octets([round(math.atan((2 * c - 63) / FOCALE) * 512 / math.pi - 0.5) for c in range(32)])
    t += octets([round(-32 * math.log2(math.cos(math.atan((2 * c - 63) / FOCALE)))) for c in range(32)])
    t += "; Bas d'une haie : adresse de la rangee, points, saut dans SKY.\nKBOT:\n"
    t += octets([v // 4 * 64 & 255 for v in range(64)])
    t += octets([v // 4 * 64 >> 8 for v in range(64)])
    t += octets([[0, 0x03, 0x0F, 0][v % 4] for v in range(64)])
    t += octets([CIEL + 2 * min(15, v // 4 + 1) for v in range(64)])
    # Feuillage : huit tons, la grille fermee, le portail ouvert.
    tons = [
        (0x3D, 0x37, 0x1F, 0x3E), (0x1E, 0x2D, 0x39, 0x36), (0x16, 0x29, 0x1A, 0x25),
        (0x12, 0x21, 0x0C, 0x24), (0x10, 0x02, 0x20, 0x04), (0x08, 0, 0, 0x01),
        (0, 0, 0, 0), (0, 0, 0, 0), (0x15, 0x15, 0x15, 0x15), (0x3F, 0x3F, 0x3F, 0x3F),
    ]
    t += "; Feuillage : par ton, colonne paire puis impaire, rangee paire puis impaire.\nPATS:\n"
    t += octets([v | 0x80 for a, b, c, d in tons for v in (a, c, b, d)])
    t += "; Colonnes d'ecart d'un astre, selon son angle.\nTANT:\n"
    t += octets([round(49 * math.tan(n * math.pi / 512)) for n in range(120)])
    t += "        INCLUDE astres.asm\n        ORG PATS+100H\n"
    t += "; Haut d'une haie : saut dans SKY, saut dans WALL, points a garder.\n"
    t += "; SKY et WALL finissent la page : voir vue.asm.\nKTOP:\n"
    t += octets([CIEL + 2 * (15 - v // 4) for v in range(64)])
    t += octets([HAIE + 2 * min(15, v // 4 + 1) for v in range(64)])
    t += octets([[0x3F, 0x3C, 0x30, 0][v % 4] for v in range(64)])
    return t


Q = 16


def dessine(formes, large, lignes, points=()):
    """Formes de couleur 1 (clair), 0 (noir) ou .5 (gris), dans un carre unite."""
    w, h = large * Q, lignes * Q
    clair, masque, gris = (Image.new("L", (w, h), 0) for _ in range(3))
    for couleur, p in formes:
        for image, valeur in ((masque, 255), (clair, 255 * (couleur == 1)), (gris, 255 * (couleur == 0.5))):
            d = ImageDraw.Draw(image)
            if isinstance(p, list):
                d.polygon([(x * w, y * h) for x, y in p], fill=valeur)
            else:
                d.ellipse((p[0] * w, p[1] * h, p[2] * w, p[3] * h), fill=valeur)
    clair, masque, gris = (i.resize((large, lignes), Image.BOX) for i in (clair, masque, gris))
    lit = [[0] * large for _ in range(lignes)]
    msk = [[0] * large for _ in range(lignes)]
    for y in range(lignes):
        for x in range(large):
            msk[y][x] = int(masque.getpixel((x, y)) >= 110)
            lit[y][x] = int(clair.getpixel((x, y)) >= 120 or gris.getpixel((x, y)) >= 110 and (x + y) % 2 == 1)
    for x, y, v in points:
        lit[y][x], msk[y][x] = v, 1
    haut = (0,) if lignes < 9 else (-1, 0, 1)  # un point noir tout autour

    def bord(x, y):
        return any(
            0 <= y + b < lignes and 0 <= x + a < large and msk[y + b][x + a] for a in (-1, 0, 1) for b in haut
        )

    return lit, [[int(bord(x, y)) for x in range(large)] for y in range(lignes)]


def deux(couleur, p):
    return [(couleur, p), (couleur, [(1 - x, y) for x, y in p])]


def loup(large, lignes, pas=0):
    a, b = (0, 0.07) if pas == 0 else (0.07, 0)
    f = [(0.5, [(0.24, 0.5), (0.76, 0.5), (0.80, 0.86), (0.2, 0.86)])]
    f += [(1, [(0.23, 0.72), (0.40, 0.72), (0.39, 1 - a), (0.25, 1 - a)])]
    f += [(1, [(0.60, 0.72), (0.77, 0.72), (0.75, 1 - b), (0.61, 1 - b)])]
    f += [(0, [(0.40, 0.72), (0.60, 0.72), (0.60, 0.97), (0.40, 0.97)])]
    f += deux(1, [(0.12, 0), (0.10, 0.30), (0.42, 0.17)]) + deux(0, [(0.17, 0.09), (0.17, 0.24), (0.31, 0.17)])
    f += [(1, [(0.14, 0.17), (0.86, 0.17), (0.97, 0.42), (0.80, 0.52), (0.70, 0.56), (0.62, 0.78),
               (0.38, 0.78), (0.30, 0.56), (0.20, 0.52), (0.03, 0.42)])]
    f += [(0, [(0.46, 0.17), (0.54, 0.17), (0.52, 0.42), (0.48, 0.42)])]
    f += deux(0, [(0.17, 0.27), (0.45, 0.38), (0.44, 0.50), (0.24, 0.46)])
    if lignes >= 11:
        f += deux(1, [(0.24, 0.335), (0.42, 0.42), (0.39, 0.47), (0.29, 0.43)])
    f += [(0, [(0.41, 0.57), (0.59, 0.57), (0.56, 0.66), (0.44, 0.66)])]
    if lignes >= 16:
        f += [(0, [(0.36, 0.71), (0.64, 0.71), (0.60, 0.80), (0.40, 0.80)])]
        f += [(1, [(x, 0.70), (x + 0.05, 0.70), (x + 0.025, 0.765)]) for x in (0.38, 0.445, 0.51, 0.57)]
    yeux = []
    if 6 <= lignes < 11:
        c, d = large // 2, max(1, round(large * 0.17))
        yeux = [(c - 1 - d, round(lignes * 0.38), 0), (c + d, round(lignes * 0.38), 0)]
    return dessine(f, large, lignes, yeux)


def agneau(large, lignes, pas=0):
    f = [(1, [(0.24, 0.7), (0.36, 0.7), (0.36, 1), (0.24, 1)]), (1, [(0.64, 0.7), (0.76, 0.7), (0.76, 1), (0.64, 1)])]
    f += [(1, (0.05, 0.12, 0.60, 0.82)), (1, (0.40, 0.12, 0.95, 0.82)), (1, (0.22, 0, 0.78, 0.6))]
    if lignes >= 5:
        f += [(0, (0.33, 0.24, 0.67, 0.80))] + deux(0, [(0.20, 0.28), (0.40, 0.26), (0.38, 0.40)])
    if lignes >= 8:
        f += [(1, (0.38, 0.36, 0.47, 0.49)), (1, (0.53, 0.36, 0.62, 0.49))]
    return dessine(f, large, lignes)


def cases(points, appui=True):
    """Cases de 2 x 3 points : (masque, clair), le bas du dessin sur une rangee."""
    lit, msk = points
    lignes, large = len(lit), len(lit[0])
    h, w = (lignes + 2) // 3, (large + 1) // 2
    decale = h * 3 - lignes if appui else 0
    sortie = [[[0x3F, 0x80] for _ in range(h)] for _ in range(w)]
    for y in range(lignes):
        for x in range(large):
            bit = 1 << ((y + decale) % 3 * 2 + x % 2)
            c = sortie[x // 2][(y + decale) // 3]
            if msk[y][x]:
                c[0] &= ~bit
            if lit[y][x]:
                c[1] |= bit
    return w, h, sortie


def image(nom, points):
    w, h, c = cases(points)
    # Le masque garde aussi le bit 7 du fond ; le clair l'ajoute deja.
    return f"{nom}: DB {w},{h}\n" + octets([v for colonne in c for case in colonne for v in case])


TAILLES_LOUP = [(32, 25), (22, 17), (16, 12), (12, 9), (8, 6), (6, 4)]
TAILLES_AGNEAU = [(28, 14), (20, 10), (14, 7), (10, 5), (6, 3), (4, 2)]


def gueule():
    """Moitie gauche de la gueule ouverte, 64 points sur 45."""
    f = [(1, [(0.10, 0.0), (0.16, 0.24), (0.36, 0.08)]), (0, [(0.145, 0.06), (0.18, 0.18), (0.28, 0.09)])]
    f += [(0.5, [(0.16, 0.12), (0.5, 0.06), (0.5, 1), (0.22, 1), (0.05, 0.62)])]
    f += [(1, [(0.30, 0.10), (0.5, 0.10), (0.5, 0.52), (0.30, 0.44), (0.20, 0.30)])]
    f += [(0, [(0.475, 0.08), (0.5, 0.08), (0.5, 0.36), (0.49, 0.36)])]
    f += [(0, [(0.17, 0.20), (0.44, 0.33), (0.42, 0.42), (0.22, 0.36)])]
    f += [(1, [(0.23, 0.265), (0.40, 0.345), (0.37, 0.39), (0.27, 0.35)]), (0, (0.31, 0.30, 0.345, 0.37))]
    f += [(0, [(0.42, 0.42), (0.5, 0.42), (0.5, 0.52), (0.455, 0.50)])]
    f += [(0, [(0.20, 0.50), (0.36, 0.57), (0.5, 0.58), (0.5, 0.98), (0.36, 0.97), (0.25, 0.80)])]
    f += [(1, [(0.23, 0.515), (0.285, 0.54), (0.265, 0.70)])]
    f += [(1, [(x, 0.565), (x + 0.045, 0.575), (x + 0.024, 0.66)]) for x in (0.30, 0.35, 0.40, 0.45)]
    f += [(1, [(0.29, 0.93), (0.335, 0.96), (0.30, 0.76)])]
    f += [(1, [(x, 0.97), (x + 0.04, 0.98), (x + 0.02, 0.88)]) for x in (0.345, 0.39, 0.435, 0.475)]
    lit, _ = dessine(f, 128, 45)
    return [ligne[:64] for ligne in lit]


ETOILES = '''; Etoiles : angle en 4 pas, rangee x 64, dessin.
STARS:  DB 6,64,90H,20,0,82H,33,128,84H,47,64,81H,62,0,0A0H,75,192,82H
        DB 88,64,88H,104,128,81H,121,0,84H,137,64,90H,152,192,82H,168,64,81H
        DB 176,0,88H,207,64,0A0H,222,128,82H,240,0,81H
STARN   EQU 16
'''

LETTRES = {
    "A": ["XXXXXXXXX"] * 2 + ["XXX...XXX"] * 2 + ["XXXXXXXXX"] * 2 + ["XXX...XXX"] * 3,
    "P": ["XXXXXXXXX"] * 2 + ["XXX...XXX"] * 2 + ["XXXXXXXXX"] * 2 + ["XXX......"] * 3,
    "S": ["XXXXXXXXX"] * 2 + ["XXX......"] * 2 + ["XXXXXXXXX"] * 1 + ["......XXX"] * 2 + ["XXXXXXXXX"] * 2,
    "D": ["XXXXXXXX."] * 2 + ["XXX...XXX"] * 5 + ["XXXXXXXX."] * 2,
    "E": ["XXXXXXXXX"] * 2 + ["XXX......"] * 2 + ["XXXXXXX.."] * 1 + ["XXX......"] * 2 + ["XXXXXXXXX"] * 2,
    "L": ["XXX......"] * 7 + ["XXXXXXXXX"] * 2,
    "O": ["XXXXXXXXX"] * 2 + ["XXX...XXX"] * 5 + ["XXXXXXXXX"] * 2,
    "U": ["XXX...XXX"] * 7 + ["XXXXXXXXX"] * 2,
}


def titre():
    lignes = [""] * 9
    for i, mot in enumerate("A PAS DE LOUP".split()):
        for y in range(9):
            if i:
                lignes[y] += "." * 7
            lignes[y] += "..".join(LETTRES[c][y] for c in mot)
    marge = (128 - len(lignes[0])) // 2
    return ["." * marge + l + "." * (128 - marge - len(l)) for l in lignes]


def semi(lignes):
    return "".join(
        "        SEMI " + ",".join('"' + l + '"' for l in lignes[k : k + 3]) + "\n" for k in range(0, len(lignes), 3)
    )


def court(lignes):
    """Cases graphiques sans leur bit 7 ; 40H + n repete n fois la derniere ; 0FFH finit."""
    v = []
    for k in range(0, len(lignes), 3):
        for x in range(0, len(lignes[0]), 2):
            v.append(sum(1 << (y * 2 + b) for y in range(3) for b in range(2) if lignes[k + y][x + b] == "X"))
    s, i = [], 0
    while i < len(v):
        n = 1
        while i + n < len(v) and v[i + n] == v[i] and n < 180:
            n += 1
        s += [v[i]] + ([0x40 + n - 1] if n > 1 else [])
        i += n
    return octets(s + [255])


def dessins():
    t = "; Cree par dessins.py : ne pas modifier a la main.\n"
    t += "; Un dessin : largeur, hauteur en cases, puis par colonne (points du fond, points clairs).\n"
    for pas in (0, 1):
        t += f"WOLVES{pas}: DW " + ",".join(f"W{pas}{k}" for k in range(6)) + "\n"
    t += "LAMBS: DW " + ",".join(f"L{k}" for k in range(6)) + "\n"
    t += "STONES: DW P0,P1,P2,P2,P3,P3\n"
    for pas in (0, 1):
        for k, (w, h) in enumerate(TAILLES_LOUP):
            t += image(f"W{pas}{k}", loup(w, h, pas))
    for k, (w, h) in enumerate(TAILLES_AGNEAU):
        t += image(f"L{k}", agneau(w, h))
    for nom, w, l in (("P0", 6, 3), ("P1", 4, 2), ("P2", 2, 2), ("P3", 2, 1)):
        p = [[1] * w for _ in range(l)]
        if nom == "P0":
            p[0][0] = p[0][5] = 0
        t += image(nom, (p, p))
    t += "; Moitie gauche de la gueule, 32 cases sur 15.\nJAWS:\n"
    t += court(["".join("X" if v else "." for v in l) for l in gueule()])
    t += "; Le titre, 128 points sur 9.\nLOGO:\n" + court(titre())
    return t


def astres():
    t = "; Cree par dessins.py : ne pas modifier a la main.\n"
    lune = [["X" if ((x - 7) / 6.6) ** 2 + ((y - 4) / 4.3) ** 2 < 1 and not ((x - 10.5) / 6) ** 2 + ((y - 3.4) / 3.8) ** 2 < 1
             else "." for x in range(14)] for y in range(9)]
    return t + "; La lune, 7 cases sur 3.\nMOON:\n" + semi(["".join(l) for l in lune]) + ETOILES


if __name__ == "__main__":
    (ICI / "tables.asm").write_text(tables(), encoding="ascii", newline="\n")
    (ICI / "astres.asm").write_text(astres(), encoding="ascii", newline="\n")
    (ICI / "dessins.asm").write_text(dessins(), encoding="ascii", newline="\n")
