"""Petit assembleur Z80 pour les jeux du TRS-80.

    python asm80.py jeu.asm NOM

Crée jeu.cas (cassette SYSTEM, NOM sur 6 lettres au plus) et jeu.sym (adresses
des étiquettes, pour les essais). Directives : ORG, EQU, DB, DW, DS, GFX (points
dessinés avec X et .), SEMI (trois lignes de points, en caractères graphiques),
REPT/ENDR, MACRO/ENDM, INCLUDE fichier, END entrée. TXT est un DB dont les paires
de caractères fréquentes tiennent en un octet, à partir de 80H ; PAIRS pose la
table de ces paires, deux octets chacune, qui peuvent être des paires à leur tour.
"""

import re
import sys
from pathlib import Path

R8 = {r: i for i, r in enumerate(["B", "C", "D", "E", "H", "L", "(HL)", "A"])}
R16 = {"BC": 0, "DE": 1, "HL": 2, "SP": 3}
STACK = {"BC": 0, "DE": 1, "HL": 2, "AF": 3}
COND = {c: i for i, c in enumerate(["NZ", "Z", "NC", "C", "PO", "PE", "P", "M"])}
ALU = {m: i for i, m in enumerate(["ADD", "ADC", "SUB", "SBC", "AND", "XOR", "OR", "CP"])}
ROT = {m: i for i, m in enumerate(["RLC", "RRC", "RL", "RR", "SLA", "SRA", "SLL", "SRL"])}
BIT = {"BIT": 0x40, "RES": 0x80, "SET": 0xC0}
PLAIN = {
    "NOP": [0], "RLCA": [7], "RRCA": [15], "RLA": [0x17], "RRA": [0x1F], "DAA": [0x27],
    "CPL": [0x2F], "SCF": [0x37], "CCF": [0x3F], "HALT": [0x76], "RET": [0xC9],
    "EXX": [0xD9], "DI": [0xF3], "EI": [0xFB], "NEG": [0xED, 0x44], "LDI": [0xED, 0xA0],
    "LDIR": [0xED, 0xB0], "LDD": [0xED, 0xA8], "LDDR": [0xED, 0xB8], "CPI": [0xED, 0xA1],
    "CPIR": [0xED, 0xB1], "RRD": [0xED, 0x67], "RLD": [0xED, 0x6F],
}
INDEX = {"IX": 0xDD, "IY": 0xFD}


class AsmError(Exception):
    pass


def split(text, separator=","):
    """Découpe hors des guillemets et des parenthèses."""
    parts, depth, quote, start = [], 0, "", 0
    for i, c in enumerate(text):
        if quote:
            quote = "" if c == quote else quote
        elif c in "\"'":
            quote = c
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif c == separator and depth == 0:
            parts.append(text[start:i].strip())
            start = i + 1
    parts.append(text[start:].strip())
    return [p for p in parts if p]


