; DU TAC AU TAC - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Une balle, deux raquettes, un filet, comme sur les bornes des annees 70.
; Le joueur est a gauche, la machine a droite. Elle a neuf niveaux, et donne
; son avis entre deux points. Le premier a onze points gagne le match.
; Haut, bas : raquette. P : pause. BREAK : fin. Sans joueur, la machine joue
; contre elle-meme au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/tac/tac.asm TAC
;
; PRINCIPES
; - 60 images par seconde. Positions et vitesses en 256es de point ; un point
;   de l'ecran est deux fois plus haut que large.
; - BUF garde le fond (filet, score, raquettes) sans la balle. Seules les cases
;   qui changent sont ecrites a l'ecran, une seule fois chacune : rien ne
;   clignote.
; - La pente de la balle ne depend que de l'endroit touche sur la raquette ;
;   sa vitesse, que du nombre de coups. La machine prevoit donc le point de
;   chute par une seule multiplication, puis se trompe selon son niveau.
; - La macro TICK, semee a intervalles a peu pres egaux, fait avancer l'onde
;   sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; rangee des fleches et de la barre d'espace
KEYP    EQU 3804H           ; rangee de la touche P
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
BUF     EQU 4800H           ; le fond, 16 rangees de 64
GAP     EQU 0CH             ; BUF moins VIDEO, en pages
VARS    EQU 7E00H
STACK   EQU 7FF0H

TICKS   EQU 84              ; passages par image
FS      EQU 5040            ; passages par seconde
DEMO1   EQU 2400            ; attente avant la demonstration, en 1/20 s
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 4500            ; duree en images, soit 75 secondes
POINTS  EQU 11
LEVELS  EQU 9

HIGH    EQU 8               ; hauteur d'une raquette
LOWEST  EQU 48-HIGH
XL      EQU 10              ; la balle touche la raquette de gauche
XR      EQU 116             ; et celle de droite

; Une raquette.
PF      EQU 0               ; fraction
PY      EQU 1               ; ligne du haut
PO      EQU 2               ; derniere ligne dessinee, 255 si aucune
PC      EQU 3               ; colonne de caracteres
PS      EQU 4               ; 0 a droite, 1 a gauche
PL      EQU 5               ; niveau, si la machine la tient
PW      EQU 6               ; images avant qu'elle reagisse
PG      EQU 7               ; 0 rien de prevu, 1 premier jugement, 2 second
PT      EQU 8               ; ligne visee
PA      EQU 9               ; endroit de la raquette qui doit toucher

TICK MACRO
        exx
        add hl,de
        ld a,h
        and c
        out (0FFH),a
        dec b
        exx
ENDM

        ORG 5200H

START:  di
        ld sp,STACK
        exx
        ld hl,0
        ld de,0
        ld bc,0
        exx
        ld hl,VARS
        ld de,VARS+1
        ld bc,VAREND-VARS-1
        ld (hl),0
        ldir
        ld hl,1972
        ld (SEED),hl
        ld a,1
        ld (LEVEL),a
        ld hl,DEMO1
        ld (WAITING),hl

; ======================================================================
; PAGE DE TITRE
; ======================================================================
TITLE:  ld sp,STACK
        call QUIET
        xor a
        ld (DEMO),a
        call DRAWTITLE
        call RELEASE
.beat:  ld b,3                  ; trois images, soit 1/20 s
.image: push bc
        call PARADE
        call RND
        ld a,TICKS
        call PAUSEB
        pop bc
        djnz .image
        call WAITED
        jr .beat

; Une touche ? Espace commence, gauche et droite changent le niveau, une autre
; remet l'attente a zero. Au bout du compte, la demonstration.
WAITED: ld a,(KEYS)
        and 80H
        jr nz,NEWMATCH
        ld a,(ANYKEY)
        or a
        jr z,.none
        ld hl,DEMO1
        ld (WAITING),hl
        ld hl,LEVEL
        ld a,(KEYS)
        bit 6,a
        jr nz,.up
        bit 5,a
        ret z
        dec (hl)
        jr nz,.set
        ld (hl),LEVELS
        jr .set
.up:    ld a,(hl)
        inc (hl)
        cp LEVELS
        jr c,.set
        ld (hl),1
.set:   call SHOWLEVEL
        jp RELEASE
.none:  ld hl,(WAITING)
        dec hl
        ld (WAITING),hl
        ld a,h
        or l
        ret nz
        ld hl,DEMO2
        ld (WAITING),hl
        inc a
        ld (DEMO),a
        ld hl,DEMOLEN
        ld (DEMOT),hl

; ======================================================================
; LE MATCH
; ======================================================================
NEWMATCH: ld sp,STACK
        call QUIET
        ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld ix,PADL
        ld iy,PADR
        ld a,LOWEST/2
        ld (ix+PY),a
        ld (iy+PY),a
        ld (ix+PC),4
        ld (iy+PC),59
        ld (ix+PS),1
        ld a,(LEVEL)
        ld (iy+PL),a
        ld a,(DEMO)
        or a
        jr z,.court
        ld (ix+PL),6            ; la demonstration : deux bons joueurs
        ld (iy+PL),7
.court: call COURT
        call SCORES
        call RND
        and 1
        ld (TOWARD),a
        ld a,(DEMO)
        or a
        ld de,TALONE
        jr nz,.alone
        ld de,TREADY
        call REMARK
        ld a,(LEVEL)
        add a,'0'
        ld (VIDEO+15*64+24),a
        jr .go
