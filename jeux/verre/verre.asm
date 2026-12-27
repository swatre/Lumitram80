; CASSE-CARREAUX - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Un vitrier n'a plus d'ouvrage : la nuit, il va casser les carreaux de la
; ville. Son apprenti et lui portent une planche, qui renvoie la balle.
; Un carreau se fend, puis casse. Ses eclats tombent et fendent ceux du
; dessous. Un pan qui ne tient plus a rien s'effondre d'un bloc.
; Fleches : courir. Espace : lancer la balle, ou lever la planche pour frapper
; fort. P : pause. M : musique. BREAK : fin. Sans joueur, la machine joue
; seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/verre/verre.asm VERRE
;
; PRINCIPES
; - Le jeu va de X = 4 a 123 et de Y = 3 a 47, en points. Un carreau fait 8
;   points sur 6. CELLS les range par lignes de 16 : ligne x 16 + colonne.
; - Une case vaut son etat, qui est aussi son dessin : voir NEXTS. Bit 7 : elle
;   tombe avec son pan.
; - Le haut de la verriere et le fer portent le reste : FLOOD cherche ce qui
;   n'y tient plus, par des ou et des decalages sur des lignes de 15 bits.
; - La balle avance d'un point au plus, quatre fois par image, sur chaque axe.
; - BUF garde la verriere sans ce qui bouge. A chaque image les personnages y
;   sont dessines, BUF est copie a l'ecran, puis on rend ce qu'ils cachaient.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; rangee des fleches et de la barre d'espace
KEYP    EQU 3804H           ; rangee de la touche P
KEYM    EQU 3802H           ; rangee de la touche M
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
; De 4800 a 51FF : la memoire du BASIC, libre une fois le jeu lance.
BUF     EQU 4800H           ; image en preparation, 16 rangees de 64
CELLS   EQU 4C00H           ; les carreaux, 5 lignes de 16
FLIST   EQU 4C80H           ; ceux qui tombent, du bas vers le haut
DOTS    EQU 4D00H           ; ce que cachent les points : adresse, octet
UNDO    EQU 5000H           ; ce que cachent les dessins : 15 octets, adresse
REVT    EQU 5100H           ; octets retournes
VARS    EQU 7E00H
STACK   EQU 7FF0H

TICKS   EQU 180             ; passages par image
FS      EQU 5000            ; passages par seconde, mesure
STAGES  EQU 12
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes

; Etats d'un carreau.
FINE    EQU 1               ; verre fin
CLEAR1  EQU 2               ; verre clair, fendu
CLEAR0  EQU 3               ; et entier
STAIN0  EQU 5               ; vitrail
WIRED0  EQU 9               ; verre arme : quatre coups
IRON    EQU 10              ; fer : ne casse pas, et porte
BEAM    EQU 11              ; le haut de la verriere, quand le carreau manque

; Une balle : 14 octets.
BS      EQU 0               ; 0 absente, 1 vole, 2 tenue par la planche
BX      EQU 1               ; quatre points sur deux
BY      EQU 2
FX      EQU 3               ; fractions
FY      EQU 4
VX      EQU 5               ; 256es de point par quart d'image
VY      EQU 6
BD      EQU 7               ; bit 0 : vers la gauche, bit 1 : vers le haut
BA      EQU 8               ; inclinaison, de 0 a 3
BF      EQU 9               ; frappee fort
BO      EQU 10              ; tenue : place sur la planche
BT      EQU 11              ; et temps restant
BU      EQU 12              ; chocs inutiles de suite
BSIZE   EQU 14
PLANKY  EQU 42              ; ligne de la planche

; Cadeaux.
LONGER  EQU 1
PUTTY   EQU 2
CUTTER  EQU 3
THREE   EQU 4
SHEET   EQU 5
CLOCK   EQU 6
SNACK   EQU 7

TICK MACRO
        exx
        add hl,de
        ld a,h
        and c
        out (0FFH),a
        dec b
        exx
ENDM

; Bruit : pas tire au hasard. Meme duree pour tous les sons sans bruit.
STIR MACRO
        ld a,(NOISE)
        or a
        call nz,STIRUP
ENDM

COPY16 MACRO
        REPT 16
        ldi
        ENDR
        TICK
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
        ld hl,1976
        ld (SEED),hl
        ld a,1
        ld (HUMON),a
        ld (FIRST),a
        ld hl,DEMO1
        ld (WAITING),hl
        ld hl,REVT
.byte:  ld a,l
        ld b,8
.bit:   rra
        rl c
        djnz .bit
        ld (hl),c
        inc l
        jr nz,.byte

; ======================================================================
; PAGE DE TITRE
; ======================================================================
TITLE:  ld sp,STACK
        call QUIET
        ld a,1
        ld (LISTEN),a
        ld hl,DEMO
        ld a,(hl)
        ld (hl),0
        or a
        ld hl,LAST              ; la demonstration rend le score du joueur
        ld de,SCORE
        call nz,COPY3
        call DRAWTITLE
        call RELEASE
.again: ld hl,TUNE
        ld (TPTR),hl
.note:  ld hl,(TPTR)
        ld a,(hl)
        or a
        jr z,.wait
        ld c,a
        push bc
        call PLAY               ; une note, HL avance
        ld (TPTR),hl
        call PARADE
        pop bc
        call WAITED
        jr .note
.wait:  ld b,40                 ; l'air est fini : un silence
.beat:  push bc
        call PARADE
        ld b,13
.idle:  push bc
        ld a,60
        call PAUSEB
        call RND
        pop bc
        ld c,0
        call WAITED
        djnz .idle
        ld c,3
        call WAITED
        pop bc
        djnz .beat
        jr .again

; Une touche ? Espace commence, les fleches changent de verriere, une autre
; remet l'attente a zero. Sinon C vingtiemes de seconde ont passe ; au bout du
; compte, la demonstration.
WAITED: ld a,(KEYS)
        and 80H
        jp nz,NEWGAME
        ld a,(ANYKEY)
        or a
        jr z,.none
        ld hl,DEMO1
        ld (WAITING),hl
        ld a,(KEYS)
        ld hl,FIRST             ; verriere 1, 5 ou 9
        bit 6,a
        jr nz,.up
        bit 5,a
        ret z
        ld a,(hl)
        sub 4
        jr nc,.set
        ld a,9
        jr .set
.up:    ld a,(hl)
        add a,4
        cp 10
        jr c,.set
        ld a,1
.set:   ld (hl),a
        push bc
        call SHOWFIRST
        call RELEASE
        pop bc
        ret
.none:  ld hl,(WAITING)
        ld e,c
        ld d,0
        or a
        sbc hl,de
        ld (WAITING),hl
        ret nc
        ld hl,DEMO2
        ld (WAITING),hl
        ld a,1
        ld (DEMO),a
        ld hl,DEMOLEN
        ld (DEMOT),hl
        ld hl,SCORE
        ld de,LAST
        call COPY3

NEWGAME: ld sp,STACK
        xor a
        ld (ROUND),a
        ld (EXTRA),a
        ld (GLASS),a
        ld a,(DEMO)
        ld (LISTEN),a
        or a
        ld a,(FIRST)
        jr z,.from
        ld hl,WHICH             ; la demonstration change de verriere
        ld a,(hl)
        inc a
        and 3
        ld (hl),a
        ld hl,DEMOS
        call ADDA
        ld a,(hl)
.from:  dec a
        ld (STAGE),a
        ld a,4
        ld (LIVES),a
        ld hl,0
        ld (SCORE),hl
        ld (SCORE+1),hl

NEWSTAGE: ld sp,STACK
        call QUIET
        ld hl,STAGE
        inc (hl)
        ld a,(hl)
        cp STAGES+1
        jr c,.ok
        ld (hl),1
        call FINALE
        ld hl,ROUND
        inc (hl)
.ok:    call CARD
        call BUILD

NEWBALL: ld sp,STACK
        call QUIET
        ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld a,54
        ld (PX),a
        ld a,20
        ld (WIDE),a
        ld a,(SPEED0)
        ld (SPEED),a
        ld a,PLANKY
        ld (PLANKB),a
        ld a,1
        ld (BALLN),a
        ld ix,BALL
        ld (ix+BS),2
        ld (ix+BO),9
        ld (ix+BT),140
        ld a,(RIVALT)
        ld (RWAIT),a
        ld a,(MOTHT)
        ld (MWAIT),a
        call SCREEN
        call DRAWNET
        call HUD
        call SHOW
        ld hl,JGO
        call PLAYALL
        ld a,(KEYS)
        ld (OLDK),a

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call READKEYS
        call PLANK
        TICK
        call BALLS
        call PANS
        TICK
        call SHARDS
        call GIFTS
        TICK
        call RIVAL
        call MOTHS
        TICK
        call WIND
        call TIMERS
        call SHOW
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE

        call DEMOKEY
        ld a,(PANES)            ; plus rien ne tient, plus rien ne tombe
        or a
        jp z,CLEARED
        ld a,(BALLN)
        or a
        jp z,LOST
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr nz,.quit
        ld a,(KEYP)
        rra
        call c,PAUSE
        ld hl,OLDM              ; M : musique, une fois par appui
        ld a,(KEYM)
        and 20H
        ld b,(hl)
        ld (hl),a
        cpl
        or b
        and 20H                 ; vient d'etre enfoncee si nul
        jp nz,MAIN
        ld hl,HUMON
        ld a,(hl)
        xor 1
        ld (hl),a
        jp MAIN
.demo:  ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        ld a,h
        or l
        jp nz,MAIN
        jp TITLE
.quit:  call RECORD
        jp TITLE

; La derniere balle est passee.
LOST:   ld hl,XLOST
        ld a,9
        call SAY
        ld b,30
.wait:  push bc
        exx
        ld b,TICKS
        exx
        call SHOW
        call SOUND
        call IDLE
        call DEMOKEY
        pop bc
        djnz .wait
        ld a,(FALLN)            ; un pan en l'air finit de tomber
        or a
        call nz,SMASH
        ld hl,LIVES
        dec (hl)
        jr z,.over
        ld a,(PANES)
        or a
        jp nz,NEWBALL
        jr CLEARED
.over:  ld a,(DEMO)
        or a
        jp nz,TITLE
        call RECORD
        call HUD
        ld hl,VIDEO+11*64+24
        ld de,TOVER
        call PUTSW
        ld hl,JOVER
        call PLAYALL
        ld a,45
        call FREEZE
        jp TITLE

; Plus un carreau. Prime de 500 points.
CLEARED: xor a
        ld (MSGT),a
        call HUD
        ld a,(DEMO)
        or a
        jr nz,.short
        ld hl,VIDEO+7*64+21
        ld de,TCLEAR
        call PUTSW
        ld bc,500H
        call SCOREUP
.short: ld hl,JCLEAR
        call PLAYALL
        ld a,14
        call FREEZE
        ld a,(DEMO)
        or a
        jp nz,NEWGAME           ; la demonstration passe a une autre verriere
        jp NEWSTAGE

; ======================================================================
; TOUCHES
; ======================================================================
; HELD : ce qui est enfonce. PUSH : images ou la planche reste levee, puis
; repos, de 14 a 1.
READKEYS: ld a,(DEMO)
        or a
        ld a,(KEYS)
        call nz,ROBOT
        ld b,a
        ld (HELD),a
        ld hl,OLDK
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        ld hl,PUSH
        and 80H
        jr z,.down
        ld ix,BALL              ; une balle tenue part
        ld b,3
        ld c,0
.l:     ld a,(ix+BS)
        cp 2
        jr nz,.next
        inc c
        push bc
        call LAUNCH
        pop bc
.next:  ld de,BSIZE
        add ix,de
        djnz .l
        ld hl,PUSH
        ld a,c
        or (hl)
        jr nz,.down
        ld (hl),15
        ld hl,XPUSH
        ld a,2
        call SAY
        ld hl,PUSH
.down:  ld a,(hl)
        or a
        ret z
        dec (hl)
        ret

; La machine joue : elle suit la balle la plus basse, en visant de travers.
ROBOT:  ld ix,BALL
        ld b,3
        ld c,0                  ; C sa hauteur, D son X
        ld d,60
.l:     ld a,(ix+BS)
        or a
        jr z,.next
        ld a,(ix+BY)
        bit 1,(ix+BD)
        jr z,.down
        srl a                   ; celles qui montent comptent moins
        srl a
