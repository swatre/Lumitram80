; LACETS - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Un soir de 1931, le dernier autocar doit passer le col avant la neige. Six
; etapes, douze voyageurs, une poule. Trop lentement, la neige ferme la route ;
; trop vite, les voyageurs ont mal au coeur et finissent a pied. En montee le
; radiateur chauffe, en descente ce sont les freins.
; Gauche, droite : volant. Haut : gaz. Bas : frein. Espace : klaxon.
; P : pause. M : moteur. BREAK : fin.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/lacets/dessins.py, python jeux/lacets/etapes.py, puis
;             python jeux/outils/asm80.py jeux/lacets/lacets.asm LACETS
;
; PRINCIPES
; - La vue fait 42 lignes de points, sous une rangee de cadrans. HZ est la ligne
;   d'horizon. La ligne i sous l'horizon montre la route a la distance 1024 / i ;
;   tout ce qui est au bord y est a une largeur proportionnelle a i.
; - ROAD part du bas et remonte vers l'horizon : le milieu de la route glisse
;   d'un pas de plus a chaque ligne, le pas grandit avec le virage. Une paroi
;   cache ce qui est derriere elle : COVL et COVR, les colonnes qu'elle couvre a
;   chaque ligne, ne font que se rapprocher. WALL garde l'aspect de la paroi, le
;   meme de haut en bas de chaque colonne. Une paroi monte aussi haut au-dessus
;   de l'horizon qu'elle descend au-dessous : VEE donne la ligne a relire.
; - PAINT compose les quatorze rangees dans VBUF : montagnes, touffes, bords,
;   puis les parois par-dessus. THINGS pose les rencontres, de la plus lointaine
;   a la plus proche, sans depasser les parois.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYHO   EQU 3802H           ; lettres H a O
KEYPW   EQU 3804H           ; lettres P a W
KEYS    EQU 3840H           ; ENTER, BREAK, fleches, Espace
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
; De 4000 a 4CFF : la memoire du BASIC, libre une fois le jeu lance.
; Une page par table de lignes, toutes a partir de 40H : la ligne i est en
; 40H + i, et on change de table en changeant de page.
WALL    EQU 4000H           ; aspect de la paroi, par colonne
ZLOW    EQU 4040H           ; octet bas de la distance
CENT    EQU 4140H           ; milieu de la route, en points, plus 64
ZLINE   EQU 4200H           ; distance / 4 -> ligne
COVL    EQU 4340H           ; colonnes cachees a gauche
COVR    EQU 4940H           ; premiere colonne cachee a droite
SIDES   EQU 4A40H           ; bords du troncon
WALLW   EQU 4B40H           ; demi-largeur entre parois
WIDE    EQU 4C40H           ; demi-largeur de la route, en points
FLAKX   EQU 4300H           ; flocons : 24 colonnes, 24 lignes
FLAKY   EQU 4320H
YLOW    EQU 4970H           ; par ligne de la vue : adresse et points
YHIGH   EQU 49A0H
YMASK   EQU 49D0H
VEE     EQU 4BA0H           ; ligne vue - horizon -> ligne ou lire les caches
MBUF    EQU 4A80H
VBUF    EQU 4400H           ; image en preparation
VARS    EQU 4800H
STACK   EQU 7FF0H

TICKS   EQU 230             ; passages par image
FS      EQU 3220            ; passages par seconde, mesure
FPS     EQU 14              ; images par seconde
DEMO1   EQU 2700            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 1000            ; duree en images

; Ce qu'on croise, dans l'ordre des dessins.
CARN    EQU 0
CARTN   EQU 1
BIKEN   EQU 2
COWN    EQU 3
SHEEPN  EQU 4
ROCKN   EQU 5
SIGNN   EQU 6
HOUSEN  EQU 8
TREEN   EQU 9
; Une rencontre : sorte + 1 (0 : libre), distance (2), ecart au centre de la
; route (64 : le bord), glissade de cote, vitesse, deja jugee, libre.
OBJN    EQU 7
OBJSZ   EQU 8
SEATS   EQU 12
FLAKN   EQU 24
NEAR    EQU 38              ; premiere ligne calculee, plus basse que l'ecran
CZ      EQU 44              ; distance de l'autocar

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

COPY32 MACRO
        REPT 32
        ldi
        ENDR
        TICK
ENDM

        ORG 4D00H
        INCLUDE dessins.asm
        INCLUDE etapes.asm

; Par pente : plat, montee, forte montee, descente, forte descente.
HORIZON: DB 17,15,13,19,21
VMAX:   DB 232,180,132,240,240
; Par sorte : demi-largeur du choc.
GIRTH:  DB 17,19,8,17,14,10,0,0,0,0
; Aspect des parois : quatre bandes, sans neige puis avec.
ROCKS:  DB 99H,0BBH,0A6H,88H, 99H,0BBH,0BEH,99H, 0BBH,0BFH,0BEH,99H, 0BFH,0BBH,0BFH,0B7H
; Taille du dessin, selon la ligne.
SIZES:  DB 0,0,0,1,1,2,2,2,3,3,3,3,4,4,4,4,4,5,5,5,5,5,5,5,5,5,5,5,5,5,5,5

START:  di
        ld sp,STACK
        exx
        ld hl,0
        ld de,0
        ld bc,0
        exx
        ld hl,4000H
        ld de,4001H
        ld bc,4D00H-4001H
        ld (hl),0
        ldir
        ld hl,1931
        ld (SEED),hl
        ld hl,DEMO1
        ld (WAITING),hl
        ld a,1
        ld (MOTOR),a
        ld (FIRST),a
        call TABLES

; ======================================================================
; PAGE DE TITRE
; ======================================================================
TITLE:  ld sp,STACK
        call QUIET
        ld a,1
        ld (LISTEN),a
        xor a
        ld (DEMO),a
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
        pop bc
        call WAITED
        jr .note
.wait:  ld b,100                ; l'air est fini : un silence
.beat:  push bc
        ld hl,FRAME             ; et l'autocar roule
        inc (hl)
        ld hl,POS
        ld a,(hl)
        add a,9
        ld (hl),a
        call TITLEPIC
        call RND
        pop bc
        ld c,2
        call WAITED
        djnz .beat
        jr .again
; Une touche ? Espace commence, les fleches changent le depart, une autre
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
        ld hl,FIRST             ; etape 1, 3 ou 5
        bit 6,a
        jr nz,.up
        bit 5,a
        ret z
        ld a,(hl)
        sub 2
        jp p,.set
        ld a,5
        jr .set
.up:    ld a,(hl)
        add a,2
        cp 7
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

NEWGAME: ld sp,STACK
        call QUIET
        ld a,(DEMO)
        ld (LISTEN),a
        ld hl,0
        ld (SCORE),hl
        xor a
        ld (ROUND),a
        ld a,SEATS
        ld (SEATED),a
        ld a,(FIRST)
        ld b,a
        ld a,(DEMO)             ; la demonstration change d'etape a chaque fois
        or a
        jr z,.mine
        ld hl,DEMON
        ld a,(hl)
        inc a
        cp STAGEN
        jr c,.in
        xor a
.in:    ld (hl),a
        inc a
        ld b,a
.mine:  ld a,b
        dec a
        ld (STAGE),a

; ======================================================================
; UNE ETAPE
; ======================================================================
NEWSTAGE: ld sp,STACK
        ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld a,(STAGE)
        add a,a
        ld hl,STAGETAB
        call ADDA
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(ROUND)            ; cinq secondes de moins a chaque voyage
        cp 10
        jr c,.few
        ld a,9
.few:   ld b,a
        add a,a
        add a,a
        add a,b
        ld b,a
        ld a,(hl)
        sub b
        ld (TIME),a
        inc hl
        ld a,(hl)
        ld (SNOW),a
        inc hl
        ld a,(hl)
        ld (GAP),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (TOGO),de
        ld a,d
        ld (LENGTH),a
        ld (MEETS),hl
        ld de,8
        add hl,de
        ld (SEGP),hl
        ld h,(hl)               ; longueur du premier troncon
        ld l,0
        srl h
        rr l
        srl h
        rr l
        ld (SEGR),hl
        ld a,FPS
        ld (TENTH),a
        ld a,17
        ld (HZ),a
        ld hl,18*256            ; on part a droite de la route
        ld (PX),hl
        ld hl,900
        ld (SPAWNR),hl
        ld hl,300
        ld (TREER),hl
        call SCREEN
        ld ix,PHUD
        call WORDS
        ld a,2                  ; deux maisons au depart
        ld de,90
        ld bc,HOUSEN*256+100
        call PUTOBJ
        ld de,120
        ld bc,HOUSEN*256+156    ; -100
        call PUTOBJ
        call SCENE
        call HUDALL
        ld a,(STAGE)
        ld hl,NAMES
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        call TELL
        ld hl,JSTART
        call PLAYALL
        call RELEASED

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call WHEEL
        call DRIVE
        TICK
        call WORLD
        call SCENE
        call HUD
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE
        TICK
        call DEMOKEY
        ld a,(ENDED)            ; 1 au relais, 2 la neige, 3 plus personne
        or a
        jp nz,FINISH
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr nz,.quit
        call LETTERS
        jr MAIN
.quit:  call RECORD
        jp TITLE
.demo:  ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        ld a,h
        or l
        jr nz,MAIN
        jp TITLE

; L'image entiere, sans attendre.
SCENE:  call ROAD
        call PAINT
        call THINGS
        call COACH
        call FLAKES
        jp BLIT

; P : pause. M : moteur.
LETTERS: ld a,(KEYHO)
        and 20H
        ld b,a
        ld a,(KEYPW)
        and 1
        or b
        ld hl,OLDL
        cp (hl)
        ld (hl),a
        ret z
        or a
        ret z
        rra
        jr c,.pause
        ld hl,MOTOR
        ld a,(hl)
        xor 1
        ld (hl),a
        jp QUIET
.pause: call QUIET
        ld de,MPAUSE
        call TELL
        call RELEASED
.l:     ld a,1
        call FREEZE
        ld a,(ANYKEY)
        or a
        jr z,.l
        call RELEASED
        ld a,1
        ld (MSGT),a
        ret

; HL = HL + A.
ADDA:   add a,l
        ld l,a
        ret nc
        inc h
        ret