.alone: call REMARK
.go:    ld a,150
        ld (RESTT),a

MAIN:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call PLAYER
        TICK
        ld ix,PADR
        call ROBOT
        TICK
        ld ix,PADL
        call DRAWPAD
        TICK
        ld ix,PADR
        call DRAWPAD
        TICK
        ld hl,RESTT             ; entre deux points, pas de balle
        ld a,(hl)
        or a
        jr z,.fly
        dec (hl)
        call z,SERVE
        jr .sound
.fly:   call BALL
        TICK
        call DRAWBALL
        TICK
.sound: call SOUND
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call IDLE
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jp nz,TITLE
        ld a,(KEYP)
        rra
        call c,PAUSE
        jp MAIN
.demo:  call DEMOKEY
        ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        ld a,h
        or l
        jp nz,MAIN
        jp TITLE

; La raquette du joueur. Une pression breve la deplace peu ; tenue, la touche
; la lance.
PLAYER: ld ix,PADL
        ld a,(DEMO)
        or a
        jp nz,ROBOT
        ld a,(KEYS)
        and 18H
        ld hl,HELD
        cp (hl)
        ld (hl),a
        ld hl,RUN
        jr z,.same
        ld (hl),70
.same:  or a
        ret z
        cp 18H
        ret z
        ld c,(hl)               ; pas de cette image, puis elan
        ld b,a
        ld a,c
        add a,22
        jr c,.top
        ld (hl),a
.top:   ld e,c
        ld d,0
        ld l,(ix+PF)
        ld h,(ix+PY)
        bit 3,b
        jr z,.down
        or a
        sbc hl,de
        jr nc,.set
        ld hl,0
        jr .set
.down:  add hl,de
        ld a,h
        cp LOWEST
        jr c,.set
        ld hl,LOWEST*256
.set:   ld (ix+PF),l
        ld (ix+PY),h
        ret

; La machine tient la raquette IX.
ROBOT:  ld a,(RESTT)
        or a
        jr nz,.home
        ld a,(BDIR)
        cp (ix+PS)
        jr nz,.home
        ld a,(ix+PW)            ; elle met un temps a reagir
        or a
        jr z,.awake
        dec (ix+PW)
        ret
.awake: ld a,(ix+PG)
        or a
        jr z,.plan
        dec a
        jr nz,.go
        call AWAY               ; de plus pres, elle juge mieux
        cp 45
        jr nc,.go
.plan:  call PLAN
        TICK
.go:    call SKILL
        ld e,(hl)
        jr .move
; La balle s'eloigne : retour au milieu, sans se presser.
.home:  ld (ix+PT),LOWEST/2
        call SKILL
        ld e,(hl)
        srl e
.move:  ld d,0                  ; DE : pas d'une image
        ld l,(ix+PF)
        ld h,(ix+PY)
        ld a,(ix+PT)
        cp h
        jr z,.there
        jr c,.up
        add hl,de
        cp h
        jr nz,.set
.there: ld h,a
        ld l,0
        jr .set
.up:    or a
        sbc hl,de
        jr c,.there
        cp h
        jr z,.set
        jr nc,.there
.set:   ld (ix+PF),l
        ld (ix+PY),h
        ret

; HL : la ligne de SKILLS du niveau de IX.
SKILL:  ld a,(ix+PL)
        ld l,a
        add a,a
        add a,l
        ld hl,SKILLS-3
ADDA:   add a,l
        ld l,a
        ret nc
        inc h
        ret

; A : points qui separent la balle de la raquette IX.
AWAY:   ld a,(BX)
        ld l,a
        ld a,(ix+PS)
        or a
        ld a,l
        jr z,.right
        sub XL
        ret nc
        xor a
        ret
.right: ld a,XR
        sub l
        ret nc
        xor a
        ret

; Ou la balle arrivera-t-elle ? Chute = ligne + pente x distance, repliee sur
; les bords, plus l'erreur du niveau.
PLAN:   call AWAY
        ld e,a
        ld a,(SLOPE)
        call MUL                ; HL en 256es de ligne
        TICK
        ld de,(BYF)
        ld a,(BUP)
        or a
        jr z,.down
        ex de,hl
        or a
        sbc hl,de
        jr .fold
.down:  add hl,de
.fold:  call FOLD
        push hl
        ld a,(ix+PG)
        inc (ix+PG)
        or a
        jr nz,.aimed
        ld a,(ix+PL)            ; ou la toucher ? au milieu, ou au bord
        ld bc,0302H             ; de 2 a 5
        cp 4
        jr c,.pick
        ld bc,0701H             ; de 1 a 7, sauf rabat
        cp 7
        jr c,.pick
        ld bc,0700H
.pick:  call RND
        and b
        add a,c
        cp HIGH
        jr c,.in
        ld a,HIGH/2
.in:    ld (ix+PA),a
        ld a,(ix+PL)            ; les plus forts visent loin de l'adversaire
        cp 7
        jr c,.aimed
        call RND
        rra
        jr c,.aimed
        ld a,(PADL+PY)
        cp LOWEST/2
        ld (ix+PA),7
        jr c,.aimed
        ld (ix+PA),0