class Assembler:
    def __init__(self):
        self.symbols, self.code, self.entry = {}, {}, None
        self.pc, self.scope, self.final = 0, "", False
        self.pairs, self.packed = [], {}

    # ---- Expressions ----------------------------------------------------

    def value(self, text):
        scope = self.scope
        pieces = re.split(r"('(?:[^'])')", text)
        for i, piece in enumerate(pieces):
            if len(piece) == 3 and piece[0] == piece[2] == "'":
                pieces[i] = str(ord(piece[1]))
                continue
            piece = re.sub(r"\b([0-9][0-9A-Fa-f]*)[Hh]\b", lambda m: str(int(m[1], 16)), piece)
            piece = re.sub(r"(?<![\w.])\.([A-Za-z_]\w*)", lambda m: f"{scope}__{m[1]}", piece)
            pieces[i] = piece.replace("$", str(self.pc))
        expression = "".join(pieces)
        try:
            return int(eval(expression, {"__builtins__": {}}, self.symbols))
        except NameError as error:
            if self.final:
                raise AsmError(f"inconnu : {error}") from None
            return self.pc

    def byte(self, text):
        value = self.value(text)
        if self.final and not -128 <= value <= 255:
            raise AsmError(f"octet hors limites : {text} = {value}")
        return value & 0xFF

    def word(self, text):
        value = self.value(text)
        if self.final and not -32768 <= value <= 65535:
            raise AsmError(f"mot hors limites : {text} = {value}")
        return [value & 0xFF, value >> 8 & 0xFF]

    def relative(self, text):
        offset = self.value(text) - self.pc - 2
        if self.final and not -128 <= offset <= 127:
            raise AsmError(f"saut trop long : {text} ({offset})")
        return offset & 0xFF

    # ---- Instructions ---------------------------------------------------

    def encode(self, name, args):
        """Les formes IX et IY sont celles de HL, avec un préfixe."""
        upper = [a.upper().replace(" ", "") if '"' not in a and "'" not in a else a for a in args]
        for register, prefix in INDEX.items():
            for i, arg in enumerate(upper):
                if arg == register or arg == f"({register})" and name == "JP":
                    others = ["HL" if a == register else a for a in upper]
                    if name == "JP":
                        others = ["(HL)"]
                    elif "HL" in upper:
                        raise AsmError("HL et IX ensemble")
                    return [prefix] + self.plain(name, others, args)
                match = re.match(rf"\({register}([+-].+)?\)$", arg)
                if match:
                    shift = self.value(match[1] or "0")
                    if self.final and not -128 <= shift <= 127:
                        raise AsmError(f"décalage : {arg}")
                    others = upper[:i] + ["(HL)"] + upper[i + 1:]
                    if any(a in ("H", "L") for a in others) and name != "LD":
                        raise AsmError("H ou L avec IX")
                    code = self.plain(name, others, args)
                    return [prefix, code[0], shift & 0xFF] + code[1:]
        return self.plain(name, upper, args)

    def plain(self, name, a, raw):
        count = len(a)
        if name in PLAIN and count == 0:
            return PLAIN[name]
        if name in ALU:
            if name == "ADD" and a[0] == "HL" and a[1] in R16:
                return [9 | R16[a[1]] << 4]
            if name in ("ADC", "SBC") and a[0] == "HL":
                return [0xED, (0x4A if name == "ADC" else 0x42) | R16[a[1]] << 4]
            source, text = (a[1], raw[1]) if count == 2 and a[0] == "A" else (a[0], raw[0])
            if count == 2 and a[0] != "A":
                raise AsmError("opérandes")
            if source in R8:
                return [0x80 | ALU[name] << 3 | R8[source]]
            return [0xC6 | ALU[name] << 3, self.byte(text)]
        if name in ("INC", "DEC"):
            low = name == "DEC"
            if a[0] in R8:
                return [4 + low | R8[a[0]] << 3]
            return [(0x0B if low else 3) | R16[a[0]] << 4]
        if name in ROT:
            return [0xCB, ROT[name] << 3 | R8[a[0]]]
        if name in BIT:
            return [0xCB, BIT[name] | self.value(raw[0]) << 3 | R8[a[1]]]
        if name in ("PUSH", "POP"):
            return [(0xC5 if name == "PUSH" else 0xC1) | STACK[a[0]] << 4]
        if name == "RET":
            return [0xC0 | COND[a[0]] << 3]
        if name == "RST":
            return [0xC7 | self.value(raw[0])]
        if name == "DJNZ":
            return [0x10, self.relative(raw[0])]
        if name == "JR":
            if count == 1:
                return [0x18, self.relative(raw[0])]
            if COND[a[0]] > 3:
                raise AsmError("condition de JR")
            return [0x20 | COND[a[0]] << 3, self.relative(raw[1])]
        if name in ("JP", "CALL"):
            if name == "JP" and a[0] == "(HL)":
                return [0xE9]
            if count == 1:
                return [0xC3 if name == "JP" else 0xCD] + self.word(raw[0])
            return [(0xC2 if name == "JP" else 0xC4) | COND[a[0]] << 3] + self.word(raw[1])
        if name == "EX":
            return {"DE,HL": [0xEB], "AF,AF'": [8], "(SP),HL": [0xE3]}[",".join(a)]
        if name == "OUT":
            return [0xD3, self.byte(raw[0][1:-1])] if a[0] != "(C)" else [0xED, 0x41 | R8[a[1]] << 3]
        if name == "IN":
            return [0xDB, self.byte(raw[1][1:-1])] if a[1] != "(C)" else [0xED, 0x40 | R8[a[0]] << 3]
        if name == "IM":
            return [0xED, [0x46, 0x56, 0x5E][self.value(raw[0])]]
        if name == "LD":
            return self.load(a, raw)
        raise AsmError(f"instruction inconnue : {name}")

    def load(self, a, raw):
        to, source = a
        special = {("A", "I"): 0x57, ("A", "R"): 0x5F, ("I", "A"): 0x47, ("R", "A"): 0x4F}
        if (to, source) in special:
            return [0xED, special[to, source]]
        if (to, source) == ("SP", "HL"):
            return [0xF9]
        if to in R8 and source in R8:
            if to == source == "(HL)":
                raise AsmError("LD (HL),(HL)")
            return [0x40 | R8[to] << 3 | R8[source]]
        pointers = {"(BC)": 2, "(DE)": 0x12}
        if to in pointers and source == "A":
            return [pointers[to]]
        if source in pointers and to == "A":
            return [pointers[source] | 8]
        # Un opérande entièrement entre parenthèses est une adresse.
        if raw[1].startswith("(") and self.closed(raw[1]):
            address = self.word(raw[1][1:-1])
            if to == "A":
                return [0x3A] + address
            if to == "HL":
                return [0x2A] + address
            return [0xED, 0x4B | R16[to] << 4] + address
        if raw[0].startswith("(") and to != "(HL)":
            address = self.word(raw[0][1:-1])
            if source == "A":
                return [0x32] + address
            if source == "HL":
                return [0x22] + address
            return [0xED, 0x43 | R16[source] << 4] + address
        if to in R8:
            return [6 | R8[to] << 3, self.byte(raw[1])]
        return [1 | R16[to] << 4] + self.word(raw[1])

    @staticmethod
    def closed(text):
        depth = 0
        for i, c in enumerate(text):
            depth += (c == "(") - (c == ")")
            if depth == 0:
                return i == len(text) - 1
        return False

    # ---- Fichier --------------------------------------------------------

    def expand(self, lines):
        """Développe macros et répétitions."""
        macros, output, i = {}, [], 0
        while i < len(lines):
            number, line = lines[i]
            words = line.split()
            if len(words) == 2 and words[1].upper() == "MACRO":
                end = next(j for j in range(i, len(lines)) if lines[j][1].strip().upper() == "ENDM")
                macros[words[0].upper()] = lines[i + 1:end]
                i = end + 1
                continue
            if words and words[0].upper() == "REPT":
                end = next(j for j in range(i, len(lines)) if lines[j][1].strip().upper() == "ENDR")
                lines[i:end + 1] = lines[i + 1:end] * int(words[1])
                continue
            if len(words) == 1 and words[0].upper() in macros:
                lines[i:i + 1] = [(number, text) for _, text in macros[words[0].upper()]]
                continue
            output.append((number, line))
            i += 1
        return output

    def emit(self, data):
        for value in data:
            if self.final:
                if self.pc in self.code:
                    raise AsmError(f"adresse {self.pc:04X} déjà occupée")
                self.code[self.pc] = value
            self.pc += 1

    def statement(self, line):
        match = re.match(r"\s*(\.?[A-Za-z_]\w*):(.*)", line)
        if match:
            name, line = match.groups()
            if name[0] == ".":
                name = f"{self.scope}__{name[1:]}"
            else:
                self.scope = name
            if self.final and self.symbols[name] != self.pc:
                raise AsmError(f"{name} a bougé entre les deux passes")
            if not self.final and name in self.symbols:
                raise AsmError(f"{name} défini deux fois")
            self.symbols[name] = self.pc
        line = line.strip()
        if not line:
            return
        words = line.split(None, 2)
        if len(words) == 3 and words[1].upper() == "EQU":
            self.symbols[words[0]] = eval_equ = self.exact(words[2])
            if self.final and eval_equ is None:
                raise AsmError("EQU")
            return
        name, _, rest = line.partition(" ")
        name, args = name.upper(), split(rest)
        if name == "ORG":
            self.pc = self.value(rest)
        elif name == "END":
            self.entry = self.value(rest)
        elif name == "DS":
            self.pc += self.value(args[0])
        elif name == "DB":
            for arg in args:
                if arg[0] == '"':
                    self.emit(arg[1:-1].encode("ascii"))
                else:
                    self.emit([self.byte(arg)])
        elif name == "TXT":
            for arg in args:
                self.emit(self.packed[arg[1:-1]] if arg[0] == '"' else [self.byte(arg)])
        elif name == "PAIRS":
            for pair in self.pairs:
                self.emit(pair)
        elif name == "DW":
            for arg in args:
                self.emit(self.word(arg))
        elif name == "GFX":
            dots = rest.strip().strip('"')
            if set(dots) - set("X.") or len(dots) % 8:
                raise AsmError(f"dessin : {dots}")
            for i in range(0, len(dots), 8):
                self.emit([int(dots[i:i + 8].replace("X", "1").replace(".", "0"), 2)])
        elif name == "SEMI":
            rows = [row.strip().strip('"') for row in rest.split(",")]
            width = len(rows[0])
            if len(rows) != 3 or width % 2 or any(len(r) != width or set(r) - set("X.") for r in rows):
                raise AsmError(f"dessin : {rest}")
            for x in range(0, width, 2):
                dots = "".join(row[x:x + 2] for row in rows)
                self.emit([0x80 + sum(1 << i for i, dot in enumerate(dots) if dot == "X")])
        else:
            self.emit(self.encode(name, args))

    def pack(self, lines):
        """Cherche les paires des textes TXT, la plus fréquente d'abord."""
        texts = {}
        for _, line in lines:
            match = re.match(r"(?:\s*\.?[A-Za-z_]\w*:)?\s*TXT\s(.*)", line)
            for arg in split(match[1]) if match else []:
                if arg[0] == '"':
                    texts[arg[1:-1]] = list(arg[1:-1].encode("ascii"))
        while len(self.pairs) < 128:
            counts = {}
            for codes in texts.values():
                last = None
                for pair in zip(codes, codes[1:]):
                    last = None if pair == last else pair   # AAA n'a qu'une paire AA
                    if last:
                        counts[pair] = counts.get(pair, 0) + 1
            best = max(counts, key=lambda pair: (counts[pair], pair), default=None)
            if best is None or counts[best] < 3:            # la table en coûte deux
                break
            code = 0x80 + len(self.pairs)
            self.pairs.append(best)
            for text, codes in texts.items():
                packed, i = [], 0
                while i < len(codes):
                    double = tuple(codes[i:i + 2]) == best
                    packed.append(code if double else codes[i])
                    i += 1 + double
                texts[text] = packed
        self.packed = texts

    def exact(self, text):
        """Valeur d'un EQU, sans arrondi : les fréquences ont des décimales."""
        text = re.sub(r"\b([0-9][0-9A-Fa-f]*)[Hh]\b", lambda m: str(int(m[1], 16)), text)
        return eval(text.replace("$", str(self.pc)), {"__builtins__": {}}, self.symbols)

    def read(self, path):
        """Lignes d'un fichier et de ceux qu'il inclut, sans commentaires."""
        lines = []
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            line = self.uncomment(line)
            words = line.split()
            if len(words) == 2 and words[0].upper() == "INCLUDE":
                lines += self.read(path.parent / words[1])
            else:
                lines.append((f"{path.name}:{number}", line))
        return lines

    def assemble(self, source):
        return self.build([(n, self.uncomment(line)) for n, line in enumerate(source.splitlines(), 1)])

    def build(self, lines):
        lines = self.expand(lines)
        self.pack(lines)
        for self.final in (False, True):
            self.pc, self.scope = 0, ""
            for number, line in lines:
                try:
                    self.statement(line)
                except (AsmError, KeyError, IndexError, SyntaxError, TypeError, ValueError) as error:
                    raise SystemExit(f"{number} : {line.strip()}\n  {type(error).__name__} {error}")
        return self.code

    @staticmethod
    def uncomment(line):
        quote = ""
        for i, c in enumerate(line):
            if quote:
                quote = "" if c == quote else quote
            elif c == '"' or c == "'" and line[i + 2:i + 3] == "'":
                quote = c
            elif c == ";":
                return line[:i].rstrip()
        return line.rstrip()