; ======================================================================
; CONDUIRE
; ======================================================================
; Les touches, ou la machine. TURN va de -4 a 4, un cran par image.
WHEEL:  ld a,(DEMO)
        or a
        ld a,(KEYS)
        call nz,ROBOT
        ld (HELD),a
        ld hl,TURN
        ld b,(hl)
        bit 6,a
        jr nz,.right
        bit 5,a
        jr nz,.left
        ld a,b                  ; il revient seul, deux fois plus vite
        or a
        jr z,.horn
        jp m,.up
        dec b
        jr z,.set
        dec b
        jr .set
.up:    inc b
        jr z,.set
        inc b
        jr .set
.right: ld a,b
        cp 4
        jr z,.set
        inc b
        jr .set
.left:  ld a,b
        cp -4
        jr z,.set
        dec b
.set:   ld (hl),b
.horn:  ld a,(HELD)             ; le klaxon
        rla
        ret nc
        ld hl,HORN
        ld a,(hl)
        or a
        ret nz
        ld (hl),14
        ld hl,XHORN
        ld a,3
        jp SAY

; La vitesse, la place sur la route, ce qui chauffe, les voyageurs.
DRIVE:  ld hl,HORN
        ld a,(hl)
        or a
        jr z,.quiet
        dec (hl)
.quiet: ld hl,(SEGP)
        inc hl
        ld a,(hl)
        ld (BEND),a
        inc hl
        ld a,(hl)
        ld (EDGE),a
        rrca
        rrca
        rrca
        rrca
        and 7
        ld (SLOPE),a
        ld b,a
        ld a,(HELD)
        ld c,a
        bit 4,c
        jr nz,.brake
        bit 3,c
        jr z,.coast
        ld a,(HOT)              ; gaz, sauf si l'eau bout
        or a
        jr nz,.coast
        ld a,b
        ld hl,VMAX
        call ADDA
        ld a,(SPD)
        cp (hl)
        jr nc,.coast
        ld b,2                  ; de moins en moins vif
        cp 70
        jr c,.more
        dec b
        cp 140
        jr c,.more
        ld a,(FRAME)
        and 1
        jr nz,.moved
.more:  ld a,(SPD)
        add a,b
        ld (SPD),a
        jr .moved
; Pied leve : on ralentit, sauf en descente.
.coast: ld a,b
        cp 3
        jr c,.slow
        ld hl,SPD
        ld c,130
        jr z,.gentle
        ld c,170
.gentle: ld a,(hl)
        cp c
        jr nc,.drag
        ld a,(FRAME)
        and 1
        jr nz,.moved
        inc (hl)
        jr .moved
.slow:  inc a                   ; plus vite en montee
        ld b,a
        jr .less
.drag:  ld b,1
        jr .less
.brake: ld b,6
        ld a,(HOT)
        or a
        jr z,.less
        ld b,1                  ; des freins brulants ne tiennent plus
.less:  ld a,(SPD)
        sub b
        jr nc,.set
        xor a
.set:   ld (SPD),a
.moved:
        TICK
        call HEATING
; Le virage pousse vers l'exterieur, comme le carre de la vitesse.
        ld a,(SPD)
        rrca
        rrca
        rrca
        rrca
        and 15
        ld c,a
        call SQUARE             ; A = C x C
        ld e,a
        ld d,0
        ld hl,0
        ld a,(BEND)
        or a
        jr z,.straight
        jp p,.abs
        neg
.abs:   ld b,a
.push:  add hl,de
        djnz .push
        ld d,h                  ; et la moitie en plus
        ld e,l
        srl d
        rr e
        add hl,de
.straight: ld (PUSH),hl
        ex de,hl
        ld hl,(PX)
        ld a,(BEND)
        rla
        jr c,.outward
        or a
        sbc hl,de
        jr .steer
.outward: add hl,de
.steer: ld a,(SPD)              ; a l'arret, le volant ne sert a rien
        cp 8
        jr c,.placed
        push hl
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,144
        add hl,de               ; 168 a 864, en 256es de point
        srl h
        rr l
        srl h
        rr l
        ex de,hl
        pop hl
        ld a,(TURN)
        or a
        jr z,.placed
        jp m,.toleft
        ld b,a
.r:     add hl,de
        djnz .r
        jr .placed
.toleft: neg
        ld b,a
        or a
.l:     sbc hl,de
        or a
        djnz .l
.placed: ld (PX),hl
        call EDGES
        call COMFORT
; On avance : SPD x 12, en 256es.
        ld a,(SPD)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld a,(FRAC)
        add a,l
        ld (FRAC),a
        ld a,h
        adc a,0
        ld (ADV),a
        ld e,a
        ld d,0
        ld a,(POS)
        add a,e
        ld (POS),a
        ld hl,(TOGO)
        or a
        sbc hl,de
        ld (TOGO),hl
        jr nc,.going
        ld a,1
        ld (ENDED),a
.going: ld hl,(SEGR)            ; troncon suivant ?
        or a
        sbc hl,de
        jr nc,.same
        push hl
        ld hl,(SEGP)
        inc hl
        inc hl
        inc hl
        ld (SEGP),hl
        ld d,(hl)
        ld e,0
        srl d
        rr e
        srl d
        rr e
        pop hl
        add hl,de
        push hl
        call SIGNS
        pop hl
.same:  ld (SEGR),hl
        ld a,(SLOPE)            ; l'horizon suit la pente, une ligne a la fois
        ld hl,HORIZON
        call ADDA
        ld a,(FRAME)
        and 3
        jr nz,.level
        ld b,(hl)
        ld hl,HZ
        ld a,(hl)
        cp b
        jr z,.level
        jr c,.lower
        dec (hl)
        jr .level
.lower: inc (hl)
.level: ld a,(BEND)             ; les montagnes glissent dans l'autre sens
        ld b,a
        ld a,(ADV)
        ld c,a
        ld hl,(PAN)
        ld a,b
        or a
        ret z
        ld d,0
        ld e,c
        jp m,.panl
        ld b,a
.pr:    add hl,de
        djnz .pr
        jr .panned
.panl:  neg
        ld b,a
        or a
.pl:    sbc hl,de
        or a
        djnz .pl
.panned: ld (PAN),hl
        ret

; A = C x C, C de 0 a 15.
SQUARE: ld b,c
        xor a
        inc b
        dec b
        ret z
.l:     add a,c
        djnz .l
        ret

; Le radiateur chauffe en montee si on force : au-dela de 35 km/h, ou de 26 si
; elle est forte. En descente, ce sont les freins.
HEATING: ld a,(SLOPE)
        or a
        jr z,.cool
        ld hl,HELD
        cp 3
        jr nc,.down
        ld b,1
        ld c,140
        dec a
        jr z,.up
        ld b,2
        ld c,104
.up:    bit 3,(hl)
        jr z,.cool
        ld a,(SPD)
        cp c
        jr nc,.warm
        jr .cool
.down:  bit 4,(hl)
        jr z,.cool
        ld b,7
.warm:  ld hl,HEAT
        ld a,(hl)
        add a,b
        jr c,.boil
        ld (hl),a
        cp 250
        ret c
.boil:  ld (hl),250
        ld hl,HOT
        ld a,(hl)
        or a
        ret nz
        ld (hl),1
        ld de,MBOIL
        ld a,(SLOPE)
        cp 3
        jp c,TELLS
        ld de,MFADE
        jp TELLS
.cool:  ld hl,HEAT
        ld a,(hl)
        or a
        jr z,.cold
        dec (hl)
.cold:  cp 140
        ret nc
        xor a
        ld (HOT),a
        ret

; Hors de la route : le bas-cote secoue ; la roche et les bornes arretent.
EDGES:  ld a,(PX+1)
        ld b,a                  ; B : place, signee ; C : sorte de bord
        ld a,(EDGE)
        ld c,a
        ld a,b
        or a
        jp p,.right
        neg
        jr .side
.right: srl c
        srl c
.side:  ld d,a                  ; D : distance au centre
        ld a,c
        and 3
        ld c,a
        ld a,d
        cp 46
        ret c
        ld a,c
        or a
        jr z,.meadow
        ld a,d
        cp 60
        jr c,.rough
        ld hl,XCRASH            ; contre la paroi, ou une borne
        ld de,MSCRAPE
        dec c
        jr z,.hit
        ld de,MSTONE
.hit:   ld a,(SPD)
        cp 24
        jr c,.soft
        srl a
        srl a
        ld (SPD),a
        push bc
        push de
        ld a,6
        call SAY
        pop de
        call TELL
        ld a,70
        call QUEASY
        ld a,10
        ld (SHAKE),a
        pop bc
.soft:  ld hl,48*256            ; remis dans le droit chemin
        ld a,b
        or a
        jp p,.put
        ld hl,-48*256
.put:   ld (PX),hl
        xor a
        ld (TURN),a
        ret
.meadow: ld a,d
        cp 92
        jr c,.rough
        ld hl,92*256
        ld a,b
        or a
        jp p,.grass
        ld hl,-92*256
.grass: ld (PX),hl
.rough: ld a,(SPD)              ; ca secoue, et ca freine
        cp 50
        ret c
        sub 4
        ld (SPD),a
        ld hl,SHAKE
        ld a,(hl)
        or a
        jr nz,.shaken
        ld (hl),2
.shaken: ld a,1
        jr QUEASY

; Le mal de coeur : les virages trop vifs et les coups de frein. Il passe tout
; seul, un cran par image.
COMFORT: ld hl,(PUSH)
        ld de,-480
        add hl,de
        jr nc,.easy
        add hl,hl               ; un cran par 64 au-dela de 480
        add hl,hl
        ld a,h
        inc a
        jr QUEASY
.easy:  ld a,(HELD)
        and 10H
        jr z,.calm
        ld a,(SPD)
        cp 90
        jr c,.calm
        ld a,1
        jr QUEASY
.calm:  ld hl,SICK
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret
; A crans de plus. Quand c'est trop, un voyageur descend.
QUEASY: ld hl,SICK
        add a,(hl)
        jr c,.full
        ld (hl),a
        cp 240
        ret c
.full:  ld (hl),120
LEAVE:  ld hl,SEATED            ; un voyageur de moins
        dec (hl)
        ld a,(hl)
        jr nz,.some
        ld a,3
        ld (ENDED),a
        ret
.some:  and 3
        add a,a
        ld hl,LEAVERS
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        jp TELLS