.aimed:
        TICK
        call SKILL
        inc hl
        inc hl
        ld a,(ix+PG)
        cp 2
        ld a,(hl)               ; erreur la plus grande, en quarts de ligne
        jr c,.first
        srl a
.first: ld c,a
        add a,a
        inc a
        ld e,a
        call RND
        push bc
        call MUL                ; H : de 0 a deux fois l'erreur
        pop bc
        ld a,h
        sub c
        sra a
        sra a                   ; en lignes
        pop hl
        add a,h
        sub (ix+PA)
        cp 200                  ; au-dessus du bord
        jr c,.low
        xor a
.low:   cp LOWEST
        jr c,.set
        ld a,LOWEST
.set:   ld (ix+PT),a
        ret

; Replie HL entre les deux bords.
FOLD:   bit 7,h
        jr z,.pos
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
.pos:   ld a,h
        cp 48
        ret c
        ex de,hl
        ld hl,48*512-1
        or a
        sbc hl,de
        jr FOLD

; HL = A x E.
MUL:    ld hl,0
        ld d,h
        ld b,8
.l:     add hl,hl
        rlca
        jr nc,.n
        add hl,de
.n:     djnz .l
        ret

; ======================================================================
; LA BALLE
; ======================================================================
; Mise en jeu, du filet, vers celui qui vient de perdre le point.
SERVE:  call CLEARLINE
        xor a
        ld (HITS),a
        ld (LOST),a
        ld (BXF),a
        ld a,63
        ld (BX),a
        call RND
        and 31
        add a,8
        ld (BY),a
        ld a,(TOWARD)
        ld (BDIR),a
        call RND
        and 1
        ld (BUP),a
        call RND
        and 1
        inc a                   ; pente 1 ou 2
        ld hl,SLOPES
        call ADDA
        ld a,(hl)
        ld (SLOPE),a
; Vitesse selon les coups echanges, et les deux raquettes sont prevenues.
PACE:   ld a,(HITS)
        ld b,0
        or a
        jr z,.serve
.three: inc b                   ; un cran tous les trois coups
        sub 3
        jr nc,.three
        ld a,(PADR+PL)          ; et un cran de plus aux niveaux 4 et 7
        cp 4
        jr c,.serve
        inc b
        cp 7
        jr c,.serve
        inc b
.serve: ld a,b
        cp PACEN
        jr c,.in
        ld a,PACEN-1
.in:    ld hl,PACES
        call ADDA
        ld a,(hl)               ; en 64es de point par image
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld (VX),hl
        ld e,a
        ld a,(SLOPE)
        call MUL
        add hl,hl
        add hl,hl
        ld l,h
        ld h,0
        ld (VY),hl
        TICK
        ld ix,PADL
        call WAKE
        ld ix,PADR
WAKE:   ld (ix+PG),0
        ld a,(ix+PL)
        or a
        ret z
        call SKILL
        inc hl
        ld a,(hl)
        ld (ix+PW),a
        ret

BALL:   ld hl,(BYF)
        ld de,(VY)
        ld a,(BUP)
        or a
        jr nz,.up
        add hl,de
        ld a,h
        cp 48
        jr c,.y
        jr .wall
.up:    or a
        sbc hl,de
        jr nc,.y
.wall:  call FOLD
        ld a,(BUP)
        xor 1
        ld (BUP),a
        push hl
        ld hl,XWALL
        ld a,1
        call SAY
        pop hl
.y:     ld (BYF),hl
        TICK
        ld hl,(BXF)
        ld de,(VX)
        ld a,(BDIR)
        or a
        jr nz,.left
        add hl,de
        ld (BXF),hl
        ld a,h
        cp XR
        ret c
        ld ix,PADR
        ld c,XR
        call MEET
        ret nc
        ld a,(BX)
        cp 123
        ret c
        xor a                   ; un point a gauche
        jp POINT
.left:  or a
        sbc hl,de
        ld (BXF),hl
        ld a,h
        cp XL+1
        ret nc
        ld ix,PADL
        ld c,XL
        call MEET
        ret nc
        ld a,(BX)
        cp 4
        ret nc
        ld a,1
        jp POINT

; La balle atteint la raquette IX, en X = C. Retenue si elle passe.
MEET:   ld a,(LOST)
        or a
        scf
        ret nz
        ld a,(BY)
        sub (ix+PY)
        inc a                   ; un point de grace en haut et en bas
        cp HIGH+2
        jr c,.hit
        ld a,1
        ld (LOST),a
        scf
        ret
.hit:   ld hl,ANGLES            ; pente, de haut en bas de la raquette
        call ADDA
        ld a,(hl)
        ld b,a
        rlca
        and 1
        ld (BUP),a
        ld a,b
        and 7FH
        ld hl,SLOPES
        call ADDA
        ld a,(hl)
        ld (SLOPE),a
        TICK
        ld a,c
        ld (BX),a
        xor a
        ld (BXF),a
        ld hl,BDIR
        ld a,(hl)
        xor 1
        ld (hl),a
        ld hl,HITS
        ld a,(hl)
        cp 99
        jr nc,.full
        inc (hl)
.full:  ld hl,XPAD
        ld a,2
        call SAY
        call PACE
        or a
        ret

