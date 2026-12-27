; DERNIER RANG - jeu d'echecs original pour TRS-80 Model I, 48 Ko, Level II
;
; Fleches et ENTER, ou la case au clavier (E2 ENTER E4 ENTER).
; I : une idee. J : jouer a ma place. R : retour. T : tourner l'echiquier.
; N : niveau. S : sauver la partie sur cassette, L au titre pour la reprendre.
; BREAK : abandonner. Pendant la reflexion, J : jouer tout de suite.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/echecs/rang.asm RANG
;
; PRINCIPES
; - moteur.asm cherche le coup, sans rien savoir de l'ecran. Il appelle USERPOLL
;   toutes les 64 positions, et SHOWBM quand il trouve mieux.
; - Une case fait 6 caracteres sur 2 rangees. Une piece a deux dessins, son corps
;   et son contour ; une case claire montre le dessin en negatif.
; - OUT 254,4CH demande a Lumitram 80 un processeur rapide, IN 254 lit alors
;   l'heure. Sur une vraie machine ce port rend 255 : le temps est estime.
; - Une partie est la suite de ses coups : la cassette n'en garde pas plus. Le
;   moteur occupe la memoire de la ROM : le jeu ecrit et lit la bande lui-meme.

CLKPORT EQU 0FEH
VIDEO   EQU 3C00H
PANEL   EQU VIDEO+48        ; 16 colonnes a droite de l'echiquier
ANYKEY  EQU 387FH

; Touches, dans l'ordre de la matrice
KC      EQU 3
KD      EQU 4
KF      EQU 6
KI      EQU 9
KJ      EQU 10
KL      EQU 12
KN      EQU 14
KR      EQU 18
KS      EQU 19
KT      EQU 20
K0      EQU 32
KENTER  EQU 48
KCLEAR  EQU 49
KBREAK  EQU 50
KUP     EQU 51
KDOWN   EQU 52
KLEFT   EQU 53
KRIGHT  EQU 54
KSPACE  EQU 55
NOKEY   EQU 255

LEVELN  EQU 7
DEMO1   EQU 2400            ; attente avant la demonstration, en 1/20 s
DEMO2   EQU 400             ; puis entre deux parties de demonstration
MAXGAME EQU 316             ; demi-coups gardes en memoire

        ORG 5200H
START:  di
        ld sp,STACK
        ld hl,GV
        ld de,GV+1
        ld bc,GVLEN-1
        ld (hl),0
        ldir
        ld hl,TWAIT
        call CENTER
        call FAST
        call ENGINIT
        call SLOW
        ld a,3
        ld (LEVEL),a
        ld a,10H
        ld (HMODE),a

; ======================================================================
; PAGE DE TITRE
; ======================================================================
TITLE:  ld sp,STACK
        call SLOW
        ld hl,DEMO1
        ld (REST),hl
        xor a
        out (0FFH),a            ; une lecture abandonnee : moteur arrete
        ld (DEMO),a
        ld (FLIP),a
        ld (CURON),a
        call SCAN               ; la touche qui ramene ici ne compte pas
        ld (LASTK),a
        call CLS
        ld hl,BIGNAME
        ld de,VIDEO+2
        ld bc,60
        ldir
        ld de,VIDEO+66
        ld bc,60
        ldir
        ld hl,TITLESQ           ; le dernier rang, et un pion qui l'atteint
        ld de,VIDEO+200
        ld b,16
        ld c,1
.sq:    push bc
        push de
        ld a,(hl)
        inc hl
        push hl
        call PIECEAT
        pop hl
        pop de
        pop bc
        ld a,c
        xor 1
        ld c,a
        ld a,e
        add a,6
        ld e,a
        ld a,b
        cp 9
        jr nz,.sqn
        ld de,VIDEO+328
        ld a,c
        xor 1
        ld c,a
.sqn:   djnz .sq
        ld hl,TPAGE
        call TEXTS
.show:  ld de,VIDEO+8*64+18
        call LEVELTX
        ld a,(HMODE)
        rrca
        rrca
        rrca
        rrca
        dec a
        ld hl,TMODES
        call NTHSTR
        ld de,VIDEO+9*64+18
        call PUTS
.key:   ld hl,(REST)
        ld (IDLE),hl
        call WAITKEY
        ld hl,DEMO1
        ld (REST),hl
        cp KENTER
        jr z,NEWGAME
        cp KSPACE
        jr z,NEWGAME
        cp KN
        jr z,.up
        cp KC
        jr z,.mode
        cp KL
        jp z,LOAD
        sub K0+1
        cp LEVELN
        jr nc,.key
        ld (LEVEL),a
        jr .show
.up:    call NEXTLEV
        jr .show
.mode:  ld a,(HMODE)
        add a,10H
        cp 40H
        jr c,.m
        ld a,10H
.m:     ld (HMODE),a
        jr .show

; La machine joue contre elle-meme.
DEMOGO: ld sp,STACK
        ld a,1
        ld (DEMO),a
        ld hl,DEMO2
        ld (REST),hl
        xor a
        jr BEGIN

NEWGAME: ld a,(HMODE)
BEGIN:  ld (HUMANS),a
        cp 20H                  ; avec les noirs, on les voit en bas
        ld a,0
        jr nz,.f
        inc a
.f:     ld (FLIP),a
        ld a,14H
        ld (CUR),a
        ld hl,0
        ld (PLYN),hl
        call FAST
        call NEWTT
        call REPLAY
SHOWALL: call SLOW
        call CLS
        call DRAWALL

; ======================================================================
; UN TOUR
; ======================================================================
TURN:   ld sp,STACK
        xor a
        ld (QASK),a
        ld (CURON),a
        call FAST
        call LEGALS
        call SLOW
        call VERDICT
        or a
        jp nz,GAMEOVER
        ld a,(SIDE)
        ld b,a
        ld a,(HUMANS)
        and b
        jp z,MACHINE