.down:  cp c
        jr c,.next
        ld c,a
        ld d,(ix+BX)
.next:  push de
        ld de,BSIZE
        add ix,de
        pop de
        djnz .l
        TICK
        ld a,(AIM)
        add a,d
        ld d,a                  ; ce que doit atteindre le milieu
        ld a,(WIDE)
        srl a
        ld b,a
        ld a,(PX)
        add a,b
        sub d
        ld b,0
        jr c,.right
        cp 3
        jr c,.fire
        ld b,20H
        jr .fire
.right: cp 254
        jr nc,.fire
        ld b,40H
.fire:  ld a,(FRAME)            ; Espace de temps en temps
        and 31
        ld a,b
        ret nz
        or 80H
        ret

; ======================================================================
; LA PLANCHE ET LA BALLE
; ======================================================================
PLANK:  ld a,(HELD)
        and 60H
        ld hl,RUN
        jr z,.stop
        ld c,a
        ld a,(OLDDIR)
        cp c
        ld a,c
        ld (OLDDIR),a
        jr z,.same
        ld (hl),0
.same:  ld a,(hl)
        cp 5
        jr nc,.full
        inc (hl)
.full:  ld hl,PACES
        call ADDA
        ld e,(hl)
        ld hl,STEPN
        ld a,(hl)
        add a,e
        ld (hl),a
        ld a,(PX)
        bit 5,c
        jr nz,.left
        ld hl,FACE
        ld (hl),1
        add a,e
        ld e,a
        ld a,(WIDE)
        ld d,a
        ld a,124
        sub d
        cp e
        jr c,.set
        ld a,e
        jr .set
.left:  ld hl,FACE
        ld (hl),0
        sub e
        cp 4
        jr nc,.set
        ld a,4
.set:   ld (PX),a
        ret
.stop:  ld (hl),0
        ld (STEPN),a
        ret
PACES:  DB 1,2,3,3,4,4

BALLS:  ld ix,BALL
        ld b,3
.l:     push bc
        ld a,(ix+BS)
        or a
        jr z,.next
        dec a
        jr z,.fly
        ld a,(PX)               ; tenue : elle suit la planche
        add a,(ix+BO)
        cp 121
        jr c,.in
        ld a,120
.in:    ld (ix+BX),a
        ld (ix+BY),PLANKY-2
        dec (ix+BT)
        call z,LAUNCH
        jr .next
.fly:   ld b,4
.q:     push bc
        ld a,(ix+FX)
        add a,(ix+VX)
        ld (ix+FX),a
        call c,STEPX
        TICK
        ld a,(ix+FY)
        add a,(ix+VY)
        ld (ix+FY),a
        call c,STEPY
        TICK
        pop bc
        ld a,(ix+BS)
        dec a
        jr nz,.next
        djnz .q
        ld a,(ix+BU)            ; elle tourne en rond : un autre angle
        cp 30
        jr c,.next
        ld (ix+BU),0
        call RND
        and 3
        ld (ix+BA),a
        call SETV
.next:  ld de,BSIZE
        add ix,de
        pop bc
        djnz .l
        ret

; Un point de cote.
STEPX:  bit 0,(ix+BD)
        jr nz,.left
        ld a,(ix+BX)
        inc a
        ld (NX),a
        add a,3
        cp 124
        jr nc,.wall
        jr .test
.left:  ld a,(ix+BX)
        dec a
        ld (NX),a
        cp 4
        jr c,.wall
.test:  ld d,a
        ld e,(ix+BY)
        call CELLAT
        jr nz,.hit
        inc e
        call CELLAT
        jr nz,.hit
.go:    ld a,(NX)
        ld (ix+BX),a
        ret
.hit:   call STRIKE
        jr c,.go                ; le diamant : elle traverse
        jr .turn
.wall:  inc (ix+BU)
        ld hl,XWALL
        ld a,1
        call SAY
.turn:  ld a,(ix+BD)
        xor 1
        ld (ix+BD),a
        ret

; Un point en hauteur.
STEPY:  bit 1,(ix+BD)
        jr z,.down
        ld a,(ix+BY)
        dec a
        ld (NX),a
        cp 4
        jr c,.wall
        ld e,a
        jr .test
.down:  ld a,(ix+BY)
        inc a
        ld (NX),a
        cp PLANKY-1             ; la planche ?
        jp z,.board
        cp 45
        jr z,.net
        jr nc,.gone
        ld e,a
        inc e
.test:  ld a,(ix+BX)            ; le milieu d'abord, puis les coins
        inc a
        ld d,a
        call CELLAT
        jr nz,.hit
        inc d
        inc d
        call CELLAT
        jr nz,.hit
        ld d,(ix+BX)
        call CELLAT
        jr nz,.hit
.go:    ld a,(NX)
        ld (ix+BY),a
        ret
.hit:   call STRIKE
        jr c,.go
        jr .turn
.wall:  ld hl,XWALL
        ld a,1
        call SAY
        inc (ix+BU)
.turn:  ld a,(ix+BD)
        xor 2
        ld (ix+BD),a
        ret
.net:   ld hl,NET               ; la bache la renvoie, une fois
        ld a,(hl)
        or a
        jr z,.go
        ld (hl),0
        call DRAWNET
        ld hl,XNET
        ld a,6
        call SAY
        jr .turn
.gone:  ld (ix+BS),0
        ld hl,BALLN
        dec (hl)
        ret
.board: ld hl,PX
        ld a,(ix+BX)
        add a,3
        sub (hl)
        jr c,.go
        ld c,a                  ; C : place sur la planche, de 0 a WIDE + 2
        ld a,(WIDE)
        add a,3
        cp c
        jr c,.go
        jr z,.go
; Renvoyee. Tous les huit coups, la partie s'accelere.
        ld (ix+BU),0
        call RND
        and 15
        sub 7
        ld (AIM),a
        ld hl,HITS
        inc (hl)
        ld a,(hl)
        and 7
        jr nz,.pace
        ld hl,SPEED
        ld a,(hl)
        cp SPEEDS-1
        jr nc,.pace
        inc (hl)
.pace:  ld a,(PUSH)
        cp 10
        ld a,0
        ld hl,XPLANK
        jr c,.soft
        inc a                   ; planche levee : elle part fort
        ld hl,XSMASH
.soft:  ld (ix+BF),a
        ld a,3
        call SAY
        ld a,(STICKY)
        or a
        jr z,AIMED
        dec a
        ld (STICKY),a
        ld a,(PX)               ; mastic : elle colle
        ld b,a
        ld a,(ix+BX)
        sub b
        jr nc,.in
        xor a
.in:    ld (ix+BO),a
        ld (ix+BS),2
        ld (ix+BT),80
        ret

; Part vers le haut. C, place sur la planche, donne l'angle : au bord, presque
; a plat ; au milieu, presque droit.
AIMED:  ld a,(WIDE)
        add a,3
        ld e,a
        ld l,c                  ; C x 8 / (WIDE + 3)
        ld h,0
        ld d,h
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,255
.div:   inc b
        or a
        sbc hl,de
        jr nc,.div
        ld a,b
        cp 4
        ld c,2                  ; vers le haut, a droite
        jr nc,.right
        ld c,3
        cpl
        add a,8                 ; 3 - A + 4
.right: sub 4
        and 3
        ld (ix+BA),a
        ld (ix+BD),c
; Vitesse d'apres l'angle et l'allure.
SETV:   ld a,(SPEED)
        add a,a
        add a,a
        add a,(ix+BA)
        add a,a
        ld hl,SPEEDT
        call ADDA
        ld a,(hl)
        ld (ix+VX),a
        inc hl
        ld a,(hl)
        ld (ix+VY),a
        ret

LAUNCH: ld (ix+BS),1
        ld a,(ix+BO)
        add a,3
        ld c,a
        ld hl,XPLANK
        ld a,3
        call SAY
        jr AIMED

ADDA:   add a,l
        ld l,a
        ret nc
        inc h
        ret

; Le carreau au point D, E -> HL ; nul s'il n'y en a pas. Garde DE.
CELLAT: ld a,e
        cp 33
        jr nc,.none
        add a,ROWOF&255
        ld l,a
        ld h,ROWOF/256
        ld l,(hl)
        ld a,d
        sub 4
        rrca
        rrca
        rrca
        and 15
        or l
        ld l,a
        ld h,CELLS/256
        ld a,(hl)
        or a
        ret p
.none:  xor a
        ret

; La balle IX touche le carreau HL. Retenue si elle le traverse.
STRIKE: ld a,(hl)
        cp IRON
        jr z,.iron
        ld (ix+BU),0
        ld a,(CUTT)
        or a
        jr nz,.cut
        ld b,1
        ld a,(ix+BF)
        or a
        jr z,.soft
        inc b
        ld (ix+BF),0
.soft:  call DAMAGE
        or a
        ret
.cut:   ld b,9
        call DAMAGE
        scf
        ret
.iron:  inc (ix+BU)
        ld hl,XIRON
        ld a,2
        call SAY
        or a
        ret

; B coups au carreau HL.
DAMAGE: ld c,(hl)
.l:     push hl
        ld a,(hl)
        ld hl,NEXTS
        call ADDA
        ld a,(hl)
        pop hl
        ld (hl),a
        or a
        jr z,.broken
        djnz .l
        call DRAWCELL
        ld bc,10H
        call SCOREUP
        ld hl,XCRACK
        ld a,4
        jp SAY
.broken: call DRAWCELL
        push hl
        ld a,c
        ld hl,WORTH
        call ADDA
        ld a,(hl)
        push bc
        ld c,a
        ld b,0
        call SCOREUP
        pop bc
        ld hl,PANES
        dec (hl)
        ld a,1
        ld (LOOSE),a
        ld hl,XBREAK
        ld a,5
        call SAY
        pop hl
        push hl
        ld a,1                  ; un eclat qui fend, un autre pour rien
        ld b,2
        call SPLINTER
        xor a
        ld b,6
        call SPLINTER
        pop hl
        ld a,c                  ; un vitrail cache toujours un cadeau
        and 14
        cp STAIN0-1
        jr z,GIVE
        call RND
        cp 26                   ; un autre carreau, une fois sur dix
        ret nc
; Un cadeau tombe de la case HL.
GIVE:   ld de,GIFT
        ld a,(de)
        or a
        jr z,.free
        ld de,GIFT+3
        ld a,(de)
        or a
        ret nz
.free:  push hl
        call RND
        and 15
        ld hl,BAG
        call ADDA
        ld a,(hl)
        cp SNACK                ; un seul casse-croute par verriere
        jr nz,.ok
        ld hl,FED
        cp (hl)
        ld (hl),a
        jr nz,.ok
        ld a,THREE
.ok:    pop hl
        ld (de),a
        inc de
        call CORNER
        ld a,b
        ld (de),a
        inc de
        ld a,c
        add a,5
        ld (de),a
        ret

; Le coin en haut a gauche de la case HL -> B, C, en points. Garde DE, HL.
CORNER: ld a,l
        and 15
        add a,a
        add a,a
        add a,a
        add a,4
        ld b,a
        ld a,l
        and 0F0H
        rrca
        rrca
        rrca
        ld c,a                  ; ligne x 2
        add a,a
        add a,c
        add a,3
        ld c,a
        ret

; Un eclat sous la case HL, a B points de son bord ; A : 1 s'il fend. Garde C,
; HL.
SPLINTER: push bc
        push hl
        ld e,a
        ld d,b
        ld hl,SHARD
        ld b,SHARDN
.l:     ld a,(hl)
        or a
        jr z,.free
        inc hl
        inc hl
        inc hl
        inc hl
        djnz .l
        pop hl
        pop bc
        ret
.free:  ex (sp),hl
        call CORNER
        ex (sp),hl
        ld a,c
        add a,6
        ld (hl),a               ; Y, X, fend, age
        inc hl
        ld a,b
        add a,d
        ld (hl),a
        inc hl
        ld (hl),e
        inc hl
        ld (hl),0
        pop hl
        pop bc
        ret

; Le dessin de la case HL dans BUF. Garde BC, HL.
DRAWCELL: push hl
        push bc
        ld a,(hl)
        and 127
        jr nz,.any
        ld a,l
        cp 16
        ld a,0
        jr nc,.any
        ld a,BEAM               ; en haut, une barre
.any:   call PLACE
        call PAINT
        pop bc
        pop hl
        ret