; ======================================================================
; RENCONTRES
; ======================================================================
; Pose la sorte B a l'ecart C, a la distance DE. IX : la rencontre, ou NC si
; tout est pris.
PUTOBJ: ld ix,OBJS
        ld a,OBJN
.l:     ex AF,AF'
        ld a,(ix+0)
        or a
        jr z,.free
        push de
        ld de,OBJSZ
        add ix,de
        pop de
        ex AF,AF'
        dec a
        jr nz,.l
        or a                    ; NC
        ret
.free:  ld a,b
        inc a
        ld (ix+0),a
        ld (ix+1),e
        ld (ix+2),d
        ld (ix+3),c
        xor a
        ld (ix+4),a
        ld (ix+5),a
        ld (ix+6),a
        scf
        ret

; On entre dans un troncon : le suivant est-il un lacet ? Un panneau devant,
; a l'exterieur.
SIGNS:  ld (SEGR),hl
        ld hl,(SEGP)
        ld de,4
        add hl,de
        ld a,(hl)
        ld bc,SIGNN*256+160     ; vers la droite : panneau a gauche, -96
        or a
        ret z
        jp p,.right
        neg
        ld bc,SIGNN*256+100H+96
.right: cp 4
        ret c
        ld de,(SEGR)
        jr PUTOBJ

; Chaque image : les rencontres approchent, glissent, sont jugees ; d'autres
; naissent au loin.
WORLD:  ld ix,OBJS
        ld b,OBJN
.l:     push bc
        ld a,(ix+0)
        or a
        call nz,MEET
        ld de,OBJSZ
        add ix,de
        TICK
        pop bc
        djnz .l
        ld a,(ADV)
        ld e,a
        ld d,0
        ld hl,(TREER)           ; un arbre, si le bord est un pre
        or a
        sbc hl,de
        jr nc,.notree
        push de
        call RND
        and 127
        add a,60
        ld l,a
        ld h,0
        push hl
        call RND
        ld c,110
        rra
        ld a,(FARS)
        jr nc,.tright
        ld c,-110
        and 3
        jr .tside
.tright: and 12
.tside: or a
        ld de,1020
        ld b,TREEN
        call z,PUTOBJ
        pop hl
        pop de
.notree: ld (TREER),hl
        push de                 ; deux maisons annoncent le relais
        ld hl,(TOGO)
        ld de,990
        or a
        sbc hl,de
        jr nc,.yet
        ld hl,ARRIV
        ld a,(hl)
        or a
        jr nz,.yet
        inc (hl)
        ld de,1000
        ld bc,HOUSEN*256+104
        call PUTOBJ
        ld de,1010
        ld bc,HOUSEN*256+152    ; -104
        call PUTOBJ
.yet:   pop de
        ld hl,(SPAWNR)
        or a
        sbc hl,de
        ld (SPAWNR),hl
        jp nc,SORT
        ld a,(GAP)              ; ecart x 64, plus un peu de hasard
        ld h,a
        ld l,0
        srl h
        rr l
        srl h
        rr l
        call RND
        ld e,a
        ld d,0
        add hl,de
        add hl,de
        ld (SPAWNR),hl
        ld hl,(TOGO)            ; plus rien juste avant le relais
        ld de,1300
        or a
        sbc hl,de
        jp c,SORT
        call RND
        and 7
        ld hl,(MEETS)
        call ADDA
        ld b,(hl)
        call BORN
        jp SORT

; La sorte B arrive.
BORN:   ld a,b
        cp CARN
        jr z,.car
        cp CARTN
        jr z,.cart
        cp BIKEN
        jr z,.bike
        call RND                ; un rocher, une vache, des moutons : n'importe ou
        and 63
        sub 32
        ld c,a
        push bc
        ld de,1020
        call PUTOBJ
        pop bc
        ret nc
        ld a,b
        cp SHEEPN
        ret nz
        ld (ix+3),70            ; les moutons traversent
        ld (ix+4),-1
        ld a,c
        rra
        ret c
        ld (ix+3),-70
        ld (ix+4),1
        ret
.car:   ld c,-28                ; en face, dans sa moitie
        call .far
        ret nc
        ld (ix+5),-5
        ret
.cart:  ld c,26
        call .far
        ret nc
        ld (ix+5),2
        ret
.bike:  ld c,32
        call .far
        ret nc
        ld (ix+5),4
        ret
.far:   ld de,1020
        jp PUTOBJ

; Une rencontre IX, une image de plus.
MEET:   ld a,(ADV)
        sub (ix+5)
        ld e,a
        ld d,0
        jp p,.pos
        dec d
.pos:   ld l,(ix+1)
        ld h,(ix+2)
        or a
        sbc hl,de
        ld (ix+1),l
        ld (ix+2),h
        jp m,.gone
        ld a,h
        or a
        jr nz,.far
        ld a,l
        cp 24
        jr c,.gone
        cp CZ+4
        jr nc,.slide
        ld a,(ix+6)             ; a la hauteur de l'autocar : une seule fois
        or a
        jr nz,.slide
        inc (ix+6)
        jp JUDGE
.far:   cp 5                    ; seulement devant ce qui roule plus vite
        jr c,.slide
        ld a,(ix+5)
        or a
        ret z
.gone:  ld (ix+0),0
        ret
.slide: ld a,(ix+0)
        dec a
        cp COWN
        jr z,.beast
        cp SHEEPN
        jr nz,.traffic
.beast: ld a,(HORN)             ; le klaxon les presse
        or a
        jr z,.amble
        ld a,h
        cp 3
        jr nc,.amble
        ld a,(ix+4)
        or a
        jr nz,.hurry
        ld a,(ix+3)             ; une vache s'en va du cote le plus proche
        rla
        ld a,1
        jr nc,.go
        ld a,-1
.go:    ld (ix+4),a
.hurry: ld a,(ix+3)
        add a,(ix+4)
        ld (ix+3),a
        jr .step
.amble: ld a,(FRAME)
        and 1
        ret nz
.step:  ld a,(ix+3)
        add a,(ix+4)
        ld (ix+3),a
        add a,100
        cp 200
        ret c
        jr .gone
.traffic: cp CARTN              ; charrettes et cyclistes se rangent un peu
        jr z,.aside
        cp BIKEN
        ret nz
.aside: ld a,(HORN)
        or a
        ret z
        ld a,(ix+3)
        cp 46
        ret z
        ret nc
        inc (ix+3)
        ret

; Touchee, ou evitee ?
JUDGE:  ld a,(ix+0)
        dec a
        cp SIGNN
        ret nc                  ; panneaux, maisons, arbres : hors de la route
        ld e,a
        ld hl,GIRTH
        call ADDA
        ld a,(hl)
        add a,20                ; la moitie de l'autocar
        ld c,a
        ld a,(PX+1)
        sub (ix+3)
        jp pe,.missed
        jp p,.abs
        neg
.abs:   cp c
        jr nc,.missed
        ld a,(SPD)
        cp 16
        ret c
        ld (ix+6),2
        ld a,e
        add a,a
        add a,a
        ld hl,BUMPS
        call ADDA
        ld c,(hl)               ; vitesse perdue : decalages
        inc hl
        ld b,(hl)               ; mal de coeur
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ex de,hl
        ld a,(SPD)
        inc c
.div:   dec c
        jr z,.cut
        srl a
        jr .div
.cut:   ld (SPD),a
        push bc
        ld hl,XCRASH
        ld a,6
        push de
        call SAY
        pop de
        call TELL
        pop bc
        ld a,12
        ld (SHAKE),a
        ld a,(ix+0)
        cp COWN+1               ; auto ou charrette : quelqu'un descend tout net
        ld a,b
        jp nc,QUEASY
        cp 200
        jp c,QUEASY
        ld a,(SEATED)
        cp 2
        ld a,b
        jp c,QUEASY
        ld hl,SEATED
        dec (hl)
        ld a,60
        jp QUEASY
.missed: ld a,(ix+0)            ; doubler ou croiser vaut dix points
        cp BIKEN+2
        ret nc
        ld a,10
; A points de plus.
GAIN:   ld hl,(SCORE)
        call ADDA
        bit 7,h
        ret nz
        ld (SCORE),hl
        ret

; Une passe de tri : la plus lointaine d'abord.
SORT:   ld ix,OBJS
        ld b,OBJN-1
.l:     ld l,(ix+1)
        ld h,(ix+2)
        ld e,(ix+9)
        ld d,(ix+10)
        or a
        sbc hl,de
        jr nc,.ok
        push bc
        push ix
        pop hl
        ld de,OBJSZ
        ex de,hl
        add hl,de
        ex de,hl
        ld b,OBJSZ
.swap:  ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz .swap
        pop bc
.ok:    ld de,OBJSZ
        add ix,de
        TICK
        djnz .l
        ret

; ======================================================================
; LA ROUTE
; ======================================================================
; Tables de la vue : largeurs, distances, adresses des lignes, flocons.
TABLES: ld b,NEAR+1
        ld ix,WIDE
        ld de,0                 ; i x 1,6 et i x 2,1, en 256es
        ld hl,0
.w:     push bc
        ld (ix+0),d
        push ix
        pop bc
        ld b,WALLW/256
        ld a,h
        ld (bc),a
        ld bc,410
        ex de,hl
        add hl,bc
        ex de,hl
        ld bc,538
        add hl,bc
        inc ix
        pop bc
        djnz .w
        ld hl,VEE-22            ; 23, 22... 1, 1, 2... 28
        ld a,40H+23
.v:     ld (hl),a
        inc hl
        dec a
        cp 40H
        jr nz,.v
.v2:    inc a
        ld (hl),a
        inc hl
        cp 40H+30
        jr nz,.v2
        ld c,1                  ; distance de la ligne C : 1024 / C
.z:     ld hl,1024
        ld b,0
        ld de,0
.div:   or a
        sbc hl,bc
        jr c,.done
        inc de
        jr .div
.done:  ld hl,ZLOW
        ld b,0
        add hl,bc
        ld (hl),e
        inc c
        ld a,c
        cp NEAR+1
        jr nz,.z
        ld ix,ZLINE             ; ligne de la distance 4 x n + 2
        ld de,2
.n:     ld hl,1024
        ld c,0
.d:     or a
        sbc hl,de
        jr c,.d2
        inc c
        ld a,c
        cp NEAR
        jr nz,.d
