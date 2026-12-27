"""Codes Z80 connus, un par forme utilisée : python test_asm80.py"""

from asm80 import Assembler, cassette

KNOWN = """
ld a,(hl)=7E|ld (hl),a=77|ld b,5=0605|ld (hl),3=3603|ld hl,1234h=213412|ld a,(1234h)=3A3412
ld (1234h),a=323412|ld hl,(1234h)=2A3412|ld (1234h),hl=223412|ld de,(1234h)=ED5B3412
ld (1234h),de=ED533412|ld bc,(1234h)=ED4B3412|ld (1234h),sp=ED733412|ld sp,(1234h)=ED7B3412
ld sp,hl=F9|ld a,r=ED5F|ld a,(de)=1A|ld (de),a=12|ld a,(bc)=0A|ld ix,1234h=DD213412
ld a,(ix+0)=DD7E00|ld (ix+2),a=DD7702|ld (ix+1),7=DD360107|ld l,(ix+1)=DD6E01|inc (ix+1)=DD3401
bit 0,(ix+0)=DDCB0046|inc ix=DD23|add ix,de=DD19|push ix=DDE5|add hl,de=19|adc hl,de=ED5A
sbc hl,de=ED52|add a,b=80|add a,5=C605|sub b=90|sub 6=D606|and c=A1|and 3=E603|or (hl)=B6|xor h=AC
cp 10=FE0A|cp (hl)=BE|inc a=3C|dec (hl)=35|inc hl=23|dec bc=0B|srl c=CB39|sra a=CB2F|rlca=07|rra=1F
set 6,l=CBF5|res 6,l=CBB5|bit 7,a=CB7F|push bc=C5|pop af=F1|ret z=C8|ret nc=D0|call nz,1234h=C43412
jp 1234h=C33412|jp m,1234h=FA3412|jp (hl)=E9|ex de,hl=EB|ex (sp),hl=E3|exx=D9|out (0FFH),a=D3FF
in a,(0FFH)=DBFF|ldir=EDB0|ldi=EDA0|neg=ED44|daa=27|adc a,(hl)=8E|adc a,0=CE00|di=F3|cpl=2F|rst 0=C7
ld a,'A'=3E41|ld a,(1+2)*3=3E09|jr $=18FE|djnz $=10FE|jr nc,$=30FE|dec a=3D|scf=37|or a=B7
"""

for case in KNOWN.replace("\n", "|").split("|"):
    if case:
        text, expected = case.rsplit("=", 1)
        code = Assembler().assemble(" " + text)
        assert bytes(code.values()).hex().upper() == expected, (text, bytes(code.values()).hex())

labels = Assembler().assemble("ORG 5000h\nA1: jr .x\n.x: dw A1,.x\nREPT 2\n nop\nENDR\nGFX \"X......X\"")
assert bytes(labels.values()).hex() == "1800" + "0050" + "0250" + "0000" + "81"
semi = Assembler().assemble('SEMI "X..X","XX..","...X"')
assert bytes(semi.values()).hex() == "8da2"
text = "LA PORTE, LA CLEF, LA GRILLE. LA PORTE."
packed = Assembler()
code = bytes(packed.assemble(f'TXT "{text}",0').values())
def unpack(c):
    return chr(c) if c < 0x80 else "".join(map(unpack, packed.pairs[c - 0x80]))
assert len(code) < len(text) and "".join(map(unpack, code[:-1])) == text and code[-1] == 0
tape = cassette({0x5000: 1, 0x5001: 2}, 0x5000, "ab")
assert tape[256:] == b"\xA5\x55AB    \x3C\x02\x00\x50\x01\x02\x53\x78\x00\x50"
print("assembleur : tout est juste")