; La place dans BUF de la case HL -> HL. Garde A.
PLACE:  push af
        ld a,l
        and 15
        add a,a
        add a,a
        add a,66                ; la premiere rangee est celle du score
        ld e,a
        ld d,BUF/256
        ld a,l
        and 0F0H
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        pop af
        ret

; L'image A en HL : quatre caracteres sur deux rangees.
PAINT:  add a,a
        add a,a
        add a,a
        ld de,TILES
        add a,e
        ld e,a
        jr nc,.nc
        inc d
.nc:    ex de,hl
        ldi
        ldi
        ldi
        ldi
        ex de,hl
        ld bc,60
        add hl,bc
        ex de,hl
        TICK
        ldi
        ldi
        ldi
        ldi
        ret

; ======================================================================
; UN PAN S'EFFONDRE
; ======================================================================
PANS:   ld a,(FALLN)
        or a
        jr nz,.fall
        ld hl,LOOSE
        ld a,(hl)
        or a
        ret z
        ld (hl),0
        call FLOOD
        ld a,(FALLN)
        or a
        ret z
        ld a,6                  ; il craque, puis tombe
        ld (FALLT),a
        xor a
        ld (FOFF),a
        ld hl,XCREAK
        ld a,6
        jp SAY
.fall:  ld hl,FALLT
        dec (hl)
        ret nz
        ld (hl),2
        ld hl,FLIST             ; quelque chose dessous ?
        ld a,(FALLN)
        ld b,a
.test:  push hl
        ld l,(hl)
        call UNDER
        pop hl
        jp nz,SMASH
        inc hl
        TICK
        djnz .test
        ld hl,FLIST             ; une rangee plus bas, du bas vers le haut
        ld a,(FALLN)
        ld b,a
.down:  push hl
        push bc
        ld l,(hl)
        call FALLAT
        push hl
        ld bc,64
        add hl,bc
        call PAINT
        pop hl
        ld a,80H
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        TICK
        pop bc
        pop hl
        inc hl
        djnz .down
        ld hl,FOFF
        inc (hl)
        ret

; Le carreau L qui tombe -> HL sa place du moment dans BUF, A son image.
FALLAT: ld h,CELLS/256
        ld a,(hl)
        and 127
        call PLACE
        ex de,hl
        push af
        ld a,(FOFF)
        rrca
        rrca
        ld l,a
        and 3
        ld h,a
        ld a,l
        and 0C0H
        ld l,a
        pop af
        add hl,de
        ret

; Sous le carreau L qui tombe : non nul si la rangee suivante est prise. HL la
; case qui l'arrete, H nul pour le sol.
UNDER:  ld a,l
        and 0F0H
        rrca
        rrca
        rrca
        ld e,a
        ld a,(FOFF)
        add a,e
        add a,2                 ; rangee atteinte, comptee depuis la verriere
        cp 13
        jr nc,.floor
        cp 10
        jr nc,.free
        and 14
        rlca
        rlca
        rlca
        ld e,a
        ld a,l
        and 15
        or e
        ld l,a
        ld h,CELLS/256
        ld a,(hl)
        or a
        ret p
.free:  xor a
        ret
.floor: ld h,0
        or a
        ret

; Le pan se brise : 50 points par carreau, et ce qui l'arrete se fend.
SMASH:  ld hl,FLIST
        ld a,(FALLN)
        ld b,a
        ld de,0                 ; DE les points
.l:     push bc
        push hl
        ld a,e
        add a,50H
        daa
        ld e,a
        ld a,d
        adc a,0
        daa
        ld d,a
        push de
        ld l,(hl)
        push hl
        call FALLAT
        xor a
        call PAINT
        TICK
        pop hl
        call UNDER
        jr z,.next
        ld a,h
        or a
        jr z,.next
        ld a,(hl)
        cp IRON
        jr z,.next
        ld b,1
        call DAMAGE
.next:  pop de
        pop hl
        ld c,(hl)               ; il n'est plus la
        push hl
        ld l,c
        ld h,CELLS/256
        ld (hl),0
        ld hl,PANES
        dec (hl)
        pop hl
        pop bc
        inc hl
        djnz .l
        ld b,d
        ld c,e
        call SCOREUP
        ld hl,FALLN
        ld c,(hl)
        ld (hl),0
        ld a,1
        ld (LOOSE),a
        ld hl,XPAN
        ld a,7
        call SAY
        ld a,c
        cp 3
        ret c
        push bc
        ld a,(FLIST)            ; un grand pan : un cadeau
        ld l,a
        ld h,CELLS/256
        call GIVE
        ld de,TPAN
        call TELL
        pop bc
        ld a,c
        ld hl,VIDEO+22
        jp PUT2

; Ce qui ne tient plus : bit 7 des cases, et FLIST. Une ligne tient dans quatre
; octets de OCC : les carreaux, puis ceux qui tiennent.
FLOOD:  ld ix,OCC
        ld hl,CELLS+14
.row:   ld bc,0
        ld de,0
.c:     sla c
        rl b
        sla e
        rl d
        ld a,(hl)
        or a
        jr z,.z
        inc e
        cp IRON
        jr nz,.z
        inc c
.z:     ld a,l
        dec l
        and 15
        jr nz,.c
        TICK
        ld a,l
        inc a                   ; la premiere ligne tient au toit
        jr nz,.keep
        ld b,d
        ld c,e
.keep:  ld (ix+0),e
        ld (ix+1),d
        ld (ix+2),c
        ld (ix+3),b
        ld de,4
        add ix,de
        ld a,l
        add a,31
        ld l,a
        cp 80
        jr c,.row
; De proche en proche, jusqu'a ce que rien ne change.
.again: ld ix,OCC
        ld bc,500H              ; C : quelque chose a change
.r:     ld l,(ix+2)
        ld h,(ix+3)
        ld d,h
        ld e,l
        add hl,hl
        srl d
        rr e
        ld a,l
        or e
        or (ix+2)
        or (ix-2)
        or (ix+6)
        and (ix+0)
        cp (ix+2)
        jr z,.lo
        ld (ix+2),a
        inc c
.lo:    ld a,h
        or d
        or (ix+3)
        or (ix-1)
        or (ix+7)
        and (ix+1)
        cp (ix+3)
        jr z,.hi
        ld (ix+3),a
        inc c
.hi:    ld de,4
        add ix,de
        TICK
        djnz .r
        ld a,c
        or a
        jr nz,.again
; Le reste tombe. La liste va du bas vers le haut.
        ld ix,OCC+16
        ld hl,CELLS+4*16
        ld de,FLIST
.row2:  ld a,(ix+2)
        cpl
        and (ix+0)
        ld c,a
        ld a,(ix+3)
        cpl
        and (ix+1)
        ld b,a
.c2:    ld a,b
        or c
        jr z,.done
        srl b
        rr c
        jr nc,.no
        set 7,(hl)
        ld a,l
        ld (de),a
        inc de
.no:    inc l
        jr .c2
.done:
        TICK
        ld bc,-4
        add ix,bc
        ld a,l
        and 0F0H
        sub 16
        ld l,a
        jr nc,.row2
        ld a,e
        sub FLIST&255
        ld (FALLN),a
        ret

; ======================================================================
; ECLATS, CADEAUX
; ======================================================================
SHARDS: ld hl,SHARD
        ld b,SHARDN
.l:     push bc
        push hl
        ld a,(hl)
        or a
        jr z,.next
        ld c,1                  ; de plus en plus vite
        inc hl
        inc hl
        inc hl
        inc (hl)
        ld a,(hl)
        cp 9
        jr c,.slow
        inc c
.slow:  pop hl
        push hl
        ld a,(hl)
        add a,c
        ld (hl),a
        ld e,a
        inc hl
        ld d,(hl)
        cp 33
        jr nc,.low
        inc hl
        ld c,(hl)
        call CELLAT
        jr z,.next
        cp IRON
        jr z,.gone
        ld a,c
        or a
        jr z,.gone
        ld b,1
        pop de                  ; la place se libere d'abord
        push de
        xor a
        ld (de),a
        call DAMAGE
        jr .next
.low:   cp PLANKY
        jr c,.next
        cp 47
        jr nc,.gone
        ld a,(PX)
        ld b,a
        ld a,d
        inc a
        sub b
        jr c,.next
        ld b,a
        ld a,(WIDE)
        cp b
        jr c,.next
        call COLLECT
.gone:  pop hl
        push hl
        ld (hl),0
.next:  pop hl
        inc hl
        inc hl
        inc hl
        inc hl
        pop bc
        TICK
        djnz .l
        ret

; Un eclat ramasse. A 24, une bache.
COLLECT: ld bc,5
        call SCOREUP
        ld hl,XPING
        ld a,2
        call SAY
        ld hl,GLASS
        inc (hl)
        ld a,(hl)
        cp FULL
        jr c,HUDGLASS
        ld (hl),0
        call HUDGLASS
        ld de,TSHEET
        jr SPREAD
HUDGLASS: ld a,(MSGT)
        or a
        ret nz
        ld a,(GLASS)
        ld hl,VIDEO+45
        jp PUT2

; La bache, sous la planche.
SPREAD: ld a,1
        ld (NET),a
        call TELL
        ld hl,XGIFT
        ld a,6
        call SAY
DRAWNET: ld a,(NET)
        or a
        ld de,8080H
        jr z,.fill
        ld de,90A0H
.fill:  ld hl,BUF+15*64+2
        ld b,30
.l:     ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        djnz .l
        ret

GIFTS:  ld a,(FRAME)
        rra
        ret c
        ld hl,GIFT
        call .one
        ld hl,GIFT+3
.one:   ld a,(hl)
        or a
        ret z
        push hl
        inc hl
        ld d,(hl)
        inc hl
        inc (hl)
        ld a,(hl)
        pop hl
        cp PLANKY-1
        ret c
        cp 47
        jr c,.catch
        ld (hl),0
        ret
.catch: ld a,(PX)               ; sur huit points de large
        ld b,a
        ld a,d
        add a,7
        sub b
        ret c
        ld b,a
        ld a,(WIDE)
        add a,6
        cp b
        ret c
        ld a,(hl)
        ld (hl),0
        push af
        ld bc,50H
        call SCOREUP
        ld hl,XGIFT
        ld a,6
        call SAY
        pop af
        dec a
        jr z,.longer
        dec a
        jr z,.putty
        dec a
        jr z,.cutter
        dec a
        jr z,.three
        dec a
        jr z,.sheet
        dec a
        jr z,.clock
        ld hl,LIVES
        ld a,(hl)
        cp 9
        jr nc,.full
        inc (hl)
.full:  ld de,TSNACK
        jp TELL
.longer: ld a,30
        ld (WIDE),a
        ld hl,PX                ; elle ne sort pas du cadre
        ld a,94
        cp (hl)
        jr nc,.fits
        ld (hl),a
.fits:  ld de,TLONG
        jp TELL
.putty: ld a,5
        ld (STICKY),a
        ld de,TPUTTY
        jp TELL
.cutter: ld a,216
        ld (CUTT),a
        ld de,TCUTTER
        jp TELL
.sheet: ld de,TSHEET
        jp SPREAD
.clock: ld a,(SPEED0)
        ld (SPEED),a
        ld ix,BALL
        ld b,3
.slow:  push bc
        call SETV
        ld de,BSIZE
        add ix,de
        pop bc
        djnz .slow
        ld de,TCLOCK
        jp TELL
.three: ld ix,BALL              ; la premiere qui vole se dedouble
        ld b,3
.find:  ld a,(ix+BS)
        dec a
        jr z,.got
        ld de,BSIZE
        add ix,de
        djnz .find
        ld ix,BALL              ; toutes tenues : elle part
        ld b,3
.any:   ld a,(ix+BS)
        or a
        jr nz,.free
        ld de,BSIZE
        add ix,de
        djnz .any
        ret
.free:  call LAUNCH
.got:   push ix
        pop hl
        ld de,BALL
        ld b,3
        ld c,1
.copy:  ld a,(de)
        or a
        jr nz,.busy
        push bc
        push hl
        push de
        ld bc,BSIZE
        ldir
        pop ix                  ; la copie, par un autre chemin
        push ix
        ld a,(ix+BA)
        pop de
        pop hl
        pop bc
        add a,c
        inc c
        and 3
        ld (ix+BA),a
        ld a,(ix+BD)
        xor 1
        ld (ix+BD),a
        push hl
        push de
        push bc
        call SETV
        ld hl,BALLN
        inc (hl)
        pop bc
        pop de
        pop hl
