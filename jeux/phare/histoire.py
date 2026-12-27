"""Traduit histoire.txt en histoire.asm, pour LE PHARE NE REPOND PLUS.

    python jeux/phare/histoire.py [--mots]

A relancer apres tout changement de l'histoire, avant d'assembler phare.asm. Le
format de histoire.txt est decrit a son debut, celui des tables dans phare.asm.
--mots liste les mots des textes que le joueur ne peut pas employer.
"""

import re
import sys
import unicodedata
from pathlib import Path

ICI = Path(__file__).parent
DIRECTIONS = ["nord", "sud", "est", "ouest", "haut", "bas", "entrer", "sortir"]
SONS = ["porte", "cloche", "poulie", "allumette", "tissu", "trappe", "machine", "feu",
        "vague", "sirene", "morse"]
LIEUX = {"rien": 0, "dehors": 121, "tour": 124, "partout": 125, "moi": 127}   # 120 + traits
AUCUN, TOUS = 0, 127
SI = {"ici": 1, "drapeau": 2, "a": 3, "vu": 4, "avec": 5, "objet": 6, "heure": 7, "hasard": 8, "dehors": 9}
PUIS = {"+": 10, "-": 11, ">": 12, "prend": 13, "va": 14, "points": 15, "son": 16, "fin": 17,
        "fait": 18, "nom": 19}
DEBUT = 17 * 60 + 30
LITTERAUX = range(32, 91)                    # le reste des octets code des paires


class Faute(Exception):
    pass


def capitales(texte):
    """Capitales sans accents, espace insécable avant la ponctuation haute."""
    texte = texte.replace("œ", "oe").replace("’", "'")
    texte = unicodedata.normalize("NFD", texte)
    texte = "".join(c for c in texte if not unicodedata.combining(c)).upper()
    texte = " ".join(texte.split())
    texte = re.sub(r" ([:;?!])", r"%\1", texte)
    texte = re.sub(r"(\d) (\d|H)", r"\1%\2", texte)
    texte = re.sub(r"(\dH) (\d)", r"\1%\2", texte)
    texte = re.sub(r"\s*(?<!O)/\s*", "@", texte)      # sauf O/N
    for c in texte:
        if ord(c) not in LITTERAUX:
            raise Faute(f"signe interdit {c!r} : {texte}")
    return texte


