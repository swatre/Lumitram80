; Moteur seul, pour le banc d'essai.
CLKPORT EQU 0FEH
        ORG 5200H
START:  jp ENGINIT
USERPOLL: ret
SHOWBM: ret
        INCLUDE moteur.asm
        INCLUDE memoire.asm
        END START
