"""Dessins de LACETS : python jeux/lacets/dessins.py [IMAGE.png]

Écrit dessins.asm : l'autocar vu de dos, droit puis penché, tout ce qu'on
croise à six tailles, les montagnes et le titre. Un caractère de code 0 est
transparent. Aux trois petites tailles, chaque dessin existe en six versions,
décalées d'un point vers la droite et d'une ou deux lignes vers le bas, pour
que les choses lointaines avancent sans à-coups.
"""

import sys
from pathlib import Path

CAR = """
........XXX..XXXXX........
......XXXXXX.X.X.X.XXX....
...XXXXXXXXXXXXXXXXXXXX...
..XXXXXXXXXXXXXXXXXXXXXX..
..XX..................XX..
..XX..XX...XXX...XX...XX..
..XX.XXXX.XXXXX.XXXX..XX..
..XXXXXXXXXXXXXXXXXXXXXX..
..XXXXXXXXX......XXXXXXX..
..X..XXXXX..XXXX..XXXX..X.
..XXXXXXXX..XXXX..XXXXXX..
..XXXXXXXXX......XXXXXXX..
...XXXXXXXXXXXXXXXXXXXX...
..XXXX..............XXXX..
..XXXX..............XXXX..
"""
# Ce qu'on croise, à la taille de l'autocar.
CHOSES = [
    ("AUTO", """
......XXXXXXXXXX......
.....XX........XX.....
.....XX.XX..XX.XX.....
.....XXXXXXXXXXXX.....
.XXX..XX.XXXX.XX..XXX.
XXXXX.XX.X..X.XX.XXXXX
X...X.XX.X..X.XX.X...X
XXXXX.XX.X..X.XX.XXXXX
.XXX..XX.XXXX.XX..XXX.
XXXXXXXXXXXXXXXXXXXXXX
.XXX..............XXX.
.XXX..............XXX.
"""),
    ("CHARRETTE", """
......XXXXXXXXXXXX......
...XXXXX.XXXX.XXXXXXX...
..XXX.XXXXX.XXXXX.XXXX..
.XXXXXXX.XXXXXX.XXXXXXX.
.XX.XXXXXXX.XXXXXX.XXXX.
XXXXXX.XXXXXXX.XXXXX.XXX
XXX.XXXXX.XXXXXXX.XXXXXX
.XXXXXX.XXXXX.XXXXXX.XX.
..XXXXXXXXXXXXXXXXXXXX..
....X..............X....
..XXXXX..........XXXXX..
..X.X.X..........X.X.X..
..XXXXX..........XXXXX..
"""),
    ("CYCLISTE", """
...XXXX...
...XXXX...
....XX....
..XXXXXX..
.XXXXXXXX.
.XXXXXXXX.
.XX.XX.XX.
....XX....
...XXXX...
..XX.X.X..
..X.XX.XX.
....XX....
....XX....
"""),
    ("VACHE", """
..................X..X
..............XXXXXXX.
..XXXXXXXXXXXXXXXX.XXX
.XXX..XXXXX..XXXXXXXXX
X.XX..XXXX....XXXX.XX.
X.XXXXXXXXX..XXXX.....
X.XXXXXXXXXXXXXXX.....
..XX.XX......XX.XX....
..XX.XX......XX.XX....
..X...X......X...X....
"""),
    ("MOUTONS", """
.....XXXXXXX......
...XXXXXXXXXXX.XX.
..XXXXX.XXXXXXXXXX
..XXXXXXXXXX.XX.X.
...XX.XXXXXXXX....
....X.X...X.X.....
....X.X...X.X.....
"""),
    ("ROCHER", """
....XXXX....
..XXXX.XXX..
.XXX.XXXXXX.
XXXXXXX.XXXX
X.XXXXXXX.XX
XXXX.XXXXXXX
"""),
    ("FLECHE_D", """
XXXXXXXXXXXXXXXX
X.XX....XX.....X
X...XX....XX...X
X.....XX....XX.X
X.....XX....XX.X
X...XX....XX...X
X.XX....XX.....X
XXXXXXXXXXXXXXXX
.......XX.......
.......XX.......
.......XX.......
"""),
    ("FLECHE_G", None),
    ("MAISON", """
............XX..............
..........XXXXXX......XX....
........XXXXXXXXXX....XX....
......XXXXXXXXXXXXXXXXXX....
....XXXXXXXXXXXXXXXXXXXXXX..
..XXXXXXXXXXXXXXXXXXXXXXXXXX
...X......................X.
...X..XXX..XXXXXXX..XXX...X.
...X..X.X..X.....X..X.X...X.
...X..XXX..X.....X..XXX...X.
...X.......X....XX........X.
...X.......X.....X........X.
...XXXXXXXXX.....XXXXXXXXXX.
"""),
    ("SAPIN", """
......XX......
......XX......
.....XXXX.....
....XXXXXX....
.....XXXX.....
....XXXXXX....
...XXXXXXXX...
.....XXXX.....
....XXXXXX....
..XXXXXXXXXX..
.XXXXXXXXXXXX.
......XX......
......XX......
"""),
]
TAILLES = [0.16, 0.26, 0.4, 0.6, 0.8, 1.0]
SEUIL = [0.35, 0.4, 0.42, 0.45, 0.5, 0.5]
LETTRES = {
    "L": "XXX......|XXX......|XXX......|XXX......|XXX......|XXX......|XXXXXXXXX|XXXXXXXXX",
    "A": "...XXX...|..XXXXX..|..XX.XX..|.XXX.XXX.|.XX...XX.|XXXXXXXXX|XXXXXXXXX|XXX...XXX",
    "C": ".XXXXXXX.|XXXXXXXXX|XXX...XXX|XXX......|XXX......|XXX...XXX|XXXXXXXXX|.XXXXXXX.",
    "E": "XXXXXXXXX|XXXXXXXXX|XXX......|XXXXXXX..|XXXXXXX..|XXX......|XXXXXXXXX|XXXXXXXXX",
    "T": "XXXXXXXXX|XXXXXXXXX|...XXX...|...XXX...|...XXX...|...XXX...|...XXX...|...XXX...",
    "S": ".XXXXXXXX|XXXXXXXXX|XXX......|XXXXXXXX.|.XXXXXXXX|......XXX|XXXXXXXXX|XXXXXXXX.",
}