class Histoire:
    def __init__(self, source):
        self.drapeaux, self.lieux, self.objets, self.verbes = [], [], [], []
        self.regles, self.messages, self.petits = [], [], [[] for _ in range(5)]
        self.lire(source)
        self.nom_lieu = dict(LIEUX) | {l["nom"]: i for i, l in enumerate(self.lieux, 1)}
        ordre = {"prenable": 0, "cache": 1, "": 2}
        self.objets.sort(key=lambda o: ordre[o["sorte"]])
        self.nom_objet = {o["nom"]: i for i, o in enumerate(self.objets, 1)}
        self.nom_verbe = {v["nom"]: i for i, v in enumerate(self.verbes, 1)}
        self.nom_verbe |= {"decrire": len(self.verbes) + 1, "chaque": len(self.verbes) + 2}
        self.nom_drapeau = {d: i for i, d in enumerate(self.drapeaux)}
        for noms in (self.lieux, self.objets, self.verbes, self.messages):
            if len({n["nom"] for n in noms}) != len(noms):
                raise Faute("nom en double")
        if [v["nom"] for v in self.verbes[:8]] != DIRECTIONS:
            raise Faute("les huit directions d'abord")

    def lire(self, source):
        blocs, bloc = [], []
        for ligne in source.splitlines() + [""]:
            if ligne.startswith("#") or not ligne.strip():
                continue
            if not ligne.startswith(" "):
                bloc = []
                blocs.append(bloc)
            bloc.append(ligne.strip())
        for bloc in blocs:
            try:
                self.bloc(bloc[0], bloc[1:])
            except (Faute, KeyError, ValueError, IndexError) as faute:
                raise SystemExit(f"{bloc[0]}\n  {type(faute).__name__} {faute}")

    def bloc(self, tete, suite):
        genre, _, reste = tete.partition(" ")
        if genre == "DRAPEAUX":
            self.drapeaux += reste.split()
        elif genre == "LIEU":
            gauche, titre = reste.split(" : ")
            nom, *traits = gauche.split()
            if set(traits) - {"dehors", "noir", "tour"} or not suite[-1].startswith("sorties "):
                raise Faute("traits ou sorties")
            sorties = [s.split("=") for s in suite[-1].split()[1:]]
            self.lieux.append(dict(nom=nom, traits=traits, titre=capitales(titre), sorties=sorties,
                                   texte=capitales(" ".join(suite[:-1]))))
        elif genre == "OBJET":
            gauche, mots = reste.split(" : ")
            affiche = re.search(r'"(.*)"', gauche)
            champs = re.sub(r'".*"', "", gauche).split()
            sorte = champs[-1] if champs[-1] in ("prenable", "cache") else ""
            if bool(sorte) != bool(affiche):
                raise Faute("nom affiché")
            self.objets.append(dict(nom=champs[0], lieu=champs[1][1:], sorte=sorte, mots=mots.split(),
                                    affiche=capitales(affiche[1]) if affiche else "",
                                    texte=capitales(" ".join(suite))))
        elif genre == "VERBE":
            gauche, _, texte = reste.partition(" = ")
            nom, mots = gauche.split(" : ")
            self.verbes.append(dict(nom=nom.split()[0], etoile=nom.endswith("*"), mots=mots.split(),
                                    texte=capitales(texte[1:-1])))
        elif genre in ("PETITS", "TOUT", "DEDANS", "PRONOMS", "SEPARE"):
            self.petits[["PETITS", "TOUT", "DEDANS", "PRONOMS", "SEPARE"].index(genre)] += reste.split()
        elif genre == "REGLE":
            conditions, actions, texte = [], [], ""
            if suite and suite[0].startswith("si "):
                conditions = suite.pop(0).split()[1:]
            if suite and suite[0].startswith("puis "):
                actions = suite.pop(0).split()[1:]
            if suite:
                texte = " ".join(suite)
                if texte[0] + texte[-1] != '""':
                    raise Faute("texte sans guillemets")
                texte = capitales(texte[1:-1])
            self.regles.append(dict(ordres=[o.split() for o in reste.split("|")], si=conditions,
                                    puis=actions, texte=texte, tete=tete))
        elif genre == "MESSAGE":
            self.messages.append(dict(nom=reste, texte=capitales(" ".join(suite))))
        else:
            raise Faute("genre inconnu")

    # ---- Les règles ------------------------------------------------------

    def condition(self, mot):
        non = 128 if mot[0] == "!" else 0
        mot = mot.lstrip("!")
        if mot == "dehors":
            return [SI["dehors"], non]
        if "@" in mot:
            objet, lieu = mot.split("@")
            return [SI["objet"], self.nom_objet[objet] | non, self.nom_lieu[lieu]]
        nom, _, valeur = mot.partition(":")
        if not valeur:
            return [SI["drapeau"], self.nom_drapeau[nom] | non]
        if nom == "ici":
            return [SI["ici"], self.nom_lieu[valeur] | non]
        if nom == "hasard":
            return [SI["hasard"], int(valeur)]
        heure = re.fullmatch(r"(\d+)h(\d+)", valeur)
        if nom == "a" and heure:
            cinq, reste = divmod(int(heure[1]) * 60 + int(heure[2]) - DEBUT, 5)
            if reste:
                raise Faute("heure : multiple de cinq minutes")
            return [SI["heure"], cinq]
        return [SI[nom], self.nom_objet[valeur] | non]

    def action(self, mot):
        if mot[0] in "+-":
            return [PUIS[mot[0]], self.nom_drapeau[mot[1:]]]
        if ">" in mot:
            objet, lieu = mot.split(">")
            return [PUIS[">"], self.nom_objet[objet], self.nom_lieu[lieu]]
        nom, valeur = mot.split(":")
        noms = {"prend": self.nom_objet, "va": self.nom_lieu, "fait": self.nom_verbe, "nom": self.nom_objet,
                "son": {s: i for i, s in enumerate(SONS)}}
        return [PUIS[nom], noms[nom][valeur] if nom in noms else int(valeur)]

    def regle(self, regle, code):
        octets = []
        for i, (verbe, nom) in enumerate(regle["ordres"]):
            dernier = 128 if i == len(regle["ordres"]) - 1 else 0
            objet = {"-": AUCUN, "*": TOUS}.get(nom) if nom in "-*" else self.nom_objet[nom]
            octets += [self.nom_verbe[verbe] | dernier, objet]
        for mot in regle["si"]:
            octets += self.condition(mot)
        for mot in regle["puis"]:
            octets += self.action(mot)
        if regle["texte"]:
            octets += code + [0]
        if len(octets) > 254:
            raise SystemExit(f"{regle['tete']}\n  regle trop longue : {len(octets)}")
        return [len(octets) + 1] + octets

    # ---- Les mots --------------------------------------------------------

    def abreger(self):
        """Coupe chaque debut de mot a quatre lettres, ou plus s'il se confondrait
        avec un autre."""
        listes = [[v["mots"] for v in self.verbes], [o["mots"] for o in self.objets], self.petits]
        tous = [(liste, i, mot) for liste, groupes in enumerate(listes)
                for i, groupe in enumerate(groupes) for mot in groupe]
        courts = []
        for liste, groupes in enumerate(listes):
            courts.append([])
            for i, groupe in enumerate(groupes):
                neufs = []
                for mot in groupe:
                    n = len(mot)
                    if not mot.endswith("."):
                        while n > (4 if liste < 2 else 6) and not any(m.startswith(mot[:n - 1]) and m != mot
                                                for l, j, m in tous if (l, j) != (liste, i)):
                            n -= 1
                    if not any(mot[:n].startswith(m) for m in neufs if not m.endswith(".")):
                        neufs.append(mot[:n])
                courts[-1].append(neufs)
        return courts

    @staticmethod
    def mots(groupes):
        """Bit 5 de la première lettre : autre sens. Dernière : bit 7, et bit 6
        effacé pour un mot entier."""
        octets = []
        for groupe in groupes:
            for i, mot in enumerate(groupe):
                entier = mot.endswith(".")
                codes = [ord(c) for c in mot.rstrip(".")]
                if not all(65 <= c <= 90 for c in codes):
                    raise SystemExit(f"mot : {mot}")
                codes[0] |= 0x20 * (i == 0)
                codes[-1] = codes[-1] & (0xBF if entier else 0xFF) | 0x80
                octets += codes
        return octets + [0]