.d2:    ld (ix+0),c
        inc ix
        ld hl,4
        add hl,de
        ex de,hl
        ld a,d
        cp 4
        jr nz,.n
        ld ix,YLOW              ; les 42 lignes de la vue, dans VBUF
        ld hl,VBUF+64
        ld b,14
.row:   ld c,1
.three: ld (ix+0),l
        ld (ix+30H),h
        ld (ix+60H),c
        inc ix
        ld a,c
        add a,a
        add a,a
        ld c,a
        cp 64
        jr nz,.three
        ld de,64
        add hl,de
        djnz .row
        ld hl,FLAKX             ; flocons au hasard
        ld b,FLAKN
.f:     call RND
        and 127
        ld (hl),a
        push hl
        ld de,FLAKY-FLAKX
        add hl,de
        ld a,42
        call RNDN
        ld (hl),a
        pop hl
        inc hl
        djnz .f
        ret

; Calcule la route, du bas vers l'horizon, par paquets de lignes d'un meme
; troncon. HL : milieu en 256es de point, DE : pas, BC : ce que le pas gagne.
ROAD:   ld hl,ROCKS
        ld a,(SNOW)
        add a,a
        add a,a
        call ADDA
        ld (GLYPHP),hl
        ld hl,(PX)              ; S = place / 40 = 1/64 + 1/128 + 1/512
        ld a,h
        rla
        sbc a,a                 ; HL x 4, sur 24 bits : A, H
        add hl,hl
        rla
        add hl,hl
        rla
        ld l,h
        ld h,a
        ld b,h
        ld c,l
        sra b
        rr c
        ld d,b
        ld e,c
        sra d
        rr e
        sra d
        rr e
        add hl,bc
        add hl,de
        push hl
        ld d,h                  ; milieu a la ligne NEAR + 1 : 128 - S x 39
        ld e,l
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        or a
        sbc hl,de
        ex de,hl
        ld hl,8000H
        or a
        sbc hl,de
        ld (RX),hl
        pop hl
        ld (RDX),hl
        ld hl,64*256            ; rien de cache : 0 a gauche, 64 a droite
        ld (RCL),hl
        ld hl,(SEGP)
        ld (RSEG),hl
        ld de,(SEGR)
        ld hl,0
        ld a,NEAR
        ld (RLINE),a
        ld (ROFF),a
        jr .far
.seg:   ld hl,(RSEG)            ; troncon suivant
        inc hl
        inc hl
        inc hl
        ld (RSEG),hl
        ld d,(hl)
        ld e,0
        srl d
        rr e
        srl d
        rr e
        ld hl,(RDIST)
.far:   add hl,de
        ld (RDIST),hl
        call LINEOF
        ld (REND),a
        ld hl,(RSEG)
        inc hl
        ld a,(hl)               ; 20 fois le virage
        inc hl
        ld e,a
        ld a,(hl)
        and 15
        ld (RFLAG),a
        ld a,e
        rlca
        sbc a,a
        ld d,a
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        ld (RCURV),hl
.part:  ld a,(REND)             ; lignes de RLINE a REND + 1
        ld c,a
        ld a,(RLINE)
        cp c
        jr z,.seg
        jr c,.seg
        ld b,a
        ld de,0                 ; tout droit jusqu'a l'autocar
        cp 25
        jr c,.bend
        ld a,c
        cp 24
        jr nc,.count
        ld c,24
        jr .count
.bend:  ld de,(RCURV)
.count: ld a,b
        sub c
        ld (RN),a
        ld a,(ROFF)
        or a
        jr z,.lost
        push bc
        ld a,b
        add a,40H
        ld (.at+2),a
.at:    ld ix,CENT
        ld a,(RN)
        ld b,d
        ld c,e
        ld hl,(RX)
        ld de,(RDX)
.l:     ex AF,AF'
.l2:    ex de,hl
        add hl,bc
        ex de,hl
        add hl,de
        ld a,d
        jr c,.carry
        rla
        jr c,.out               ; sorti par la gauche
.in:    ld (ix+0),h
        dec ix
        ex AF,AF'
        dec a
        jr z,.done
        bit 0,a
        jr z,.l
        bit 1,a
        jr z,.l
        ex AF,AF'
        TICK
        jr .l2
.carry: rla
        jr c,.in
        ld h,255                ; sorti par la droite
        jr .off
.out:   ld h,0
.off:   ex AF,AF'
        ld a,h
        push ix                 ; et il n'en revient pas
        pop hl
.fill:  ld (hl),a
        dec l
        bit 6,l
        jr nz,.fill
        xor a
        ld (ROFF),a
        jr .walls
.done:  ld (RX),hl
        ld (RDX),de
.walls: pop bc
.lost:  ld a,c                  ; puis ce que les parois cachent
        ld (RLINE),a
        ld a,b
        add a,40H
        ld l,a
        ld a,(RN)
        ld b,a
        ld de,(RCL)             ; E : gauche, D : droite
        ld a,(RFLAG)
        ld c,a
        and 5
        jr nz,.rock
.n:     ld h,COVL/256
        ld (hl),e
        ld h,COVR/256
        ld (hl),d
        ld h,SIDES/256
        ld (hl),c
        dec l
        djnz .n
        TICK
.over:  ld (RCL),de
        ld a,(RLINE)
        or a
        jp nz,.part
        ld a,(RFLAG)
        ld (FARS),a
        ret
.rock:  push hl
        call GLYPH              ; l'aspect de la ligne, dans A'
        ex AF,AF'
        pop hl
        ld h,SIDES/256
        ld (hl),c
        bit 0,c
        jr z,.nl
        ld h,CENT/256
        ld a,(hl)
        ld h,WALLW/256
        sub (hl)
        jr c,.nl
        sub 64
        jr c,.nl
        srl a
        cp d
        jr c,.lin
        ld a,d
.lin:   cp e
        jr c,.nl
        jr z,.nl
        push bc
        push hl
        ld c,a
        sub e
        ld b,a
        ex AF,AF'
        ld h,WALL/256
        ld l,e
.fl:    ld (hl),a
        inc l
        djnz .fl
        ex AF,AF'
        ld e,c
        pop hl
        pop bc
.nl:    bit 2,c
        jr z,.nr
        ld h,CENT/256
        ld a,(hl)
        ld h,WALLW/256
        add a,(hl)
        jr c,.nr
        sub 64
        jr nc,.rin
        xor a
.rin:   inc a
        srl a
        cp e
        jr nc,.rin2
        ld a,e
.rin2:  cp d
        jr nc,.nr
        push bc
        push hl
        ld c,a
        ld a,d
        sub c
        ld b,a
        ex AF,AF'
        ld h,WALL/256
        ld l,c
.fr:    ld (hl),a
        inc l
        djnz .fr
        ld d,c
        pop hl
        pop bc
.nr:    ld h,COVL/256
        ld (hl),e
        ld h,COVR/256
        ld (hl),d
        TICK
        dec l
        ld a,e
        cp d
        jr nc,.closed
        djnz .rock
        jp .over
; Les parois se rejoignent : plus rien a voir derriere.
.closed: ld a,15
        ld (FARS),a
.c:     bit 6,l
        ret z
        ld h,COVL/256
        ld (hl),e
        ld h,COVR/256
        ld (hl),d
        ld h,SIDES/256
        ld (hl),2
        ld h,CENT/256
        ld (hl),0
        dec l
        jr .c

; Aspect de la paroi a la ligne L : il defile quand on avance.
GLYPH:  ld h,ZLOW/256
        ld a,(POS)
        add a,(hl)
        rlca
        rlca
        rlca
        and 3
        ld hl,(GLYPHP)
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld a,(hl)
        ret

; Ligne de la distance HL, 0 au-dela de l'horizon.
LINEOF: ld a,h
        cp 4
        ld a,0
        ret nc
        ld a,l
        srl h
        rra
        srl h
        rra
        ld l,a
        ld h,ZLINE/256
        ld a,(hl)
        ret

; ======================================================================
; PEINDRE
; ======================================================================
PAINT:  ld a,(HZ)               ; rangee du premier quart des montagnes
        ld b,0
.hr:    sub 3
        jr c,.hr2
        inc b
        jr .hr
.hr2:   ld a,b
        sub 3
        ld (PEAKR),a
        ld a,(PAN+1)
        and 63
        ld (PANC),a
        xor a
        ld (ROWN),a
        ld a,(HZ)               ; 40H + ligne sous l'horizon
        ld b,a
        ld a,40H
        sub b
        ld (LN),a
        ld hl,VBUF+64
        ld (RB),hl
PROW:   ld de,64                ; tout eteindre
        add hl,de
        ld (.sp+1),sp
        ld sp,hl
        ld hl,8080H
        REPT 32
        push hl
        ENDR
.sp:    ld sp,0
        TICK
        ld a,(PEAKR)            ; les montagnes
        ld b,a
        ld a,(ROWN)
        sub b
        cp 4
        jr nc,.nopeak
        ld l,0                  ; PEAKS + 64 x A + PANC
        ld h,a
        srl h
        rr l
        srl h
        rr l
        ld de,PEAKS
        add hl,de
        push hl
        ld a,(PANC)
        ld c,a
        ld b,0
        add hl,bc
        ld de,(RB)
        ld a,64
        sub c
        push bc
        call COPYN
        pop bc
        pop hl
        ld a,c
        or a
        call nz,COPYN
        TICK
.nopeak: ld a,(LN)
        cp 3FH
        jp c,.walls             ; toute la rangee est du ciel
        inc a
        ld l,a
; Un pre : des touffes, une bande sur deux.
        ld h,ZLOW/256
        ld a,(POS)
        add a,(hl)
        and 20H
        jr z,.dots
        ld h,SIDES/256
        ld a,(hl)
        ld h,CENT/256
        ld b,(hl)
        ld h,WIDE/256
        ld c,(hl)
        push af
        and 3
        jr nz,.noml
        ld a,b                  ; du bord de l'image au bord de la route
        sub c
        jr c,.noml
        sub 64
        jr c,.noml
        srl a
        jr z,.noml
        cp 64
        jr c,.ml
        ld a,64
.ml:    push bc
        ld hl,TUFTS
        ld de,(RB)
        call COPYN
        pop bc
.noml:  pop af
        and 0CH
        jr nz,.dots
        ld a,b
        add a,c
        jr c,.dots
        sub 64
        jr nc,.mr
        xor a
