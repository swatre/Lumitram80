"""Dessins de CHEF-LIEU : python jeux/chef/dessins.py [IMAGE.png]

Écrit dessins.asm. Une case fait 8 points sur 6, soit 4 caractères sur 2. Leur
ordre est celui des sortes de cases, voir chef.asm. Une lettre à la place d'un
dessin (« lot ») est un vrai caractère : le terrain attend son bâtiment.
"""

import sys
from pathlib import Path

CASES = [
    ("eau, reflet", "........|XX..XX..|..XX..XX|........|..XX..XX|XX..XX.."),
    ("pre", "........|........|..X.....|........|........|........"),
    ("bois", "...X....|..XXX.X.|.XXXXXXX|..XXX.X.|...X..X.|...X...."),
    ("eau", "........|..XX..XX|XX..XX..|........|XX..XX..|..XX..XX"),
    ("voie", "........|XXXXXXXX|.X..X..X|.X..X..X|XXXXXXXX|........"),
    ("viaduc", "........|XXXXXXXX|.X..X..X|.X..X..X|XXXXXXXX|XX....XX"),
    ("rue", "........|........|........|........|........|........"),
    ("pont", "........|........|........|........|........|........"),
    ("passage a niveau", "X......X|.XX..XX.|........|........|.XX..XX.|X......X"),
    ("digue", "........|........|..XXXX..|.XX.XXX.|XX.XXX.X|XXXXXXXX"),
    ("square", "........|.X...X..|XXX.XXX.|.X...X..|........|X.X.X.X."),
    ("eglise", ".X......|XXX.....|X.X.....|XXXXXXX.|XXX.X.X.|XXXXXXX."),
    ("mairie", "...XXX..|...X....|.XXXXX..|XXX.XXX.|XXXXXXX.|XX...XX."),
    ("fontaine", "........|..X.X...|.X.X.X..|...X....|X..X..X.|.XXXXX.."),
    ("ecole", "...X....|..XXX...|XXXXXXX.|X.X.X.X.|XXXXXXX.|XXX.XXX."),
    ("caserne", "XX......|X.......|XXXXXXX.|XX..X...|XX..X...|XX..X..."),
    ("kiosque", "...X....|..XXX...|.XXXXX..|..X.X...|..X.X...|.XXXXX.."),
    ("gare", "..XXX...|..X.X...|XXXXXXX.|X.X.X.X.|XXXXXXX.|X.....X."),
    ("theatre", "...X....|.XXXXX..|XXXXXXX.|.X.X.X..|.X.X.X..|XXXXXXX."),
    ("ruine", "........|........|X.....X.|X..X..X.|XX.X.XX.|XXXXXXX."),
    ("lot M", "X.....X.|........|........|........|........|X.....X."),
    ("maisons", "........|........|.X..X...|XXXXXXX.|X.XX.XX.|XXXXXXX."),
    ("immeuble", "........|XXXXXXX.|X.X.X.X.|XXXXXXX.|X.X.X.X.|XXXXXXX."),
    ("beaux immeubles", ".XXXXX..|XXXXXXX.|X.X.X.X.|XXXXXXX.|X.X.X.X.|XXX.XXX."),
    ("lot A", "X.....X.|........|........|........|........|X.....X."),
    ("atelier", "........|.....X..|.....X..|X..X.X..|XXXXXXX.|XXXXXXX."),
    ("fabrique", ".....X..|.....X..|X..X.X..|XXXXXXX.|X.X.X.X.|XXXXXXX."),
    ("usine", ".X...X..|.X...X..|.XX..XX.|XXXXXXX.|X.X.X.X.|XXXXXXX."),
    ("lot H", "X.....X.|........|........|........|........|X.....X."),
    ("etals", "........|........|.XXXXX..|XXXXXXX.|X.....X.|X.XXX.X."),
    ("halle", "........|..XXX...|XXXXXXX.|X.X.X.X.|X.X.X.X.|X.X.X.X."),
    ("grande halle", "...X....|.XXXXX..|XXXXXXX.|X.X.X.X.|XXXXXXX.|X.X.X.X."),
]
FLAMMES = "X...X...|XX..XX.X|.XXXX.XX|XXXXXXX.|XXX.XXXX|.X.X.XX."
LETTRES = {
    "C": ".XXXXX.|XXXXXXX|XX...XX|XX.....|XX.....|XX...XX|XXXXXXX|.XXXXX.",
    "H": "XX...XX|XX...XX|XX...XX|XXXXXXX|XXXXXXX|XX...XX|XX...XX|XX...XX",
    "E": "XXXXXXX|XXXXXXX|XX.....|XXXXX..|XXXXX..|XX.....|XXXXXXX|XXXXXXX",
    "F": "XXXXXXX|XXXXXXX|XX.....|XXXXX..|XXXXX..|XX.....|XX.....|XX.....",
    "-": ".......|.......|.......|XXXXXXX|XXXXXXX|.......|.......|.......",
    "L": "XX.....|XX.....|XX.....|XX.....|XX.....|XX.....|XXXXXXX|XXXXXXX",
    "I": "XXXXXXX|XXXXXXX|..XXX..|..XXX..|..XXX..|..XXX..|XXXXXXX|XXXXXXX",
    "U": "XX...XX|XX...XX|XX...XX|XX...XX|XX...XX|XX...XX|XXXXXXX|.XXXXX.",
}