.busy:  push hl
        ld hl,BSIZE
        add hl,de
        ex de,hl
        pop hl
        djnz .copy
        ld de,TTHREE
        jp TELL

; ======================================================================
; LE CONCURRENT, LES PAPILLONS
; ======================================================================
; RSTATE : 0 absent, 1 descend, 2 pose, 3 remonte, 4 tombe.
RIVAL:  ld a,(RIVALT)
        or a
        ret z
        ld a,(RSTATE)
        or a
        jr nz,.here
        ld a,(FRAME)
        and 7
        ret nz
        ld hl,RWAIT
        dec (hl)
        ret nz
        ld (hl),3               ; s'il ne trouve rien, il revient vite
        ld a,(VISITS)           ; six fois au plus
        cp 6
        ret nc
        ld a,(PANES)
        cp 6
        ret c
        ld a,(FALLN)
        or a
        ret nz
        call RND
        and 15
        cp 15
        ret z
        ld l,a                  ; sous le plus haut carreau manquant
        ld h,CELLS/256
        ld b,4
.look:  ld a,(hl)
        or a
        jr z,.hole
        ret m
        ld a,l
        add a,16
        ld l,a
        djnz .look
        ret
.hole:  ld (RCELL),hl
        ex de,hl
        ld hl,VISITS
        inc (hl)
        ex de,hl
        call CORNER
        ld a,b
        ld (RX),a
        ld a,c
        add a,5
        ld (RGOAL),a
        ld a,8
        ld (RY),a
        ld a,1
        ld (RSTATE),a
        ld a,(RIVALT)
        ld (RWAIT),a
        ld de,TRIVAL
        call TELL
        ld hl,XROPE
        ld a,4
        jp SAY
.here:  cp 4
        jr z,.falls
        call RHIT
        ld a,(RSTATE)
        dec a
        jr z,.goes
        dec a
        jr z,.works
        dec a
        ret nz
        ld hl,RY                ; il remonte
        dec (hl)
        ld a,(hl)
        cp 8
        ret nc
        xor a
        ld (RSTATE),a
        ret
.goes:  ld a,(FRAME)
        rra
        ret c
        ld hl,RY
        ld a,(RGOAL)
        cp (hl)
        jr z,.there
        inc (hl)
        ret
.there: ld a,2
        ld (RSTATE),a
        ld a,56
        ld (RTIME),a
        ret
.works: ld hl,RTIME
        dec (hl)
        ld a,(hl)
        jr z,.done
        and 7
        ret nz
        ld hl,XKNOCK
        ld a,3
        jp SAY
.falls: ld hl,RY
        inc (hl)
        inc (hl)
        ld a,(hl)
        cp 47
        ret c
        xor a
        ld (RSTATE),a
        ret
.done:  ld a,3
        ld (RSTATE),a
        ld hl,(RCELL)
        ld a,(hl)               ; la place est encore libre, et tient ?
        or a
        ret nz
        ld a,l
        sub 16
        jr c,.roof
        ld e,a
        ld d,h
        ld a,(de)
        dec a
        ret m
.roof:  ld (hl),CLEAR0
        call DRAWCELL
        ld hl,PANES
        inc (hl)
        ld hl,XSET
        ld a,5
        jp SAY

; Une balle le touche ? Il tombe : 200 points.
RHIT:   ld ix,BALL
        ld b,3
.l:     ld a,(ix+BS)
        dec a
        jr nz,.next
        ld a,(RX)
        ld c,a
        ld a,(ix+BX)
        add a,3
        sub c
        cp 11
        jr nc,.next
        ld a,(RY)
        ld c,a
        ld a,(ix+BY)
        add a,6
        sub c
        cp 7
        jr nc,.next
        ld a,(ix+BD)
        xor 2
        ld (ix+BD),a
        ld a,4
        ld (RSTATE),a
        ld bc,200H
        call SCOREUP
        ld de,TFELL
        call TELL
        ld hl,XFALL
        ld a,7
        jp SAY
.next:  ld de,BSIZE
        add ix,de
        djnz .l
        ret