.mr:    srl a
        inc a
        cp 64
        jr nc,.dots
        ld c,a
        ld b,0
        ld hl,(RB)
        add hl,bc
        ex de,hl
        ld hl,TUFTS
        add hl,bc
        ld a,64
        sub c
        call COPYN
; Les trois lignes : bords, milieu, bornes. Les parois les cacheront.
.dots:  ld a,(LN)
        ld de,(RB)              ; E : octet bas de la rangee
        ld d,1                  ; D : points de la ligne
.dl:    cp 41H
        jp c,.nd
        push af
        ld l,a
        ld h,CENT/256
        ld b,(hl)               ; B : milieu, C : demi-largeur
        ld h,WIDE/256
        ld c,(hl)
        ld h,SIDES/256
        ld a,(hl)
        ex AF,AF'
        ld h,ZLOW/256
        ld a,(POS)
        add a,(hl)
        and 20H
        ld a,(RB+1)
        ld h,a
        jr z,.nob
        ld a,b                  ; le milieu, en tirets
        call DOT
        ex AF,AF'
        and 0AH
        jr z,.nob
        push bc                 ; bornes au bord du vide
        push af
        ld a,c
        srl c
        srl c
        inc c
        add a,c
        ld c,a
        pop af
        bit 1,a
        jr z,.nol
        push af
        ld a,b
        sub c
        call DOT
        ld a,b
        sub c
        dec a
        call DOT
        pop af
.nol:   bit 3,a
        jr z,.nor
        ld a,b
        add a,c
        call DOT
        ld a,b
        add a,c
        inc a
        call DOT
.nor:   pop bc
.nob:   ld a,b
        sub c
        sub 64
        jp m,.nokl
        srl a
        jr c,.oddl
        add a,e
        ld l,a
        ld a,(hl)
        or d
        jr .setl
.oddl:  add a,e
        ld l,a
        ld a,d
        add a,a
        or (hl)
.setl:  ld (hl),a
.nokl:  ld a,b
        add a,c
        sub 64
        jp m,.nokr
        srl a
        jr c,.oddr
        add a,e
        ld l,a
        ld a,(hl)
        or d
        jr .setr
.oddr:  add a,e
        ld l,a
        ld a,d
        add a,a
        or (hl)
.setr:  ld (hl),a
.nokr:
        TICK
        pop af
.nd:    inc a                   ; ligne suivante
        sla d
        sla d
        bit 6,d
        jp z,.dl
; Les parois : WALL recopie, puis ligne par ligne la ou le bord est en biais.
.walls: ld a,(LN)
        add a,VEE-40H&255
        ld l,a
        ld h,VEE/256
        ld e,(hl)               ; E, D, C : les lignes dont on lit les caches
        inc l
        ld d,(hl)
        inc l
        ld c,(hl)
        ld h,COVL/256
        ld l,e
        ld b,(hl)
        ld l,c
        ld a,(hl)
        cp b
        jr c,.min
        ld a,b
.min:   ld b,a
        or a
        jr z,.nofull
        push bc
        push de
        ld hl,WALL
        ld de,(RB)
        call COPYN
        pop de
        pop bc
        ld h,COVL/256
.nofull: ld l,e
        ld a,(hl)
        sub b
        call nz,STRIP1
        ld l,d
        ld a,(hl)
        sub b
        call nz,STRIP2
        ld l,c
        ld a,(hl)
        sub b
        call nz,STRIP3
        ld h,COVR/256           ; de meme a droite
        ld l,e
        ld b,(hl)
        ld l,c
        ld a,(hl)
        cp b
        jr nc,.max
        ld a,b
.max:   ld b,a
        cp 64
        jr nc,.nofullr
        push bc
        push de
        ld c,a
        ld b,0
        ld hl,(RB)
        add hl,bc
        ex de,hl
        ld h,WALL/256
        ld l,c
        ld a,64
        sub c
        call COPYN
        pop de
        pop bc
        ld h,COVR/256
.nofullr: ld l,e
        ld a,b
        sub (hl)
        call nz,STRIPR1
        ld l,d
        ld a,b
        sub (hl)
        call nz,STRIPR2
        ld l,c
        ld a,b
        sub (hl)
        call nz,STRIPR3
        TICK
        ld a,(LN)
        add a,3
        ld (LN),a
        ld hl,ROWN
        inc (hl)
        ld a,(hl)
        cp 14
        ret z
        ld hl,(RB)
        ld de,64
        add hl,de
        ld (RB),hl
        jp PROW

; A colonnes de paroi, des points d'une ligne seulement. A partir de la colonne
; B, ou de (HL) a droite. Garde B, C, D, E, H.
STRIPR1: push bc
        ld b,(hl)
        ld c,3
        jr STRIP
STRIPR2: push bc
        ld b,(hl)
        ld c,12
        jr STRIP
STRIPR3: push bc
        ld b,(hl)
        ld c,48
        jr STRIP
STRIP1: push bc
        ld c,3
        jr STRIP
STRIP2: push bc
        ld c,12
        jr STRIP
STRIP3: push bc
        ld c,48
STRIP:  push de
        push hl
        ld hl,(RB)
        ld e,b
        ld d,WALL/256
        ld b,a
        ld a,l
        add a,e
        ld l,a
.l:     ld a,(de)
        xor (hl)
        and c
        xor (hl)
        ld (hl),a
        inc l
        inc e
        djnz .l
        pop hl
        pop de
        pop bc
        ret

; Copie A octets (1 a 64) de HL en DE.
COPYN:  neg
        add a,64
        add a,a
        ld c,a
        ld b,0
        ld ix,.t
        add ix,bc
        jp (ix)
.t:
        REPT 64
        ldi
        ENDR
        TICK
        ret

; Un point a l'abscisse A (plus 64) de la rangee HE, points D.
DOT:    sub 64
        ret m
        srl a
        jr c,.odd
        add a,e
        ld l,a
        ld a,(hl)
        or d
        ld (hl),a
        ret
.odd:   add a,e
        ld l,a
        ld a,d
        add a,a
        or (hl)
        ld (hl),a
        ret

; ======================================================================
; CE QU'ON CROISE, L'AUTOCAR, LA NEIGE
; ======================================================================
; De la plus lointaine a la plus proche.
THINGS: ld iy,OBJS
        ld b,OBJN
.l:     push bc
        ld a,(iy+0)
        or a
        call nz,DRAWOBJ
        ld de,OBJSZ
        add iy,de
        TICK
        pop bc
        djnz .l
        ret

DRAWOBJ: ld l,(iy+1)
        ld h,(iy+2)
        ld a,h
        cp 4
        ret nc
        call LINEOF
        cp 2
        ret c
        cp 40
        ret nc
        ld c,a                  ; C : ligne sous l'horizon
        add a,40H
        ld l,a
        ld (SPRL),a
        ld h,WIDE/256
        ld d,0
        ld e,(hl)               ; ecart en points : place x largeur / 64
        ld a,(iy+3)
        or a
        jp p,.pos
        neg
.pos:   ld h,a
        ld l,0
        ld b,8                  ; HL = H x E
.mul:   add hl,hl
        jr nc,.nc
        add hl,de
.nc:    djnz .mul
        add hl,hl
        add hl,hl
        ld e,h
        ld a,(SPRL)
        ld l,a
        ld h,CENT/256
        ld a,(iy+3)
        rla
        ld a,(hl)
        jr c,.toleft
        add a,e
        ret c
        jr .at
.toleft: sub e
        ret c
.at:    ld b,a                  ; B : abscisse, plus 64
        ld a,c
        cp 32
        jr c,.sz
        ld a,31
.sz:    ld hl,SIZES
        call ADDA
        ld e,(hl)               ; taille
        ld a,(iy+0)
        dec a
        ld l,a
        ld h,0
        add hl,hl
        ld d,h
        push de
        ld d,h
        ld e,l
        add hl,hl
        add hl,de               ; x 6
        pop de
        ld a,e
        ld d,0
        add hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,SPRITES
        add hl,de
        ld a,(HZ)               ; ligne de l'image ou il repose
        add a,c
        ld d,a
        ld e,(hl)
        inc hl
        push de
        ld a,(hl)
        inc hl
        ld (SPRP+1),a
        ld a,e
        ld (SPRP),a
        ld a,(hl)
        ld (SPRW),a
        inc hl
        ld a,(hl)
        ld (SPRH),a
        inc hl
        ld a,b
        sub (hl)                ; moins la demi-largeur
        jr nc,.in
        xor a
.in:    inc hl
        ld b,a
        ld c,(hl)               ; octets par version
        pop de
        ld a,d                  ; rangee et reste
        ld d,255
.r3:    inc d
        sub 3
        jr nc,.r3
        add a,3
        ld e,a
        ld a,c
        or a
        jr z,.whole
        ld a,e                  ; version : 2 x reste + x impair
        add a,a
        srl b
        adc a,0
        jr z,.ver
        ld hl,(SPRP)
        push bc
        ld b,0
.v:     add hl,bc
        dec a
        jr nz,.v
        ld (SPRP),hl
        pop bc
        jr .ver
.whole: srl b
.ver:   ld a,b                  ; colonne, plus 32
        ld (SPRX),a
        ld a,(SPRH)             ; premiere rangee
        ld e,a
        ld a,d
        inc a
        sub e
        ld (SPRY),a
        ld a,(SPRL)
        ld l,a
        ld h,COVL/256
        ld a,(hl)
        add a,32
        ld d,a
        ld h,COVR/256
        ld a,(hl)
        add a,32
        ld e,a
; Pose SPRH rangees de SPRW caracteres, a la colonne SPRX - 32, rangee SPRY,
; entre les colonnes D et E - 1, plus 32 aussi.
POSE:   ld a,(SPRX)
        ld b,a
        ld hl,SPRW
        add a,(hl)
        cp e
        jr nc,.r
        ld e,a                  ; E : fin
.r:     ld a,b
        cp d
        jr c,.l
        ld d,a                  ; D : debut
.l:     ld a,e
        sub d
        ret c
        ret z
        ld (SPRN),a
        ld a,d
        sub b
        ld hl,(SPRP)            ; premier caractere visible
        call ADDA
        ld (SPRP),hl
        ld a,d
        sub 32
        ld (SPRX),a
.row:   ld a,(SPRY)
        cp 14
        jr nc,.skip             ; au-dessus, ou en dessous
        ld l,0
        ld h,a
        srl h
        rr l
        srl h
        rr l
        ld a,(SPRX)
        add a,l
        ld l,a
        ld de,VBUF+64
        add hl,de
        ld de,(SPRP)
        ld a,(SPRN)
        ld b,a