; ---- Le joueur -------------------------------------------------------
HUMAN:  ld a,NOEP
        ld (SEL),a
        call DRAWBRD
        call TOPLAY
HKEY:   ld a,1
        ld (CURON),a
        xor a
        ld (PHASE20),a
        call BLINK
        ld hl,0
        ld (IDLE),hl
        call WAITKEY
        push af
        call CUROFF
        pop af
        cp KBREAK
        jp z,.quit
        ld hl,QASK
        inc (hl)
        dec (hl)
        jr z,.go
        ld (hl),0
        push af
        call TOPLAY
        pop af
.go:    cp KUP
        jr z,.up
        cp KDOWN
        jr z,.down
        cp KLEFT
        jr z,.left
        cp KRIGHT
        jr z,.right
        cp KENTER
        jp z,.enter
        cp KSPACE
        jp z,.enter
        cp KCLEAR
        jp z,HUMAN
        cp KT
        jp z,.turn
        cp KN
        jp z,.level
        cp KR
        jp z,UNDO
        cp KJ
        jp z,.mine
        cp KI
        jp z,.idea
        cp KS
        jp z,SAVE
        dec a                   ; A a H : la colonne
        cp 8
        jr c,.file
        sub K0
        cp 8
        jr nc,HKEY
        rlca                    ; 1 a 8 : le rang
        rlca
        rlca
        rlca
        ld b,a
        ld a,(CUR)
        and 7
        jr .set
.file:  ld b,a
        ld a,(CUR)
        and 70H
.set:   or b
        ld (CUR),a
        jp HKEY
.up:    ld b,10H
        jr .move
.down:  ld b,0F0H
        jr .move
.left:  ld b,0FFH
        jr .move
.right: ld b,1
.move:  ld a,(FLIP)
        or a
        ld a,b
        jr z,.nf
        neg
.nf:    ld b,a
        ld a,(CUR)
        add a,b
        and 77H
        ld (CUR),a
        jp HKEY
.turn:  ld a,(FLIP)
        xor 1
        ld (FLIP),a
        call DRAWSEL
        jp HKEY
.level: call NEXTLEV
        call LEVELPN
        jp HKEY
.quit:  ld hl,QASK
        ld a,(hl)
        or a
        jp nz,TITLE
        ld (hl),1
        call ASKQUIT
        jp HKEY
.mine:  ld a,(SIDE)             ; la machine prend ce camp, le joueur l'autre
        xor 30H
        ld (HUMANS),a
        jp TURN
.idea:  ld hl,TIDEA
        call MSG1
        call THINKING
        ld a,(STOPK)
        cp 2
        jp z,TITLE
        ld hl,(RMOVE)
        ld a,h
        and 77H
        ld (CUR),a
        call CLEAR2
        ld hl,(RMOVE)
        ld de,PANEL+12*64+1
        call PRMOVE
        call FAST
        call LEGALS
        call SLOW
        jp HKEY

.enter: ld a,(SEL)
        cp NOEP
        jr z,.pick
        ld b,a
        ld a,(CUR)
        cp b
        jp z,HUMAN              ; la meme case : on repose
        ld c,a
        call FINDMV
        jr z,.found
.pick:  ld a,(CUR)              ; une piece a soi, qui peut bouger
        ld b,a
        ld c,NOEP
        call FINDMV
        jr nz,.wrong
        ld a,(CUR)
        ld (SEL),a
        call DRAWSEL
        call CLICK
        jp HKEY
.wrong: call BUZZ
        jp HKEY
.found: ld a,l                  ; promotion ?
        and 88H
        jr nz,.promo
        ld a,(SEL)
        ld e,a
        ld d,BRD/256
        ld a,(de)
        and 7
        dec a
        jr nz,.play
        ld a,l
        and 70H
        jr z,.promo
        cp 70H
        jr nz,.play
.promo: ld hl,TPROMO
        call MSG1
        ld hl,TPROMO2
        call MSG2
.pk:    call WAITKEY
        ld b,0
        cp KD
        jr z,.pgot
        ld b,80H
        cp KT
        jr z,.pgot
        ld b,88H
        cp KF
        jr z,.pgot
        ld b,8
        cp KC
        jr z,.pgot
        cp KBREAK
        jp z,HUMAN
        cp KCLEAR
        jp z,HUMAN
        jr .pk
.pgot:  ld a,(CUR)
        or b
        ld l,a
        ld a,(SEL)
        ld h,a
.play:  push hl
        call DRAWBRD
        call CLEAR2
        pop hl
        call NOTEMV
        call CLICK
        jp TURN

; Reprend le dernier coup du joueur.
UNDO:   ld hl,(PLYN)
        ld a,h
        or l
        jr nz,.l
        call BUZZ
        jp TURN
.l:     dec hl
        ld (PLYN),hl
        ld a,h
        or l
        jr z,.go
        ld a,10H
        bit 0,l
        jr z,.w
        ld a,20H
.w:     ld b,a
        ld a,(HUMANS)
        and b
        jr z,.l
.go:    call FAST
        call REPLAY
        call SLOW
        call DRAWALL
        jp TURN

; ---- La machine ------------------------------------------------------
MACHINE: call TOPLAY
        call BOOK
        jr nz,.play
        call THINKING
        ld a,(STOPK)
        cp 2
        jp z,TITLE
        call FAST               ; repart d'une position saine, coup verifie
        ld hl,(RMOVE)
        push hl
        call REPLAY
        call LEGALS
        call SLOW
        pop de
        call ISLEGAL
        jr z,.ok
        ld de,(LEG)
.ok:    ex de,hl
.play:  call SHOWMV
        jp TURN

; Reflechit au niveau choisi. RMOVE, et STOPK : 2 si on abandonne.
THINKING: call CLEAR2
        ld a,(LEVEL)
        ld b,a
        ld a,(DEMO)
        or a
        jr z,.lev
        ld b,2