; Un point : A vaut 0 a gauche, 1 a droite.
POINT:  ld (WINNER),a
        ld (TOWARD),a           ; celui qui a perdu recevra
        call HIDEBALL
        ld hl,XPOINT
        ld a,3
        call SAY
        ld a,(DEMO)
        or a
        jr nz,.count
        ld a,(HITS)             ; le plus long echange
        ld hl,LONGEST
        cp (hl)
        jr c,.count
        ld (hl),a
.count: ld a,(WINNER)
        ld hl,SCOREL
        call ADDA
        inc (hl)
        ld a,(hl)
        push af
        call SCORES
        pop af
        cp POINTS
        jp z,FINISH
        ld b,a
        ld a,60
        ld (RESTT),a
        ld a,(DEMO)
        or a
        ret nz
; Que dit la machine ? B : points de celui qui vient de marquer.
        ld a,b
        cp POINTS-1
        jr nz,.rally
        ld de,TBALL1
        ld a,(WINNER)
        or a
        jr z,.say
        ld de,TBALL2
        jr .say
.rally: ld a,(HITS)
        cp 12
        jr c,.usual
        ld de,TRALLY
        call REMARK
        ld a,(HITS)
        ld hl,VIDEO+15*64+34
        call PUT2
        jr .long
.usual: call RND                ; une fois sur deux, rien
        rra
        ret nc
        ld a,(WINNER)
        or a
        ld hl,SAIDL
        jr z,.pick
        ld hl,SAIDR
.pick:  call RND
        and 7
        inc a
        ld c,a
        ld a,(SAID)             ; pas deux fois de suite la meme
        cp c
        jr z,.pick
        ld a,c
        ld (SAID),a
        dec a
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
.say:   call REMARK
.long:  ld a,120
        ld (RESTT),a
        ret

; ======================================================================
; FIN DU MATCH
; ======================================================================
FINISH: ld sp,STACK
        ld a,(DEMO)
        or a
        jp nz,TITLE
        ld b,50                 ; le dernier point se savoure
        call HOLD
        ld a,(WINNER)
        or a
        jr nz,.lost
        ld a,(LEVEL)
        ld hl,BEATEN
        cp (hl)
        jr c,.known
        ld (hl),a
.known: ld b,7
        ld de,TWON
        call CENTRE
        ld b,9
        ld a,(LEVEL)
        cp LEVELS
        jr z,.master
        inc a
        ld (LEVEL),a
        ld de,TNEXT
        call CENTRE
        ld a,(LEVEL)
        add a,'0'
        ld (VIDEO+9*64+28),a
        jr .up
.master: ld de,TMASTER
        call CENTRE
.up:    ld de,TAGAIN1
        ld hl,JWON
        jr .show
.lost:  ld b,7
        ld de,TLOST
        call CENTRE
        ld b,9
        ld de,TTRY
        call CENTRE
        ld de,TAGAIN2
        ld hl,JLOST
.show:  push hl
        ld b,13
        call CENTRE
        ld b,11
        ld de,TLONG
        call CENTRE
        ld a,(LONGEST)
        ld hl,VIDEO+11*64+38
        call PUT2
        pop hl
        ld a,4
        call SAY
        ld b,40                 ; une touche encore tenue ne compte pas
        call HOLD
        ld hl,1200              ; vingt secondes
.wait:  push hl
        ld b,1
        call HOLD
        pop hl
        ld a,(KEYS)
        ld b,a
        and 4
        jp nz,TITLE
        ld a,b
        and 80H
        jp nz,NEWMATCH
        dec hl
        ld a,h
        or l
        jr nz,.wait
        jp TITLE

; B images, ou seul le son avance.
HOLD:   push bc
        exx
        ld b,TICKS
        exx
        call SOUND
        call IDLE
        pop bc
        djnz HOLD
        ret

; ======================================================================
; DESSIN
; ======================================================================
; La balle : deux points sur un. Les nouvelles cases d'abord, puis les
; anciennes reprennent leur fond.
DRAWBALL: ld a,(RESTT)
        or a
        ret nz
        ld a,(BY)
        ld hl,DIV3
        call ADDA
        ld a,(hl)               ; rangee x 4 + reste
        ld b,a
        and 0FCH
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(BX)
        srl a
        ld e,a
        ld d,BUF/256
        add hl,de               ; HL : sa case, dans le fond
        ld a,b
        and 3
        ld b,3                  ; ses points dans la case, puis dans la suivante
        jr z,.line
        ld b,0CH
        dec a
        jr z,.line
        ld b,30H
.line:  ld c,0
        ld a,(BX)
        rra
        jr nc,.even
        ld a,b                  ; a cheval sur deux cases
        and 15H
        ld c,a
        ld a,b
        and 2AH
        ld b,a
.even:  ld de,(CELL)            ; ou elle etait
        ld (CELL),hl
        push hl
        ld a,(hl)
        or b
        ld b,a
        inc hl
        ld a,(hl)
        or c
        ld c,a
        ld a,h
        sub GAP
        ld h,a
        ld (hl),c
        dec hl
        ld (hl),b
        pop hl
        TICK
        call OLDCELL
        inc de
; Rend son fond a la case DE, sauf si la balle y est encore.
OLDCELL: ld a,d
        or a
        ret z
        ld a,e
        cp l
        jr z,.same
        dec a
        cp l
        jr nz,.back
.same:  ld a,d
        cp h
        ret z
.back:  ld a,(de)
        ld c,a
        ld a,d
        sub GAP
        ld d,a
        ld a,c
        ld (de),a
        ld a,d
        add a,GAP
        ld d,a
        ret