def cassette(code, entry, name):
    """Bande SYSTEM : amorce, nom, blocs avec somme de contrôle, entrée."""
    tape = bytearray(256) + b"\xA5\x55" + name.upper().ljust(6).encode("ascii")
    addresses = sorted(code)
    while addresses:
        start, count = addresses[0], 1
        while count < min(256, len(addresses)) and addresses[count] == start + count:
            count += 1
        data = bytes(code[a] for a in addresses[:count])
        tape += bytes([0x3C, count & 0xFF, start & 0xFF, start >> 8]) + data
        tape.append((sum(data) + (start & 0xFF) + (start >> 8)) & 0xFF)
        addresses = addresses[count:]
    return bytes(tape + bytes([0x78, entry & 0xFF, entry >> 8]))


def main():
    path, name = Path(sys.argv[1]), sys.argv[2]
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]{0,5}", name):
        raise SystemExit("nom de cassette : 6 lettres ou chiffres au plus")
    assembler = Assembler()
    code = assembler.build(assembler.read(path))
    if assembler.entry is None:
        raise SystemExit("END manquant")
    path.with_suffix(".cas").write_bytes(cassette(code, assembler.entry, name))
    symbols = sorted((v, n) for n, v in assembler.symbols.items() if isinstance(v, int))
    path.with_suffix(".sym").write_text("".join(f"{v:04X} {n}\n" for v, n in symbols))
    print(f"{len(code)} octets, de {min(code):04X} a {max(code):04X}, entree {assembler.entry:04X}")


if __name__ == "__main__":
    main()