.lev:   ld a,b
        add a,a
        add a,b
        ld e,a
        ld d,0
        ld hl,LEVELS
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ld (LIMIT),de
        ld (MAXD),a
        xor a
        ld (STOPK),a
        ld (SECS),a
        ld h,a
        ld l,10
        ld (NEXTT),hl
        inc a
        ld (HELD),a
        call FAST
        call THINK
        jp SLOW

; Appele par le moteur : touches et secondes.
USERPOLL: ld hl,(ELAPSED)
        ld de,(NEXTT)
        or a
        sbc hl,de
        jr c,.keys
        ex de,hl
        ld de,10
        add hl,de
        ld (NEXTT),hl
        ld hl,SECS
        inc (hl)
        call SHOWSEC
.keys:  ld a,(ANYKEY)
        or a
        jr nz,.down
        ld (HELD),a
        ret
.down:  ld a,(DEMO)
        or a
        jr nz,.stop
        ld a,(HELD)
        or a
        ret nz
        inc a
        ld (HELD),a
        call SCAN
        cp KBREAK
        jr z,.break
        cp KJ
        jr z,.now
        cp KENTER
        jr z,.now
        cp KSPACE
        ret nz
.now:   ld a,(RMOVE+1)          ; a1 est la case 0 : voir les deux octets
        ld hl,RMOVE
        or (hl)
        ret z
        ld a,1
        jr .set
.break: ld hl,QASK
        ld a,(hl)
        or a
        jr nz,.stop
        ld (hl),1
        jp ASKQUIT
.stop:  ld a,2
.set:   ld (STOPK),a
        ld a,1
        ld (ABORT),a
        ret

; Appele par le moteur quand il trouve mieux.
SHOWBM: ld hl,(RMOVE)
        ld de,PANEL+12*64+1
        call PRMOVE
        inc de
        ld hl,(RSCORE)
        call PRSCORE
SHOWSEC: ld de,PANEL+13*64+1
        ld hl,TDEPTH
        call PUTS
        ld a,(IDEPTH)
        call PRBYTE
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld a,(SECS)
        call PRBYTE
        ld hl,TSEC
        jp PUTS

; ---- Fin de partie ---------------------------------------------------
GAMEOVER: ld (OVER),a
        ld hl,TMATE
        dec a
        jr z,.t
        ld hl,TDRAW
.t:     call MSG1
        ld a,(OVER)
        ld hl,TWHY
        sub 2
        jr nc,.why
        ld a,(HUMANS)           ; mat : qui a gagne ?
        ld b,a
        ld a,(SIDE)
        ld c,a
        ld a,b
        cp 10H
        jr z,.one
        cp 20H
        jr z,.one
        ld a,c                  ; ni l'un ni l'autre : la couleur
        rrca
        rrca
        rrca
        rrca
        dec a
        jr .win
.one:   ld a,b
        and c
        ld a,2
        jr z,.win
        inc a
.win:   ld hl,TWIN
.why:   call NTHSTR
        call MSG2
        call CHIME
.k:     ld hl,(REST)
        ld a,(DEMO)
        or a
        jr nz,.dt
        ld hl,DEMO1
.dt:    ld (IDLE),hl
        call WAITKEY
        cp KR
        jr z,.back
        cp KT
        jr z,.turn
        cp KENTER
        jp z,TITLE
        cp KSPACE
        jp z,TITLE
        cp KBREAK
        jp z,TITLE
        ld a,(DEMO)
        or a
        jp nz,TITLE
        jr .k
.turn:  ld a,(FLIP)
        xor 1
        ld (FLIP),a
        call DRAWBRD
        jr .k
.back:  ld a,(DEMO)
        or a
        jp nz,TITLE
        jp UNDO

; A : 0 on joue, 1 mat, 2 pat, 3 repetition, 4 cinquante coups, 5 materiel,
; 6 partie trop longue.
VERDICT: ld a,(NLEG)
        or a
        jr nz,.some
        ld a,(RCHK)
        xor 1
        inc a
        ret
.some:  ld a,(FIFTY)
        cp 100
        ld a,4
        ret nc
        ld hl,(PLYN)
        ld de,MAXGAME
        or a
        sbc hl,de
        ld a,6
        ret nc
        ld a,(PHASE)            ; plus de pion, au plus une piece mineure
        cp 2
        jr nc,.rep
        ld hl,PFILE
        ld b,16
        xor a
.pf:    or (hl)
        inc hl
        djnz .pf
        ld a,5
        ret z
.rep:   ld hl,HMEM              ; combien de fois cette position ?
        ld c,0
.h:     ld de,(HPTR)
        ld a,l
        cp e
        jr nz,.cmp
        ld a,h
        cp d
        jr z,.count
.cmp:   ld de,HASH
        ld b,4
        push hl
.b:     ld a,(de)
        cp (hl)
        jr nz,.no
        inc hl
        inc de
        djnz .b
        inc c
.no:    pop hl
        ld de,4
        add hl,de
        jr .h
.count: ld a,c
        cp 3
        ld a,3
        ret nc
        xor a
        ret

; ======================================================================
; LA PARTIE
; ======================================================================
; Rejoue PLYN demi-coups depuis le debut.
REPLAY: ld hl,BRD
        ld de,BRD+1
        ld bc,127
        ld (hl),0
        ldir
        ld hl,FIRST
        ld de,BRD
        ld b,8
.sq:    ld a,(hl)
        inc hl
        ld (de),a               ; pieces blanches, pions, pions, pieces noires
        or 20H
        xor 10H
        set 6,e
        set 5,e
        set 4,e
        ld (de),a
        ld a,11H
        res 6,e
        res 5,e
        ld (de),a
        ld a,21H
        set 6,e
        set 5,e
        res 4,e
        ld (de),a
        res 6,e
        res 5,e
        inc e
        djnz .sq
        ld a,10H
        ld (SIDE),a
        ld a,15
        ld (CASTLE),a
        ld a,NOEP
        ld (EP),a
        xor a
        ld (FIFTY),a
        ld (PLY),a
        call SETUP
        ld hl,HMEM
        ld (HPTR),hl
        call PUSHH
        ld hl,GLIST
        ld bc,(PLYN)
