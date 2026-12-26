"""Compacte les ouvertures d'un jeu d'échecs pour l'assembleur.

    python ouvertures.py ouvertures.txt

Vérifie que chaque ligne se joue (déplacements, sans le détail des échecs), puis
crée ouvertures.asm à côté : demi-coups repris de la ligne précédente, coups
(arrivée, départ), 255.
"""

import sys
from pathlib import Path

START = "RNBQKBNR" + "P" * 8 + "." * 32 + "p" * 8 + "rnbqkbnr"
SLIDES = {"b": (7, 9), "r": (1, 8), "q": (1, 7, 8, 9)}


def square(name):
    return ord(name[0]) - 97 + 8 * (int(name[1]) - 1)


def playable(board, a, b, white):
    piece, target = board[a], board[b]
    if piece == "." or piece.isupper() != white or (target != "." and target.isupper() == white):
        return False
    dx, dy = b % 8 - a % 8, b // 8 - a // 8
    kind = piece.lower()
    if kind == "p":
        way = 1 if white else -1
        if dx == 0:
            double = dy == 2 * way and a // 8 == (1 if white else 6) and board[a + 8 * way] == "."
            return target == "." and (dy == way or double)
        return abs(dx) == 1 and dy == way and target != "."
    if kind == "n":
        return sorted((abs(dx), abs(dy))) == [1, 2]
    if kind == "k":
        castle = dy == 0 and abs(dx) == 2 and a % 8 == 4
        if castle:
            corner = a + 3 if dx > 0 else a - 4
            between = board[min(a, corner) + 1:max(a, corner)]
            return board[corner].lower() == "r" and set(between) == {"."}
        return max(abs(dx), abs(dy)) == 1
    straight = dx == 0 or dy == 0
    if not (straight and kind in "rq" or abs(dx) == abs(dy) and kind in "bq"):
        return False
    step = (dx > 0) - (dx < 0) + 8 * ((dy > 0) - (dy < 0))
    return all(board[s] == "." for s in range(a + step, b, step))


def read(path):
    """Lignes triées pour partager leurs débuts."""
    lines = set()
    for text in path.read_text(encoding="utf-8").splitlines():
        moves = text.split("#")[0].split()
        board = list(START)
        for i, move in enumerate(moves):
            a, b = square(move[:2]), square(move[2:])
            if not playable(board, a, b, i % 2 == 0):
                raise SystemExit(f"coup impossible : {' '.join(moves[:i + 1])}")
            if board[a].lower() == "k" and abs(a - b) == 2:
                rook = (a + 3, a + 1) if b > a else (a - 4, a - 1)
                board[rook[1]], board[rook[0]] = board[rook[0]], "."
            board[b], board[a] = board[a], "."
        if moves:
            lines.add(tuple(moves))
    return sorted(lines)


def main():
    path = Path(sys.argv[1])
    lines = read(path)
    out = ["; Fichier produit par jeux/outils/ouvertures.py depuis ouvertures.txt.",
           f"BOOKMAX EQU {max(map(len, lines))}", "LINES:"]
    previous = ()
    for line in lines:
        same = next((i for i, (a, b) in enumerate(zip(line, previous)) if a != b), min(len(line), len(previous)))
        code = [same]
        for move in line[same:]:
            for s in (square(move[2:]), square(move[:2])):
                code.append(s // 8 * 16 + s % 8)
        out.append("        DB " + ",".join(map(str, code + [255])))
        previous = line
    out.append("        DB 255")
    path.with_suffix(".asm").write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(lines)} lignes, {sum(len(l.split(',')) for l in out[3:])} octets")


if __name__ == "__main__":
    main()
