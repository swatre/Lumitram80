"""Dessins de LE PHARE NE REPOND PLUS : le titre et l'ile.

    python jeux/phare/dessins.py [image.png]

Cree dessins.asm. Demande Pillow. A relancer apres tout changement, avant
d'assembler phare.asm. Format, voir UNPACK : 1 a 127, cases vides ; 80H a BFH, un
caractere ; 192 + n, puis un caractere, n fois ; 0, fin.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw

ICI = Path(__file__).parent
POLICE = {
    "L": "X.... X.... X.... X.... X.... X.... XXXXX",
    "E": "XXXXX X.... X.... XXXX. X.... X.... XXXXX",
    "P": "XXXX. X...X X...X XXXX. X.... X.... X....",
    "H": "X...X X...X X...X XXXXX X...X X...X X...X",
    "A": ".XXX. X...X X...X XXXXX X...X X...X X...X",
    "R": "XXXX. X...X X...X XXXX. X.X.. X..X. X...X",
}


def titre():
    """LE PHARE, sur 3 rangees de 64."""
    image = Image.new("1", (128, 9))
    x = 19
    for lettre in "LE PHARE":
        if lettre != " ":
            for y, ligne in enumerate(POLICE[lettre].split()):
                for i, point in enumerate(ligne):
                    if point == "X":
                        for k in (0, 1):
                            image.putpixel((x + 2 * i + k, y + 1), 1)
            x += 12
        else:
            x += 8
    return image


def ile():
    """Le phare, sa maison et les rochers, sur 8 rangees de 64."""
    image = Image.new("1", (128, 24))
    d = ImageDraw.Draw(image)
    d.polygon([(97, 9), (106, 9), (109, 21), (94, 21)], fill=1)     # la tour
    d.line([(95, 8), (108, 8)], fill=1)                             # la galerie
    d.rectangle([(98, 3), (105, 7)], outline=1)                     # la lanterne
    d.line([(100, 1), (103, 1)], fill=1)
    d.line([(98, 2), (105, 2)], fill=1)
    for y in (12, 16):
        d.line([(101, y), (102, y)], fill=0)
    d.rectangle([(114, 16), (123, 20)], fill=1)                     # la maison
    d.polygon([(112, 15), (125, 15), (121, 12), (116, 12)], fill=1)
    d.rectangle([(118, 17), (119, 18)], fill=0)
    d.polygon([(82, 23), (86, 21), (92, 21), (95, 19), (127, 19), (127, 23)], fill=1)
    for x, y in ((9, 13), (31, 16), (52, 12), (71, 15), (20, 18), (62, 18), (120, 4), (113, 8), (78, 11)):
        image.putpixel((x, y), 1)
    return image


def cases(image):
    points = image.load()
    for y in range(0, image.height, 3):
        for x in range(0, image.width, 2):
            yield 0x80 + sum(1 << (2 * j + i) for j in range(3) for i in range(2) if points[x + i, y + j])


def serrer(codes):
    codes, sortie, i = list(codes), [], 0
    while codes and codes[-1] == 0x80:
        codes.pop()
    while i < len(codes):
        n = 1
        while i + n < len(codes) and codes[i + n] == codes[i] and n < 63:
            n += 1
        if codes[i] == 0x80:
            sortie.append(n)
        elif n > 2:
            sortie += [192 + n, codes[i]]
        else:
            sortie += [codes[i]] * n
        i += n
    return sortie + [0]


def main():
    lignes = ["; Cree par dessins.py. Ne pas modifier a la main."]
    for nom, image in (("LOGO", titre()), ("ISLAND", ile())):
        octets = serrer(cases(image))
        lignes.append(f"{nom}:")
        lignes += ["        DB " + ",".join(map(str, octets[i:i + 20])) for i in range(0, len(octets), 20)]
        print(nom, len(octets), "octets")
    (ICI / "dessins.asm").write_text("\n".join(lignes) + "\n", encoding="utf-8", newline="\n")
    if len(sys.argv) > 1:
        vue = Image.new("1", (128, 36))
        vue.paste(titre(), (0, 0))
        vue.paste(ile(), (0, 12))
        vue.resize((1024, 576), 0).save(sys.argv[1])


if __name__ == "__main__":
    main()