.m:     ld a,b
        or c
        ret z
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push bc
        ex de,hl
        call DOMOVE
        pop bc
        pop hl
        dec bc
        jr .m

; Joue le coup HL (L arrivee, H depart) sur l'echiquier.
DOMOVE: ld (MVT),hl
        ld ix,FRAMES
        call MAKE
        ld a,(FIFTY)            ; rien d'anterieur ne peut plus revenir
        or a
        jr nz,.p
        ld hl,HMEM
        ld (HPTR),hl
.p:     jp PUSHH

; Joue HL, coup de la machine, en faisant clignoter depart et arrivee.
SHOWMV: push hl
        ld a,h
        ld b,6
.fl:    push bc
        push af
        ld hl,FRAME
        call FLASH
        pop af
        pop bc
        djnz .fl
        pop hl
        push hl
        call NOTEMV
        pop hl
        ld a,l
        and 77H
        ld b,4
.fl2:   push bc
        push af
        ld hl,FRAME
        call FLASH
        pop af
        pop bc
        djnz .fl2
        ret

; Un clignotement. Pendant la demonstration, une touche rend le titre.
FLASH:  call XORSQ
        call CLICK
        ld bc,80
        call MS
        ld a,(DEMO)
        or a
        ret z
        ld a,(ANYKEY)
        or a
        ret z
        jp TITLE

; Joue le coup HL, le note et refait l'image.
NOTEMV: ex de,hl
        ld hl,(PLYN)
        add hl,hl
        ld bc,GLIST
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,(PLYN)
        inc hl
        ld (PLYN),hl
        ex de,hl
        call DOMOVE
        call DRAWBRD
        jp MOVES

; Tous les coups legaux dans LEG, NLEG leur nombre. RCHK : echec.
LEGALS: ld ix,FRAMES
        ld hl,LISTS
        ld (ix+FLPTR),l
        ld (ix+FLPTR+1),h
        ld (ix+FLEND),l
        ld (ix+FLEND+1),h
        ld (ix+FCURS),255
        ld a,(SIDE)
        call CHECKED
        ld a,0
        rla
        ld (RCHK),a
        ld (ix+FCHK),a
        call GENCAP
        call GENQUI
        ld hl,LEG
        ld (LEGP),hl
        xor a
        ld (NLEG),a
.l:     call PICK
        ret z
        call MAKE
        call ILLEGAL
        push af
        call UNMAKE
        pop af
        jr c,.l
        ld de,(MVT)
        ld hl,(LEGP)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (LEGP),hl
        ld hl,NLEG
        inc (hl)
        jr .l

; Z si DE est un coup legal.
ISLEGAL: ld a,(NLEG)
        ld b,a
        ld hl,LEG
.l:     ld a,(hl)
        inc hl
        cp e
        ld a,(hl)
        inc hl
        jr nz,.n
        cp d
        ret z
.n:     djnz .l
        ret                     ; NZ : DJNZ garde les indicateurs

