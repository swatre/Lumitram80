"""Dessine les douze tableaux de LE PLANCHER DES VACHES et le titre.

    python jeux/vaches/tableaux.py            crée tableaux.asm
    python jeux/vaches/tableaux.py IMAGE.png  les dessine aussi, demande Pillow

Un tableau fait 128 points sur 48 ; les trois premières lignes sont prises par le
score. Tout ce qui est dessiné est solide. Format : voir STAGETAB dans vaches.asm.
"""

import sys
from pathlib import Path

L, H, HAUT = 128, 48, 3
VEAU, VACHE, TAUREAU = 1, 2, 3
PRE = 28                                    # largeur du pré, au bord


class Tableau:
    def __init__(self, nom, conseil, cote, pre, eau, fin, delai, compte, betes, haut=0, bas=0, oies=0, orage=0, moulin=(0, 0),
                 courant=8):
        self.conseil = conseil
        self.nom, self.cote, self.pre, self.eau, self.fin = nom, cote, pre, eau, fin
        self.delai, self.compte, self.betes = delai, compte, betes
        self.vent, self.oies, self.orage, self.moulin, self.courant = (haut, bas), oies, orage, moulin, courant
        self.p = [[0] * L for _ in range(H)]
        x = 0 if cote == "g" else L - PRE
        self.bloc(x, pre, PRE, H - pre, terre=True)

    def point(self, x, y, v=1):
        if 0 <= x < L and HAUT <= y < H:
            self.p[y][x] = v

    def bloc(self, x, y, w, h, v=1, terre=False):
        for j in range(y, y + h):
            for i in range(x, x + w):
                self.point(i, j, v)
        if terre:
            self.grise([(i, j) for j in range(y + 3, H) for i in range(x + 2, x + w - 2)])

    def grise(self, points):
        """La terre, un point sur deux ; les bords restent pleins."""
        for x, y in points:
            self.point(x, y, (x + y) % 2)

    def ilot(self, x, y, w):
        """Une butte, plus large en bas."""
        for j in range(y, H):
            e = min(3, (j - y) // 2)
            self.bloc(x - e, j, w + 2 * e, 1)
        self.grise([(i, j) for j in range(y + 3, H)
                    for i in range(x + 2 - min(3, (j - y) // 2), x + w - 2 + min(3, (j - y) // 2))])

    def arbre(self, x, y):
        """Un arbre : X du tronc, ligne du sommet."""
        for j, w in enumerate((3, 5, 7, 7, 6, 4)):
            self.bloc(x + 1 - w, y + j, 2 * w, 1)
        for i, j in ((-3, 2), (2, 1), (4, 3), (-1, 4)):
            self.point(x + i, y + j, 0)
        self.bloc(x, y + 6, 2, H)

    def toit(self, x, y, w, h):
        """Une maison à toit plat : ce qui se pose dessus tient."""
        self.bloc(x - 2, y, w + 4, 2)
        self.bloc(x, y + 2, w, H)
        for i in range(x + 4, x + w - 5, 8):
            self.bloc(i, y + 4, 4, h, 0)

    def pignon(self, x, y, w):
        """Une maison à toit pointu."""
        n = w // 4
        for j in range(n):
            self.bloc(x + w // 2 - 2 * j - 2, y + j, 4 * j + 4, 1)
        self.bloc(x + 1, y + n, w - 2, H)
        self.bloc(x + w // 2 - 2, y + n + 2, 4, 2, 0)

    def clocher(self, x, y):
        for j in range(4):
            self.bloc(x + 3 - j, y + 1 + j, 2 * j + 2, 1)
        self.bloc(x + 3, y, 2, 1)
        self.bloc(x, y + 5, 8, H)
        self.bloc(x + 3, y + 7, 2, 2, 0)

    def cheminee(self, x, y):
        self.bloc(x - 1, y, 8, 2)
        self.bloc(x, y + 2, 6, H)
        for j in range(y + 4, H, 3):
            self.point(x + 2, j, 0)
            self.point(x + 3, j, 0)

    def tour(self, x, y, w):
        for i in range(x - 1, x + w + 1, 4):
            self.bloc(i, y, 2, 2)
        self.bloc(x - 1, y + 2, w + 2, 2)
        self.bloc(x, y + 4, w, H)
        self.bloc(x + w // 2 - 1, y + 6, 2, 2, 0)


def tableaux():
    T = []

    def nouveau(*a, **k):
        T.append(Tableau(*a, **k))
        return T[-1]

    t = nouveau("LES PRES", "DESCENDEZ LE CROCHET SUR LE DOS DE LA VACHE.",
                "g", 33, 46, 36, 30, 2, [(VACHE, 58, 40), (VACHE, 92, 37), (VEAU, 106, 37)])
    t.ilot(52, 41, 20)
    t.ilot(88, 38, 29)

    t = nouveau("LE VERGER", "LE VENT CHANGE AVEC L'ALTITUDE.",
                "g", 33, 45, 35, 28, 2, [(VACHE, 62, 40), (VEAU, 76, 40), (VACHE, 110, 36)], bas=10)
    t.arbre(44, 28)
    t.ilot(58, 41, 28)
    t.arbre(94, 30)
    t.ilot(105, 37, 18)

    t = nouveau("LE CLOCHER", "UN CLOCHER, CELA PIQUE.",
                "d", 33, 45, 35, 28, 2, [(VACHE, 36, 41), (VACHE, 10, 37), (VACHE, 76, 34)], haut=-14)
    t.ilot(5, 38, 18)
    t.ilot(32, 42, 16)
    t.clocher(60, 27)
    t.toit(70, 35, 18, 2)

    t = nouveau("LES OIES", "UN BEC D'OIE PERCE TRES BIEN LA TOILE.",
                "g", 34, 45, 36, 26, 3, [(VEAU, 44, 42), (VACHE, 66, 39), (VACHE, 90, 41), (VACHE, 112, 37)],
                bas=12, oies=1)
    t.ilot(40, 43, 14)
    t.ilot(61, 40, 18)
    t.ilot(86, 42, 15)
    t.ilot(108, 38, 15)

    t = nouveau("LE MOULIN", "LES AILES TOURNENT. COMPTEZ.",
                "d", 33, 45, 35, 26, 2, [(VACHE, 34, 40), (VACHE, 6, 36), (VEAU, 18, 36)], haut=10,
                moulin=(66, 28))
    t.ilot(3, 37, 26)
    t.ilot(31, 41, 14)
    for j in range(H):
        t.bloc(62 - j // 8, 26 + j, 9 + j // 8 * 2, 1)
    t.bloc(65, 38, 3, 3, 0)

    t = nouveau("LA FERME", "LEON, LE TAUREAU, PESE SON POIDS.",
                "g", 33, 45, 35, 25, 3,
                [(VEAU, 38, 41), (VACHE, 112, 40), (VACHE, 88, 37), (TAUREAU, 58, 34)], haut=12, bas=-8)
    t.ilot(35, 42, 13)
    t.toit(55, 35, 18, 2)
    t.ilot(84, 38, 16)
    t.pignon(75, 34, 8)
    t.ilot(108, 41, 15)

    t = nouveau("LE PONT COUPE", "ICI, ON PASSE DESSOUS.",
                "g", 38, 46, 40, 40, 2, [(VACHE, 60, 42), (VEAU, 84, 41), (VACHE, 104, 42)])
    t.bloc(46, 8, 82, 3)
    for i in range(48, 126, 6):
        t.bloc(i, 9, 3, 1, 0)
    t.bloc(120, 11, 8, H)
    t.bloc(44, 10, 4, 1)
    t.ilot(56, 43, 17)
    t.ilot(80, 42, 13)
    t.ilot(100, 43, 14)

    t = nouveau("LA GARE", "LE TRAIN DE 8 H 12 AURA DU RETARD.",
                "d", 34, 45, 36, 25, 3,
                [(VACHE, 6, 41), (VACHE, 50, 37), (VEAU, 38, 37), (TAUREAU, 80, 40)], haut=-16, bas=12)
    t.ilot(2, 42, 17)
    t.cheminee(24, 28)
    t.bloc(35, 38, 30, 4)
    for i in (38, 46, 54):
        t.bloc(i, 42, 6, 2)
    t.bloc(33, 44, 34, H)
    t.cheminee(68, 29)
    t.ilot(78, 41, 14)

    t = nouveau("L'ORAGE", "QUAND LE NUAGE CLIGNOTE, ECARTEZ-VOUS.",
                "g", 34, 45, 36, 25, 3,
                [(VACHE, 40, 41), (VEAU, 58, 38), (VACHE, 82, 41), (VACHE, 108, 37)], haut=10, orage=1)
    t.ilot(36, 42, 16)
    t.arbre(75, 32)
    t.ilot(56, 39, 12)
    t.ilot(78, 42, 16)
    t.ilot(104, 38, 18)

    t = nouveau("L'USINE", "LES CHEMINEES NE FUMENT PLUS. C'EST DEJA CA.",
                "d", 33, 45, 35, 24, 3,
                [(VACHE, 6, 40), (VACHE, 44, 36), (TAUREAU, 56, 36), (VEAU, 86, 41)], haut=18, bas=-10, oies=1)
    t.ilot(2, 41, 16)
    t.cheminee(28, 26)
    t.toit(38, 37, 32, 3)
    t.cheminee(74, 27)
    t.ilot(84, 42, 12)

    t = nouveau("LE CHATEAU", "LE SEIGNEUR EST PARTI. PAS LES VACHES.",
                "g", 33, 45, 35, 23, 3,
                [(VEAU, 36, 41), (VACHE, 66, 38), (TAUREAU, 78, 38), (VACHE, 112, 36)], haut=14, bas=14, orage=1)
    t.ilot(33, 42, 12)
    t.tour(50, 31, 8)
    t.bloc(58, 39, 36, H, terre=True)
    t.tour(94, 32, 8)
    t.ilot(109, 37, 15)

    t = nouveau("LE BARRAGE", "IL FUIT. L'EAU MONTE VITE.",
                "d", 32, 45, 34, 19, 3,
                [(VACHE, 56, 41), (VEAU, 74, 38), (VACHE, 38, 38), (VACHE, 18, 34), (TAUREAU, 4, 34)], haut=-18, bas=18,
                oies=1, orage=1, courant=6)
    t.bloc(0, 35, 28, H, terre=True)
    t.bloc(28, 36, 2, H)
    t.bloc(30, 38, 2, H)
    t.ilot(35, 39, 13)
    t.ilot(54, 42, 12)
    t.ilot(71, 39, 12)
    return T


def cases(p, lignes=H):
    """Points vers caractères graphiques."""
    return [[128 + sum(p[y + b // 2][x + b % 2] << b for b in range(6)) for x in range(0, len(p[0]), 2)]
            for y in range(0, lignes, 3)]


def comprimer(octets):
    """80 à BF : une case. 0 à 3F : n+1 cases recopiées de la rangée du dessus.
    40 à 7F : la case précédente, n+1 fois de plus. Sous le score, la rangée du
    dessus est vide."""
    s, i, vide = [], 0, [128] * 64
    tout = vide + octets
    while i < len(octets):
        p = i + 64
        h = 0
        while h < 64 and p + h < len(tout) and tout[p + h] == tout[p + h - 64]:
            h += 1
        r = 0
        while r < 64 and p + r < len(tout) and tout[p + r] == tout[p - 1]:
            r += 1
        if h and h >= r:
            s.append(h - 1)
            i += h
        elif r:
            s.append(0x40 + r - 1)
            i += r
        else:
            s.append(octets[i])
            i += 1
    return s


def verifier(t):
    """Chaque bête tient debout, dans une place libre, et le passage est assez haut."""
    for k, x, y in t.betes:
        assert x % 2 == 0, (t.nom, "x impair", x)
        for j in range(y - 4, y + 1):
            assert not any(t.p[j][x - 1:x + 9]), (t.nom, "place prise", x, y)
        assert all(t.p[y + 1][x + 1:x + 7]), (t.nom, "sol absent", x, y)
        assert t.fin <= y + 1, (t.nom, "la crue n'arrive pas là", x, y)
    assert 1 <= t.compte <= len(t.betes) <= 6 and t.pre < t.fin <= t.eau < H, t.nom


LETTRES = {
    "L": "XX.....|XX.....|XX.....|XX.....|XX.....|XX.....|XXXXXXX|XXXXXXX",
    "E": "XXXXXXX|XXXXXXX|XX.....|XXXXX..|XXXXX..|XX.....|XXXXXXX|XXXXXXX",
    "P": "XXXXXX.|XXXXXXX|XX...XX|XX...XX|XXXXXXX|XXXXXX.|XX.....|XX.....",
    "A": ".XXXXX.|XXXXXXX|XX...XX|XX...XX|XXXXXXX|XXXXXXX|XX...XX|XX...XX",
    "N": "XX...XX|XXX..XX|XXXX.XX|XXXXXXX|XX.XXXX|XX..XXX|XX...XX|XX...XX",
    "C": ".XXXXX.|XXXXXXX|XX...XX|XX.....|XX.....|XX...XX|XXXXXXX|.XXXXX.",
    "H": "XX...XX|XX...XX|XX...XX|XXXXXXX|XXXXXXX|XX...XX|XX...XX|XX...XX",
    "R": "XXXXXX.|XXXXXXX|XX...XX|XX...XX|XXXXXX.|XXXXX..|XX.XXX.|XX...XX",
    "D": "XXXXX..|XXXXXX.|XX..XXX|XX...XX|XX...XX|XX..XXX|XXXXXX.|XXXXX..",
    "S": ".XXXXXX|XXXXXXX|XX.....|XXXXXX.|.XXXXXX|.....XX|XXXXXXX|XXXXXX.",
    "V": "XX...XX|XX...XX|XX...XX|XX...XX|XX...XX|.XX.XX.|..XXX..|...X...",
}


def titre():
    """Deux lignes de lettres, 104 points sur 18."""
    p = [[0] * 104 for _ in range(18)]
    for n, (mot, x) in enumerate((("LE PLANCHER", 4), ("DES VACHES", 9))):
        for c in mot:
            if c != " ":
                for j, r in enumerate(LETTRES[c].split("|")):
                    for i, v in enumerate(r):
                        p[n * 9 + j][x + i] = v == "X"
            x += 9 if c != " " else 6
    return cases(p, 18)


def lignes(octets):
    return "".join("        DB " + ",".join(map(str, octets[i:i + 16])) + "\n" for i in range(0, len(octets), 16))


def main():
    T = tableaux()
    s = "; Cree par tableaux.py : ne pas modifier a la main.\n"
    s += "LOGOW   EQU 52\nLOGO:\n" + "".join(lignes(r) for r in titre())
    s += "STAGETAB: DW " + ",".join(f"V{i + 1}" for i in range(len(T))) + "\n"
    total = 0
    for i, t in enumerate(T):
        verifier(t)
        o = comprimer([c for r in cases(t.p)[1:] for c in r])
        total += len(o)
        s += f'V{i + 1}:     DB "{t.nom}",0\n        DB "{t.conseil}",0\n'
        s += lignes([0 if t.cote == "g" else 1, t.pre, t.eau, t.fin, t.delai, t.vent[0] & 255, t.vent[1] & 255, t.oies,
                     t.orage, *t.moulin, t.compte, t.courant, len(t.betes)])
        s += lignes([v for b in t.betes for v in b]) + lignes(o)
    (Path(__file__).parent / "tableaux.asm").write_text(s, encoding="ascii", newline="\n")
    print(f"{len(T)} tableaux, {total} octets de decor")
    if len(sys.argv) > 1:
        dessiner(T, sys.argv[1])


def dessiner(T, nom):
    from PIL import Image
    z = 3
    o = Image.new("L", (3 * (L * z + 8), 4 * (H * 2 * z + 8)), 70)
    for k, t in enumerate(T):
        im = Image.new("L", (L, H))
        for y in range(H):
            for x in range(L):
                v = t.p[y][x] * 200
                if y >= t.eau:
                    v = 90
                im.putpixel((x, y), v)
        for g, x, y in t.betes:
            for j in range(5):
                for i in range(8):
                    im.putpixel((x + i, y - j), 255 if g == 2 else 150 if g == 1 else 220)
        o.paste(im.resize((L * z, H * 2 * z), 0), (k % 3 * (L * z + 8), k // 3 * (H * 2 * z + 8)))
    o.save(nom)


if __name__ == "__main__":
    main()