HIDEBALL: ld de,(CELL)
        ld hl,0
        ld (CELL),hl
        call OLDCELL
        inc de
        jp OLDCELL

; La raquette IX, si elle a bouge. Elle couvre trois ou quatre cases ; celles
; du dessus et du dessous sont effacees.
DRAWPAD: ld a,(ix+PY)
        cp (ix+PO)
        ret z
        ld (ix+PO),a
        ld hl,DIV3
        call ADDA
        ld a,(hl)
        ld c,a
        and 3
        add a,a
        ld e,a
        add a,a
        add a,e
        ld hl,SHAPES            ; six cases par reste
        call ADDA
        ex de,hl
        ld a,c
        and 0FCH
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,l
        add a,(ix+PC)
        ld l,a
        ld a,h
        add a,BUF/256
        ld h,a
        ld bc,-64
        add hl,bc
        TICK
        ld b,6
.cell:  ld a,h
        cp BUF/256
        jr c,.skip
        cp BUF/256+4
        jr nc,.skip
        ld a,(de)
        ld (hl),a
        ld c,a
        ld a,h
        sub GAP
        ld h,a
        ld (hl),c
        add a,GAP
        ld h,a
.skip:  inc de
        ld a,l
        add a,64
        ld l,a
        jr nc,.same
        inc h
.same:  bit 0,b
        jr z,.quiet
        TICK
.quiet: djnz .cell
        ret

; Le terrain : le filet, au milieu.
COURT:  ld hl,BUF
        call CLEAR
        ld hl,BUF+31
        ld de,63
        ld b,16
.net:   ld (hl),8AH
        inc hl
        ld (hl),85H
        add hl,de
        djnz .net
BLIT:   ld a,255                ; tout est a redessiner
        ld (PADL+PO),a
        ld (PADR+PO),a
        ld hl,0
        ld (CELL),hl
        ld hl,BUF
        ld de,VIDEO
        ld bc,1024
        ldir
        ret

CLEAR:  ld d,h
        ld e,l
        inc de
        ld bc,1023
        ld (hl),80H
        ldir
        ret

; Le score, de part et d'autre du filet.
SCORES: ld a,(SCOREL)
        ld de,BUF+64+20
        cp 10
        jr c,.left
        sub 10
        push af
        ld a,1
        ld de,BUF+64+13
        call DIGIT
        pop af
        ld de,BUF+64+20
.left:  call DIGIT
        ld a,(SCORER)
        ld de,BUF+64+38
        cp 10
        jr c,.right
        sub 10
        push af
        ld a,1
        call DIGIT
        pop af
        ld de,BUF+64+45
.right: call DIGIT
        ld hl,BUF+64+12
        ld de,VIDEO+64+12
        ld bc,3*64+40
        ldir
        ret

; Le chiffre A en DE : 4 rangees de 6 cases.
DIGIT:  add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc
        ld bc,DIGITS
        add hl,bc
        ld b,4
.row:   push bc
        ld bc,6
        ldir
        ex de,hl
        ld c,58
        add hl,bc
        ex de,hl
        pop bc
        djnz .row
        ret

; Une remarque DE, sur la derniere rangee.
REMARK: push de
        call CLEARLINE
        pop de
        ld b,15
        jp CENTRE

CLEARLINE: ld hl,BUF+15*64
        ld de,VIDEO+15*64
        ld bc,64
        ldir
        ret

DRAWTITLE: ld hl,BUF
        call CLEAR
        ld hl,LOGO
        ld de,BUF+64
        ld bc,192
        ldir
        ld ix,TITLEW
        call WORDS
        ld a,(BEATEN)
        or a
        jr z,.new
        ld de,TBEATEN
        ld hl,BUF+14*64+1
        call PUTSW
        ld a,(BEATEN)
        add a,'0'
        ld (hl),a
.new:   ld a,(LONGEST)
        or a
        jr z,.blit
        ld de,TLONGT
        ld hl,BUF+14*64+38
        call PUTSW
        ld a,(LONGEST)
        call PUT2
.blit:  call SHOWLEVEL
        ld hl,BUF+11*64+9       ; deux raquettes
        ld de,128
        ld a,0BFH
        ld (BUF+12*64+9),a
        ld (BUF+12*64+54),a
        ld a,0B0H
        ld (BUF+11*64+9),a
        ld (BUF+11*64+54),a
        ld a,83H
        ld (BUF+13*64+9),a
        ld (BUF+13*64+54),a
        ld a,37
        ld (BY),a
        ld a,63
        ld (BX),a
        xor a
        ld (BDIR),a
        ld (RESTT),a
        ld (TACT),a
        jp BLIT

SHOWLEVEL: ld a,(LEVEL)
        add a,'0'
        ld (BUF+15*64+54),a
        ld (VIDEO+15*64+54),a
        ret

; Sur la page de titre, la balle va et vient. Du tac au tac.
PARADE: ld hl,TACT
        ld a,(hl)
        or a
        jr z,.fly
        dec (hl)
        jr nz,.fly
        ld de,TBLANK
        ld hl,VIDEO+12*64+4
        call PUTSW
        ld de,TBLANK
        ld hl,VIDEO+12*64+57
        call PUTSW
.fly:   ld hl,BX
        ld a,(BDIR)
        or a
        jr nz,.left
        inc (hl)
        ld a,(hl)
        cp 106
        jr c,.draw
        ld hl,VIDEO+12*64+57
        jr .tac