; Z et HL = coup legal de B vers C (n'importe ou si C = NOEP).
FINDMV: ld a,(NLEG)
        or a
        jr z,.no
        ld hl,LEG
        ld d,a
.l:     ld a,(hl)
        inc hl
        and 77H
        cp c
        jr z,.to
        ld a,c
        cp NOEP
        jr nz,.n
.to:    ld a,(hl)
        cp b
        jr z,.yes
.n:     inc hl
        dec d
        jr nz,.l
.no:    or 1
        ret
.yes:   ld d,(hl)
        dec hl
        ld e,(hl)
        ex de,hl
        ret

; Coup d'une ouverture connue : NZ et HL. Chaque ligne reprend le debut de la
; precedente : nombre de demi-coups repris, puis coups, puis 255.
BOOK:   ld hl,(PLYN)
        ld a,h
        or a
        jr nz,.none
        ld a,l
        cp BOOKMAX
        jr nc,.none
        xor a
        ld (BFOUND),a
        ld hl,LINES
.line:  ld a,(hl)
        inc hl
        cp 255
        jr z,.done
        add a,a
        add a,LINE&255
        ld e,a
        ld d,LINE/256
.copy:  ld a,(hl)
        inc hl
        cp 255
        jr z,.full
        ld (de),a
        inc de
        jr .copy
.full:  push hl
        ld hl,(PLYN)            ; assez longue ?
        add hl,hl
        ld bc,LINE
        add hl,bc
        ld a,l
        cp e
        jr nc,.next
        ld c,l                  ; C fin de ce qui doit etre pareil
        ld hl,GLIST
        ld de,LINE
.cmp:   ld a,e
        cp c
        jr z,.same
        ld a,(de)
        cp (hl)
        jr nz,.next
        inc hl
        inc de
        jr .cmp
.same:  ld hl,BFOUND            ; une chance sur n de remplacer le choix
        inc (hl)
        ld b,(hl)
        push de
        call RND
.mod:   sub b
        jr nc,.mod
        add a,b
        pop de
        or a
        jr nz,.next
        ex de,hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (BMOVE),de
.next:  pop hl
        jr .line
.done:  ld hl,(BMOVE)
        ld a,(BFOUND)
        or a
        ret
.none:  xor a
        ret

; ======================================================================
; LA CASSETTE
; ======================================================================
; Bande a 500 bauds, comme la ROM : amorce de zeros, A5, puis TMAGIC (PARTIE et
; six lettres pour le jeu), LEVEL a FLIP, PLYN, les coups et la somme.
HEADLEN EQU 12+5+2

SAVE:   ld hl,TSAVE
        call MSG1
        ld hl,TREC
        call MSG2
        call WAITKEY
        cp KENTER
        jp nz,HUMAN
        ld hl,TWRITE
        call MSG2
        ld de,0
        ld b,d
.lead:  call WBYTE
        djnz .lead
        ld e,0A5H
        call WBYTE
        ld hl,TMAGIC
        ld c,12
        call WBLOCK
        ld hl,LEVEL
        ld c,5
        call WBLOCK
        ld hl,PLYN
        ld c,2
        call WBLOCK
        ld hl,(PLYN)
        add hl,hl
        ld b,h
        ld c,l
        ld hl,GLIST
        call WBLOCK
        ld e,d
        call WBYTE
        xor a
        out (0FFH),a
        call TOPLAY
        ld hl,TSAVED
        ld de,PANEL+13*64
        call MSGPUT
        jp HKEY

; BC octets depuis HL, ajoutes a la somme D. Rend BC nul.
WBLOCK: ld a,b
        or c
        ret z
        ld e,(hl)
        inc hl
        dec bc
        call SUM
        call WBYTE
        jr WBLOCK

; Octet E ajoute a la somme D.
SUM:    ld a,d
        rlca
        add a,e
        ld d,a
        ret

; Ecrit E, garde tout sauf A. Une impulsion par bit, une autre 1 ms apres si
; le bit vaut 1.
WBYTE:  push bc
        ld c,8
.bit:   call PULSE
        rlc e
        ld b,133
        jr nc,.zero
        call PULSE
        ld b,1
.zero:  djnz .zero
        dec c
        jr nz,.bit
        pop bc
        ret

; Une impulsion et sa suite : 1 ms. Le bit 2 fait tourner le moteur.
PULSE:  ld a,5
        out (0FFH),a
        ld b,11
.h:     djnz .h
        ld a,6
        out (0FFH),a
        ld b,11
.l:     djnz .l
        ld a,4
        out (0FFH),a
        ld b,106
.w:     djnz .w
        ret

; Reprend une partie. Chaque coup est verifie : une bande abimee est refusee.
LOAD:   ld hl,TLOAD
        call CENTER
        ld hl,TQUIT
        ld de,VIDEO+9*64+20
        call PUTS
        ld a,4
        out (0FFH),a
        ld de,0
.sync:  call RBIT
        ld a,e
        cp 0A5H
        jr nz,.sync
        ld (VIDEO+63),a         ; un signe : la bande est lue
        ld hl,LINE
        ld bc,HEADLEN
        call RBLOCK
        push de
        ld hl,LINE
        ld de,TMAGIC
        ld b,12
.name:  ld a,(de)
        cp (hl)
        jp nz,.bad
        inc de
        inc hl
        djnz .name
        pop de
        ld a,(hl)               ; niveau
        cp LEVELN
        jp nc,.bad
        ld bc,(LINE+17)
        ld hl,MAXGAME
        sbc hl,bc               ; retenue mise par CP : moins de MAXGAME coups
        jp c,.bad
        sla c
        rl b
        ld hl,GLIST
        call RBLOCK
        call RBYTE
        xor a
        out (0FFH),a
        ld a,d
        cp e
        jp nz,.bad

        ld hl,0
        ld (PLYN),hl
        call FAST
        call NEWTT
        call REPLAY
.next:  ld hl,(PLYN)
        ld de,(LINE+17)
        or a
        sbc hl,de
        jr z,.done
        call LEGALS
        call VERDICT
        or a
        jp nz,.bad
        ld hl,(PLYN)
        add hl,hl
        ld de,GLIST
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        call ISLEGAL
        jp nz,.bad
        ex de,hl
        call DOMOVE
        ld hl,(PLYN)
        inc hl
        ld (PLYN),hl
        jr .next
.done:  ld a,(LINE+12)
        ld (LEVEL),a
        ld a,(LINE+14)
        and 30H
        ld (HUMANS),a
        ld a,(LINE+16)
        and 1
        ld (FLIP),a
        ld a,14H
        ld (CUR),a
        jp SHOWALL
.bad:   xor a
        out (0FFH),a
        call SLOW
        ld hl,TBAD
        call CENTER
        call BUZZ
        ld hl,DEMO1
        ld (IDLE),hl
        call WAITKEY
        jp TITLE

; BC octets lus en HL, ajoutes a la somme D. Rend BC nul.
RBLOCK: ld a,b
        or c
        ret z
        call RBYTE
        ld (hl),e
        inc hl
        dec bc
        call SUM
        jr RBLOCK

; Lit E, garde tout sauf A.
RBYTE:  push bc
        ld c,8
.bit:   call RBIT
        dec c
        jr nz,.bit
        pop bc
        ret

; Attend une impulsion et fait entrer le bit suivant dans E. BREAK abandonne.
RBIT:   ld a,(3840H)
        and 4
        jp nz,TITLE
        in a,(0FFH)
        rla
        jr nc,RBIT
        ld b,65
.p:     djnz .p
        ld a,4                  ; oublie l'impulsion d'horloge
        out (0FFH),a
        ld b,118
.d:     djnz .d
        in a,(0FFH)
        rla
        rl e
        ld a,4
        out (0FFH),a
        ret

; ======================================================================
; L'ECRAN
; ======================================================================
CLS:    ld hl,VIDEO
        ld de,VIDEO+1
        ld bc,1023
        ld (hl),' '
        ldir
        ret

DRAWALL: ld hl,TNAME
        ld de,PANEL
        call PUTS
        ld hl,PANEL+65
        ld b,15
.l:     ld (hl),8CH
        inc hl
        djnz .l
        ld hl,THELP1
        ld de,PANEL+14*64
        call PUTS
        ld hl,THELP2
        ld de,PANEL+15*64
        call PUTS
        call LEVELPN
        call MOVES
        call CLEAR2
DRAWBRD: xor a
.l:     push af
        call DRAWSQ
        pop af
        inc a
        bit 3,a
        jr z,.l
        add a,8
        jp p,.l
        ret

; L'echiquier, la piece choisie et ses arrivees.
DRAWSEL: call DRAWBRD
        ld a,(SEL)
        cp NOEP
        ret z
        ld hl,FRAME
        call XORSQ
        ld a,(NLEG)
        ld b,a
        ld hl,LEG
        ld c,255
.l:     ld e,(hl)
        inc hl
        ld a,(SEL)
        cp (hl)
        inc hl
        jr nz,.n
        ld a,e
        and 77H
        cp c                    ; quatre promotions : un seul point
        jr z,.n
        ld c,a
        push hl
        push bc
        ld hl,DOT
        call XORSQ
        pop bc
        pop hl
.n:     djnz .l
        ret

; Case A sur l'ecran.
DRAWSQ: ld c,a
        call SQADDR
        ld a,c
        rrca
        rrca
        rrca
        rrca
        xor c
        and 1                   ; 1 : case claire
        ld h,BRD/256
        ld l,c
        ld c,a
        ld a,(hl)
; Piece A, case C claire (1) ou sombre (0), a l'adresse DE.
PIECEAT: ld b,0
        bit 0,c
        jr z,.dark
        ld b,3FH
.dark:  or a
        jr z,.empty
        ld l,a
        and 7
        dec a
        rlca
        rlca
        rlca                    ; type x 24
        ld h,a
        add a,a
        add a,h
        ld h,a
        ld a,l
        rlca                    ; noir : bit 6
        rlca
        rlca                    ; noir : bit 0
        xor c                   ; contour : blanc sur clair, noir sur sombre
        and 1
        ld a,h
        jr z,.solid
        add a,12
.solid: ld hl,GLYPHS
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    call .row
        ld a,e
        add a,58
        ld e,a
        jr nc,.row
        inc d
.row:   ld c,6
.c:     ld a,(hl)
        xor b
        ld (de),a
        inc hl
        inc de
        dec c
        jr nz,.c
        ret
.empty: ld a,b
        or 80H
        call .fill
        ld l,a
        ld a,e
        add a,58
        ld e,a
        ld a,l
        jr nc,.fill
        inc d
.fill:  ld c,6
.f:     ld (de),a
        inc de
        dec c
        jr nz,.f
        ret

; DE = adresse de la case A.
SQADDR: ld l,a
        ld a,(FLIP)
        or a
        ld a,l
        jr z,.n
        xor 77H
.n:     ld l,a
        and 7
        ld e,a
        add a,a
        add a,e
        add a,a
        ld e,a
        ld a,l
        and 70H
        xor 70H
        rlca
        rlca
        rlca
        ld d,a
        and 80H
        or e
        ld e,a
        ld a,d
        and 3
        add a,VIDEO/256
        ld d,a
        ret

; Inverse sur la case A les points du masque HL.
XORSQ:  push hl
        call SQADDR
        pop hl
        call .row
        ld a,e
        add a,58
        ld e,a
        jr nc,.row
        inc d
.row:   ld b,6
.c:     ld a,(de)
        xor (hl)
        ld (de),a
        inc hl
        inc de
        djnz .c
        ret

; Le curseur clignote.
BLINK:  ld a,(CURON)
        or a
        ret z
        ld a,(CURPH)
        xor 1
        ld (CURPH),a
CURXOR: ld a,(CUR)
        ld hl,FRAME
        jr XORSQ
CUROFF: xor a
        ld (CURON),a
        ld hl,CURPH
        cp (hl)
        ret z
        ld (hl),a
        jr CURXOR

LEVELPN: ld de,PANEL+2*64+1
LEVELTX: ld a,(LEVEL)
        push de
        ld hl,TLEVELS
        call NTHSTR
        pop de
        jp PUTS

NEXTLEV: ld a,(LEVEL)
        inc a
        cp LEVELN
        jr c,.s
        xor a
.s:     ld (LEVEL),a
        ret

; Les six derniers coups.
MOVES:  ld hl,(PLYN)
        inc hl
        srl h
        rr l                    ; coups entames
        ld de,6
        or a
        sbc hl,de
        jr nc,.from
        ld hl,0
.from:  ld c,l                  ; C coup, depuis 0
        ld de,PANEL+4*64
        ld b,6
.l:     push bc
        push de
        ld h,0
        ld l,c
        add hl,hl
        push hl
        ld de,(PLYN)
        or a
        sbc hl,de
        pop hl
        pop de
        push de
        push af
        push hl
        ld hl,TBLANK
        call PUTS
        pop hl
        pop af
        pop de
        push de
        jr nc,.n
        push hl
        ld a,c
        inc a
        call PRNO
        pop hl
        push hl
        call .one
        pop hl
        inc hl
        push de
        push hl
        ld de,(PLYN)
        or a
        sbc hl,de
        pop hl
        pop de
        inc de
        call c,.one

.n:     pop hl
        ld de,64
        add hl,de
        ex de,hl
        pop bc
        inc c
        djnz .l
        ret
.one:   push de                 ; demi-coup HL
        add hl,hl
        ld de,GLIST
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        pop de
        jp PRMOVE

; Qui joue, et l'echec.
TOPLAY: ld a,(SIDE)
        cp 10H
        ld hl,TWHITE
        jr z,.w
        ld hl,TBLACK
.w:     call MSG1
        call CLEAR2
        ld a,(SIDE)             ; au joueur seulement
        ld hl,HUMANS
        and (hl)
        ld hl,TSAVER
        ld de,PANEL+13*64
        call nz,PUTS
        ld a,(RCHK)
        or a
        ret z
        ld hl,TCHECK
        jr MSG2
CLEAR2: ld hl,TBLANK
        ld de,PANEL+13*64
        call PUTS
        ld hl,TBLANK
        ld de,PANEL+12*64
        jr PUTS
MSG2:   ld de,PANEL+12*64
        jr MSGPUT
ASKQUIT: ld hl,TQUIT
MSG1:   ld de,PANEL+11*64
MSGPUT: push hl                 ; efface la ligne, puis ecrit
        push de
        ld hl,TBLANK
        call PUTS
        pop de
        pop hl
        inc de
PUTS:   ld a,(hl)
        inc hl
        or a
        ret z
        ld (de),a
        inc de
        jr PUTS
; Suite de textes : HL adresse d'ecran (mot), texte, 0 ; mot nul a la fin.
TEXTS:  ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or a
        ret z
        call PUTS
        jr TEXTS
; HL = texte numero A de la suite HL.
NTHSTR: or a
        ret z
        ld b,a
.l:     ld a,(hl)
        inc hl
        or a
        jr nz,.l
        djnz .l
        ret
CENTER: push hl
        call CLS
        pop hl
        ld de,VIDEO+7*64+20
        jr PUTS

; Coup HL en DE : E2-E4.
PRMOVE: ld a,h
        call .sq
        ld a,'-'
        ld (de),a
        inc de
        ld a,l
.sq:    ld c,a
        and 7
        add a,'A'
        ld (de),a
        inc de
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and 7
        add a,'1'
        ld (de),a
        inc de
        ret

; Numero A sur 4 places : a droite, puis un blanc.
PRNO:   ld b,2
        ld c,100
        call .d
        ld c,10
        call .d
        add a,'0'
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
        ret
.d:     ld h,255
.s:     inc h
        sub c
        jr nc,.s
        add a,c
        ld l,a
        ld a,h
        or a
        jr nz,.nz
        bit 0,b
        jr nz,.nz
        ld a,' '-'0'
        jr .put
.nz:    ld b,1
.put:   add a,'0'
        ld (de),a
        inc de
        ld a,l
        ret

; Octet A, sans zeros devant.
PRBYTE: ld l,a
        ld h,0
        ld b,0
        ld c,100
        call .d
        ld c,10
        call .d
        ld a,l
        add a,'0'
        ld (de),a
        inc de
        ret
.d:     ld h,'0'-1
        ld a,l
.s:     inc h
        sub c
        jr nc,.s
        add a,c
        ld l,a
        ld a,h
        cp '0'
        jr nz,.p
        inc b
        dec b
        ret z
.p:     ld (de),a
        inc de
        inc b
        ret

; Score HL : +1.2, ou MAT 3.
PRSCORE: ld a,'+'
        bit 7,h
        jr z,.pos
        call NEGHL
        ld a,'-'
.pos:   ld (de),a
        inc de
        push hl
        ld bc,MATED
        or a
        sbc hl,bc
        pop hl
        jr nc,.mate
        ld b,255                ; centaines : pions
        ld a,b
.h:     inc a
        ld bc,100
        or a
        sbc hl,bc
        jr nc,.h
        add hl,bc
        push hl
        call PRBYTE
        ld a,'.'
        ld (de),a
        inc de
        pop hl
        ld a,l
        ld b,'0'-1
.t:     inc b
        sub 10
        jr nc,.t
        ld a,b
        ld (de),a
        inc de
.pad:   ld hl,T3BL
        jp PUTS
.mate:  ex de,hl
        push hl
        ld hl,MATE+1
        or a
        sbc hl,de
        srl h
        rr l
        ld a,l
        pop de
        ld hl,TMAT
        push af
        call PUTS
        pop af
        call PRBYTE
        ld hl,T3BL+2            ; un seul blanc : la ligne est pleine
        jp PUTS

; ======================================================================
; CLAVIER, TEMPS, SON
; ======================================================================
FAST:   ld a,4CH
        out (CLKPORT),a
        ret
SLOW:   xor a
        out (CLKPORT),a
        ret

; A = touche enfoncee, ou NOKEY.
SCAN:   ld hl,3801H
        ld b,0
.r:     ld a,(hl)
        or a
        jr nz,.hit
        ld a,b
        add a,8
        ld b,a
        sla l
        jp p,.r
        ld a,NOKEY
        ret
.hit:   rra
        jr c,.got
        inc b
        jr .hit
.got:   ld a,b
        ret

; Touche nouvelle, ou fleche tenue ; sinon NOKEY.
GETKEY: ld hl,(SEED)
        inc hl
        ld (SEED),hl
        call SCAN
        ld hl,LASTK
        cp (hl)
        jr z,.same
        ld (hl),a
        inc hl
        ld (hl),70              ; avant la premiere repetition
        push af
        ld bc,15                ; rebonds du contact
        call MS
        pop af
        ret
.same:  cp KUP
        jr c,.no
        cp KRIGHT+1
        jr nc,.no
        inc hl
        dec (hl)
        jr nz,.no
        ld (hl),20
        ret
.no:    ld a,NOKEY
        ret

; Attend une touche. IDLE (1/20 s, 0 : jamais) mene a la demonstration.
WAITKEY: ld a,(PHASE20)
        inc a
        cp 5
        jr c,.p
        call BLINK
        xor a
.p:     ld (PHASE20),a
        ld b,10
.i:     push bc
        call GETKEY
        pop bc
        cp NOKEY
        ret nz
        push bc
        ld bc,5
        call MS
        pop bc
        djnz .i
        ld hl,(IDLE)
        ld a,h
        or l
        jr z,WAITKEY
        dec hl
        ld (IDLE),hl
        ld a,h
        or l
        jr nz,WAITKEY
        jp DEMOGO

; BC millisecondes a 1,77 MHz.
MS:     ld a,108
.l:     dec a
        jr nz,.l
        dec bc
        ld a,b
        or c
        jr nz,MS
        ret

RND:    ld hl,(SEED)
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,12345
        add hl,de
        ld (SEED),hl
        ld a,h
        xor l
        ret

; B periodes, C demi-periode.
TONE:   ld a,1
        out (0FFH),a
        ld a,c
.a:     dec a
        jr nz,.a
        ld a,2
        out (0FFH),a
        ld a,c
.b:     dec a
        jr nz,.b
        djnz TONE
        xor a
        out (0FFH),a
        ret
CLICK:  ld bc,1428H
        jr TONE
BUZZ:   ld bc,18C8H
        jr TONE
CHIME:  ld bc,5050H
        call TONE
        ld bc,6440H
        call TONE
        ld bc,0A035H
        jr TONE

; ======================================================================
; TEXTES ET DESSINS
; ======================================================================
; Limite en dixiemes de seconde, profondeur maximale.
LEVELS: DW 20
        DB 1
        DW 20
        DB 3
        DW 20
        DB 30
        DW 50
        DB 30
        DW 150
        DB 30
        DW 300
        DB 30
        DW 600
        DB 30
TLEVELS: DB "NIVEAU 1 FACILE",0
        DB "NIVEAU 2 MOYEN ",0
        DB "NIVEAU 3   2 S ",0
        DB "NIVEAU 4   5 S ",0
        DB "NIVEAU 5  15 S ",0
        DB "NIVEAU 6  30 S ",0
        DB "NIVEAU 7  60 S ",0
TMODES: DB "VOUS AVEZ LES BLANCS",0
        DB "VOUS AVEZ LES NOIRS ",0
        DB "DEUX JOUEURS        ",0
TPAGE:  DW VIDEO+8*64+8
        DB "1 A 7",0
        DW VIDEO+9*64+8
        DB "C",0
        DW VIDEO+10*64+8
        DB "ENTER     COMMENCER",0
        DW VIDEO+11*64+8
        DB "L         REPRENDRE UNE PARTIE SUR CASSETTE",0
        DW VIDEO+13*64+2
        DB "FLECHES ET ENTER, OU LA CASE AU CLAVIER : E2 ENTER E4 ENTER",0
        DW VIDEO+14*64+2
        DB "I IDEE   J JOUER A MA PLACE   R RETOUR   T TOURNER",0
        DW VIDEO+15*64+2
        DB "N NIVEAU   S SAUVER SUR CASSETTE   BREAK ABANDONNER",0
        DW 0
TNAME:  DB "  DERNIER RANG",0
TWAIT:  DB "UN INSTANT, SVP",0
THELP1: DB " IDEE  RETOUR ",0
THELP2: DB " JOUER TOURNER",0
TSAVER: DB " SAUVER",0
TSAVE:  DB "SAUVER SUR K7",0
TREC:   DB "REC PUIS ENTER",0
TWRITE: DB "ECRITURE",0
TSAVED: DB "ENVOYEE SUR K7",0
TLOAD:  DB "METTRE LA CASSETTE, PUIS PLAY",0
TBAD:   DB "CASSETTE ILLISIBLE",0
TMAGIC: DB "PARTIERANG  "
TWHITE: DB "AUX BLANCS",0
TBLACK: DB "AUX NOIRS",0
TCHECK: DB "ECHEC AU ROI",0
TQUIT:  DB "BREAK : QUITTER",0
TIDEA:  DB "UNE IDEE",0
TPROMO: DB "DAME TOUR",0
TPROMO2: DB "FOU CAVALIER ?",0
TMATE:  DB "ECHEC ET MAT",0
TDRAW:  DB "PARTIE NULLE",0
TWIN:   DB "NOIRS GAGNANTS",0
        DB "BLANCS GAGNANTS",0
        DB "VOUS GAGNEZ",0
        DB "JE GAGNE",0
TWHY:   DB "PAT",0
        DB "TROIS FOIS",0
        DB "50 COUPS",0
        DB "MATERIEL",0
        DB "TROP LONGUE",0
TDEPTH: DB "PROF ",0
TSEC:   DB " S  ",0
TMAT:   DB "MAT ",0
TBLANK: DB "                ",0
T3BL:   DB "   ",0

FRAME:  DB 17H,3,3,3,3,2BH,35H,30H,30H,30H,30H,3AH
DOT:    DB 0,0,30H,30H,0,0,0,0,3,3,0,0
FIRST:  DB 14H,12H,13H,15H,16H,13H,12H,14H
TITLESQ: DB 24H,22H,23H,0,26H,23H,22H,24H
        DB 21H,21H,21H,11H,21H,21H,21H,21H

        INCLUDE titre.asm
        INCLUDE pieces.asm
        INCLUDE ouvertures.asm
        INCLUDE moteur.asm
        INCLUDE memoire.asm

; Variables du jeu
GV      EQU 8F00H
LINE    EQU GV              ; ouverture en cours de lecture
SEED    EQU GV+80
LEVEL   EQU GV+82
HMODE   EQU GV+83
HUMANS  EQU GV+84           ; camps tenus par des joueurs
DEMO    EQU GV+85
FLIP    EQU GV+86
CUR     EQU GV+87
SEL     EQU GV+88
CURON   EQU GV+89
CURPH   EQU GV+90
REST    EQU GV+91
IDLE    EQU GV+93
LASTK   EQU GV+95           ; et compteur de repetition
PHASE20 EQU GV+97
PLYN    EQU GV+98
NLEG    EQU GV+100
LEGP    EQU GV+101
QASK    EQU GV+103
STOPK   EQU GV+104
HELD    EQU GV+105
SECS    EQU GV+106
NEXTT   EQU GV+107
OVER    EQU GV+109
BFOUND  EQU GV+110
BMOVE   EQU GV+111
GVLEN   EQU 113
LEG     EQU LISTS+800H      ; coups legaux du joueur
GLIST   EQU 4D80H           ; la partie : arrivee, depart
        END START