.c:     ld a,(de)
        or a
        jr z,.out
        ld (hl),a
.out:   inc de
        inc l
        djnz .c
.skip:  ld hl,(SPRP)
        ld a,(SPRW)
        call ADDA
        ld (SPRP),hl
        TICK
        ld hl,SPRY
        inc (hl)
        ld hl,SPRH
        dec (hl)
        jr nz,.row
        ret

; L'autocar : droit, ou penche.
COACH:  ld hl,TURN
        ld a,(hl)
        ld hl,CARC
        add a,2
        jp m,.left
        cp 5
        jr c,.lean
        ld hl,CARR
        jr .lean
.left:  ld hl,CARL
.lean:  ld (SPRP),hl
        ld a,CARW
        ld (SPRW),a
        ld a,CARH
        ld (SPRH),a
        ld b,9
        ld hl,SHAKE
        ld a,(hl)
        or a
        jr z,.calm
        dec (hl)
        and 1
        add a,8
        ld b,a
.calm:  ld a,b
        ld (SPRY),a
        ld a,25+32
        ld (SPRX),a
        ld de,32*256+96
        call POSE
        ld a,(HOT)              ; ca fume
        or a
        ret z
        ld b,6
.puff:  call RND
        ld c,a
        and 15
        ld e,a
        ld d,0
        ld hl,VBUF+9*64+25
        bit 7,c
        jr z,.low
        ld hl,VBUF+10*64+25
.low:   add hl,de
        call RND
        and 63
        or 80H
        ld (hl),a
        djnz .puff
        ret

; Les flocons tombent ; plus nombreux quand le temps presse.
FLAKES: ld a,(SNOW)
        ld b,a
        ld a,(TIME)
        cp 20
        jr nc,.early
        inc b
        cp 10
        jr nc,.early
        inc b
.early: ld a,b
        or a
        ret z
        cp 4
        jr c,.n
        ld a,3
.n:     add a,a
        add a,a
        add a,a
        ld b,a
        ld ix,FLAKX
.l:     ld a,(ix+20H)
        inc a
        bit 0,b
        jr z,.slow
        inc a
.slow:  cp 42
        jr c,.in
        call RND
        and 127
        ld (ix+0),a
        xor a
.in:    ld (ix+20H),a
        ld e,a
        ld d,0
        ld hl,YLOW
        add hl,de
        ld e,(hl)
        ld a,l
        add a,30H
        ld l,a
        ld d,(hl)
        add a,30H
        ld l,a
        ld c,(hl)
        ld a,(FRAME)            ; un peu de vent
        and 3
        ld a,(ix+0)
        jr nz,.still
        dec a
        and 127
        ld (ix+0),a
.still: srl a
        jr nc,.even
        sla c
.even:  add a,e
        ld e,a
        ld a,(de)
        or c
        ld (de),a
        inc ix
        TICK
        djnz .l
        ret

BLIT:   ld hl,VBUF+64
        ld de,VIDEO+64
        ld bc,896
.row:
        COPY32
        COPY32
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

; ======================================================================
; CADRANS
; ======================================================================
HUDALL: ld b,4
.l:     push bc
        ld hl,FRAME
        inc (hl)
        call HUD
        pop bc
        djnz .l
        ret
; Un cadran par image, et la seconde qui passe.
HUD:    ld hl,TENTH
        dec (hl)
        jr nz,.dial
        ld (hl),FPS
        ld hl,TIME
        ld a,(hl)
        or a
        jr z,.dial
        dec (hl)
        jr nz,.more
        ld a,(ENDED)
        or a
        jr nz,.more
        ld a,2
        ld (ENDED),a
.more:  ld a,(hl)
        cp 11
        jr nc,.dial
        ld hl,XTICK
        ld a,2
        call SAY
.dial:  ld a,(FRAME)
        and 3
        jr z,.speed
        dec a
        jr z,.time
        dec a
        jp z,.gauges
        ld hl,MSGT              ; en bas : message, ou etat de l'etape
        ld a,(hl)
        or a
        jr z,.road
        dec (hl)
        ret nz
        call STATUS
.road:  ld a,(TOGO+1)           ; l'autocar sur sa ligne : 24 x reste / longueur
        cp 128
        jr c,.left
        xor a                   ; arrive, un peu depasse
.left:  ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(LENGTH)
        ld e,a
        ld a,25
.div:   dec a
        jr z,.found
        or a
        sbc hl,de
        jr nc,.div
.found:
        ld hl,VIDEO+15*64+20
        ld b,25
.dash:  ld (hl),8CH
        or a
        jr nz,.nohere
        ld (hl),0BFH
.nohere: dec a
        inc hl
        djnz .dash
        TICK
        ld hl,VIDEO+15*64+54
        ld de,(SCORE)
        jp PUTN
.speed: ld a,(SPD)
        srl a
        srl a
        ld hl,VIDEO+6
        jr NUM3
.time:  ld a,(TIME)
        ld hl,VIDEO+17
        call NUM3
        ld a,(SEATED)
        ld hl,VIDEO+31
        jr NUM3
.gauges: ld a,(SICK)
        ld hl,VIDEO+43
        call GAUGE
        ld a,(SLOPE)
        cp 3
        ld de,TWATER
        jr c,.up
        ld de,TBRAKE
.up:    ld hl,VIDEO+51
        call COPYS
        ld a,(HEAT)
        ld hl,VIDEO+57
; Jauge A en HL : six caracteres, douze crans.
GAUGE:  ld c,a
        srl a
        ld b,a                  ; A x 12 / 256
        add a,b
        rr a
        rrca
        rrca
        rrca
        rrca
        and 15
        ld b,6
.l:     cp 2
        jr c,.part
        ld (hl),0BFH
        sub 2
        jr .n
.part:  or a
        ld (hl),8CH
        jr z,.n
        ld (hl),9DH
        dec a
.n:     inc hl
        djnz .l
        TICK
        ret

; A sur trois colonnes, blancs devant.
NUM3:   ld c,' '
        ld b,100
        call .digit
        ld b,10
        call .digit
        add a,'0'
        ld (hl),a
        inc hl
        ret
.digit: ld d,'0'
.s:     cp b
        jr c,.put
        sub b
        inc d
        ld c,'0'
        jr .s
.put:   ex AF,AF'
        ld a,d
        cp '0'
        jr nz,.yes
        ld a,c
.yes:   ld (hl),a
        inc hl
        ex AF,AF'
        ret

; Nombre DE en HL, sans zeros devant. HL avance.
PUTN:   ex de,hl
        xor a
        ld (LEAD),a
        ld bc,-10000
        call .digit
        ld bc,-1000
        call .digit
        ld bc,-100
        call .digit
        ld bc,-10
        call .digit
        ld a,l
        add a,'0'
        ld (de),a
        inc de
        ex de,hl
        ret
.digit: ld a,'0'-1
.sub:   inc a
        add hl,bc
        jr c,.sub
        sbc hl,bc
        cp '0'
        jr nz,.put
        ld b,a
        ld a,(LEAD)
        or a
        ret z
        ld a,b
.put:   ld (de),a
        ld (LEAD),a
        inc de
        ret

; La rangee du bas : l'etape, la ligne, le score.
STATUS: call BOTTOM
        ld a,(STAGE)
        ld hl,NAMES
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,VIDEO+15*64+1
        call COPYS
        ld de,TSCORE
        ld hl,VIDEO+15*64+48
        jp COPYS

; Message DE, pour trois secondes, a la place de l'etape. TELLS sonne.
TELLS:  ld hl,XBELL
        ld a,5
        push de
        call SAY
        pop de
TELL:   call BOTTOM
        ld hl,VIDEO+15*64+1
        call COPYS
        ld a,FPS*3/4
        ld (MSGT),a
        ret
BOTTOM: ld hl,VIDEO+15*64
WIPE:   ld b,64
.l:     ld (hl),' '
        inc hl
        djnz .l
        TICK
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
        call COPYS
        jr WORDS

; ======================================================================
; AU BOUT DE L'ETAPE
; ======================================================================
; A : 1 au relais, 2 la neige, 3 plus personne.
FINISH: call QUIET
        ld a,(DEMO)
        or a
        jp nz,TITLE
        ld a,(ENDED)
        dec a
        jp nz,LOST
        ld b,5                  ; un cadre noir au milieu de l'image
        ld c,9
        call PANEL
        ld a,(STAGE)
        ld hl,RELAYS
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld b,4
        call CENTRE
        ld b,5
        call CENTRE
        ld ix,PRELAY
        call WORDS
        ld a,(SEATED)
        ld hl,VIDEO+7*64+34
        call NUM3
        ld a,(TIME)
        ld hl,VIDEO+8*64+34
        call NUM3
        call .total
        ld hl,JRELAY
        ld a,(STAGE)
        cp STAGEN-1
        jr nz,.air
        ld hl,JEND
.air:   call PLAYALL
        ld a,(SEATED)           ; on compte : 50 par voyageur
        ld b,a
.seat:  push bc
        ld a,50
        call .add
        pop bc
        djnz .seat
        ld a,(TIME)             ; 10 par seconde d'avance
        or a
        jr z,.counted
        ld b,a
.sec:   push bc
        ld a,10
        call .add
        pop bc
        djnz .sec
.counted: call QUIET
        call SPACE
        ld hl,STAGE
        inc (hl)
        ld a,(hl)
        cp STAGEN
        jp c,NEWSTAGE
        ld (hl),0               ; nouveau voyage, neige plus pressee
        ld hl,ROUND
        inc (hl)
        ld a,SEATS
        ld (SEATED),a
        jp NEWSTAGE
.add:   call GAIN
        ld hl,XCOUNT
        ld a,3
        call SAY
        call SOUND
        call .total
        ld a,130
        jp PAUSEB
.total: ld hl,VIDEO+10*64+34
        ld de,(SCORE)
        jp PUTN

; La route s'arrete la.
LOST:   dec a
        ld de,TSNOWED
        jr z,.why
        ld de,TEMPTY
.why:   push de
        ld b,5
        ld c,8
        call PANEL
        pop de
        ld b,5
        call CENTRE
        ld b,7
        call CENTRE
        ld ix,PLOST
        call WORDS
        ld hl,VIDEO+9*64+34
        ld de,(SCORE)
        call PUTN
        ld hl,JLOSE
        call PLAYALL
        call RECORD
        call SPACE
        jp TITLE