.left:  dec (hl)
        ld a,(hl)
        cp 21
        jr nc,.draw
        ld hl,VIDEO+12*64+4
.tac:   ld de,TTAC
        call PUTSW
        ld a,30
        ld (TACT),a
        ld hl,BDIR
        ld a,(hl)
        xor 1
        ld (hl),a
.draw:  jp DRAWBALL

; Pendant la demonstration, toute touche ramene au titre.
DEMOKEY: ld a,(ANYKEY)
        or a
        ret z
        ld hl,DEMO1
        ld (WAITING),hl
        jp TITLE

PAUSE:  call QUIET
        ld de,TPAUSE
        ld b,7
        call CENTRE
        call RELEASE
.wait:  ld a,(KEYP)
        rra
        jr nc,.wait
        ld hl,BUF+7*64          ; rend le fond
        ld de,VIDEO+7*64
        ld bc,64
        ldir
; Attend que tout soit relache, contacts stables.
RELEASE: ld bc,3000
.l:     ld a,(ANYKEY)
        or a
        jr nz,RELEASE
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret

; Texte DE au milieu de la rangee B.
CENTRE: push de
        ld c,64
.len:   ld a,(de)
        inc de
        dec c
        or a
        jr nz,.len
        inc c
        srl c
        ld a,b
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,VIDEO/256
        add hl,bc
        pop de
        jr PUTSW

; Textes : adresse, texte, jusqu'a une adresse nulle.
WORDS:  ld l,(ix+0)
        ld h,(ix+1)
        ld a,h
        or l
        ret z
        ld e,(ix+2)
        ld d,(ix+3)
        ld bc,4
        add ix,bc
        call PUTSW
        jr WORDS

; Texte DE, fini par 0, en HL.
PUTSW:  ld a,(de)
        inc de
        or a
        ret z
        ld (hl),a
        inc hl
        jr PUTSW

; Nombre A sur deux chiffres.
PUT2:   ld b,'0'
.tens:  sub 10
        jr c,.unit
        inc b
        jr .tens
.unit:  add a,'0'+10
        ld (hl),b
        inc hl
        ld (hl),a
        ret

; Hasard : A, sur 65535 valeurs. Ne change que A.
RND:    push hl
        ld hl,(SEED)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (SEED),hl
        ld a,l
        pop hl
        ret

; ======================================================================
; SON
; ======================================================================
; Bruitage HL, de priorite A. Un son plus important n'est pas coupe.
SAY:    push bc
        ld b,a
        ld a,(PRIO)
        cp b
        jr z,.start
        jr nc,.no
.start: ld a,b
        ld (PRIO),a
        ld (SPTR),hl
        xor a
        ld (SCNT),a
.no:    pop bc
        ret

; Une fois par image : duree, pas ; duree nulle a la fin.
SOUND:  ld a,(PRIO)
        or a
        ret z
        ld hl,SCNT
        ld a,(hl)
        or a
        jr z,.next
        dec (hl)
        ret nz
.next:  ld hl,(SPTR)
        ld a,(hl)
        or a
        jr z,QUIET
        ld (SCNT),a
        inc hl
        ld a,(hl)
        inc hl
        exx
        ld e,a
        exx
        ld a,(hl)
        inc hl
        ld (SPTR),hl
        exx
        ld d,a
        ld c,3
        exx
        ret

QUIET:  xor a
        ld (PRIO),a
        ld (SCNT),a
        exx
        ld c,a
        ld d,a
        ld e,a
        exx
        out (0FFH),a
        ret

; Attend A passages.
PAUSEB: exx
        ld b,a
        exx
; Attend la fin de l'image en faisant sonner l'onde. 352 cycles par passage.
IDLE:
        TICK
        ld b,21
.d:     djnz .d
        exx
        ld a,b
        exx
        dec a
        cp 200                  ; 0, ou deja depasse
        jr c,IDLE
        ret

; ======================================================================
; DONNEES
; ======================================================================
; Ligne -> rangee x 4 + reste.
DIV3:   DB 0,1,2,4,5,6,8,9,10,12,13,14,16,17,18,20,21,22,24,25,26,28,29,30
        DB 32,33,34,36,37,38,40,41,42,44,45,46,48,49,50,52,53,54,56,57,58,60,61,62

; Pentes, en 256es de ligne par point : droit, 13, 29 et 45 degres.
SLOPES: DB 0,31,72,128
; Selon l'endroit touche, bords de grace compris. Bit 7 : vers le haut.
ANGLES: DB 83H,83H,82H,81H,0,0,1,2,3,3
; Vitesse, en 64es de point par image : mise en jeu, puis cran par cran.
PACES:  DB 52,66,82,100,118,138,158,178,198,214
PACEN   EQU $-PACES

; Par niveau : vitesse de la raquette (256es de ligne par image), images avant
; de reagir, erreur la plus grande en quarts de ligne.
SKILLS: DB 62,28,35
        DB 80,23,30
        DB 100,18,27
        DB 120,15,24
        DB 144,12,22
        DB 160,10,21
        DB 200,8,14
        DB 224,6,11
        DB 250,4,9