; Un papillon : X (0 s'il est absent), sens, pas de vol. Il devie la balle.
MOTHS:  ld a,(MOTHT)
        or a
        ret z
        ld a,(FRAME)
        and 7
        jr nz,.fly
        ld hl,MWAIT
        dec (hl)
        jr nz,.fly
        ld (hl),a
        ld a,(MOTHT)
        ld (hl),a
        ld hl,MOTH
        ld a,(hl)
        or a
        jr z,.come
        ld hl,MOTH+3
        ld a,(hl)
        or a
        jr nz,.fly
.come:  call RND
        ld b,a
        and 1
        ld c,a
        ld a,4
        jr z,.side
        ld a,115
.side:  ld (hl),a
        inc hl
        ld (hl),c
        inc hl
        ld (hl),b
.fly:   ld hl,MOTH
        call .one
        ld hl,MOTH+3
.one:   ld a,(hl)
        or a
        ret z
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        inc (hl)
        dec hl
        dec hl
        ld a,(FRAME)            ; une image sur deux
        rra
        jr c,.still
        ld a,b
        dec c
        jr z,.left
        inc a
        jr .move
.left:  dec a
.move:  ld (hl),a
        cp 3
        jr z,.out
        cp 116
        jr nz,.still
.out:   ld (hl),0
        ret
.still: push hl
        call MOTHY
        ld d,b
        ld e,c
        ld ix,BALL
        ld b,3
.l:     ld a,(ix+BS)
        dec a
        jr nz,.next
        ld a,(ix+BX)
        add a,3
        sub d
        cp 11
        jr nc,.next
        ld a,(ix+BY)
        add a,4
        sub e
        cp 5
        jr nc,.next
        ld a,(ix+BD)
        xor 2
        ld (ix+BD),a
        pop hl
        ld (hl),0
        ld bc,50H
        call SCOREUP
        ld hl,XMOTH
        ld a,4
        jp SAY
.next:  push de
        ld de,BSIZE
        add ix,de
        pop de
        djnz .l
        pop hl
        ret

; Le papillon HL -> B son X, C ses pieds.
MOTHY:  ld b,(hl)
        inc hl
        inc hl
        ld a,(hl)
        rra
        and 15
        ld hl,WAVE
        call ADDA
        ld c,(hl)
        ret
WAVE:   DB 34,33,32,31,31,32,33,34,35,36,37,38,38,37,36,35

; ======================================================================
; LE TEMPS QUI PASSE
; ======================================================================
; Quand il ne reste que quatre carreaux, le vent les fend un a un.
WIND:   ld a,(PANES)
        cp 5
        ret nc
        ld hl,WINDT
        inc (hl)
        ld a,(hl)
        cp 160
        ret c
        ld (hl),0
        call RND
        ld b,80
.l:     and 127
        cp 80
        jr c,.in
        sub 80
.in:    ld l,a
        ld h,CELLS/256
        ld a,(hl)
        dec a
        cp IRON-1
        jr c,.found
        ld a,l
        inc a
        djnz .l
        ret
.found: ld b,1
        call DAMAGE
        ld de,TWIND
        jp TELL

TIMERS: ld hl,CUTT
        ld a,(hl)
        or a
        jr z,.msg
        dec (hl)
.msg:   ld hl,MSGT
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret nz
        jp HUD

; Message DE a la place du score, deux secondes.
TELL:   ld a,56
        ld (MSGT),a
        ld hl,VIDEO
        ld b,64
.l:     ld (hl),' '
        inc hl
        djnz .l
        TICK
        ld hl,VIDEO+2
        jp PUTSW

; ======================================================================
; A L'ECRAN
; ======================================================================
SHOW:   ld hl,UNDO
        ld (UPTR),hl
        ld hl,DOTS
        ld (DPTR),hl
        call PLANKS
        TICK
        ld hl,SHARD             ; les eclats
        ld b,SHARDN
.shard: push bc
        push hl
        ld c,(hl)
        ld a,c
        or a
        jr z,.none
        cp 48
        jr nc,.none
        inc hl
        ld b,(hl)
        call LINEAT
        call DOT
.none:  pop hl
        inc hl
        inc hl
        inc hl
        inc hl
        pop bc
        TICK
        djnz .shard
        call ROPE
        call CREW
        call FIGURES
        call BLIT
GIVEBACK: call ERASE
        ld hl,(DPTR)            ; les points rendent leur place, en remontant
.dots:  ld a,l
        or a
        ret z
        dec hl
        ld a,(hl)
        dec hl
        ld d,(hl)
        dec hl
        ld e,(hl)
        ld (de),a
        TICK
        jr .dots

; Allume les points A du caractere HL. Garde HL.
DOT:    ld c,a
        ex de,hl
        ld hl,(DPTR)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(de)
        ld (hl),a
        inc hl
        ld (DPTR),hl
        or c
        ld (de),a
        ex de,hl
        ret

; La planche, un point plus haut quand elle est levee.
PLANKS: ld a,(PUSH)
        cp 10
        ld a,(PLANKB)
        ld c,a
        jr c,.low
        dec c
.low:   ld a,(PX)
        ld b,a
        call LINEAT
        ld c,a
        ld a,(WIDE)
        srl a
        ld b,a
        ld a,(PX)
        rra
        jr nc,.l
        push bc                 ; X impair : une moitie a chaque bout
        ld a,c
        and 2AH
        call DOT
        pop bc
        inc l
        dec b
        push bc
        call .l
        pop bc
        ld a,c
        and 15H
        jr DOT
.l:     push bc
        ld a,c
        call DOT
        TICK
        pop bc
        inc l
        djnz .l
        ret

; La corde du concurrent.
ROPE:   ld a,(RSTATE)
        dec a
        cp 3
        ret nc
        ld a,(RY)
        sub 6
        ret c
        ld c,a
        ld a,(RX)
        add a,3
        ld b,a
.l:     ld a,c
        cp 3
        ret c
        push bc
        call LINEAT
        and 2AH
        call DOT
        TICK
        pop bc
        dec c
        jr .l

; Le vitrier et son apprenti, un a chaque bout.
CREW:   ld a,(STEPN)
        and 8
        ld hl,IMAN
        ld de,IBOY
        jr z,.step
        ld hl,IMAN2
        ld de,IBOY2
.step:  push de
        ld a,(PLANKB)
        add a,5
        ld c,a
        ld a,(PX)
        ld b,a
        ld a,(FACE)
        push bc
        call DRAW
        pop bc
        ld a,(WIDE)
        sub 8
        add a,b
        ld b,a
        pop hl
        ld a,(FACE)
        jp DRAW

FIGURES: ld a,(RSTATE)
        or a
        jr z,.gifts
        ld hl,IRIVAL
        cp 4
        jr z,.fell
        cp 2
        jr nz,.rival
        ld a,(FRAME)
        and 4
        jr z,.rival
.fell:  ld hl,IRIVAL2
.rival: ld a,(RX)
        ld b,a
        ld a,(RY)
        ld c,a
        xor a
        call DRAW
.gifts: ld hl,GIFT
        call .gift
        ld hl,GIFT+3
        call .gift
        ld hl,MOTH
        call .moth
        ld hl,MOTH+3
        call .moth
        ld ix,BALL
        ld b,3
.l:     push bc
        ld a,(ix+BS)
        or a
        jr z,.next
        ld b,(ix+BX)
        ld c,(ix+BY)
        inc c
        ld hl,IBALL
        ld a,(ix+BF)            ; frappee fort, ou au diamant, elle scintille
        ld d,a
        ld a,(CUTT)
        or d
        jr z,.plain
        ld a,(FRAME)
        and 2
        jr z,.plain
        ld hl,IBALL2
.plain: xor a
        call DRAW
.next:  ld de,BSIZE
        add ix,de
        pop bc
        djnz .l
        ret
.gift:  ld a,(hl)
        or a
        ret z
        inc hl
        ld b,(hl)
        inc hl
        ld c,(hl)
        dec a                   ; six octets par dessin
        ld e,a
        add a,a
        add a,e
        add a,a
        ld hl,IGIFTS
        call ADDA
        xor a
        jp DRAW
.moth:  ld a,(hl)
        or a
        ret z
        call MOTHY
        ld hl,IMOTH
        ld a,(FRAME)
        and 2
        jr z,.wing
        ld hl,IMOTH2
.wing:  xor a
        jp DRAW

; Dessin HL (nombre de lignes, puis un octet par ligne, tourne a gauche), X en B,
; pieds en C ; A : 0 tel quel, 1 pour le retourner.
; Un lisere noir d'un point le detache du decor. Ce qu'il cache va dans UNDO :
; trois rangees de cinq caracteres, l'adresse.
DRAW:   ld (DFACE),a
        ld a,(hl)
        inc hl
        ld (DROWS),a
        push hl
        neg
        add a,c
        inc a                   ; ligne du haut
        ld l,a
        ld h,DIV3/256
        ld d,(hl)
        ld a,b
        and 1
        ld (DODD),a
        ld a,b
        rra
        and 63
        ld b,a                  ; colonne
        ld a,d
        and 3CH                 ; rangee x 4, soit l'adresse / 16
        rlca
        rlca
        rlca
        rlca
        ld h,a
        and 0C0H
        or b
        ld l,a
        ld a,h
        and 3
        add a,BUF/256
        ld h,a
        ld c,3                  ; C : les deux points de la ligne
        ld a,d
        and 3
        jr z,.line
        ld c,12
        dec a
        jr z,.line
        ld c,48
.line:  push hl
        push bc
        TICK
        ld de,(UPTR)
        push hl
        ld bc,64
        REPT 5
        ldi
        ENDR
        add hl,bc
        ld c,64
        REPT 5
        ldi
        ENDR
        add hl,bc
        ld c,64
        REPT 5
        ldi
        ENDR
        pop bc
        ex de,hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (UPTR),hl
        TICK
        pop bc
        pop hl
        pop de                  ; DE : les octets du dessin
        ld a,(DROWS)
        ld b,a
.row:   push bc
        ld a,(DFACE)
        or a
        ld a,(de)
        inc de
        push de
        jr nz,.right
        ld e,a
        ld d,REVT/256
        ld a,(de)
.right: ld e,a
        ld a,(DODD)             ; S : les points, 9 bits au plus, dans DE
        or a
        ld d,0
        jr z,.even
        sla e
        rl d
.even:  ld a,e                  ; M : les memes et leurs voisins, dans B
        add a,a
        or e
        ld b,a
        ld a,d
        rra
        ld a,e
        rra
        or b
        ld b,a
        ld a,d                  ; cinquieme caractere
        or a
        ld a,3FH
        jr nz,.hi
        bit 7,e
        ld a,15H
        jr nz,.hi
        xor a
.hi:    ld (DHI),a
        ld a,d
        or a
        jr z,.lo
        ld d,15H
.lo:
        TICK
        bit 0,c                 ; amene les points sur la ligne
        jr nz,.ready
        rlc e
        rlc e
        rlc b
        rlc b
        bit 2,c
        jr nz,.ready
        rlc e
        rlc e
        rlc b
        rlc b
.ready:
        REPT 4
        ld a,b
        and c
        cpl
        and (hl)
        ld (hl),a
        ld a,e
        and c
        or (hl)
        ld (hl),a
        inc l
        rrc e
        rrc e
        rrc b
        rrc b
        ENDR
        ld a,(DHI)
        and c
        cpl
        and (hl)
        ld (hl),a
        ld a,d
        and c
        or (hl)
        ld (hl),a
        ld a,l
        sub 4
        ld l,a
        pop de
        pop bc
        rlc c                   ; ligne suivante
        rlc c
        bit 6,c
        jr z,.same
        ld c,3
        ld a,l
        add a,64
        ld l,a
        jr nc,.same
        inc h
.same:
        TICK
        dec b
        jp nz,.row
        ret

ERASE:  ld hl,(UPTR)
.l:     ld a,l
        or a
        ret z
        ld bc,-17
        add hl,bc
        push hl
        ld bc,15
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        push hl
        ld b,3
.r:
        REPT 5
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ENDR
        ld a,e
        add a,59
        ld e,a
        jr nc,.nc
        inc d
.nc:    djnz .r
        TICK
        pop hl
        jr .l

; Point B, ligne C -> HL dans BUF, A masque des deux points de la ligne.
LINEAT: ld h,DIV3/256
        ld l,c
        ld a,(hl)
        ld e,a
        rrca
        rrca
        and 15
        rrca
        rrca
        ld h,a
        and 0C0H
        ld l,a
        ld a,b
        rra
        and 63
        or l
        ld l,a
        ld a,h
        and 3
        add a,BUF/256
        ld h,a
        ld a,e
        and 3
        ld a,3
        ret z
        bit 0,e
        ld a,12
        ret nz
        ld a,48
        ret

BLIT:   ld hl,BUF+64
        ld de,VIDEO+64
        ld bc,960
.row:
        COPY16
        COPY16
        COPY16
        COPY16
        STIR
        ld a,b
        or c
        jp nz,.row
        ret

SCREEN: ld hl,VIDEO
CLEAR:  ld d,h
        ld e,l
        inc de
        ld bc,1023
        ld (hl),80H
        ldir
        ret

; La demonstration ne bat pas de record.
RECORD: ld a,(DEMO)
        or a
        ret nz
        ld hl,SCORE+2
        ld de,BEST+2
        ld b,3
.cmp:   ld a,(de)
        cp (hl)
        jr c,.better
        ret nz
        dec hl
        dec de
        djnz .cmp
        ret
.better: ld hl,SCORE
        ld de,BEST
COPY3:  ld bc,3
        ldir
        ret

; BC en decimal code : ajoute au score.
SCOREUP: ld hl,SCORE
        ld a,(hl)
        add a,c
        daa
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,b
        daa
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        daa
        ld (hl),a
        ld a,(MSGT)
        or a
        ld hl,VIDEO+7
        ld de,SCORE+2
        call z,PUT6
        TICK
        ld a,(SCORE+2)          ; une balle de plus tous les 10 000 points
        ld hl,EXTRA
        cp (hl)
        ret z
        ld (hl),a
        ld hl,LIVES
        ld a,(hl)
        cp 9
        ret nc
        inc (hl)
        ld hl,XLIFE
        ld a,8
        jp SAY

HUD:    ld hl,VIDEO
        ld b,64
.l:     ld (hl),' '
        inc hl
        djnz .l
        xor a
        ld (MSGT),a
        ld ix,PANELS
        TICK
        call WORDS
        TICK
        ld hl,VIDEO+7
        ld de,SCORE+2
        call PUT6
        ld hl,VIDEO+21
        ld de,BEST+2
        call PUT6
        ld a,(LIVES)
        add a,'0'
        ld (VIDEO+35),a
        TICK
        call STAGENO
        ld hl,VIDEO+61
        call PUT2
        jp HUDGLASS

; Le numero de la verriere, d'un tour a l'autre.
STAGENO: ld a,(ROUND)
        ld b,a
        add a,a
        add a,b
        add a,a
        add a,a                 ; 12 par tour
        ld b,a
        ld a,(STAGE)
        add a,b
        ret

; ======================================================================
; UNE VERRIERE
; ======================================================================
; Allure de depart, delai du concurrent en huit images (0 : aucun), delai des
; papillons, puis cinq lignes de quatre octets : la moitie gauche et le milieu,
; un etat par chiffre.
BUILD:  ld hl,BUF
        call CLEAR
        ld hl,CELLS
        ld de,CELLS+1
        ld bc,127
        ld (hl),0
        ldir
        call STAGEAT
        ex de,hl
        call PASS
        call PASS
        ld a,(ROUND)            ; plus vite a chaque tour
        ld b,a
        ld a,(de)
        inc de
        add a,b
        cp SPEEDS
        jr c,.fast
        ld a,SPEEDS-1
.fast:  ld (SPEED0),a
        ld a,(de)
        inc de
        ld (RIVALT),a
        ld a,(de)
        inc de
        ld (MOTHT),a
        ld hl,CELLS
        ld bc,0                 ; C les carreaux a casser
.row:   push hl
        ld a,l
        add a,14
        ld l,a
        ex (sp),hl              ; pile : la case symetrique
.byte:  ld a,(de)
        rrca
        rrca
        rrca
        rrca
        call .put
        ld a,(de)
        inc de
        call .put
        bit 3,l
        jr z,.byte
        ex (sp),hl
        pop hl
        ld a,l
        and 0F0H
        add a,16
        ld l,a
        cp 80
        jr c,.row
        ld a,c
        ld (PANES),a
        xor a
        ld (LOOSE),a
        ld (FALLN),a
        ld (FED),a
        ld (WINDT),a
        ld (VISITS),a
        ld hl,CELLS             ; tout dessiner
.draw:  ld a,l
        and 15
        cp 15
        call nz,DRAWCELL
        inc l
        ld a,l
        cp 80
        jr c,.draw
        ld hl,BUF+64            ; les montants
        ld b,15
        ld de,61
.post:  ld (hl),0A7H
        inc hl
        ld (hl),95H
        add hl,de
        ld (hl),0AAH
        inc hl
        ld (hl),9BH
        inc hl
        djnz .post
        ret
; Le chiffre A dans les deux moities ; HL avance.
.put:   and 15
        ld (hl),a
        ld b,a
        dec a
        cp IRON-1
        jr nc,.iron
        inc c
        ld a,l
        and 15
        cp 7
        jr z,.iron
        inc c
.iron:  inc l
        pop ix                  ; l'adresse de retour
        ex (sp),hl
        ld (hl),b
        dec l
        ex (sp),hl
        jp (ix)

STAGEAT: ld a,(STAGE)
        dec a
        add a,a
        ld hl,STAGETAB
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ret

; DE apres le texte.
PASS:   ld a,(de)
        inc de
        or a
        jr nz,PASS
        ret

CARD:   call SCREEN
        ld hl,VIDEO+4*64+25
        ld de,TSTAGE
        call PUTSW
        inc hl
        call STAGENO
        call PUT2
        call STAGEAT
        ex de,hl
        ld b,6
        call CENTRE
        ld b,9
        call CENTRE
        ld hl,JCARD
        call PLAYALL
        ld a,40
.wait:  push af
        ld a,1
        call FREEZE
        ld a,(KEYS)
        and 80H
        pop bc
        ret nz
        ld a,b
        dec a
        jr nz,.wait
        ret

FINALE: ld a,(DEMO)
        or a
        ret nz
        call SCREEN
        ld ix,ENDW
        call WORDS
        ld hl,JEND
        call PLAYALL
        ld a,60
        jp FREEZE

DRAWTITLE: call SCREEN
        ld hl,BUF
        call CLEAR
        ld hl,LOGO
        ld de,BUF+64
        ld bc,192
        ldir
        ld ix,TITLEW
        call WORDS
        ld hl,VIDEO+8
        ld de,SCORE+2
        call PUT6
        ld hl,VIDEO+56
        ld de,BEST+2
        call PUT6
        ld a,20
        ld (WIDE),a
        ld a,4
        ld (PX),a
        ld a,39
        ld (PLANKB),a
        xor a
        ld (PUSH),a
        ld (HOP),a
        inc a
        ld (FACE),a
SHOWFIRST: ld hl,BUF+15*64+57
        ld a,(FIRST)
        call PUT2
; Sur la page de titre, ils vont et viennent, et la balle saute.
PARADE: ld hl,UNDO
        ld (UPTR),hl
        ld hl,DOTS
        ld (DPTR),hl
        ld hl,STEPN
        ld a,(hl)
        add a,8
        ld (hl),a
        ld hl,PX
        ld a,(FACE)
        or a
        jr z,.left
        inc (hl)
        inc (hl)
        ld a,(hl)
        cp 100
        jr c,.go
        xor a
        jr .turn
.left:  dec (hl)
        dec (hl)
        ld a,(hl)
        cp 5
        jr nc,.go
        ld a,1
.turn:  ld (FACE),a
.go:    call PLANKS
        call CREW
        ld hl,HOP
        ld a,(hl)
        inc a
        and 7
        ld (hl),a
        ld hl,HOPS
        call ADDA
        ld c,(hl)
        ld a,(PX)
        add a,8
        ld b,a
        ld hl,IBALL
        xor a
        call DRAW
        call BLIT
        jp GIVEBACK
HOPS:   DB 38,37,35,34,34,35,37,38

; Pendant la demonstration, toute touche ramene au titre.
DEMOKEY: ld a,(DEMO)
        or a
        ret z
        ld a,(ANYKEY)
        or a
        ret z
        ld hl,DEMO1
        ld (WAITING),hl
        jp TITLE

PAUSE:  call QUIET
        ld hl,VIDEO+7*64+26
        ld de,TPAUSE
        call PUTSW
        call RELEASE
.wait:  ld a,(KEYP)
        rra
        jr nc,.wait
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

; Attend A images, et l'onde se tait.
FREEZE: push af
        call QUIET
        ld a,TICKS
        call PAUSEB
        call DEMOKEY
        pop af
        dec a
        jr nz,FREEZE
        ret

; Texte DE au milieu de la rangee B. DE passe au suivant.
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
        jp PUTSW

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

; Six chiffres depuis l'octet fort DE.
PUT6:   ld b,3
.l:     ld a,(de)
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        ld a,(de)
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        dec de
        djnz .l
        ret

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
        inc hl
        ret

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

; Une fois par image : duree, pas, bruit ; duree nulle a la fin.
SOUND:  ld a,(PRIO)
        or a
        jr z,MUSIC
        ld hl,SCNT
        ld a,(hl)
        or a
        jr z,.next
        dec (hl)
        ret nz
.next:  ld hl,(SPTR)
        ld a,(hl)
        or a
        jr z,.end
        ld (SCNT),a
        inc hl
        ld a,(hl)
        inc hl
        exx
        ld e,a
        exx
        ld a,(hl)
        inc hl
        exx
        ld d,a
        ld c,3
        exx
        ld a,(hl)
        inc hl
        ld (NOISE),a
        ld (SPTR),hl
        ret
.end:   call QUIET

; La musique du jeu : une valse, une note toutes les cinq images.
MUSIC:  ld a,(HUMON)
        or a
        ret z
        ld hl,MUSN
        inc (hl)
        ld a,(hl)
        cp 5
        jr c,.hold
        ld (hl),0
        ld hl,MUSI
        ld a,(hl)
        inc a
        cp SONGE-SONG
        jr c,.in
        xor a
.in:    ld (hl),a
.hold:  ld a,(MUSN)
        cp 3                    ; les notes sont detachees
        jr nc,QUIET
        ld a,(MUSI)
        ld hl,SONG
        call ADDA
        ld a,(hl)
        or a
        jr z,QUIET
        exx
        ld e,a
        ld d,0
        ld c,3
        exx
        ret

QUIET:  xor a
        ld (NOISE),a
        ld (PRIO),a
        ld (SCNT),a
        exx
        ld c,a
        exx
        out (0FFH),a
        ret

STIRUP: exx
        ld e,a
        ld a,r
        xor h
        and e
        ld d,a
        exx
        ret

; Attend A passages.
PAUSEB: exx
        ld b,a
        exx
; Attend la fin de l'image en faisant sonner l'onde.
IDLE:
        TICK
        STIR
        ld b,13
.d:     djnz .d
        exx
        ld a,b
        exx
        dec a
        cp 200                  ; 0, ou deja depasse
        jr c,IDLE
        ret

; Air a deux voix, hors du jeu. HL : duree, pas de la voix 1, de la voix 2.
; Les deux ondes sont envoyees tour a tour, 12 700 fois par seconde. Au titre
; et en demonstration, une touche coupe la note.
PLAY:   push hl
        ld hl,ANYKEY
        ld a,(LISTEN)
        or a
        jr nz,.ear
        ld hl,LISTEN            ; vaut 0 : rien a entendre
.ear:   ld (.key+1),hl          ; l'adresse que lit la boucle
        pop hl
        ld a,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        push bc
        exx
        pop de
        ld hl,0
        exx
        ld hl,0                 ; duree x 634 passages
        ld bc,634
.mul:   add hl,bc
        dec a
        jr nz,.mul
        ld b,h
        ld c,l
        ld hl,0
.l:     add hl,de               ; 140 cycles par passage
        ld a,h
        rlca
        and 1
        inc a
        out (0FFH),a
        exx
        add hl,de
        ld a,h
        rlca
        and 1
        inc a
        out (0FFH),a
        exx
        dec bc
.key:   ld a,(ANYKEY)
        or a
        jr nz,.cut
        ld a,b
        or c
        jr nz,.l
.cut:   xor a
        out (0FFH),a            ; silence
        exx
        ld de,0
        ld bc,0
        exx
        pop hl
        ret

PLAYALL: ld a,(hl)
        or a
        ret z
        call PLAY
        push hl
        call DEMOKEY
        pop hl
        ld b,0                  ; detache les notes
.gap:   djnz .gap
        jr PLAYALL


; ======================================================================
; DONNEES
; ======================================================================
        ORG ($+255)//256*256
; Ligne de points -> rangee x 4, plus la ligne dans la rangee, de 0 a 2.
DIV3:   DB 0,1,2,4,5,6,8,9,10,12,13,14,16,17,18,20,21,22,24,25,26,28,29,30
        DB 32,33,34,36,37,38,40,41,42,44,45,46,48,49,50,52,53,54,56,57,58,60,61,62
; Ligne de points -> ligne de carreaux x 16. Dans la meme page que DIV3.
ROWOF:  DB 0,0,0,0,0,0,0,0,0,16,16,16,16,16,16
        DB 32,32,32,32,32,32,48,48,48,48,48,48,64,64,64,64,64,64
; Etat suivant d'un carreau frappe, et points quand il casse, en decimal code.
NEXTS:  DB 0,0,0,2,0,4,0,6,7,8,10
WORTH:  DB 0,10H,20H,20H,50H,50H,80H,80H,80H,80H,0
; Vitesses en 256es de point par quart d'image, cote puis hauteur, pour quatre
; angles : 10, 28, 44 et 57 degres. Un point est deux fois plus haut que large.
SPEEDS  EQU 12
SPEEDT:
        DB 16,44,42,40,62,32,75,24
        DB 17,48,46,43,68,35,82,27
        DB 18,52,50,47,73,38,88,29
        DB 20,56,53,50,79,41,95,31
        DB 21,60,57,54,84,44,102,33
        DB 22,64,61,57,90,46,108,35
        DB 24,68,64,61,95,49,115,37
        DB 25,71,68,64,101,52,122,40
        DB 27,75,72,68,106,55,128,42
        DB 28,79,76,71,112,58,135,44
        DB 29,83,79,75,117,61,142,46
        DB 31,87,83,78,123,64,148,48
; Les cadeaux, tires au sort parmi seize.
BAG:    DB 1,1,1,2,2,3,3,4,4,4,5,5,6,6,1,7
DEMOS:  DB 1,2,5,9            ; verrieres de la demonstration

; Les carreaux, dans l'ordre des etats : 8 points sur 6.
TILES:
; rien
        SEMI "........","........","........"
        SEMI "........","........","........"
; verre fin
        SEMI "XXXXXXX.","X....XX.","X...X.X."
        SEMI "X..X..X.","XXXXXXX.","........"
; verre clair fendu
        SEMI "XX.XXXX.","XXX.XX..","X...X.X."
        SEMI ".XXX.XX.","XXXX.XX.","........"
; verre clair
        SEMI "XXXXXXX.","XXXXXXX.","XXXXXXX."
        SEMI "XXXXXXX.","XXXXXXX.","........"
; vitrail fendu
        SEMI "XX..XXX.","X...X.X.","..X.X..."
        SEMI "X.X...X.","XXX.X.X.","........"
; vitrail
        SEMI "XXX.XXX.","X.X.X.X.","..XXX..."
        SEMI "X.X.X.X.","XXX.XXX.","........"
; verre arme, un coup
        SEMI "X.X.XXX.","X.....X.",".X..X.X."
        SEMI "X.....X.","XXX.X.X.","........"
; deux
        SEMI "XXX.XXX.","X.....X.","XXX.XXX."
        SEMI "X.X...X.","XXXXX.X.","........"
; trois
        SEMI "XXXXXXX.","X.X...X.","XXX.XXX."
        SEMI "X.X.X.X.","XXXXXXX.","........"
; verre arme
        SEMI "XXXXXXX.","X.X.X.X.","XXXXXXX."
        SEMI "X.X.X.X.","XXXXXXX.","........"
; fer
        SEMI "XXXXXXXX","X.XXXX.X","XXXXXXXX"
        SEMI "XXXXXXXX","X.XXXX.X","XXXXXXXX"
; barre du haut
        SEMI "XXXXXXXX","........","........"
        SEMI "........","........","........"

; Les dessins : nombre de lignes, puis huit points par ligne.
IMAN:   DB 5                    ; le vitrier, tourne a gauche
        GFX "X..XX..X"
        GFX "X.XXXX.X"
        GFX ".XXXXXX."
        GFX "..XXXX.."
        GFX "..X..X.."
IMAN2:  DB 5
        GFX "X..XX..X"
        GFX "X.XXXX.X"
        GFX ".XXXXXX."
        GFX "..XXXX.."
        GFX ".X....X."
IBOY:   DB 5                    ; son apprenti
        GFX "X......X"
        GFX ".X.XX.X."
        GFX "..XXXX.."
        GFX "...XX..."
        GFX "..X.X..."
IBOY2:  DB 5
        GFX "X......X"
        GFX ".X.XX.X."
        GFX "..XXXX.."
        GFX "...XX..."
        GFX "...XX..."
IBALL:  DB 2                    ; la balle
        GFX "XXXX...."
        GFX "XXXX...."
IBALL2: DB 2
        GFX "X..X...."
        GFX ".XX....."
IRIVAL: DB 6                    ; le concurrent
        GFX "..XXXX.."
        GFX "..X..X.."
        GFX ".XXXXXX."
        GFX "X.XXXX.X"
        GFX "..XXXX.."
        GFX "..X..X.."
IRIVAL2:DB 6
        GFX "X.XXXX.X"
        GFX "X.X..X.X"
        GFX ".XXXXXX."
        GFX "..XXXX.."
        GFX "..XXXX.."
        GFX ".X....X."
IMOTH:  DB 3                    ; papillon de nuit
        GFX "XX....XX"
        GFX "XXXXXXXX"
        GFX ".XX..XX."
IMOTH2: DB 3
        GFX "........"
        GFX "..XXXX.."
        GFX "..XXXX.."
IGIFTS: DB 5                    ; rallonge
        GFX "..X..X.."
        GFX ".X....X."
        GFX "XXXXXXXX"
        GFX ".X....X."
        GFX "..X..X.."
        DB 5                    ; mastic
        GFX "..XXX..."
        GFX ".XXXXXX."
        GFX "XXXXXXXX"
        GFX "XXXXXXXX"
        GFX ".X.XX.X."
        DB 5                    ; diamant
        GFX ".XXXXXX."
        GFX "XX.XX.XX"
        GFX ".XXXXXX."
        GFX "..XXXX.."
        GFX "...XX..."
        DB 5                    ; trois balles
        GFX "...XX..."
        GFX "...XX..."
        GFX "........"
        GFX "XX....XX"
        GFX "XX....XX"
        DB 5                    ; bache
        GFX "XXXXXXXX"
        GFX "X.X.X.X."
        GFX ".X.X.X.X"
        GFX "X.X.X.X."
        GFX "XXXXXXXX"
        DB 5                    ; sablier
        GFX "XXXXXXXX"
        GFX ".XX..XX."
        GFX "...XX..."
        GFX ".X.XX.X."
        GFX "XXXXXXXX"
        DB 5                    ; casse-croute
        GFX ".XXXXXX."
        GFX "XXXXXXXX"
        GFX "........"
        GFX "XXXXXXXX"
        GFX ".XXXXXX."

; Le titre, 128 points sur 9, avec trois fentes.
LOGO:
        SEMI ".....XXXX.....XXX.....XXX.X....XXXXX...XXXXXXX...........XXXX.....XXX.....XXXXX...XXXXXX...XXXXXXX....XXX....XX...XX..XX...XX...","....XXXXXX...XXXXX...XXXXX.X..XXXXXXX..XXXXXXX..........XXXXXX...XXXXX...XXXXXXX..XXXXXXX..XXXXXXX...XXXXX...XX...XX..XX...XX...","...XX...XX..XX...XX..XX....X..XX...XX..XX..............XX...XX..XX...XX..XX...XX..XX...XX..XX.......XX...XX...X...XX...XX.XX...."
        SEMI "...XX.......XX...XX..XXXX.....XXXX.....XX..............XX.......XX...XX..XX...XX..XX...XX..XX.......XX...XX..X....XX....XXX.....","...XX.......XXXXXXX...XXXX.....XXXXX...XXXXXX...XXXXX..XX.......XXXXXXX..XXXXXX...XXXXXX...XXXXXX...XXXXXXX...X...XX....XXX.....","...XX.......XXXXXXX.....XXX......XXXX..XX.......XXXXX..XX.......XXXXXXX..XXXXXX...XXXXXX...XX.......XXXXXXX..X....XX....XXX....."
        SEMI "...XX...XX..XX...XX..XX....X..XX...XX..XX..............XX...XX..XX...X...XX..XX...XX..XX...XX.......XX...XX..XX...XX...XX.XX....","....XXXXXX..XX...XX..XXXXXX...XXXXXXX..XXXXXXX..........XXXXXX..XX...XX..XX...XX..XX...XX..XXXXXXX..XX...XX..XX.XXXX..XX...XX...",".....XXXX...XX...XX...XXXXX....XXXXX...XXXXXXX...........XXXX...XX...X...XX...XX..XX...XX..XXXXXXX..XX...XX...XX.XX...XX...XX..."

PANELS: DW VIDEO+1,TSCORE
        DW VIDEO+14,TBEST
        DW VIDEO+28,TLIVES
        DW VIDEO+38,TGLASS
        DW VIDEO+52,TNUM
        DW 0
TITLEW: DW VIDEO+2,TSCORE
        DW VIDEO+49,TBEST
        DW BUF+5*64+2,TT1
        DW BUF+6*64+2,TT2
        DW BUF+7*64+2,TT3
        DW BUF+8*64+2,TT4
        DW BUF+9*64+2,TK1
        DW BUF+10*64+2,TK2
        DW BUF+15*64+1,TBEGIN
        DW BUF+15*64+61,TARROW
        DW 0
ENDW:   DW VIDEO+4*64+8,TE1
        DW VIDEO+6*64+10,TE2
        DW VIDEO+8*64+9,TE3
        DW VIDEO+10*64+8,TE4
        DW 0

TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TLIVES: DB "BALLES",0
TGLASS: DB "ECLATS   /24",0
TNUM:   DB "VERRIERE",0
TSTAGE: DB "VERRIERE",0
TT1:    DB "LE VITRIER N'A PLUS D'OUVRAGE. LA NUIT, IL VA EN CHERCHER.",0
TT2:    DB "UN CARREAU SE FEND, PUIS CASSE. SES ECLATS TOMBENT ET",0
TT3:    DB "FENDENT CEUX DU DESSOUS. CE QUI NE TIENT PLUS S'EFFONDRE.",0
TT4:    DB "RAMASSEZ LES ECLATS : 24 FONT UNE BACHE, QUI SAUVE LA BALLE.",0
TK1:    DB "FLECHES : COURIR.   ESPACE : LANCER LA BALLE, OU FRAPPER FORT.",0
TK2:    DB "P : PAUSE.   M : MUSIQUE.   BREAK : FIN.",0
TE1:    DB "IL NE RESTE PLUS UN CARREAU DANS TOUTE LA VILLE.",0
TE2:    DB "AU MATIN, ON FAIT LA QUEUE CHEZ LE VITRIER.",0
TE3:    DB "LE SIEN AUSSI EST CASSE : IL COMMENCE PAR LA.",0
TE4:    DB "A LA PROCHAINE LUNE, LES BALLES IRONT PLUS VITE.",0
TBEGIN: DB "ESPACE POUR COMMENCER                 DEPART : VERRIERE",0
TARROW: DB "<>",0
TOVER:  DB " FIN DE PARTIE ",0
TPAUSE: DB "   PAUSE   ",0
TCLEAR: DB " PLUS UN CARREAU ! 500 ",0
TPAN:   DB "UN PAN S'EFFONDRE :    CARREAUX D'UN COUP !",0
TSHEET: DB "UNE BACHE : ELLE SAUVE LA BALLE, UNE FOIS.",0
TLONG:  DB "RALLONGE : LA PLANCHE GRANDIT.",0
TPUTTY: DB "MASTIC : LA BALLE COLLE, CINQ FOIS. ESPACE LA LANCE.",0
TCUTTER:DB "DIAMANT : LA BALLE COUPE LE VERRE SANS REBONDIR.",0
TTHREE: DB "TROIS BALLES !",0
TCLOCK: DB "SABLIER : LA BALLE RALENTIT.",0
TSNACK: DB "CASSE-CROUTE : UNE BALLE DE PLUS.",0
TRIVAL: DB "VOTRE CONCURRENT VIENT POSER UN CARREAU !",0
TFELL:  DB "LE CONCURRENT TOMBE : 200 POINTS.",0
TWIND:  DB "LE VENT S'EN MELE.",0
FULL    EQU 24                  ; eclats pour une bache

; ======================================================================
; LES VERRIERES
; ======================================================================
; Voir BUILD. 1 verre fin, 3 clair, 5 vitrail, 9 arme, A fer, 0 rien.
STAGETAB: DW V1,V2,V3,V4,V5,V6,V7,V8,V9,V10,V11,V12
V1:     DB "LA SERRE",0
        DB "UN CARREAU CLAIR SE FEND, PUIS CASSE. LE VERRE FIN CASSE NET.",0
        DB 0,0,0
        DB 033H,033H,033H,033H
        DB 011H,011H,011H,011H
        DB 010H,010H,010H,010H
        DB 000H,000H,000H,000H
        DB 000H,000H,000H,000H
V2:     DB "L'ATELIER",0
        DB "CE QUI NE TIENT PLUS A RIEN TOMBE D'UN BLOC. COUPEZ L'ATTACHE.",0
        DB 1,0,0
        DB 003H,000H,000H,003H
        DB 033H,030H,003H,033H
        DB 033H,030H,003H,033H
        DB 013H,010H,001H,031H
        DB 000H,000H,000H,000H
V3:     DB "LE JARDIN D'HIVER",0
        DB "UN VITRAIL CACHE TOUJOURS QUELQUE CHOSE.",0
        DB 1,0,0
        DB 010H,010H,010H,010H
        DB 030H,050H,030H,050H
        DB 030H,030H,030H,030H
        DB 030H,030H,030H,030H
        DB 000H,000H,000H,000H
V4:     DB "LE PASSAGE",0
        DB "LE FER NE CASSE PAS, ET IL PORTE CE QUI L'ENTOURE.",0
        DB 2,0,0
        DB 033H,033H,033H,033H
        DB 030H,00AH,000H,003H
        DB 003H,033H,030H,033H
        DB 001H,001H,000H,011H
        DB 000H,000H,000H,000H
V5:     DB "LA GARE",0
        DB "UN CONCURRENT POSE DES CARREAUX NEUFS. VISEZ-LE.",0
        DB 3,50,0
        DB 033H,033H,033H,033H
        DB 033H,030H,000H,001H
        DB 033H,000H,003H,035H
        DB 010H,000H,003H,033H
        DB 000H,000H,000H,000H
V6:     DB "LE KIOSQUE",0
        DB "LES PAPILLONS DE NUIT DEVIENT LA BALLE.",0
        DB 3,0,30
        DB 000H,003H,033H,033H
        DB 000H,030H,030H,035H
        DB 003H,033H,033H,033H
        DB 011H,001H,001H,001H
        DB 000H,000H,000H,000H
V7:     DB "L'ENTREPOT",0
        DB "LE VERRE ARME EST DUR. MIEUX VAUT COUPER CE QUI LE PORTE.",0
        DB 4,60,0
        DB 010H,001H,000H,001H
        DB 099H,009H,090H,099H
        DB 099H,009H,090H,099H
        DB 011H,001H,010H,011H
        DB 000H,000H,000H,000H
V8:     DB "LES HALLES",0
        DB "UNE BALLE AU-DESSUS DU TOIT TRAVAILLE TOUTE SEULE.",0
        DB 4,50,40
        DB 03AH,033H,033H,0A3H
        DB 030H,030H,030H,030H
        DB 033H,033H,0A3H,033H
        DB 001H,001H,001H,001H
        DB 000H,000H,000H,000H
V9:     DB "LE LUSTRE",0
        DB "UNE SEULE ATTACHE PORTE TOUT.",0
        DB 5,0,30
        DB 000H,000H,000H,009H
        DB 000H,033H,033H,035H
        DB 003H,035H,033H,053H
        DB 001H,001H,001H,003H
        DB 000H,000H,000H,000H
V10:    DB "LA CHAPELLE",0
        DB "TOUS CES VITRAUX... QUEL DOMMAGE.",0
        DB 5,45,0
        DB 001H,0A0H,01AH,001H
        DB 053H,003H,050H,035H
        DB 035H,005H,030H,053H
        DB 053H,003H,050H,035H
        DB 000H,000H,000H,000H
V11:    DB "LA BANQUE",0
        DB "ON A PRIS SOIN DE TOUT ARMER.",0
        DB 6,60,30
        DB 039H,039H,039H,039H
        DB 090H,0A0H,030H,0A0H
        DB 030H,093H,039H,035H
        DB 031H,011H,011H,019H
        DB 000H,000H,000H,000H
V12:    DB "LA GRANDE ROSACE",0
        DB "LA PLUS BELLE. ON VOUS ENTENDRA DE LOIN.",0
        DB 6,55,25
        DB 000H,009H,039H,039H
        DB 009H,03AH,053H,053H
        DB 095H,035H,005H,035H
        DB 009H,03AH,053H,053H
        DB 000H,009H,030H,039H

; Bruitages : duree en images, pas de l'onde, bruit.
XPLANK:
        DB 1
        DW 330*1024/FS
        DB 0
        DB 1
        DW 440*1024/FS
        DB 0
        DB 0
XWALL:
        DB 1
        DW 520*1024/FS
        DB 0
        DB 0
XPUSH:
        DB 1
        DW 180*1024/FS
        DB 1
        DB 0
XSMASH:
        DB 1
        DW 440*1024/FS
        DB 0
        DB 1
        DW 660*1024/FS
        DB 0
        DB 1
        DW 990*1024/FS
        DB 3
        DB 0
XCRACK:
        DB 1
        DW 2100*1024/FS
        DB 3
        DB 1
        DW 1500*1024/FS
        DB 1
        DB 0
XBREAK:
        DB 1
        DW 2300*1024/FS
        DB 3
        DB 1
        DW 1800*1024/FS
        DB 3
        DB 1
        DW 2400*1024/FS
        DB 3
        DB 1
        DW 2093*1024/FS
        DB 0
        DB 1
        DW 1500*1024/FS
        DB 3
        DB 1
        DW 1760*1024/FS
        DB 0
        DB 0
XIRON:
        DB 1
        DW 1400*1024/FS
        DB 0
        DB 1
        DW 1100*1024/FS
        DB 0
        DB 2
        DW 1400*1024/FS
        DB 0
        DB 0
XCREAK:
        DB 2
        DW 140*1024/FS
        DB 1
        DB 2
        DW 170*1024/FS
        DB 1
        DB 2
        DW 120*1024/FS
        DB 1
        DB 0
XPAN:
        DB 2
        DW 300*1024/FS
        DB 3
        DB 2
        DW 1900*1024/FS
        DB 3
        DB 2
        DW 900*1024/FS
        DB 3
        DB 1
        DW 2200*1024/FS
        DB 3
        DB 2
        DW 600*1024/FS
        DB 3
        DB 1
        DW 1700*1024/FS
        DB 3
        DB 2
        DW 350*1024/FS
        DB 3
        DB 1
        DW 2100*1024/FS
        DB 3
        DB 3
        DW 200*1024/FS
        DB 3
        DB 0
XPING:
        DB 1
        DW 1319*1024/FS
        DB 0
        DB 1
        DW 1760*1024/FS
        DB 0
        DB 0
XNET:
        DB 1
        DW 220*1024/FS
        DB 0
        DB 1
        DW 262*1024/FS
        DB 0
        DB 1
        DW 330*1024/FS
        DB 0
        DB 2
        DW 440*1024/FS
        DB 0
        DB 0
XGIFT:
        DB 1
        DW 784*1024/FS
        DB 0
        DB 1
        DW 988*1024/FS
        DB 0
        DB 1
        DW 1175*1024/FS
        DB 0
        DB 3
        DW 1568*1024/FS
        DB 0
        DB 0
XROPE:
        DB 1
        DW 700*1024/FS
        DB 0
        DB 1
        DW 650*1024/FS
        DB 0
        DB 1
        DW 600*1024/FS
        DB 0
        DB 1
        DW 550*1024/FS
        DB 0
        DB 1
        DW 500*1024/FS
        DB 0
        DB 1
        DW 450*1024/FS
        DB 0
        DB 0
XKNOCK:
        DB 1
        DW 240*1024/FS
        DB 1
        DB 0
XSET:
        DB 2
        DW 392*1024/FS
        DB 0
        DB 2
        DW 494*1024/FS
        DB 0
        DB 2
        DW 587*1024/FS
        DB 0
        DB 0
XFALL:
        DB 1
        DW 1200*1024/FS
        DB 0
        DB 1
        DW 1130*1024/FS
        DB 0
        DB 1
        DW 1060*1024/FS
        DB 0
        DB 1
        DW 990*1024/FS
        DB 0
        DB 1
        DW 920*1024/FS
        DB 0
        DB 1
        DW 850*1024/FS
        DB 0
        DB 1
        DW 780*1024/FS
        DB 0
        DB 1
        DW 710*1024/FS
        DB 0
        DB 1
        DW 640*1024/FS
        DB 0
        DB 1
        DW 570*1024/FS
        DB 0
        DB 1
        DW 500*1024/FS
        DB 0
        DB 1
        DW 430*1024/FS
        DB 0
        DB 3
        DW 150*1024/FS
        DB 3
        DB 0
XMOTH:
        DB 1
        DW 1500*1024/FS
        DB 1
        DB 1
        DW 1100*1024/FS
        DB 1
        DB 1
        DW 800*1024/FS
        DB 1
        DB 0
XLOST:
        DB 3
        DW 494*1024/FS
        DB 0
        DB 3
        DW 466*1024/FS
        DB 0
        DB 3
        DW 440*1024/FS
        DB 0
        DB 3
        DW 392*1024/FS
        DB 0
        DB 3
        DW 330*1024/FS
        DB 0
        DB 6
        DW 165*1024/FS
        DB 0
        DB 0
XLIFE:
        DB 2
        DW 659*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 2
        DW 1047*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 4
        DW 1319*1024/FS
        DB 0
        DB 0
; La musique du jeu : une valse originale, 0 pour un silence.
SONG:
        DB 20,30,51,30,40,51
        DB 30,45,54,23,45,54
        DB 30,38,54,23,38,54
        DB 20,30,51,40,0,0
        DB 20,30,51,30,40,51
        DB 34,43,60,34,51,60
        DB 23,34,54,34,45,54
        DB 23,45,68,54,45,0
        DB 27,40,68,34,40,54
        DB 20,30,51,30,40,51
        DB 30,38,54,23,45,60
        DB 20,30,51,20,0,0
SONGE:

; Airs a deux voix : duree en 1/20 de seconde, pas de chaque voix.
NF2     EQU 87.31*65536/12672
NG2     EQU 98.00*65536/12672
NA2     EQU 110.00*65536/12672
NC3     EQU 130.81*65536/12672
ND3     EQU 146.83*65536/12672
NE3     EQU 164.81*65536/12672
NF3     EQU 174.61*65536/12672
NG3     EQU 196.00*65536/12672
NGS3    EQU 207.65*65536/12672
NA3     EQU 220.00*65536/12672
NB3     EQU 246.94*65536/12672
NC4     EQU 261.63*65536/12672
ND4     EQU 293.66*65536/12672
NE4     EQU 329.63*65536/12672
NF4     EQU 349.23*65536/12672
NG4     EQU 392.00*65536/12672
NGS4    EQU 415.30*65536/12672
NA4     EQU 440.00*65536/12672
NB4     EQU 493.88*65536/12672
NC5     EQU 523.25*65536/12672
ND5     EQU 587.33*65536/12672
NE5     EQU 659.26*65536/12672
NF5     EQU 698.46*65536/12672
NG5     EQU 783.99*65536/12672

NFS3    EQU 185.00*65536/12672
NFS4    EQU 369.99*65536/12672
NFS5    EQU 739.99*65536/12672
NA5     EQU 880.00*65536/12672
; L'air du titre : une valse originale.
TUNE:
        DB 6
        DW ND5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NG4,NG2
        DB 5
        DW NB4,ND3
        DB 5
        DW ND5,NB3
        DB 6
        DW NC5,ND3
        DB 5
        DW 0,NFS3
        DB 5
        DW NA4,NC4
        DB 6
        DW NFS4,ND3
        DB 5
        DW NA4,NFS3
        DB 5
        DW NC5,NC4
        DB 6
        DW NE5,ND3
        DB 5
        DW 0,NFS3
        DB 5
        DW NC5,NC4
        DB 6
        DW NA4,ND3
        DB 5
        DW NC5,NFS3
        DB 5
        DW NE5,NC4
        DB 6
        DW ND5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NG4,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW 0,NB3
        DB 6
        DW ND5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NGS4,NE3
        DB 5
        DW NB4,NGS3
        DB 5
        DW ND5,ND4
        DB 6
        DW NC5,NA2
        DB 5
        DW 0,NE3
        DB 5
        DW NA4,NC4
        DB 6
        DW NA4,NA2
        DB 5
        DW NC5,NE3
        DB 5
        DW NE5,NC4
        DB 6
        DW NG5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NE5,NE4
        DB 6
        DW ND5,NG2
        DB 5
        DW NB4,ND3
        DB 5
        DW NG4,NB3
        DB 6
        DW NA4,ND3
        DB 5
        DW ND5,NFS3
        DB 5
        DW NFS4,NC4
        DB 6
        DW NG4,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW 0,NB3
        DB 6
        DW NE5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NG5,NE4
        DB 6
        DW NE5,NC3
        DB 5
        DW ND5,NG3
        DB 5
        DW NC5,NE4
        DB 6
        DW ND5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW NG5,NB3
        DB 6
        DW ND5,NG2
        DB 5
        DW NC5,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NC5,ND3
        DB 5
        DW 0,NFS3
        DB 5
        DW NFS5,NC4
        DB 6
        DW NE5,ND3
        DB 5
        DW ND5,NFS3
        DB 5
        DW NC5,NC4
        DB 6
        DW NB4,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW ND5,NB3
        DB 6
        DW NB4,NG2
        DB 5
        DW NA4,ND3
        DB 5
        DW NG4,NB3
        DB 6
        DW NE5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NG5,NE4
        DB 6
        DW NA5,NC3
        DB 5
        DW NG5,NG3
        DB 5
        DW NE5,NE4
        DB 6
        DW ND5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW NG5,NB3
        DB 6
        DW NB4,NE3
        DB 5
        DW ND5,NGS3
        DB 5
        DW NGS4,ND4
        DB 6
        DW NA4,NA2
        DB 5
        DW NC5,NE3
        DB 5
        DW NE5,NC4
        DB 6
        DW ND5,ND3
        DB 5
        DW NC5,NFS3
        DB 5
        DW NFS4,NC4
        DB 6
        DW NG4,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NG4,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW 0,NB3
        DB 0
; Balle en main.
JGO:
        DB 2
        DW ND5,NG2
        DB 2
        DW NB4,ND3
        DB 2
        DW ND5,NG3
        DB 4
        DW NG5,NB3
        DB 0
; Devant la verriere.
JCARD:
        DB 5
        DW ND5,NG2
        DB 4
        DW 0,ND3
        DB 4
        DW NB4,NB3
        DB 5
        DW NGS4,NE3
        DB 4
        DW NB4,NGS3
        DB 4
        DW ND5,ND4
        DB 5
        DW NC5,NA2
        DB 4
        DW 0,NE3
        DB 4
        DW NE5,NC4
        DB 5
        DW ND5,ND3
        DB 4
        DW NC5,NFS3
        DB 4
        DW NFS4,NC4
        DB 5
        DW NG4,NG2
        DB 4
        DW 0,ND3
        DB 4
        DW 0,NB3
        DB 0
; Plus un carreau.
JCLEAR:
        DB 2
        DW NG4,NG2
        DB 2
        DW NB4,NG2
        DB 2
        DW ND5,NB3
        DB 2
        DW NG5,NB3
        DB 2
        DW NE5,NC3
        DB 2
        DW NG5,NC3
        DB 3
        DW NFS5,ND3
        DB 2
        DW NA5,ND3
        DB 7
        DW NG5,NG2
        DB 0
; Fin de partie.
JOVER:
        DB 6
        DW ND5,NG3
        DB 5
        DW NC5,NFS3
        DB 5
        DW NB4,NF3
        DB 6
        DW NA4,NE3
        DB 5
        DW NGS4,NE3
        DB 5
        DW NA4,ND3
        DB 12
        DW NG4,NG2
        DB 0
; Toute la ville.
JEND:
        DB 6
        DW NE5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NG5,NE4
        DB 6
        DW NA5,NC3
        DB 5
        DW NG5,NG3
        DB 5
        DW NE5,NE4
        DB 6
        DW ND5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW NG5,NB3
        DB 6
        DW NB4,NE3
        DB 5
        DW ND5,NGS3
        DB 5
        DW NGS4,ND4
        DB 6
        DW NA4,NA2
        DB 5
        DW NC5,NE3
        DB 5
        DW NE5,NC4
        DB 6
        DW ND5,ND3
        DB 5
        DW NE5,NFS3
        DB 5
        DW NFS5,NC4
        DB 6
        DW NG5,NG2
        DB 5
        DW ND5,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NG5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW 0,NB3
        DB 0

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
SHARDN  EQU 8
        ORG VARS
; Remis a zero a chaque balle.
ZEROS:
FRAME:  DS 1
BALL:   DS 3*BSIZE
SHARD:  DS SHARDN*4             ; Y (0 si la place est libre), X, fend, age
GIFT:   DS 6                    ; nature, X, Y
MOTH:   DS 6                    ; X, sens, vol
BALLN:  DS 1                    ; balles en jeu
HITS:   DS 1                    ; renvois
STICKY: DS 1                    ; mastic : fois restantes
CUTT:   DS 1                    ; diamant : images restantes
PUSH:   DS 1
RUN:    DS 1                    ; elan
OLDDIR: DS 1
STEPN:  DS 1
RSTATE: DS 1                    ; le concurrent
RX:     DS 1
RY:     DS 1
RGOAL:  DS 1
RTIME:  DS 1
RCELL:  DS 2
MSGT:   DS 1                    ; images restantes du message
MUSN:   DS 1
MUSI:   DS 1
AIM:    DS 1                    ; ou vise la machine
ZEROE:
PX:     DS 1                    ; la planche : bord gauche, longueur, ligne
WIDE:   DS 1
PLANKB: DS 1
FACE:   DS 1
HOP:    DS 1
NX:     DS 1
SPEED:  DS 1
SPEED0: DS 1
RIVALT: DS 1
RWAIT:  DS 1
MOTHT:  DS 1
MWAIT:  DS 1
PANES:  DS 1                    ; carreaux restants, ceux qui tombent compris
LOOSE:  DS 1                    ; un carreau a casse : que tient-il encore ?
FALLN:  DS 1                    ; carreaux du pan qui tombe
FALLT:  DS 1
FOFF:   DS 1                    ; rangees deja tombees
WINDT:  DS 1
VISITS: DS 1                    ; venues du concurrent
FED:    DS 1
NET:    DS 1                    ; la bache est tendue
GLASS:  DS 1                    ; eclats ramasses
        DS 2                    ; zero : la ligne d'avant OCC
OCC:    DS 20                   ; voir FLOOD
        DS 4                    ; zero : la ligne d'apres
UPTR:   DS 2
DPTR:   DS 2
DFACE:  DS 1
DROWS:  DS 1
DODD:   DS 1
DHI:    DS 1
HELD:   DS 1
OLDK:   DS 1
OLDM:   DS 1
HUMON:  DS 1                    ; musique pendant le jeu
SPARE:  DS 1                    ; passages restants, pour les essais
FIRST:  DS 1                    ; verriere de depart
STAGE:  DS 1
ROUND:  DS 1                    ; tours complets
LIVES:  DS 1
EXTRA:  DS 1                    ; balles gagnees au score
SCORE:  DS 3
BEST:   DS 3
LAST:   DS 3                    ; score du joueur, pendant la demonstration
DEMO:   DS 1
DEMOT:  DS 2
WHICH:  DS 1
WAITING: DS 2                   ; avant la demonstration, en 1/20 s
LISTEN: DS 1                    ; une touche coupe l'air
SEED:   DS 2
TPTR:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
NOISE:  DS 1
VAREND:

        END START
