"""Étapes de LACETS : python jeux/lacets/etapes.py

Écrit etapes.asm. Un tronçon : longueur (en 64es, 1 à 255), virage de -5
(gauche) à 5 (droite), bord gauche et bord droit, pente. Les bords : P pré,
R rocher, V vide derrière ses bornes. La pente : 0 plat, 1 montée, 2 forte
montée, 3 descente, 4 forte descente. À 4 et 5, un virage est un lacet : le jeu
pose un panneau devant.

Deux tronçons de suite ne tournent pas à 5 en sens contraires sans une ligne
droite entre eux.
"""

from pathlib import Path

ETAPES = [
    # nom, secondes accordées, neige (0 à 3), écart entre deux rencontres (en 64es), rencontres, tronçons
    ("LES PRES DU BAS", 90, 0, 9, "SSVCRSVB",
     "10 0 PP 0, 8 2 PP 0, 5 0 PP 0, 8 -2 PP 0, 5 0 RP 1, 8 3 RP 1, 4 0 RP 1, 8 -3 PR 1, 5 0 PP 0, 9 2 PV 0,"
     "8 -2 PV 0, 5 0 PP 0, 7 4 RP 1, 6 0 PP 0, 8 -3 PP 0, 16 0 PP 0"),
    ("LA GORGE", 102, 0, 9, "RRARCRBR",
     "7 0 RR 0, 8 2 RR 1, 7 -3 RR 1, 4 0 RV 1, 8 4 RV 1, 5 0 RV 1, 7 -5 RV 1, 6 0 RV 0, 8 3 VR 1, 4 0 VR 1,"
     "8 -4 VR 1, 6 0 RR 1, 7 3 RR 1, 7 -3 RR 1, 5 0 RV 0, 7 5 RV 1, 16 0 RV 0"),
    ("LES ALPAGES", 92, 1, 8, "VVSCBAVC",
     "7 0 PP 1, 8 -2 PV 1, 7 3 PV 1, 4 0 RV 2, 7 -5 RV 2, 5 0 PP 1, 7 5 VR 2, 5 0 VR 1, 8 -2 PP 1, 7 4 PP 1,"
     "5 0 RV 2, 7 -4 RV 2, 5 0 RV 1, 8 3 PP 1, 7 -3 PP 1, 16 0 PP 0"),
    ("LE COL", 104, 3, 8, "RAARVCRA",
     "6 0 RV 2, 7 -5 RV 2, 4 0 VR 2, 7 5 VR 2, 4 0 RV 2, 7 -5 RV 2, 6 0 RV 1, 8 3 RV 2, 7 -3 RV 2, 4 0 VR 2,"
     "7 4 VR 2, 4 0 RR 1, 7 -4 RR 2, 4 0 RV 2, 7 5 RV 2, 16 0 VV 0"),
    ("LA FORET", 93, 2, 7, "CBARCSAR",
     "8 0 VV 3, 8 3 VR 3, 6 -3 VR 3, 5 0 VR 4, 7 5 VR 4, 5 0 RV 3, 7 -5 RV 4, 6 0 PP 3, 9 2 PP 4, 9 -2 PP 4,"
     "5 0 RV 3, 7 4 RV 4, 4 0 RV 4, 7 -5 RV 4, 8 0 PP 3, 7 3 PP 3, 16 0 PP 0"),
    ("LA DESCENTE", 93, 1, 7, "ASCVBRAC",
     "6 0 RV 4, 7 -5 RV 4, 4 0 VR 4, 7 5 VR 4, 4 0 RV 4, 7 -5 RV 4, 6 0 PP 3, 8 3 PP 3, 8 -4 PV 4, 5 0 RV 4,"
     "7 5 RV 4, 5 0 VR 3, 7 -5 VR 4, 6 0 PP 3, 8 2 PP 0, 8 -2 PP 0, 16 0 PP 0"),
]
BORD = {"P": 0, "R": 1, "V": 2}
CHOSE = {"A": 0, "C": 1, "B": 2, "V": 3, "S": 4, "R": 5}    # auto, charrette, bicyclette, vache, moutons, rocher


def main():
    t = "; Produit par etapes.py : ne pas modifier.\n; Par etape : secondes, neige, ecart, longueur, 8 rencontres, troncons, nom.\nSTAGETAB: DW " + ",".join(f"STAGE{i+1}" for i in range(len(ETAPES))) + "\n"
    for i, (nom, temps, neige, ecart, quoi, troncons) in enumerate(ETAPES):
        l, total, avant = [], 0, 0
        for q in troncons.split(","):
            n, c, b, p = q.split()
            n, c, p = int(n), int(c), int(p)
            assert 0 < n < 256 and -5 <= c <= 5 and 0 <= p <= 4
            assert not (abs(c) == 5 and avant and avant * c < 0 and abs(avant) == 5), (nom, q)
            avant = c
            total += n
            l.append((n, c & 255, BORD[b[0]] | BORD[b[1]] << 2 | p << 4))
        assert total * 64 < 32768 and len(quoi) == 8
        t += f"STAGE{i+1}: DB {temps},{neige},{ecart}\n        DW {total * 64}\n        DB {','.join(str(CHOSE[x]) for x in quoi)}\n"
        for a in l:
            t += "        DB %d,%d,%d\n" % a
        t += "        DB 255,0,%d\n        DB 255,0,0\n" % l[-1][2]
        print(nom, total * 64, "unites")
    t += "STAGEN  EQU %d\n" % len(ETAPES)
    (Path(__file__).parent / "etapes.asm").write_text(t, encoding="ascii", newline="\n")


if __name__ == "__main__":
    main()