def lire(t):
    l = t.strip("\n").split("\n")
    assert len({len(x) for x in l}) == 1, [len(x) for x in l]
    return [[c == "X" for c in x] for x in l]


def miroir(p):
    return [r[::-1] for r in p]


def reduire(p, e, seuil):
    if e == 1:
        return p
    H, W = len(p), len(p[0])
    h, w = max(1, round(H * e)), max(2, round(W * e))
    o = []
    for y in range(h):
        r = []
        for x in range(w):
            y0, y1, x0, x1 = y * H / h, (y + 1) * H / h, x * W / w, (x + 1) * W / w
            s = n = 0.0
            for v in range(int(y0), min(H, int(y1 - 1e-9) + 1)):
                for u in range(int(x0), min(W, int(x1 - 1e-9) + 1)):
                    a = (min(v + 1, y1) - max(v, y0)) * (min(u + 1, x1) - max(u, x0))
                    n += a
                    s += a * p[v][u]
            r.append(s / n >= seuil)
        o.append(r)
    return o


def octets(p, dx=0, dy=0, w=None, h=None, vide=0):
    """Caractères graphiques ; posés sur leur bord inférieur."""
    H, W = len(p), len(p[0])
    w, h = w or (W + dx + 1) // 2, h or (H + dy + 2) // 3
    o = []
    for r in range(h):
        for c in range(w):
            v = 0
            for b in range(6):
                x, y = c * 2 + b % 2 - dx, r * 3 + b // 2 - dy
                if 0 <= x < W and 0 <= y < H and p[y][x]:
                    v |= 1 << b
            o.append(128 + v if v else vide)
    return o, w, h