; La raquette, de la case du dessus a celle du dessous, selon le reste.
SHAPES: DB 80H,0BFH,0BFH,8FH,80H,80H
        DB 80H,0BCH,0BFH,0BFH,80H,80H
        DB 80H,0B0H,0BFH,0BFH,83H,80H

; Les chiffres : 12 points sur 10, en 4 rangees de 6 cases.
DIGITS:
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","XXXX....XXXX"
        SEMI "XXXX....XXXX","XXXX....XXXX","XXXX....XXXX"
        SEMI "XXXX....XXXX","XXXX....XXXX","XXXXXXXXXXXX"
        SEMI "XXXXXXXXXXXX","............","............"
        SEMI "........XXXX","........XXXX","........XXXX"
        SEMI "........XXXX","........XXXX","........XXXX"
        SEMI "........XXXX","........XXXX","........XXXX"
        SEMI "........XXXX","............","............"
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","........XXXX"
        SEMI "........XXXX","XXXXXXXXXXXX","XXXXXXXXXXXX"
        SEMI "XXXX........","XXXX........","XXXXXXXXXXXX"
        SEMI "XXXXXXXXXXXX","............","............"
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","........XXXX"
        SEMI "........XXXX","XXXXXXXXXXXX","XXXXXXXXXXXX"
        SEMI "........XXXX","........XXXX","XXXXXXXXXXXX"
        SEMI "XXXXXXXXXXXX","............","............"
        SEMI "XXXX....XXXX","XXXX....XXXX","XXXX....XXXX"
        SEMI "XXXX....XXXX","XXXXXXXXXXXX","XXXXXXXXXXXX"
        SEMI "........XXXX","........XXXX","........XXXX"
        SEMI "........XXXX","............","............"
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","XXXX........"
        SEMI "XXXX........","XXXXXXXXXXXX","XXXXXXXXXXXX"
        SEMI "........XXXX","........XXXX","XXXXXXXXXXXX"
        SEMI "XXXXXXXXXXXX","............","............"
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","XXXX........"
        SEMI "XXXX........","XXXXXXXXXXXX","XXXXXXXXXXXX"
        SEMI "XXXX....XXXX","XXXX....XXXX","XXXXXXXXXXXX"
        SEMI "XXXXXXXXXXXX","............","............"
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","........XXXX"
        SEMI "........XXXX","........XXXX","........XXXX"
        SEMI "........XXXX","........XXXX","........XXXX"
        SEMI "........XXXX","............","............"
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","XXXX....XXXX"
        SEMI "XXXX....XXXX","XXXXXXXXXXXX","XXXXXXXXXXXX"
        SEMI "XXXX....XXXX","XXXX....XXXX","XXXXXXXXXXXX"
        SEMI "XXXXXXXXXXXX","............","............"
        SEMI "XXXXXXXXXXXX","XXXXXXXXXXXX","XXXX....XXXX"
        SEMI "XXXX....XXXX","XXXXXXXXXXXX","XXXXXXXXXXXX"
        SEMI "........XXXX","........XXXX","XXXXXXXXXXXX"
        SEMI "XXXXXXXXXXXX","............","............"

; Le titre, 128 points sur 9.
LOGO:
        SEMI "....XXXXXXXX...XXX...XXX......XXXXXXXXX..XXXXXXXXX..XXXXXXXXX......XXXXXXXXX..XXX...XXX......XXXXXXXXX..XXXXXXXXX..XXXXXXXXX....","....XXXXXXXX...XXX...XXX......XXXXXXXXX..XXXXXXXXX..XXXXXXXXX......XXXXXXXXX..XXX...XXX......XXXXXXXXX..XXXXXXXXX..XXXXXXXXX....","....XXX...XXX..XXX...XXX.........XXX.....XXX...XXX..XXX............XXX...XXX..XXX...XXX.........XXX.....XXX...XXX..XXX.........."
        SEMI "....XXX...XXX..XXX...XXX.........XXX.....XXX...XXX..XXX............XXX...XXX..XXX...XXX.........XXX.....XXX...XXX..XXX..........","....XXX...XXX..XXX...XXX.........XXX.....XXXXXXXXX..XXX............XXXXXXXXX..XXX...XXX.........XXX.....XXXXXXXXX..XXX..........","....XXX...XXX..XXX...XXX.........XXX.....XXXXXXXXX..XXX............XXXXXXXXX..XXX...XXX.........XXX.....XXXXXXXXX..XXX.........."
        SEMI "....XXX...XXX..XXX...XXX.........XXX.....XXX...XXX..XXX............XXX...XXX..XXX...XXX.........XXX.....XXX...XXX..XXX..........","....XXXXXXXX...XXXXXXXXX.........XXX.....XXX...XXX..XXXXXXXXX......XXX...XXX..XXXXXXXXX.........XXX.....XXX...XXX..XXXXXXXXX....","....XXXXXXXX...XXXXXXXXX.........XXX.....XXX...XXX..XXXXXXXXX......XXX...XXX..XXXXXXXXX.........XXX.....XXX...XXX..XXXXXXXXX...."

TITLEW: DW BUF+5*64+2,TT1
        DW BUF+6*64+2,TT2
        DW BUF+7*64+2,TT3
        DW BUF+8*64+2,TT4
        DW BUF+9*64+2,TK1
        DW BUF+15*64+1,TBEGIN
        DW 0