; Un cadre vide, des rangees 3 a 3 + C.
PANEL:  ld hl,VIDEO+3*64+8
.l:     push bc
        ld b,48
.c:     ld (hl),80H
        inc hl
        djnz .c
        ld bc,16
        add hl,bc
        pop bc
        dec c
        jr nz,.l
        ld hl,VIDEO+3*64+8
        ld b,48
        ld a,83H
.top:   ld (hl),a
        inc hl
        djnz .top
        ret

; Attend Espace, ou ENTER.
SPACE:  call RELEASED
.l:     ld a,1
        call FREEZE
        ld a,(KEYS)
        and 81H
        jr z,.l
        ret

; Le score est-il un record ? Pas celui de la demonstration.
RECORD: ld a,(DEMO)
        or a
        ret nz
        ld hl,(BEST)
        ld de,(SCORE)
        ld (SCOREL),de
        or a
        sbc hl,de
        ret nc
        ld (BEST),de
        ret

; ======================================================================
; LA MACHINE CONDUIT
; ======================================================================
; Elle garde sa droite, contourne ce qui vient, coupe un peu les virages et
; leve le pied avant les lacets. Rend les touches dans A.
ROBOT:  ld c,16                 ; C : ou aller
        ld ix,OBJS
        ld b,OBJN
        ld hl,600               ; la plus proche
        ld (BOTD),hl
.look:  push bc
        ld a,(ix+0)
        dec a
        cp SIGNN                ; libre, ou au bord
        jr nc,.next
        ld a,(ix+6)
        or a
        jr nz,.next
        ld e,(ix+1)
        ld d,(ix+2)
        ld hl,(BOTD)
        or a
        sbc hl,de
        jr c,.next
        ld (BOTD),de
        push ix
        pop hl
        ld (BOTP),hl
.next:  ld de,OBJSZ
        add ix,de
        pop bc
        djnz .look
        TICK
        ld b,0                  ; B : les touches
        ld hl,(BOTD)
        ld de,600
        or a
        sbc hl,de
        jr z,.free
        ld ix,(BOTP)
        ld a,(ix+0)
        dec a
        cp CARTN
        jr c,.pass
        cp ROCKN
        jr nc,.pass
        ld b,80H                ; un coup de klaxon
.pass:  ld a,(ix+3)             ; par ou passer : du cote le plus large
        ld c,-24
        cp 12
        jr z,.away
        jp m,.right
.away:  sub 44
        ld c,a
        jr .free
.right: ld c,a
        ld a,(ix+0)
        dec a
        jr nz,.wide
        ld c,24                 ; une auto en face : bien a droite
        jr .free
.wide:  ld a,c
        add a,44
        ld c,a
.free:  ld a,(BEND)             ; vers l'interieur du virage
        add a,a
        add a,a
        add a,c
        ld c,a
        ld a,(PX+1)
        sub c
        jp p,.toleft
        cp -3
        jr nc,.gas
        set 6,b
        jr .gas
.toleft: cp 4
        jr c,.gas
        set 5,b
.gas:   ld a,(BEND)
        call .safe
        ld c,a
        ld hl,(SEGR)            ; le virage suivant, s'il est pres
        ld de,-260
        add hl,de
        jr c,.far
        ld hl,(SEGP)
        ld de,4
        add hl,de
        ld a,(hl)
        call .safe
        cp c
        jr nc,.far
        ld c,a
.far:   ld a,(SPD)
        cp c
        jr nc,.over
        ld a,(HEAT)             ; laisse refroidir
        cp 215
        ld a,b
        jr c,.push
        ld a,(SPD)
        cp 100
        ld a,b
        ret nc
.push:  or 8
        ret
.over:  sub 12
        cp c
        ld a,b
        ret c
        or 10H
        ret
.safe:  or a
        jp p,.abs
        neg
.abs:   ld hl,SAFE
        add a,l
        ld l,a
        ld a,(hl)
        ret nc
        inc h
        ld a,(hl)
        ret

; ======================================================================
; LE TITRE
; ======================================================================
DRAWTITLE: call SCREEN
        ld a,1                  ; un lacet des alpages, au crepuscule
        ld (SNOW),a
        ld a,99
        ld (TIME),a
        ld a,16
        ld (HZ),a
        ld hl,TITLEP
        ld (SEGP),hl
        ld hl,300
        ld (SEGR),hl
        ld hl,14*256
        ld (PX),hl
        ld hl,OBJS
        ld de,OBJS+1
        ld bc,OBJN*OBJSZ+1
        ld (hl),0
        ldir                    ; et TURN
        ld (HOT),a
        call TITLEPIC
        ld ix,PTITLE
        call WORDS
        ld hl,VIDEO+7
        ld de,(SCOREL)
        call PUTN
        ld hl,VIDEO+55
        ld de,(BEST)
        call PUTN
SHOWFIRST: ld a,(FIRST)
        add a,'0'
        ld (VIDEO+15*64+57),a
        ret

; La route du titre, sous le nom du jeu.
TITLEPIC: call ROAD
        call PAINT
        call COACH
        call FLAKES
        ld hl,LOGO
        ld de,VBUF+64+(62-LOGOW)/2
        ld a,3
.row:   ex de,hl
        ld (hl),80H             ; un peu de noir autour
        inc hl
        ex de,hl
        ld bc,LOGOW
        ldir
        ex de,hl
        ld (hl),80H
        ld bc,63-LOGOW
        add hl,bc
        ex de,hl
        dec a
        jr nz,.row
        ld hl,VBUF+4*64+15
        ld de,TSUB
        call COPYS
        jp BLIT

DEMOKEY: ld a,(DEMO)
        or a
        ret z
        ld a,(ANYKEY)
        or a
        ret z
        ld hl,DEMO1
        ld (WAITING),hl
        jp TITLE

; Attend que tout soit relache, contacts stables.
RELEASED:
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

COPYS:  ld a,(de)
        inc de
        or a
        ret z
        call .put
        TICK
        jr COPYS
.put:   or a                    ; a partir de 80H, une paire
        jp p,.plain
        push de
        push hl
        add a,a
        ld hl,PACKED
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ld a,e
        push de
        call .put
        pop de
        ld a,d
        pop de
        jr .put
.plain: ld (hl),a
        inc hl
        ret


; Texte DE au milieu de la rangee B. DE passe au suivant.
CENTRE: ld hl,MBUF
        call COPYS
        ld (hl),0
        push de
        ld a,MBUF+64&255        ; blancs a gauche : (64 - longueur) / 2
        sub l
        srl a
        ld c,a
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
        ld de,MBUF
        call COPYS
        pop de
        ret

; Hasard : A, sur 65535 valeurs.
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

; Hasard de 0 a A-1 : (hasard x A) / 256. Registres gardes.
RNDN:   push hl
        push de
        ld e,a
        ld d,0
        call RND
        ld h,a
        ld l,d
        TICK
        ld a,8
.bit:   add hl,hl
        jr nc,.no
        add hl,de
.no:    dec a
        jr nz,.bit
        ld a,h
        pop de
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

; Une fois par image : duree, pas, bruit ; duree nulle a la fin.
SOUND:  ld a,(PRIO)
        or a
        jr z,ENGINE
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

QUIET:  xor a
        ld (NOISE),a
        ld (PRIO),a
        ld (SCNT),a
        exx
        ld c,a
        exx
        out (0FFH),a
        ret

; Le moteur : trois rapports, le pas monte dans chacun.
ENGINE: ld a,(MOTOR)
        or a
        ret z
        ld a,(SPD)
        srl a
        ld c,0
.gear:  sub 40
        jr c,.in
        inc c
        jr .gear
.in:    add a,40
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,b
        add a,12                ; de 40 a 240 Hz environ
        ld b,a
        ld a,(FRAME)            ; il tousse un peu
        and 1
        add a,b
        exx
        ld e,a
        ld d,0
        ld c,2
        exx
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
        ld b,33
.d:     djnz .d
        exx
        ld a,b
        exx
        dec a
        cp TICKS                ; 0, ou deja depasse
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


; Airs a deux voix : duree en 1/20 de seconde, pas de chaque voix.
NF2     EQU 87.31*65536/12672
NG2     EQU 98.00*65536/12672
NA2     EQU 110.00*65536/12672
NC3     EQU 130.81*65536/12672
ND3     EQU 146.83*65536/12672
NE3     EQU 164.81*65536/12672
NF3     EQU 174.61*65536/12672
NG3     EQU 196.00*65536/12672
NA3     EQU 220.00*65536/12672
NB3     EQU 246.94*65536/12672
NC4     EQU 261.63*65536/12672
NE4     EQU 329.63*65536/12672
NF4     EQU 349.23*65536/12672
NG4     EQU 392.00*65536/12672
NA4     EQU 440.00*65536/12672
NB4     EQU 493.88*65536/12672
NC5     EQU 523.25*65536/12672
ND5     EQU 587.33*65536/12672
NE5     EQU 659.26*65536/12672
NF5     EQU 698.46*65536/12672
NG5     EQU 783.99*65536/12672
NA5     EQU 880.00*65536/12672
; Bruitages : duree en images, pas, bruit.
XHORN:
        DB 4
        DW 370*1024/FS
        DB 0
        DB 1
        DW 20*1024/FS
        DB 0
        DB 8
        DW 294*1024/FS
        DB 0
        DB 0
XCRASH:
        DB 3
        DW 900*1024/FS
        DB 1
        DB 5
        DW 400*1024/FS
        DB 3
        DB 5
        DW 150*1024/FS
        DB 7
        DB 0
XTICK:
        DB 1
        DW 1000*1024/FS
        DB 0
        DB 0
XBELL:
        DB 3
        DW 880*1024/FS
        DB 0
        DB 2
        DW 660*1024/FS
        DB 0
        DB 4
        DW 440*1024/FS
        DB 0
        DB 0
XCOUNT:
        DB 1
        DW 1200*1024/FS
        DB 0
        DB 0