def paires(textes, places):
    """Les paires de signes les plus utiles, puis chaque texte en moins d'octets."""
    suites = [[ord(c) for c in t] for t in textes]
    table = {}
    for code in places:
        compte = {}
        for suite in suites:
            avant = None
            for paire in zip(suite, suite[1:]):
                avant = None if paire == avant else paire
                if avant:
                    compte[paire] = compte.get(paire, 0) + 1
        meilleure = max(compte, key=lambda p: (compte[p], p), default=None)
        if meilleure is None or compte[meilleure] < 4:
            break
        table[code] = meilleure
        for n, suite in enumerate(suites):
            neuve, i = [], 0
            while i < len(suite):
                double = tuple(suite[i:i + 2]) == meilleure
                neuve.append(code if double else suite[i])
                i += 1 + double
            suites[n] = neuve
    return table


def developpe(table):
    mots = {c: chr(c) for c in LITTERAUX}
    for code, (a, b) in table.items():
        mots[code] = mots[a] + mots[b]
    return mots


def coder(texte, mots):
    """Le découpage le plus court. Le premier code est au moins 32 : une règle
    reconnaît ainsi son texte."""
    n = len(texte)
    cout = [0] * (n + 1)
    choix = [0] * (n + 1)
    parmot = {}
    for code, mot in mots.items():
        parmot.setdefault(mot, code)
    longueur = max(map(len, parmot))
    for i in range(n - 1, -1, -1):
        cout[i] = 10 ** 9
        for j in range(i + 1, min(n, i + longueur) + 1):
            code = parmot.get(texte[i:j])
            if code is not None and (i or code >= 32) and cout[j] + 1 < cout[i]:
                cout[i], choix[i] = cout[j] + 1, code
    codes, i = [], 0
    while i < n:
        codes.append(choix[i])
        i += len(mots[choix[i]])
    return codes