TT1:    DB "UNE BALLE, DEUX RAQUETTES, UN FILET. ET MOI, EN FACE.",0
TT2:    DB "LE BORD DE LA RAQUETTE RENVOIE DE BIAIS, LE MILIEU TOUT DROIT.",0
TT3:    DB "PLUS L'ECHANGE DURE, PLUS LA BALLE VA VITE.",0
TT4:    DB "LE PREMIER A ONZE POINTS GAGNE.",0
TK1:    DB "HAUT, BAS : JOUER.   P : PAUSE.   BREAK : FIN.",0
TBEGIN: DB "ESPACE POUR COMMENCER               MACHINE : NIVEAU 1  <>",0
TBEATEN: DB "NIVEAU BATTU : ",0
TLONGT: DB "PLUS LONG ECHANGE : ",0
TTAC:   DB "TAC",0
TBLANK: DB "   ",0
TPAUSE: DB "   PAUSE   ",0

TREADY: DB "NIVEAU 1. VOUS ETES A GAUCHE.",0
TALONE: DB "JE JOUE CONTRE MOI-MEME. UNE TOUCHE M'ARRETE.",0
TBALL1: DB "BALLE DE MATCH POUR VOUS.",0
TBALL2: DB "BALLE DE MATCH POUR MOI.",0
TRALLY: DB "QUEL ECHANGE :    COUPS !",0
; Le joueur marque.
SAIDL:  DW TL1,TL2,TL3,TL4,TL5,TL6,TL7,TL8
TL1:    DB "BIEN JOUE.",0
TL2:    DB "JE REGARDAIS AILLEURS.",0
TL3:    DB "UN PARASITE SUR LA LIGNE.",0
TL4:    DB "JE VOUS LAISSE PRENDRE CONFIANCE.",0
TL5:    DB "ELLE ETAIT DEHORS, NON ?",0
TL6:    DB "J'Y ETAIS PRESQUE.",0
TL7:    DB "MES CIRCUITS CHAUFFENT.",0
TL8:    DB "HUM.",0
; La machine marque.
SAIDR:  DW TR1,TR2,TR3,TR4,TR5,TR6,TR7,TR8
TR1:    DB "ET TAC.",0
TR2:    DB "JE NE TRANSPIRE MEME PAS.",0
TR3:    DB "LA BALLE EST POURTANT CARREE.",0
TR4:    DB "PRENEZ VOTRE TEMPS.",0
TR5:    DB "J'AVAIS TOUT CALCULE.",0
TR6:    DB "JE NE L'AI PAS FAIT EXPRES.",0
TR7:    DB "UN CAFE, PEUT-ETRE ?",0
TR8:    DB "SANS LES MAINS.",0

TWON:   DB " VOUS GAGNEZ. ",0
TNEXT:  DB " AU NIVEAU 2, JE M'APPLIQUE. ",0
TMASTER: DB " JE N'AI PLUS RIEN A VOUS APPRENDRE. ",0
TLOST:  DB " JE GAGNE. ",0
TTRY:   DB " CONSOLEZ-VOUS : 11 EN BINAIRE, CELA NE FAIT QUE 3. ",0
TLONG:  DB " PLUS LONG ECHANGE : 00 COUPS ",0
TAGAIN1: DB " ESPACE : MATCH SUIVANT   BREAK : FIN ",0
TAGAIN2: DB " ESPACE : REVANCHE   BREAK : FIN ",0

; Bruitages : duree en images, pas de l'onde.
XPAD:   DB 5
        DW 480*1024/FS
        DB 0
XWALL:  DB 2
        DW 240*1024/FS
        DB 0
XPOINT: DB 18
        DW 160*1024/FS
        DB 0
JWON:   DB 7
        DW 392*1024/FS
        DB 7
        DW 494*1024/FS
        DB 7
        DW 587*1024/FS
        DB 20
        DW 784*1024/FS
        DB 0
JLOST:  DB 10
        DW 392*1024/FS
        DB 10
        DW 330*1024/FS
        DB 26
        DW 196*1024/FS
        DB 0

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
; Remis a zero a chaque match.
ZEROS:
FRAME:  DS 1
PADL:   DS 10
PADR:   DS 10
SCOREL: DS 1                    ; points du joueur, puis de la machine
SCORER: DS 1
RESTT:  DS 1                    ; images avant la mise en jeu, 0 en jeu
HITS:   DS 1                    ; coups de l'echange
LOST:   DS 1                    ; la balle a passe une raquette
WINNER: DS 1
HELD:   DS 1
RUN:    DS 1
SAID:   DS 1
ZEROE:
BXF:    DS 1                    ; la balle : fraction et point, puis la ligne
BX:     DS 1
BYF:    DS 1
BY:     DS 1
VX:     DS 2
VY:     DS 2
SLOPE:  DS 1
BUP:    DS 1                    ; 1 vers le haut
BDIR:   DS 1                    ; 1 vers la gauche
TOWARD: DS 1                    ; qui recoit la prochaine balle
CELL:   DS 2                    ; case de la balle a l'ecran, 0 si aucune
TACT:   DS 1
SPARE:  DS 1                    ; passages restants, pour les essais
LEVEL:  DS 1
BEATEN: DS 1                    ; plus haut niveau battu
LONGEST: DS 1                   ; plus long echange du joueur
DEMO:   DS 1
DEMOT:  DS 2
WAITING: DS 2                   ; avant la demonstration, en 1/20 s
SEED:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
VAREND:

        END START