def octets(texte, large=8):
    """Les caractères graphiques d'un dessin, rangée par rangée."""
    p = [[v == "X" for v in r] for r in texte.split("|")]
    assert all(len(r) == large for r in p) and len(p) % 3 == 0, texte
    return [0x80 + sum(p[y + j][x + i] << (2 * j + i) for j in range(3) for i in range(2))
            for y in range(0, len(p), 3) for x in range(0, large, 2)]


def rue(voisins):
    """Bordures ouvertes vers les rues voisines : 1 droite, 2 gauche, 4 bas, 8 haut."""
    p = [[False] * 8 for _ in range(6)]
    for x in range(8):
        p[0][x] = not voisins & 8 or x in (0, 7)
        p[5][x] = not voisins & 4 or x in (0, 7)
    for y in range(6):
        p[y][0] |= not voisins & 2
        p[y][7] |= not voisins & 1
    if voisins == 0:
        p[2][3] = p[2][4] = True
    return "|".join("".join("X" if v else "." for v in r) for r in p)


def cases():
    r = []
    for nom, dessin in CASES:
        o = octets(dessin)
        if nom.startswith("lot"):
            o[1] = o[2] = 0x80
            o[5] = ord(nom[-1])
        r.append((nom, o))
    return r


def titre():
    mot = "CHEF-LIEU"
    p = [""] * 9
    for c in mot:
        for y, r in enumerate((LETTRES[c] + "|.......").split("|")):
            p[y] += "".join(v * 1 for v in r) + ".."
    p = [r + "." for r in p]
    return octets("|".join(p), len(p[0])), len(p[0]) // 2


def lignes(o):
    return "".join("        DB " + ",".join(map(str, o[i:i + 16])) + "\n" for i in range(0, len(o), 16))


def main():
    c = cases()
    assert len(c) == 32
    s = "; Cree par dessins.py : ne pas modifier a la main.\n; 32 cases de 8 caracteres, en debut de page.\nTILES:\n"
    s += "".join(lignes(o) for _, o in c)
    s += "; Les rues, selon les voisines : 1 droite, 2 gauche, 4 bas, 8 haut.\nROADS:\n"
    s += "".join(lignes(octets(rue(v))) for v in range(16))
    s += "FLAMES:\n" + lignes(octets(FLAMMES))
    (Path(__file__).parent / "dessins.asm").write_text(s, encoding="ascii", newline="\n")
    t, large = titre()
    (Path(__file__).parent / "titre.asm").write_text(
        f"; Cree par dessins.py : ne pas modifier a la main.\nLOGOW   EQU {large}\nLOGO:\n" + lignes(t),
        encoding="ascii", newline="\n")
    print(len(t), "octets de titre, large de", large)
    if len(sys.argv) > 1:
        apercu(c, t, large, sys.argv[1])


def apercu(c, t, large, nom):
    from PIL import Image, ImageDraw
    z = 5
    im = Image.new("L", (16 * 9 * z, 130 * z), 60)
    d = ImageDraw.Draw(im)

    def poser(o, l, X, Y):
        for k, v in enumerate(o):
            cx, cy = X + k % l * 2, Y + k // l * 3
            for b in range(6):
                q = v >> b & 1 if v >= 0x80 else 0
                x, y = cx + b % 2, cy + b // 2
                d.rectangle((x * z, y * 2 * z, x * z + z - 1, y * 2 * z + 2 * z - 1), fill=255 if q else 0)
            if v < 0x80:
                d.text((cx * z + 2, cy * 2 * z + 6), chr(v), fill=255)
    for i, (_, o) in enumerate(c):
        poser(o, 4, i % 16 * 9, i // 16 * 7)
    for v in range(16):
        poser(octets(rue(v)), 4, v * 9, 14)
    poser(octets(FLAMMES), 4, 0, 21)
    poser(t, large, 12, 21)
    # Un quartier, sans espace.
    plan = ["....r.*.oo..~~..", "..cTr.M..op.~~~.", "rrrrrrrrrrrrPPrr", "MmIarfeEkr.g~...", "==========x=v===",
            "o*.*rAaU*hs~~dd."]
    num = {".": 1, "*": 2, "~": 3, "=": 4, "v": 5, "r": 6, "P": 7, "x": 8, "d": 9, "s": 10, "c": 11, "T": 12, "f": 13, "e": 14,
           "E": 15, "k": 16, "g": 17, "p": 18, "M": 20, "m": 21, "I": 22, "a": 23, "A": 25, "o": 21, "U": 27, "h": 30}
    for j, l in enumerate(plan):
        for i, v in enumerate(l):
            o = c[num[v]][1]
            if v in "rP":
                n = sum(b for b, (x, y) in ((1, (i + 1, j)), (2, (i - 1, j)), (4, (i, j + 1)), (8, (i, j - 1)))
                        if not (0 <= y < 6 and 0 <= x < 16) or plan[y][x] in "rPx")
                o = octets(rue(n))
            poser(o, 4, i * 8, 31 + j * 6)
    im.save(nom)


if __name__ == "__main__":
    main()