def traduire(source):
    h = Histoire(source)
    textes = []
    textes += [l["titre"] for l in h.lieux] + [l["texte"] for l in h.lieux]
    textes += [o["affiche"] for o in h.objets if o["sorte"]] + [o["texte"] for o in h.objets]
    reponses = []
    for v in h.verbes:
        if v["texte"] not in ("", "?") and v["texte"] not in reponses:
            reponses.append(v["texte"])
    textes += reponses + [r["texte"] for r in h.regles if r["texte"]] + [m["texte"] for m in h.messages]
    places = list(range(91, 256)) + list(range(1, 32))
    table = paires(textes, places)
    mots = developpe(table)
    code = {t: coder(t, mots) for t in textes}
    sortie = ["; Cree par histoire.py depuis histoire.txt. Ne pas modifier a la main."]

    def poser(nom, octets, note=""):
        if nom:
            sortie.append(f"{nom}:" + (f"{'':8}; {note}" if note else ""))
        for i in range(0, len(octets), 20):
            sortie.append("        DB " + ",".join(map(str, octets[i:i + 20])))

    def liste(nom, contenu, note=""):
        poser(nom, [o for t in contenu for o in code[t] + [0]], note)

    constantes = [("F", h.nom_drapeau), ("R", {k: v for k, v in h.nom_lieu.items() if k not in LIEUX}),
                  ("O", h.nom_objet), ("V", h.nom_verbe),
                  ("M", {m["nom"]: i for i, m in enumerate(h.messages)}),
                  ("S", {s: i for i, s in enumerate(SONS)})]
    for lettre, noms in constantes:
        for nom, valeur in noms.items():
            sortie.append(f"{lettre}_{nom.replace('-', '_').upper():14} EQU {valeur}")
    prenables = sum(1 for o in h.objets if o["sorte"])
    montres = sum(1 for o in h.objets if o["sorte"] == "prenable")
    for nom, valeur in (("NFLAG", len(h.drapeaux)), ("NROOM", len(h.lieux)), ("NOBJ", len(h.objets)),
                        ("NTAKE", prenables), ("NSHOW", montres), ("PAIRLOW", 164)):
        sortie.append(f"{nom:16} EQU {valeur}")
    poser("PAIRTAB", [o for c in places if c in table for o in table[c]], "deux codes par paire")
    if len(table) < len(places):
        sortie.append(f"; {len(places) - len(table)} codes libres")
    salles = []
    for l in h.lieux:
        traits = sum({"dehors": 1, "noir": 2, "tour": 4}[t] for t in l["traits"])
        sorties = [DIRECTIONS.index(d) << 5 | h.nom_lieu[r] for d, r in l["sorties"]]
        salles += [len(sorties) + 2, traits] + sorties
    poser("ROOMS", salles, "par lieu : longueur, traits, puis sens x 32 + lieu")
    liste("RNAMES", [l["titre"] for l in h.lieux])
    liste("RTEXTS", [l["texte"] for l in h.lieux])
    poser("OSTART", [h.nom_lieu[o["lieu"]] for o in h.objets], "place de chaque objet au depart")
    liste("ONAMES", [o["affiche"] for o in h.objets if o["sorte"]])
    liste("OTEXTS", [o["texte"] for o in h.objets])
    verbes, noms, petits = h.abreger()
    poser("VERBS", h.mots(verbes), "bit 5 : autre verbe ; bit 7 : fin ; bit 6 nul : entier")
    poser("NOUNS", h.mots(noms))
    poser("SMALLS", h.mots(petits))
    poser("VSAYS", [(reponses.index(v["texte"]) if v["texte"] not in ("", "?") else 0) | 128 * v["etoile"]
                    for v in h.verbes], "reponse par defaut ; bit 7 : complement necessaire")
    liste("SAYS", reponses)
    regles = [o for r in h.regles for o in h.regle(r, code.get(r["texte"], []))] + [0]
    poser("RULES", regles, "voir RUN dans phare.asm")
    liste("MSGS", [m["texte"] for m in h.messages])
    clairs = sum(map(len, textes))
    codes = sum(map(len, code.values()))
    print(f"{len(h.lieux)} lieux, {len(h.objets)} objets, {len(h.verbes)} verbes, {len(h.regles)} regles")
    print(f"textes : {clairs} signes en {codes} octets, plus {2 * len(table)} de paires ; regles : {len(regles)}")
    total = 0
    for ligne in sortie:
        if ligne.strip().startswith("DB "):
            total += ligne.count(",") + 1
    print(f"total : {total} octets")
    return h, sortie


def inconnus(h):
    """Les mots des lieux et des objets que le joueur ne peut pas employer."""
    connus = [m for groupe in [o["mots"] for o in h.objets] + [v["mots"] for v in h.verbes] + h.petits
              for m in groupe]

    def connu(mot):
        return any(mot == c[:-1] if c.endswith(".") else mot.startswith(c) for c in connus)

    for sorte, elements in (("lieu", h.lieux), ("objet", h.objets)):
        for e in elements:
            restes = [m for m in re.findall(r"[A-Z]+", e["texte"]) if len(m) > 3 and not connu(m)]
            print(f"{sorte} {e['nom']} : {' '.join(dict.fromkeys(restes))}")


def main():
    h, sortie = traduire((ICI / "histoire.txt").read_text(encoding="utf-8"))
    (ICI / "histoire.asm").write_text("\n".join(sortie) + "\n", encoding="utf-8", newline="\n")
    if "--mots" in sys.argv:
        inconnus(h)


if __name__ == "__main__":
    main()