def tailles(p):
    """Pour chaque taille : largeur et hauteur en caractères, demi-largeur en points, octets."""
    out = []
    for k, (e, s) in enumerate(zip(TAILLES, SEUIL)):
        q = reduire(p, e, s)
        W, H = len(q[0]), len(q)
        if k < 3:
            w, h = (W + 2) // 2, (H + 2 + 2) // 3
            d = []
            for dy in range(3):       # dy : lignes vides sous le dessin
                for dx in range(2):
                    d += octets(q, dx, h * 3 - H - (2 - dy), w, h)[0]
        else:
            h = (H + 2) // 3
            d, w, h = octets(q, 0, h * 3 - H, None, h)
        out.append((w, h, W // 2, d))
    return out


def car(penche):
    """Le toit et les bagages se décalent dans le virage."""
    p = lire(CAR)
    o = []
    for y, r in enumerate(p):
        d = penche * (2 if y < 2 else 1 if y < 8 else 0)
        r = [False] + r + [False]
        o.append([r[x - d] if 0 <= x - d < len(r) else False for x in range(len(r))])
    v, w, h = octets(o)
    # Noir plein sous le toit, transparent autour des bagages.
    for k in range(len(v)):
        if v[k] == 0 and k >= 2 * w:
            v[k] = 128
    return v, w, h


def montagnes():
    """Quatre rangées de 64 caractères, qui se raccordent."""
    cimes = [(4, 9), (17, 3), (30, 8), (45, 1), (58, 7), (71, 4), (86, 9), (99, 2), (113, 6)]
    pts = []
    for i, (x, y) in enumerate(cimes):
        pts.append((x, y))
        n = cimes[(i + 1) % len(cimes)]
        nx = n[0] + (128 if n[0] < x else 0)
        pts.append(((x + nx) // 2, 10 if i % 2 else 9))
    p = [[False] * 128 for _ in range(12)]
    haut = []
    for x in range(128):
        for i in range(len(pts)):
            (a, ya), (b, yb) = pts[i], pts[(i + 1) % len(pts)]
            if b < a:
                b += 128
            for u in (x, x + 128):
                if a <= u < b:
                    y = ya + (yb - ya) * (u - a) / (b - a)
        haut.append(round(y))
    for x in range(128):
        h = haut[x]
        p[h][x] = True                       # la crête
        for y in range(h + 1, 12):
            if y < 6:                        # la neige des cimes
                p[y][x] = (x + y) % 3 != 0 if haut[(x + 1) % 128] >= h else True
            else:                            # l'ombre d'un seul versant
                p[y][x] = haut[(x + 1) % 128] > h and (x + y) % 2 == 0
    return octets(p, vide=128)[0]


def db(o):
    return "".join("        DB " + ",".join(f"{v:03X}H" for v in o[i:i + 16]) + "\n" for i in range(0, len(o), 16))


def main():
    t = "; Produit par dessins.py : ne pas modifier.\n; Par chose et par taille : adresse, largeur, hauteur, demi-largeur en points,\n; octets par version (0 : une seule).\n"
    corps = ""
    choses = []
    for nom, d in CHOSES:
        p = lire(d) if d else miroir(precedent)
        precedent = p
        choses.append((nom, tailles(p)))
    t += "SPRITES:\n"
    for nom, l in choses:
        for k, (w, h, m, o) in enumerate(l):
            t += f"        DW {nom}{k}\n        DB {w},{h},{m},{w * h if k < 3 else 0},0,0\n"
            corps += f"{nom}{k}:\n" + db(o)
    t += corps
    for nom, d in (("CARL", -1), ("CARC", 0), ("CARR", 1)):
        v, w, h = car(d)
        t += f"{nom}:\n" + db(v)
    t += f"CARW    EQU {w}\nCARH    EQU {h}\n"
    t += "PEAKS:\n" + db(montagnes())
    lignes = ["....".join(LETTRES[c].split("|")[y] for c in "LACETS") + "." for y in range(8)]
    logo, lw, lh = octets(lire("\n".join(lignes)), vide=128)
    t += f"LOGOW   EQU {lw}\nLOGO:\n" + db(logo)
    ici = Path(__file__).parent
    (ici / "dessins.asm").write_text(t, encoding="ascii", newline="\n")
    print("dessins.asm :", t.count("H,") + t.count("H\n") - 0, "octets environ")
    if len(sys.argv) > 1:
        apercu(choses, logo, lw, sys.argv[1])


def apercu(choses, logo, lw, nom):
    from PIL import Image, ImageDraw
    z = 4
    im = Image.new("L", (170 * z, 200 * 2 * z), 60)
    d = ImageDraw.Draw(im)

    def poser(o, l, X, Y):
        for k, v in enumerate(o):
            if not v:
                continue
            for b in range(6):
                x, y = X + k % l * 2 + b % 2, Y + k // l * 3 + b // 2
                d.rectangle((x * z, y * 2 * z, x * z + z - 1, y * 2 * z + 2 * z - 1), fill=255 if v >> b & 1 else 0)
    for i, q in enumerate((-1, 0, 1)):
        v, w, h = car(q)
        poser(v, w, i * 32, 0)
    poser(montagnes(), 64, 0, 17)
    poser(logo, lw, 0, 31)
    y = 42
    for nom_, l in choses:
        x = 0
        for w, h, m, o in reversed(l):
            poser(o[:w * h], w, x, y + 15 - h * 3)
            x += w * 2 + 3
        y += 16
    im.save(nom)


if __name__ == "__main__":
    main()
