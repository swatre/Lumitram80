"""Traduit les puits de GARE AU GRISOU en données d'assembleur.

    python puits.py puits.txt        crée puits.asm à côté

Un puits fait 32 cases sur 20 ; le bord est en acier. Format de puits.txt :

    PUITS nom affiché
    CONSEIL une ligne de conseil
    air 100 lampes 10 etais 2 crue 8 graine 1887
    fond . roche 40 lampe 10 vide 5     (chances sur 255)
    mettre o 3,4 7,9                    (cases une à une)
    rect # 2,3 10 1                     (coin, largeur, hauteur)
    plan 5,6                            (dessin, jusqu'à « fin »)
    #o*#
    fin

Signes : espace ou _ vide, . terre, # maçonnerie, % acier, | étai, C cage,
o rocher, * lampe, ~ eau, g et G grisou, r rat (n et R : vers la gauche et la
droite), M mineur, ? laisse la case comme elle est.
"""

import sys
from pathlib import Path

SIGNES = " .#%|Co*~gGrnRM?"
OCTETS = [0, 4, 8, 12, 16, 20, 32, 36, 40, 48, 52, 80, 84, 92, 96]


def signe(c):
    n = SIGNES.find(" " if c == "_" else c)
    if n < 0:
        raise SystemExit(f"signe inconnu : {c!r}")
    return n


def paires(mots):
    return {mots[i]: mots[i + 1] for i in range(0, len(mots), 2)}


def place(texte):
    x, y = map(int, texte.split(","))
    if not (0 < x < 31 and 0 < y < 19):
        raise SystemExit(f"hors du puits : {texte}")
    return [x, y]


def traduire(texte):
    puits, lignes, i = [], texte.splitlines(), 0
    while i < len(lignes):
        ligne = lignes[i].rstrip()
        i += 1
        if not ligne or ligne.startswith(";"):
            continue
        cle, _, reste = ligne.partition(" ")
        if cle == "PUITS":
            p = {"nom": reste, "conseil": "", "corps": []}
            puits.append(p)
        elif cle == "CONSEIL":
            p["conseil"] = reste
        elif cle == "air":
            v = {k: int(n) for k, n in paires(ligne.split()).items()}
            if not 0 < v["air"] <= 120 or v["etais"] > 9 or v["crue"] < 2:
                raise SystemExit(f"{p['nom']} : air, étais ou crue hors limites")
            p["tete"] = [v["air"], v["lampes"], v["etais"], v["crue"], v["graine"] & 255, v["graine"] >> 8]
        elif cle == "fond":
            v = paires(ligne.split())
            roche = int(v["roche"])
            lampe = max(1, roche + int(v["lampe"]))
            p["tete"] += [OCTETS[signe(v["fond"])], roche, lampe, lampe + int(v["vide"])]
        elif cle == "mettre":
            mots = reste.split()
            places = [n for m in mots[1:] for n in place(m)]
            p["corps"] += [OCTETS[signe(mots[0])], len(mots) - 1] + places
        elif cle == "rect":
            mots = reste.split()
            p["corps"] += [OCTETS[signe(mots[0])] + 1] + place(mots[1]) + [int(mots[2]), int(mots[3])]
        elif cle == "plan":
            debut, dessin = place(reste), []
            while lignes[i].strip() != "fin":
                dessin.append(lignes[i])
                i += 1
            i += 1
            largeur = max(map(len, dessin))
            if debut[0] + largeur > 31 or debut[1] + len(dessin) > 19:
                raise SystemExit(f"{p['nom']} : plan {reste} trop grand")
            p["corps"] += [2] + debut + [largeur, len(dessin)]
            for rang in dessin:
                n = [signe(c) for c in rang.ljust(largeur)]
                n += [15] * (largeur % 2)
                p["corps"] += [a << 4 | b for a, b in zip(n[::2], n[1::2])]
        else:
            raise SystemExit(f"ligne {i} : {ligne}")
    return puits


def main():
    source = Path(sys.argv[1])
    puits = traduire(source.read_text(encoding="utf-8"))
    sortie = ["; Fichier produit par puits.py : modifier puits.txt.", "SHAFTS:"]
    sortie += [f"        DW SHAFT{n}" for n in range(1, len(puits) + 1)]
    total = 0
    for n, p in enumerate(puits, 1):
        sortie.append(f"SHAFT{n}:" + "        DB " + ",".join(map(str, p["tete"])))
        sortie.append(f'        DB "{p["nom"]}",0')
        sortie.append(f'        DB "{p["conseil"]}",0')
        corps = p["corps"] + [255]
        for i in range(0, len(corps), 24):
            sortie.append("        DB " + ",".join(map(str, corps[i:i + 24])))
        total += 12 + len(p["nom"]) + len(p["conseil"]) + len(corps)
    source.with_suffix(".asm").write_text("\n".join(sortie) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(puits)} puits, {total} octets")


if __name__ == "__main__":
    main()