TUNE:
        DB 6
        DW NG4,NC3
        DB 3
        DW NC5,NE3
        DB 3
        DW ND5,NG3
        DB 6
        DW NE5,NC3
        DB 6
        DW NC5,NE3
        DB 6
        DW ND5,NG2
        DB 3
        DW NB4,ND3
        DB 3
        DW NC5,NF3
        DB 6
        DW ND5,NG2
        DB 6
        DW NG4,ND3
        DB 6
        DW NA4,NF3
        DB 3
        DW NC5,NA3
        DB 3
        DW ND5,NC4
        DB 6
        DW NE5,NC3
        DB 6
        DW ND5,NE3
        DB 6
        DW NC5,NA2
        DB 3
        DW ND5,NE3
        DB 3
        DW NB4,NA3
        DB 12
        DW NG4,NG2
        DB 6
        DW NG4,NC3
        DB 3
        DW NC5,NE3
        DB 3
        DW NE5,NG3
        DB 6
        DW NG5,NC3
        DB 6
        DW NE5,NE3
        DB 6
        DW NF5,NF3
        DB 3
        DW NE5,NA3
        DB 3
        DW ND5,NC4
        DB 6
        DW NE5,NG3
        DB 6
        DW NC5,NE3
        DB 6
        DW ND5,NG2
        DB 3
        DW NE5,ND3
        DB 3
        DW ND5,NF3
        DB 6
        DW NB4,NG2
        DB 6
        DW ND5,NG3
        DB 12
        DW NC5,NC3
        DB 0
JSTART:
        DB 2
        DW NC5,NC3
        DB 2
        DW NE5,NE3
        DB 2
        DW NG5,NG3
        DB 1
        DW NE5,NE3
        DB 5
        DW NG5,NC4
        DB 0
JRELAY:
        DB 3
        DW NG4,NC3
        DB 3
        DW NC5,NE3
        DB 2
        DW NE5,NG3
        DB 2
        DW ND5,NF3
        DB 7
        DW NE5,NC4
        DB 0
JEND:
        DB 4
        DW NC5,NC3
        DB 2
        DW ND5,ND3
        DB 2
        DW NE5,NE3
        DB 4
        DW NG5,NG3
        DB 4
        DW NE5,NE3
        DB 4
        DW NF5,NF3
        DB 2
        DW NE5,NE3
        DB 2
        DW ND5,ND3
        DB 8
        DW NG5,NG2
        DB 4
        DW NE5,NC3
        DB 4
        DW ND5,NG3
        DB 10
        DW NC5,NC3
        DB 0
JLOSE:
        DB 6
        DW NE5,NA3
        DB 3
        DW ND5,NF3
        DB 6
        DW NC5,NE3
        DB 3
        DW NB4,ND3
        DB 10
        DW NA4,NA2
        DB 0

; ======================================================================
; TEXTES ET TABLES
; ======================================================================
PACKED: PAIRS

; Vitesse sure, par virage.
SAFE:   DB 240,240,205,172,140,126
TUFTS:
        REPT 8
        DB 80H,90H,80H,80H,84H,80H,0A0H,80H
        ENDR
TITLEP: DB 12,1,9, 12,-5&255,9, 255,3,6, 255,0,0

NAMES:  DW NAME1,NAME2,NAME3,NAME4,NAME5,NAME6
NAME1:  TXT "LES PRES DU BAS",0
NAME2:  TXT "LA GORGE",0
NAME3:  TXT "LES ALPAGES",0
NAME4:  TXT "LE COL",0
NAME5:  TXT "LA FORET",0
NAME6:  TXT "LA DESCENTE",0
RELAYS: DW REL1,REL2,REL3,REL4,REL5,REL6
REL1:   TXT "RELAIS DU MOULIN",0
        TXT "LA POULE A PONDU SUR LE TOIT.",0
REL2:   TXT "RELAIS DE LA GORGE",0
        TXT "LE GUIDE PARIE QUE LE COL EST FERME.",0
REL3:   TXT "RELAIS DES BERGERS",0
        TXT "SOUPE AU LARD. LES PREMIERS FLOCONS.",0
REL4:   TXT "HOSPICE DU COL",0
        TXT "ON FERME LA BARRIERE DERRIERE VOUS.",0
REL5:   TXT "MAISON FORESTIERE",0
        TXT "LES FREINS SENTENT LE CHAUD.",0
REL6:   TXT "TERMINUS",0
        TXT "LE BOURG ENTIER ATTENDAIT L'AUTOCAR.",0

BUMPS:  DB 3,220
        DW MCAR
        DB 2,150
        DW MCART
        DB 1,110
        DW MBIKE
        DB 2,120
        DW MCOW
        DB 1,90
        DW MSHEEP
        DB 2,130
        DW MROCK
MCAR:   TXT "CHOC DE FACE ! UN VOYAGEUR S'EN VA A PIED.",0
MCART:  TXT "DU FOIN PLEIN LE RADIATEUR.",0
MBIKE:  TXT "LE CYCLISTE VOUS TRAITE DE TOUS LES NOMS.",0
MCOW:   TXT "LA VACHE N'A RIEN. L'AILE, SI.",0
MSHEEP: TXT "LES MOUTONS S'EPARPILLENT EN BELANT.",0
MROCK:  TXT "UN ROCHER. LES RESSORTS GEMISSENT.",0
MSCRAPE: TXT "LA TOLE RACLE LA ROCHE.",0
MSTONE: TXT "UNE BORNE VOUS RETIENT AU BORD DU VIDE.",0
MBOIL:  TXT "L'EAU BOUT ! LEVEZ LE PIED.",0
MFADE:  TXT "LES FREINS BRULENT ! LACHEZ-LES.",0
MPAUSE: TXT "PAUSE. UNE TOUCHE POUR REPARTIR.",0
LEAVERS: DW LEAVE1,LEAVE2,LEAVE3,LEAVE4
LEAVE1: TXT "LE NOTAIRE DESCEND, VERT. IL FINIRA A PIED.",0
LEAVE2: TXT "LA FERMIERE DESCEND. ELLE LAISSE SA POULE.",0
LEAVE3: TXT "LE PHOTOGRAPHE DESCEND PRENDRE L'AIR.",0
LEAVE4: TXT "DEUX FIANCES SE FACHENT. L'UN DESCEND.",0
TSNOWED: TXT "LA NEIGE A FERME LA ROUTE",0
        TXT "TOUT LE MONDE COUCHE DANS L'AUTOCAR.",0
TEMPTY: TXT "L'AUTOCAR EST VIDE",0
        TXT "LE DERNIER VOYAGEUR PREFERE MARCHER.",0
TWATER: TXT "EAU  ",0
TBRAKE: TXT "FREIN",0
TSCORE: TXT "SCORE",0
PHUD:   DW VIDEO+1
        DW .a
        DW VIDEO+11
        DW .b
        DW VIDEO+21
        DW .c
        DW VIDEO+37
        DW .d
        DW 0
.a:     TXT "KM/H",0
.b:     TXT "NEIGE",0
.c:     TXT "VOYAGEURS",0
.d:     TXT "COEUR",0
PRELAY: DW VIDEO+7*64+18
        DW .a
        DW VIDEO+7*64+39
        DW .b
        DW VIDEO+8*64+18
        DW .c
        DW VIDEO+8*64+39
        DW .d
        DW VIDEO+10*64+18
        DW TSCORE
        DW VIDEO+11*64+21
        DW .e
        DW 0
.a:     TXT "VOYAGEURS",0
.b:     TXT "X 50",0
.c:     TXT "AVANCE",0
.d:     TXT "X 10",0
.e:     TXT "ESPACE POUR REPARTIR",0
PLOST:  DW VIDEO+9*64+18
        DW TSCORE
        DW VIDEO+10*64+22
        DW .a
        DW 0
.a:     TXT "ESPACE POUR REVENIR",0
PTITLE: DW VIDEO+1
        DW TSCORE
        DW VIDEO+48
        DW .r
        DW VIDEO+15*64+2
        DW .b
        DW VIDEO+15*64+33
        DW .c
        DW 0
.r:     TXT "RECORD",0
.b:     TXT "ESPACE POUR COMMENCER",0
.c:     TXT "GAUCHE, DROITE : ETAPE",0
TSUB:   TXT "LE DERNIER AUTOCAR AVANT LA NEIGE",0
CODEEND:

; ======================================================================
; VARIABLES
; ======================================================================
        ORG VARS
ZEROS:
OBJS:   DS OBJN*OBJSZ+3         ; SORT lit la suivante de la derniere
TURN:   DS 1
SPD:    DS 1
FRAC:   DS 1
ADV:    DS 1
POS:    DS 1
PAN:    DS 2
SICK:   DS 1
HEAT:   DS 1
HOT:    DS 1
HORN:   DS 1
SHAKE:  DS 1
ENDED:  DS 1
BEND:   DS 1
EDGE:   DS 1
SLOPE:  DS 1
FARS:   DS 1
MSGT:   DS 1
OLDL:   DS 1
ARRIV:  DS 1
PUSH:   DS 2
ZEROE:
PX:     DS 2
HZ:     DS 1
SEGP:   DS 2
SEGR:   DS 2
TOGO:   DS 2
LENGTH: DS 1                    ; longueur de l'etape, en 256es
MEETS:  DS 2
GAP:    DS 1
SNOW:   DS 1
TIME:   DS 1
TENTH:  DS 1
SPAWNR: DS 2
TREER:  DS 2
RDIST:  DS 2
RSEG:   DS 2
RCURV:  DS 2
RX:     DS 2
RDX:    DS 2
RCL:    DS 2                    ; colonnes cachees : gauche, droite
RLINE:  DS 1
REND:   DS 1
RN:     DS 1
ROFF:   DS 1
RFLAG:  DS 1
GLYPHP: DS 2
LN:     DS 1
PEAKR:  DS 1
PANC:   DS 1
ROWN:   DS 1
RB:     DS 2
SPRP:   DS 2
SPRW:   DS 1
SPRH:   DS 1
SPRX:   DS 1
SPRY:   DS 1
SPRL:   DS 1
SPRN:   DS 1
BOTD:   DS 2
BOTP:   DS 2
HELD:   DS 1
FRAME:  DS 1
STAGE:  DS 1
ROUND:  DS 1
SEATED: DS 1
SCORE:  DS 2
SCOREL: DS 2
BEST:   DS 2
FIRST:  DS 1
DEMON:  DS 1
MOTOR:  DS 1
SPARE:  DS 1
LEAD:   DS 1
DEMO:   DS 1
DEMOT:  DS 2
WAITING: DS 2
LISTEN: DS 1
SEED:   DS 2
TPTR:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
NOISE:  DS 1
VAREND:

        END START
