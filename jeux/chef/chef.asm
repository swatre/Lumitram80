; CHEF-LIEU - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Mai 1884 : on vient d'elire le maire de Trifouilly. En mai 1904, le prefet
; choisira le chef-lieu : Trifouilly, ou Saint-Glinglin, le bourg voisin. Il
; faut loger, donner du travail, de l'eau, une ecole ; tenir ses promesses,
; garder de quoi payer, et rester elu tous les quatre ans.
; Fleches : aller. Espace : batir. Une lettre choisit quoi. ENTER : catalogue.
; B : la mairie. S : vitesse. P : pause. BREAK : fin.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/chef/dessins.py, puis
;             python jeux/outils/asm80.py jeux/chef/chef.asm CHEF
;
; PRINCIPES
; - La vallee fait 30 cases sur 14, dans MAP, avec un bord : 32 octets par
;   ligne. STATE, 200H plus loin, dit l'etat de chaque case. Une case se
;   designe partout par son adresse dans MAP.
; - Un mois est un passage sur toute la carte, quelques cases par image (SIM) :
;   chaque batiment regarde autour de lui (SCAN), pousse ou decline, et ajoute
;   sa part aux comptes. MONTH ferme les comptes et tire les evenements.
; - VBUF est l'image en preparation. Une rangee de cases y est redessinee a
;   chaque image ; charrettes, train et curseur s'y posent, puis rendent leur
;   place (DOTS).
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.

VIDEO   EQU 3C00H
KEYL    EQU 3801H           ; lettres : 3801, 3802, 3804, 3808
KEYS    EQU 3840H           ; ENTER, BREAK, fleches, Espace
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
; De 4000 a 4CFF : la memoire du BASIC, libre une fois le jeu lance.
MAP     EQU 4000H           ; les cases, 512 octets
STATE   EQU 4200H           ; leur etat, meme disposition
VBUF    EQU 4400H           ; image en preparation
VARS    EQU 4800H
DOTS    EQU 4B00H           ; caracteres a rendre : adresse, valeur
QUEUE   EQU 4C00H           ; file d'attente de LINKS, une page
STACK   EQU 7FF0H

TICKS   EQU 180             ; passages par image
FS      EQU 5000            ; passages par seconde, mesure
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes

; Sortes de cases, dans l'ordre des dessins.
OUT     EQU 0
GRASS   EQU 1
WOOD    EQU 2
WATER   EQU 3
RAIL    EQU 4
RAILB   EQU 5               ; viaduc
ROAD    EQU 6
BRIDGE  EQU 7
CROSS   EQU 8               ; passage a niveau
DIKE    EQU 9
SQUARE  EQU 10
CHURCH  EQU 11
HALL    EQU 12
FOUNT   EQU 13
SCHOOL  EQU 14
CASERN  EQU 15
KIOSK   EQU 16
STATION EQU 17
THEATRE EQU 18
RUIN    EQU 19
HOUSE   EQU 20              ; quatre tailles : terrain, petit, moyen, grand
SHOP    EQU 24
MARKET  EQU 28

; STATE. Bits 0 a 3 : pour une rue, ses voisines ; 10H : vient de changer ;
; 20H : en feu ; 40H : sous l'eau ; 80H : rue qui mene a la mairie.

; Ce qui manque, dans l'ordre de NEEDT.
NONE    EQU 0
NROAD   EQU 1
NWATER  EQU 2
NMARKET EQU 3
NSCHOOL EQU 4
NGREEN  EQU 5
NSMOKE  EQU 6
NTRAIN  EQU 7
NFIRE   EQU 8
NPEOPLE EQU 9
NJOBS   EQU 10
NARMS   EQU 11
NMUSIC  EQU 12
NEEDN   EQU 13

; Une charrette : case, sens (0 droite, 1 gauche, 2 bas, 3 haut), pas de 0 a 3,
; en route ou non.
CARTN   EQU 6
CARTSZ  EQU 5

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

        ORG 4D00H               ; debut d'une page : TILES en occupe une
        INCLUDE dessins.asm
SMOKET: DB 90H,88H,82H,80H
DELTAS: DW 1,-1,32,-32
; Le curseur, a inverser ; une charrette dans chaque sens ; le train.
CURB:   DB 17H,03H,03H,2BH, 35H,30H,30H,3AH
CARTB:  DB 0FH,0EH, 34H,3CH, 2AH,15H, 2AH,15H
TRAIN0: DB 0B7H,0B7H,0B7H,8CH, 0B7H,0B7H,0B7H,8CH, 0BFH,0B0H,0BAH,90H
TRAIN1: DB 8EH,8CH,8DH,8CH, 8EH,8CH,8DH,8CH, 8FH,8DH,8EH,8DH
        ORG 4F00H
; Par sorte de case. Ce qu'elle apporte a 4 cases a la ronde : 1 eau, 2 halle,
; 4 ecole, 8 verdure, 10H caserne, 20H kiosque, 40H eglise ou theatre.
KTAB:   DB 0,0,8,0,0,0,0,0, 0,0,8,40H,0,1,4,10H, 20H,0,40H,0,0,0,0,0, 0,0,0,0,0,2,2,2
; Habitants, emplois, prestige, entretien par mois.
POPT:   DB 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,4,10,24, 0,0,0,0,0,0,0,0
JOBT:   DB 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,10,25,60,0,3,6,10
PRET:   DB 0,0,0,0,0,0,0,0, 0,0,0,5,5,0,4,3, 3,20,50,0,0,0,0,1, 0,0,0,0,0,0,1,3
UPKT:   DB 0,0,0,0,0,0,1,3, 1,0,1,0,2,1,10,10, 3,12,20,0,0,0,0,0, 0,0,0,0,0,0,0,0
; Ce que chaque service vaut dans l'humeur d'une maison.
WEIGHT: DB 10,10,12,8,8,8,5
; Au besoin, le bit de KTAB qui le comble.
NEEDBIT: DB 0,0,1,2,4,8,0,0,10H,0,0,0,20H
; Et l'outil : sa place dans TOOLS.
NEEDTOOL: DB 0,0,4,3,5,8,0,10,6,1,2,1,7
RIVAL0: DB 28,74,108            ; progres du voisin, en 64es par mois
CASH0:  DW 5000,4000,3000

; Les outils : lettre, case posee, prix, nom, effet.
TOOLN   EQU 13
TOOLSZ  EQU 8
TOOLS:  DB "R",ROAD
        DW 10,KROAD,EROAD
        DB "M",HOUSE
        DW 40,KHOUS1,EHOUSE
        DB "A",SHOP
        DW 100,KSHOP1,ESHOP
        DB "H",MARKET
        DW 120,KMARK2,EMARK
        DB "F",FOUNT
        DW 100,KFOUNT,EFOUNT
        DB "E",SCHOOL
        DW 400,KSCHOOL,ESCHOOL
        DB "C",CASERN
        DW 300,KCASERN,ECASERN
        DB "K",KIOSK
        DW 250,KKIOSK,EKIOSK
        DB "V",SQUARE
        DW 60,KSQUARE,ESQUARE
        DB "D",DIKE
        DW 50,KDIKE,EDIKE
        DB "G",STATION
        DW 800,KSTAT,ESTAT
        DB "T",THEATRE
        DW 2500,KTHEA,ETHEA
        DB "X",GRASS
        DW 5,KRAZE,ERAZE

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
        ld hl,DEMO1
        ld (WAITING),hl
        ld a,1
        ld (LEVEL),a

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
; Une touche ? Espace commence, les fleches changent le voisin, une autre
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
        ld hl,LEVEL             ; 0 endormi, 1 actif, 2 enrage
        bit 6,a
        jr nz,.up
        bit 5,a
        ret z
        ld a,(hl)
        dec a
        jp p,.set
        ld a,2
        jr .set
.up:    ld a,(hl)
        inc a
        cp 3
        jr c,.set
        xor a
.set:   ld (hl),a
        push bc
        call SHOWLEVEL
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
        ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        call VALLEY
        ld a,(LEVEL)
        ld hl,CASH0
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (MONEY),de
        ld hl,25*64             ; le voisin part avec un peu d'avance
        ld (RIVAL),hl
        ld a,8
        ld (TAX),a
        ld a,55
        ld (MOOD),a
        ld a,4
        ld (MONTHN),a           ; mai 1884
        ld a,12
        ld (PETT),a
        ld a,4
        ld (SPEED),a
        ld a,(DEMO)
        or a
        jr z,.calm
        ld a,8                  ; la demonstration est pressee, et gourmande
        ld (SPEED),a
        ld a,12
        ld (TAX),a
.calm:  ld a,60
        ld (TRT),a
        ld hl,MAP+32
        ld (SIMP),hl
        call LINKS
        call CENSUS             ; les comptes du premier jour
        call EARN
        call CENTERED
        call SCREEN
        call DRAWALL
        call HUD
        ld de,MWELCOME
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
        call COMMAND
        call MOVE
        TICK
        ld a,(PAUSED)
        or a
        call z,SIM
        TICK
        call TRAFFIC
        call SHOW
        call INFO
        ld a,(HUDD)
        or a
        call nz,HUD
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE
        TICK
        call DEMOKEY
        ld a,(PEND)             ; une affaire a regler ?
        or a
        call nz,AFFAIR
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr z,MAIN
        call RECORD
        jp TITLE
.demo:  ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        ld a,h
        or l
        jr nz,MAIN
        jp TITLE

; ======================================================================
; TOUCHES
; ======================================================================
; A : la touche qui vient d'etre enfoncee, lettre ou ENTER (13), sinon 0.
LETTER: ld hl,KEYL
        ld c,'@'
.row:   ld a,(hl)
        or a
        jr nz,.bit
        ld a,c
        add a,8
        ld c,a
        sla l
        bit 4,l
        jr z,.row
        ld c,0
        ld a,(KEYS)
        rra
        jr nc,.got
        ld c,13
        jr .got
.bit:   rra
        jr c,.got
        inc c
        jr .bit
.got:   ld hl,OLDL
        ld a,(hl)
        ld (hl),c
        cp c
        ld a,c
        ret nz
        xor a
        ret

; Une lettre choisit un outil, ou commande.
COMMAND: ld a,(DEMO)
        or a
        ret nz
        call LETTER
        or a
        ret z
        call CHOOSE
        ret z
        cp 'S'
        jr z,.speed
        cp 'P'
        jr z,.pause
        cp 'B'
        jp z,OFFICE
        cp 13
        jp z,BOOK
        ret
.speed: ld a,(SPEED)
        add a,a
        cp 16
        jr c,.set
        ld a,2
.set:   ld (SPEED),a
        ld de,MSLOW
        cp 4
        jp c,TELL
        ld de,MNORMAL
        jp z,TELL
        ld de,MFAST
        jp TELL
.pause: ld hl,PAUSED
        ld a,(hl)
        xor 1
        ld (hl),a
        ld de,MPAUSE
        jp nz,TELL
        ld de,MRESUME
        jp TELL

; La lettre A est-elle un outil ? Z si oui, et il est pris. A garde.
CHOOSE: ld hl,TOOLS
        ld b,TOOLN
        ld c,0
.l:     cp (hl)
        jr z,.found
        ld de,TOOLSZ
        add hl,de
        inc c
        djnz .l
        ret                     ; NZ
.found: ld a,c
        ld (TOOL),a
        xor a
        ld (MSGT),a
        ld (INFOT),a
        ret

; HL : l'outil en main.
MYTOOL: ld a,(TOOL)
        add a,a
        add a,a
        add a,a
        ld hl,TOOLS
; HL = HL + A.
ADDA:   add a,l
        ld l,a
        ret nc
        inc h
        ret

; Le curseur avance, au coup par coup puis de plus en plus vite ; Espace
; batit, et batit encore a chaque case si on la garde.
MOVE:   ld a,(DEMO)
        or a
        ld a,(KEYS)
        call nz,ROBOT
        ld (HELD),a
        ld hl,OLDK              ; Espace vient d'etre enfoncee : bit 7 nul
        ld b,(hl)
        ld (hl),a
        cpl
        or b
        rla
        call nc,BUILD           ; la d'abord, avant de bouger
        ld a,(HELD)
        and 78H
        ld hl,AGAIN
        jr nz,.arrow
        ld (hl),0
        ret
.arrow: ld a,(hl)
        inc (hl)
        or a
        jr z,.go
        cp 7
        ret c
        ld (hl),5
.go:    ld a,(HELD)
        ld hl,CX
        bit 6,a
        jr z,.noright
        inc (hl)
.noright: bit 5,a
        jr z,.noleft
        dec (hl)
.noleft: inc hl                 ; CY
        bit 4,a
        jr z,.nodown
        inc (hl)
.nodown: bit 3,a
        jr z,.noup
        dec (hl)
.noup:  call CURSOR
        ld a,(HELD)
        rla
        ret nc

; ======================================================================
; BATIR
; ======================================================================
BUILD:  call MYTOOL
        inc hl
        ld b,(hl)               ; B : ce qu'on pose
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (PRICE),de
        ld hl,(CUR)
        ld a,(TOOL)
        cp TOOLN-1
        jr z,.raze
        ld a,(hl)
        cp GRASS
        jr z,.free
        cp WOOD
        jr z,.free
        cp RUIN
        jr z,.free
        ld c,a
        ld a,b                  ; une rue passe la riviere et la voie
        cp ROAD
        jr nz,.taken
        ld a,c
        ld de,120
        ld b,BRIDGE
        cp WATER
        jr z,.over
        ld de,40
        ld b,CROSS
        cp RAIL
        jr z,.over
.taken: ld a,(OLDC)             ; la meme case, touche gardee : rien a dire
        cp b
        ret z
        ld de,MTAKEN
        jr .refuse
.over:  ld (PRICE),de
        jr .pay
.free:  ld a,b
        cp STATION
        jr nz,.notrain
        push hl
        ld de,-32               ; contre la voie
        add hl,de
        ld a,(hl)
        cp RAIL
        ld de,64
        add hl,de
        jr z,.rails
        ld a,(hl)
        cp RAIL
.rails: pop hl
        ld de,MRAILS
        jr nz,.refuse
.single: push hl                ; une seule gare, un seul theatre
        push bc
        ld a,b
        ld hl,MAP
        ld bc,512
        cpir
        pop bc
        pop hl
        ld de,MONE
        jr z,.refuse
        jr .pay
.notrain: cp THEATRE
        jr nz,.pay
        push hl
        ld hl,(POP)             ; un theatre pour un hameau ? non
        ld de,-400
        add hl,de
        pop hl
        ld de,MFEW
        jr nc,.refuse
        jr .single
.raze:  ld a,(hl)
        ld b,WATER
        cp BRIDGE
        jr z,.pay
        ld b,RAIL
        cp CROSS
        jr z,.pay
        ld b,GRASS
        cp ROAD
        jr z,.pay
        cp WOOD
        jr z,.pay
        cp HALL
        jr z,.keep
        cp DIKE
        jr nc,.pay
.keep:  ld de,MKEEP
.refuse: ld hl,XNO
.say:   push de
        ld a,3
        call SAY
        pop de
        jp TELL
.pay:   push hl
        ld hl,(MONEY)
        ld de,(PRICE)
        or a
        sbc hl,de
        jp p,.rich
        pop hl
        ld de,MPOOR
        jr .refuse
.rich:  ld (MONEY),hl
        pop hl
        ld a,(hl)               ; c'etait une rue : tout le reseau est a revoir
        call ISROAD
        ld a,b
        ld (hl),a
        ld (OLDC),a
        push af
        set 1,h
        ld a,(hl)
        and 40H                 ; ni feu, ni voisines
        ld (hl),a
        pop af
        jr c,.links
        ld a,b
        call ISROAD
        call c,ADDROAD
        jr .linked
.links: call LINKS
.linked:
        ld a,1
        ld (HUDD),a
        xor a
        ld (INFOT),a
        ld a,(VY)               ; la rangee de la case, et ses voisines
        ld b,a
        ld a,(CY)
        sub b
        dec a
        ld b,3
.draw:  push bc
        push af
        cp 7
        call c,DRAWROW
        pop af
        inc a
        pop bc
        djnz .draw
        ld hl,XBUILD
        ld a,2
        jp SAY

; La sorte A est-elle une rue, un pont ou un passage a niveau ? C si oui.
ISROAD: sub ROAD
        cp 3
        ret

; Le curseur reste dans la vallee, et la vue le suit.
CURSOR: ld hl,CX
        ld a,(hl)
        ld b,30
        call .clip
        inc hl
        ld a,(hl)
        ld b,14
        call .clip
        ld a,(CX)
        ld b,a
        ld a,(CY)
        call CELL
        ld (CUR),hl
        xor a
        ld (OLDC),a
        ld (INFOT),a
        ld hl,VX                ; deux cases de marge, tant que la carte le permet
        ld a,(CX)
        ld bc,1*256+15
        ld de,2*256+13
        call .follow
        ld a,(CY)
        ld bc,1*256+8
        ld de,1*256+5
        call .follow
        ld a,(MOVED)
        or a
        ret z
        xor a
        ld (MOVED),a
        call SETVIEW
        jp DRAWALL
.clip:  or a
        jr nz,.low
        inc a
.low:   cp b
        jr c,.ok
        ld a,b
.ok:    ld (hl),a
        ret
; Vue (HL), curseur A ; au moins B, au plus C ; entre D et E cases du bord.
.follow: sub (hl)
        cp d
        jr c,.back
        cp e
        jr c,.same
        jr z,.same
        ld a,(hl)
        cp c
        jr nc,.same
        inc (hl)
        jr .moved
.back:  ld a,(hl)
        cp b
        jr z,.same
        dec (hl)
.moved: ld a,1
        ld (MOVED),a
.same:  inc hl
        ret
SETVIEW: ld a,(VX)
        ld b,a
        ld a,(VY)
        call CELL
        ld (VIEW),hl
        ret
; La vue se place autour du curseur.
CENTERED: ld a,(CX)
        sub 8
        ld b,15
        call .in
        ld (VX),a
        ld a,(CY)
        sub 3
        ld b,8
        call .in
        ld (VY),a
        call SETVIEW
        jp CURSOR
.in:    jr z,.one
        jp p,.pos
.one:   ld a,1
.pos:   cp b
        ret c
        ld a,b
        ret

; Colonne B, ligne A -> HL dans MAP.
CELL:   rrca
        rrca
        rrca
        ld l,a
        and 1
        or MAP/256
        ld h,a
        ld a,l
        and 0E0H
        or b
        ld l,a
        ret
; HL dans MAP -> D colonne, E ligne.
XY:     ld a,l
        and 31
        ld d,a
        ld a,l
        rlca
        rlca
        rlca
        and 7
        bit 0,h
        jr z,.top
        or 8
.top:   ld e,a
        ret

; Les rues : leurs voisines, puis celles qui menent a la mairie.
LINKS:  ld hl,MAP+32
.l:     call PATTERN
        TICK
        inc hl
        ld a,l
        cp 0E0H
        jr nz,.l
        bit 0,h
        jr z,.l
        ld hl,(TOWN)            ; de proche en proche, depuis la mairie
        jr SPREAD
; La rue HL vient d'etre posee : ses voisines la voient ; si elle touche le
; reseau, elle l'etend.
ADDROAD: ld hl,(CUR)
        call PATTERN
        inc hl
        call PATTERM
        dec hl
        dec hl
        call PATTERM
        ld de,33
        add hl,de
        call PATTERM
        ld de,-64
        add hl,de
        call PATTERM
        ld hl,(CUR)
        call LINKED
        ret z
SPREAD: set 1,h
        set 7,(hl)
        res 1,h
        ld a,l
        ld (QUEUE),a
        ld a,h
        ld (QUEUE+1),a
        ld bc,2*256             ; B : ou ecrire, C : ou lire
        jr QUEUED
; Les voisines d'une rue, bits 0 a 3 de son etat. PATTERM garde aussi
; qu'elle mene a la mairie.
PATTERN: ld b,70H
        jr FRIENDS
PATTERM: ld b,0F0H
FRIENDS: ld a,(hl)
        call ISROAD
        ret nc
        push bc
        ld c,0
        push hl
        inc hl
        ld a,(hl)
        call ISROAD
        rl c                    ; bit 3, a retourner ensuite : droite
        dec hl
        dec hl
        ld a,(hl)
        call ISROAD
        rl c                    ; gauche
        ld de,33
        add hl,de
        ld a,(hl)
        call ISROAD
        rl c                    ; bas
        ld de,-64
        add hl,de
        ld a,(hl)
        call ISROAD
        rl c                    ; haut
        ld a,c                  ; dans l'ordre 1 droite, 2 gauche, 4 bas, 8 haut
        rra
        rl b
        rra
        rl b
        rra
        rl b
        rra
        rl b
        ld a,b
        and 15
        ld c,a
        pop hl
        pop af                  ; ce qu'on garde
        set 1,h
        and (hl)
        or c
        ld (hl),a
        res 1,h
        ret
QUEUED: ld a,b
        cp c
        ret z
        ld h,QUEUE/256
        ld l,c
        ld e,(hl)
        inc l
        ld d,(hl)
        inc l
        ld c,l
        ex de,hl
        inc hl
        call .try
        dec hl
        dec hl
        call .try
        ld de,33
        add hl,de
        call .try
        ld de,-64
        add hl,de
        call .try
        TICK
        jr QUEUED
.try:   ld a,(hl)
        call ISROAD
        ret nc
        set 1,h
        bit 7,(hl)
        set 7,(hl)
        res 1,h
        ret nz
        ex de,hl
        ld h,QUEUE/256
        ld l,b
        ld (hl),e
        inc l
        ld (hl),d
        inc l
        ld b,l
        ex de,hl
        ret

; Une rue de la mairie touche-t-elle la case HL ? NZ si oui. Garde HL.
LINKED: push hl
        ld de,STATE-MAP+1
        add hl,de
        ld a,(hl)
        dec hl
        dec hl
        or (hl)
        ld de,33
        add hl,de
        or (hl)
        ld de,-64
        add hl,de
        or (hl)
        pop hl
        and 80H
        ret

; ======================================================================
; LA VALLEE
; ======================================================================
; Une vallee nouvelle : la riviere descend au milieu, la voie la traverse, les
; bois poussent ou ils peuvent. Le bourg est a gauche.
VALLEY: ld hl,MAP
        ld de,MAP+1
        ld bc,1023
        ld (hl),0
        ldir
        ld b,1
.row:   push bc
        ld a,b
        ld b,1
        call CELL
        ld b,30
.col:   ld (hl),GRASS
        inc hl
        djnz .col
        TICK
        pop bc
        inc b
        ld a,b
        cp 15
        jr nz,.row
        ld a,5                  ; la riviere, d'un bord a l'autre
        call RNDN
        add a,18
        ld c,a
        ld b,1
.river: push bc
        ld a,b
        ld b,c
        call CELL
        ld (hl),WATER
        ld a,3
        call RNDN
        dec a
        ld d,a
        add a,c
        cp 16
        jr c,.straight
        cp 26
        jr nc,.straight
        ld e,a
        ld a,d
        call SIGNED
        ld (hl),WATER           ; un coude : les deux cases se touchent
        ld c,e
.straight: ld e,c
        pop bc
        ld c,e
        inc b
        ld a,b
        cp 15
        jr nz,.river
        call RND                ; la voie, au nord ou au sud
        and 9
        add a,3
        cp 5
        jr c,.north
        cp 12
        jr z,.north
        sub 1
.north: ld (RAILY),a
        ld b,1
        call CELL
        ld b,30
.rail:  ld a,(hl)
        cp WATER
        ld (hl),RAIL
        jr nz,.land
        ld (hl),RAILB
.land:  inc hl
        djnz .rail
        ld b,9                  ; neuf bois, au fil d'une promenade
.wood:  push bc
        call ANYCELL
        ld b,7
.tree:  ld a,(hl)
        cp GRASS
        jr nz,.no
        ld (hl),WOOD
.no:    ld a,4
        call RNDN
        ld de,DELTAS
        add a,a
        add a,e
        ld e,a
        push hl
        ex de,hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        push hl
        add hl,de
        pop de
        ld a,(hl)
        or a
        jr nz,.in
        ex de,hl
.in:
        TICK
        djnz .tree
        pop bc
        djnz .wood
        ld a,3                  ; le bourg
        call RNDN
        add a,8
        ld b,a
        ld a,7
        call CELL
        ld (TOWN),hl
        ld (CUR),hl
        call XY
        ld a,d
        ld (CX),a
        ld a,e
        ld (CY),a
        ld de,-4                ; une clairiere, puis les batiments
        add hl,de
        ld de,VILLAGE
        ld b,3
.line:  push bc
        ld b,9
.spot:  ld a,(de)
        ld (hl),a
        inc de
        inc hl
        djnz .spot
        ld bc,32-9
        add hl,bc
        pop bc
        djnz .line
        ret
; HL = HL + A, A signe.
SIGNED: push de
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        pop de
        ret
; Une case au hasard, dans la vallee.
ANYCELL: ld a,30
        call RNDN
        inc a
        ld b,a
        ld a,14
        call RNDN
        inc a
        jp CELL

; ======================================================================
; LA SIMULATION
; ======================================================================
; Quelques cases par image ; un tour de carte fait un mois.
SIM:    ld a,(SPEED)
        ld b,a
.l:     push bc
        ld hl,(SIMP)
        call ONE
        ld hl,(SIMP)
        inc hl
        ld a,l
        cp 0E0H
        jr nz,.more
        bit 0,h
        jr z,.more
        call MONTH
        ld hl,MAP+32
.more:  ld (SIMP),hl
        TICK
        pop bc
        djnz .l
        ret

; Le mois de la case HL.
ONE:    ld a,(hl)
        cp ROAD
        ret c
        ld c,a
        call COUNT
        ld a,c
        cp STATION
        jr nz,.notrain
        call LINKED
        ret z
        ld (ASTAT),a
        ret
.notrain: cp HOUSE+1
        jr c,.lot
        ld b,a                  ; au feu ?
        set 1,h
        bit 5,(hl)
        res 1,h
        jp nz,BURNS
        ld a,b
.lot:   cp HOUSE
        ret c
        call NEEDS
; B : ce qu'elle peut devenir, C : ce qui manque. Une plainte de plus.
        push hl
        ld a,c
        ld hl,TALLY
        call ADDA
        inc (hl)
        pop de
        ld a,c                  ; et une adresse, pour la petition
        add a,a
        ld hl,SAMPLE
        call ADDA
        call RND
        and 3
        jr z,.keep
        ld (hl),e
        inc hl
        ld (hl),d
.keep:  ex de,hl
        ld a,(hl)
        cp HOUSE+1
        jr c,.grow
        cp SHOP
        call c,OPINION
.grow:  ld a,(LEV)
        cp b
        ret z
        jr nc,.shrink
        ld a,c                  ; ni travail, ni ouvriers : on attend
        cp NJOBS
        ret z
        cp NARMS
        ret z
        call RND
        and 3
        ret nz
        ld a,(hl)
        inc (hl)
        jr CHANGED
.shrink: call RND
        and 7
        ret nz
        dec (hl)
        ret
; Une sorte A devient la suivante : les emplois libres suivent, sans attendre
; la fin du mois.
CHANGED: ld e,a
        ld d,POPT/256
        push hl
        ld hl,(FREE)
        push hl
        ld a,e
        add a,JOBT&255
        ld l,a
        ld h,d
        inc l
        ld a,(hl)
        dec l
        sub (hl)
        ld c,a
        ld a,e
        add a,POPT&255
        ld l,a
        inc l
        ld a,(hl)
        dec l
        sub (hl)
        srl a
        ld b,a
        ld a,c
        sub b
        pop hl
        call SIGNED
        ld (FREE),hl
        pop hl
        ret

; Ajoute la case C aux comptes. Garde HL, C.
COUNT:  push hl
        ld d,KTAB/256
        ld a,c
        add a,POPT&255
        ld e,a
        ld hl,APOP
        ld b,4                  ; habitants, emplois, prestige, entretien
.l:     ld a,(de)
        add a,(hl)
        ld (hl),a
        inc hl
        jr nc,.nc
        inc (hl)
.nc:    inc hl
        ld a,e
        add a,32
        ld e,a
        djnz .l
        pop hl
        ld a,c                  ; les halles rapportent selon leur taille
        sub MARKET
        ret c
        ld b,a
        ld a,(ACOMM)
        add a,b
        ret c
        ld (ACOMM),a
        ret

; L'avis d'une maison : ce qu'elle a autour d'elle, moins les fumees. Il pese
; selon sa taille. Garde HL, B, C.
OPINION:
        TICK
        push hl
        push bc
        ld a,(SMOKES)
        cp 4
        jr c,.few
        ld a,3
.few:   ld b,a
        add a,a
        add a,b
        add a,a
        add a,a                 ; 12 par fumee
        ld b,a
        ld a,36
        sub b
        ld c,a                  ; au pire, 0
        ld hl,WEIGHT
        ld a,(MASK)
        ld b,7
.l:     rra
        jr nc,.no
        push af
        ld a,c
        add a,(hl)
        ld c,a
        pop af
.no:    inc hl
        djnz .l
        TICK
        ld a,(LEV)
        ld b,a
        ld hl,AMOODN
        add a,(hl)
        ld (hl),a
        jr nc,.nc
        inc hl
        inc (hl)
.nc:    ld hl,(AMOOD)
        ld d,0
        ld e,c
.add:   add hl,de
        djnz .add
        ld (AMOOD),hl
        pop bc
        pop hl
        ret

; Le batiment HL : LEV sa taille, B celle que le quartier permet, C ce qui
; manque pour grandir. Garde HL.
NEEDS:  call SCAN
        ld a,(hl)
        and 3
        ld (LEV),a
        ld bc,NROAD
        call LINKED
        ret z
        ld a,(MASK)
        ld e,a
        ld b,1
        ld a,(hl)
        cp SHOP
        jr nc,.shop
        ld c,NWATER             ; une maison
        bit 0,e
        jr z,.jobs
        ld c,NMARKET
        bit 1,e
        jr z,.jobs
        inc b
        ld c,NSCHOOL
        bit 2,e
        jr z,.jobs
        ld c,NGREEN
        bit 3,e
        jr z,.jobs
        ld c,NSMOKE
        ld a,(SMOKES)
        or a
        jr nz,.jobs
        inc b
        ld c,NFIRE              ; elle ne grandira plus, mais elle espere
        bit 4,e
        jr z,.jobs
        ld c,NMUSIC
        bit 5,e
        jr z,.jobs
        ld c,NONE
.jobs:  ld a,(LEV)
        cp b
        ret nc
        ld a,(FREE+1)           ; pas d'emploi libre, personne ne vient
        rla
        ret nc
        ld c,NJOBS
        ret
.shop:  cp MARKET
        jr nc,.market
        ld c,NTRAIN             ; un atelier
        ld a,(STATN)
        or a
        jr z,.arms
        inc b
        ld c,NFIRE
        bit 4,e
        jr z,.arms
        inc b
        ld c,NONE
.arms:  ld a,(LEV)
        cp b
        ret nc
        ld de,(FREE)            ; plus de 12 emplois libres : personne a embaucher
        bit 7,d
        ret nz
        ld a,d
        or a
        jr nz,.nobody
        ld a,e
        cp 13
        ret c
.nobody: ld c,NARMS
        ret
.market: ld c,NPEOPLE           ; une halle
        ld de,(POP)
        ld a,d
        or a
        jr nz,.crowd
        ld a,e
        cp 150
        ret c
.crowd: inc b
        ld c,NTRAIN
        ld a,(STATN)
        or a
        ret z
        ld c,NPEOPLE
        ld a,d
        cp 2                    ; 512
        ret c
        inc b
        ld c,NONE
        ret

; Autour de la case HL : MASK, les services a 4 cases ; SMOKES, les ateliers a
; 2 cases. Garde HL.
SCAN:
        TICK
        push hl
        call XY
        push de
        ld a,4
        call WINDOW
        ld a,c
        ld (WCOL),a
        ld c,0
.row:   push bc
        push hl
        ld d,KTAB/256
        ld a,(WCOL)
        ld b,a
.col:   ld e,(hl)
        ld a,(de)
        or c
        ld c,a
        inc l
        djnz .col
        pop hl
        ld de,32
        add hl,de
        ld a,c
        pop bc
        ld c,a
        TICK
        djnz .row
        ld a,c
        ld (MASK),a
        pop de
        ld a,2
        call WINDOW
        ld a,c
        ld (WCOL),a
        ld c,0
.srow:  push hl
        ld a,(WCOL)
        ld d,a
.scol:  ld a,(hl)
        sub SHOP+1
        cp 3
        jr nc,.clear
        inc c
.clear: inc l
        dec d
        jr nz,.scol
        pop hl
        ld de,32
        add hl,de
        TICK
        djnz .srow
        ld a,c
        ld (SMOKES),a
        pop hl
        ret
; Les cases a A au plus de la colonne D, ligne E : HL la premiere, B lignes,
; C colonnes.
WINDOW: ld b,a
        ld a,d
        sub b
        jr c,.left
        jr nz,.x0
.left:  ld a,1
.x0:    ld l,a
        ld a,d
        add a,b
        cp 31
        jr c,.x1
        ld a,30
.x1:    sub l
        inc a
        ld c,a
        ld a,e
        sub b
        jr c,.above
        jr nz,.y0
.above: ld a,1
.y0:    ld h,a
        ld a,e
        add a,b
        cp 15
        jr c,.y1
        ld a,14
.y1:    sub h
        inc a
        push bc
        ld b,l
        ld l,a
        ld a,h
        ld h,l                  ; H : le nombre de lignes
        push hl
        call CELL
        pop de
        ld a,d
        pop bc
        ld b,a
        ret

; ======================================================================
; LE FEU
; ======================================================================
; La case HL brule. Une caserne l'eteint ; sinon le feu passe parfois chez les
; voisins, et il ne reste qu'une ruine.
BURNS:  set 1,h
        bit 4,(hl)              ; il vient de prendre : au mois prochain
        res 4,(hl)
        res 1,h
        ret nz
        call SCAN
        ld a,(MASK)
        and 10H
        jr z,.lost
        set 1,h
        res 5,(hl)
        ret
.lost:  ld b,4
        ld de,DELTAS
.side:  push bc
        ld a,(de)
        inc de
        ld c,a
        ld a,(de)
        inc de
        ld b,a
        push hl
        add hl,bc
        call RND
        cp 70
        call c,IGNITE
        pop hl
        pop bc
        TICK
        djnz .side
        ld (hl),RUIN
        set 1,h
        res 5,(hl)
        ld a,-2
; La reputation change de A, entre -30 et 30.
REPUTE: ld hl,REPUT
        add a,(hl)
        jp m,.neg
        cp 31
        jr c,.ok
        ld a,30
        jr .ok
.neg:   cp -30
        jr nc,.ok
        ld a,-30
.ok:    ld (hl),a
        ret
; Le feu prend dans la case HL, si c'est un batiment habite. C si oui.
IGNITE: ld a,(hl)
        sub HOUSE+1
        cp 11
        ret nc
        inc a
        and 3
        ret z
        set 1,h
        ld a,(hl)
        or 30H
        ld (hl),a
        res 1,h
        scf
        ret

; ======================================================================
; LE MOIS
; ======================================================================
; Les comptes du mois deviennent ceux du bourg, et repartent de zero.
CLOSE:  ld hl,APOP
        ld de,POP
        ld bc,COUNTE-APOP
        ldir
        ld hl,APOP
        ld de,APOP+1
        ld bc,COUNTE-APOP-1
        ld (hl),0
        ldir
        ld hl,(POP)             ; la part du prefet : (habitants / 64) au
                                ; carre, moins un quart
        ld b,6
        call SHIFT4__l
        ex de,hl
        ld hl,0
        ld a,e
        or a
        jr z,.exempt
        ld b,e
.share: add hl,de
        djnz .share
        ld d,h
        ld e,l
        ld b,2
        call SHIFT4__l
        ex de,hl
        or a
        sbc hl,de
        ld de,(UPKEEP)
        add hl,de
        ld (UPKEEP),hl
.exempt: ld hl,(POP)            ; emplois libres : emplois, moins la moitie des gens
        srl h
        rr l
        ex de,hl
        ld hl,(JOBS)
        or a
        sbc hl,de
        ld (FREE),hl
        ld a,1
        ld (HUDD),a
        xor a
        ld (INFOT),a
        ret
; Les comptes du premier jour, sans laisser passer le temps.
CENSUS: ld hl,MAP+32
.l:     ld c,(hl)
        call COUNT
        TICK
        inc hl
        ld a,l
        cp 0E0H
        jr nz,.l
        bit 0,h
        jr z,.l
        call CLOSE
        jp STANDING

MONTH:  call CLOSE
        call MOODY
        call EARN
        ld de,(UPKEEP)
        or a
        sbc hl,de
        jr c,.loss
        ld a,(MONEY+1)
        sub 120
        cp 8
        jr c,.rich              ; la caisse est pleine : 30 000 F
.loss:  ld de,(MONEY)
        add hl,de
        ld (MONEY),hl
.rich:  call STANDING
        ld a,(LEVEL)            ; le voisin avance aussi
        ld hl,RIVAL0
        call ADDA
        ld a,(hl)
        ld b,a
        call RND
        and 31
        add a,b
        sub 16
        ld hl,(RIVAL)
        call SIGNED
        ld (RIVAL),hl
        ld hl,MONTHN
        inc (hl)
        ld a,(hl)
        cp 12
        jr nz,.year
        ld (hl),0
        inc hl
        inc (hl)
.year:  call GROWN
        call DEBT
        call FIRES
        TICK
        call FLOOD
        TICK
        call PROMISES
        ld a,(MONTHN)           ; mai : elections, ou le choix du prefet
        cp 4
        ret nz
        ld a,(YEAR)
        and 3
        ret nz
        ld hl,PEND
        ld a,(hl)
        cp 2
        ret z
        ld (hl),1
        ret

; Les recettes : habitants x impot / 16, et les halles.
EARN:   ld a,(TAX)
        ld b,a
        ld de,(POP)
        ld hl,0
        or a
        jr z,.free
.mul:   add hl,de
        djnz .mul
.free:  call SHIFT4
        ld a,(COMM)
        ld e,a
        ld d,0
        add hl,de
        add hl,de
        add hl,de
        ld (INCOME),hl
        ret

; HL / 16.
SHIFT4: ld b,4
.l:     srl h
        rr l
        djnz .l
        ret

; Prestige : batiments, un huitieme des habitants, un quart de l'humeur.
STANDING: ld hl,(POP)
        ld b,3
        call SHIFT4__l
        ld de,(PRESTB)
        add hl,de
        ld a,(MOOD)
        srl a
        srl a
        call ADDA
        ld (PREST),hl
        ret

; L'humeur va d'un quart vers la moyenne des avis, corrigee par l'impot, le
; chomage et la reputation du maire.
MOODY:  ld hl,(MOODS)
        ld de,(MOODN)
        ld a,d
        or e
        ret z
        ld c,-1
.div:
        TICK
        inc c
        or a
        sbc hl,de
        jr nc,.div
        ld a,(YEAR)             ; on s'habitue a tout : un point par an
        ld b,a
        ld a,c
        sub b
        ld c,a
        ld a,(TAX)              ; 2 par point d'impot, a partir de 9
        ld b,a
        ld a,9
        sub b
        add a,a
        add a,c
        ld c,a
        ld a,(REPUT)
        add a,c
        ld c,a
        ld hl,(FREE)
        bit 7,h
        jr z,.work
        call NEGHL              ; un point pour quatre chomeurs, quinze au plus
        call SHIFT4             ; divise par 16, puis fois 4
        ld a,h
        or a
        jr nz,.many
        ld a,l
        cp 4
        jr c,.fewer
.many:  ld a,4
.fewer: add a,a
        add a,a
        ld b,a
        ld a,c
        sub b
        ld c,a
.work:  ld a,c
        cp 200                  ; negatif
        jr nc,.zero
        cp 100
        jr c,.fine
        ld a,99
        jr .fine
.zero:  xor a
.fine:  ld hl,MOOD
        sub (hl)
        jr z,.calm
        sra a
        jr z,.one
        sra a
        jr nz,.go
.one:   inc a
.go:    add a,(hl)
        ld (hl),a
.calm:  ld a,(MONTHN)           ; la reputation s'use, un point tous les deux mois
        rra
        ret c
        ld hl,REPUT
        ld a,(hl)
        or a
        ret z
        jp m,.up
        dec (hl)
        ret
.up:    inc (hl)
        ret
NEGHL:  xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        ret

; Une etape franchie se fete ; en janvier, on rappelle qu'on vote en mai.
GROWN:  ld a,(STEP)
        cp 5
        jr nc,.vote
        add a,a
        add a,a
        ld hl,STEPS
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(POP)
        or a
        sbc hl,de
        pop hl
        jr c,.vote
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,STEP
        inc (hl)
        ld hl,XHAPPY
        ld a,6
        push de
        call SAY
        pop de
        jp TELL
.vote:  ld a,(MONTHN)
        or a
        ret nz
        ld a,(YEAR)
        ld b,a
        and 3
        ret nz
        ld de,MVOTE
        ld a,b
        cp 20
        jp c,TELL
        ld de,MPREF
        jp TELL

; Un an de decouvert, et le prefet s'en mele.
DEBT:   ld hl,DEBTM
        ld a,(MONEY+1)
        rla
        jr c,.red
        ld (hl),0
        ret
.red:   inc (hl)
        ld a,(hl)
        cp 12
        jr z,.over
        ld de,MDEBT
        jp TELLS
.over:  ld a,2
        ld (PEND),a
        ret

; Un feu se declare de temps en temps.
FIRES:  ld hl,(POP)
        ld a,h
        or a
        jr nz,.big
        ld a,l
        cp 60
        ret c
.big:   call RND
        cp 12
        ret nc
        ld b,20
.try:   push bc
        call ANYCELL
        ld a,(hl)
        cp HOUSE
        jr c,.no
        call IGNITE
        jr c,.fire
.no:
        TICK
        pop bc
        djnz .try
        ret
.fire:  pop bc
        call SCAN
        ld a,(MASK)
        and 10H
        ld de,MFIRE
        jr z,.bad
        ld de,MSAVED
.bad:   ld hl,XBELL
        ld a,7
        call SAY
        jp TELL

; La riviere : en fevrier elle menace, en mars elle deborde, en avril elle
; rentre dans son lit.
FLOOD:  ld a,(MONTHN)
        dec a
        jr z,.warn
        dec a
        jr z,.rise
        dec a
        ret nz
        ld hl,MAP+32            ; avril : les degats
        ld c,0
.dry:   set 1,h
        bit 6,(hl)
        res 6,(hl)
        res 1,h
        jr z,.safe
        ld a,(hl)
        cp HOUSE
        jr c,.safe
        and 3
        jr z,.safe
        dec (hl)
        inc c
.safe:
        TICK
        inc hl
        ld a,l
        cp 0E0H
        jr nz,.dry
        bit 0,h
        jr z,.dry
        ld a,c
        or a
        ret z
        srl a
        neg
        call REPUTE
        ld de,MDAMAGE
        jp TELLS
.warn:  ld a,(YEAR)
        cp 2
        ret c
        call RND
        cp 100
        ret nc
        ld a,1
        ld (HIGH),a
        ld de,MRISING
        jp TELLS
.rise:  ld hl,HIGH
        ld a,(hl)
        ld (hl),0
        or a
        ret z
        call SPILL              ; a une case de la riviere, parfois a deux
        call RND
        and 3
        call z,SPILL
        ld hl,XWATER
        ld a,7
        call SAY
        ld de,MFLOOD
        jp TELL
; L'eau gagne une case tout autour, sauf derriere une digue.
SPILL:  ld hl,MAP+32
.l:     call WET
        jr nc,.no
        push hl
        inc hl
        call .mark
        dec hl
        dec hl
        call .mark
        ld de,33
        add hl,de
        call .mark
        ld de,-64
        add hl,de
        call .mark
        pop hl
.no:
        TICK
        inc hl
        ld a,l
        cp 0E0H
        jr nz,.l
        bit 0,h
        jr z,.l
        ld hl,STATE+32
.set:   bit 4,(hl)
        jr z,.next
        bit 5,(hl)              ; un feu qui prend se sert aussi de ce bit
        jr nz,.next
        res 4,(hl)
        set 6,(hl)
.next:
        TICK
        inc hl
        ld a,l
        cp 0E0H
        jr nz,.set
        bit 0,h
        jr z,.set
        ret
.mark:  ld a,(hl)
        or a
        ret z
        cp DIKE
        ret z
        set 1,h
        set 4,(hl)              ; pour de bon a la fin seulement
        res 1,h
        ret
; La case HL est-elle de l'eau ? C si oui.
WET:    ld a,(hl)
        cp WATER
        scf
        ret z
        cp RAILB
        scf
        ret z
        cp BRIDGE
        scf
        ret z
        set 1,h
        bit 6,(hl)
        res 1,h
        scf
        ret nz
        or a
        ret

; ======================================================================
; PETITIONS ET PROMESSES
; ======================================================================
PROMISES: ld a,(PROMC)
        or a
        jr z,.ask
        call KEPT
        jr nz,.done
        ld hl,PROMT
        dec (hl)
        ret nz
        xor a
        ld (PROMC),a
        ld a,-12
        call REPUTE
        ld hl,XSAD
        ld a,6
        call SAY
        ld de,MBROKEN
        jp TELL
.done:  xor a
        ld (PROMC),a
        ld a,9
        call REPUTE
        ld hl,XHAPPY
        ld a,6
        call SAY
        ld de,MKEPT
        jp TELL
.ask:   ld hl,PETT
        dec (hl)
        ret nz
        call RND
        and 7
        add a,9
        ld (hl),a
        call RND                ; une plainte au hasard, parmi celles du mois
        and 7
        add a,NWATER
        ld b,NEEDN
.l:     cp NEEDN
        jr c,.in
        ld a,NWATER
.in:    ld c,a
        ld hl,NEEDBIT
        call ADDA
        ld a,(hl)
        or a
        jr z,.next
        ld a,c
        ld hl,WANTS
        call ADDA
        ld a,(hl)
        or a
        jr nz,.found
.next:  ld a,c
        inc a
        djnz .l
        ret
.found: ld a,c
        ld (ASKC),a
        add a,a
        ld hl,SAMPLE
        call ADDA
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (ASKP),hl
        ld a,(hl)               ; la maison y est-elle encore ?
        sub HOUSE+1
        cp 3
        ret nc
        ld hl,PEND              ; la tutelle passe avant
        ld a,(hl)
        or a
        ret nz
        ld (hl),3
        ret
; La promesse PROMC est-elle tenue ? NZ si oui. Si la maison n'est plus la,
; revient directement chez l'appelant de PROMISES.
KEPT:   ld hl,(PROMP)
        ld a,(hl)
        sub HOUSE
        cp 4
        jr nc,.gone
        call SCAN
        ld a,(PROMC)
        ld hl,NEEDBIT
        call ADDA
        ld a,(MASK)
        and (hl)
        ret
.gone:  xor a                   ; quitte de sa promesse, sans rien dire
        ld (PROMC),a
        pop hl
        ret

; ======================================================================
; A L'ECRAN
; ======================================================================
; Les charrettes roulent a droite, une image sur trois. Le train passe.
TRAFFIC: ld hl,TRT               ; attente du train, puis il avance
        ld a,(hl)
        or a
        jr z,.train
        ld a,(FRAME)
        and 3
        jr nz,.carts
        dec (hl)
        jr nz,.carts
        ld hl,TRX
        ld (hl),-12
        jr .carts
.train: ld a,(FRAME)
        rra
        jr c,.carts
        ld hl,TRX
        inc (hl)
        ld a,(hl)
        cp 125
        jr nz,.carts
        call RND
        or 127
        ld (TRT),a
.carts: ld hl,CARTT
        dec (hl)
        ret p
        ld (hl),2
        ld ix,CARTS
        ld b,CARTN
.l:     push bc
        call CART
        ld de,CARTSZ
        add ix,de
        TICK
        pop bc
        djnz .l
        ret

CART:   ld a,(ix+4)
        or a
        jr nz,.runs
        ld hl,(POP)             ; une charrette pour 32 habitants
        ld b,5
        call SHIFT4__l
        inc l
        ld a,(CARTM)
        cp l
        ret nc
        call ANYCELL            ; elle part de n'importe quelle rue
        ld a,(hl)
        cp ROAD
        ret nz
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+4),1
        ld a,(CARTM)
        inc a
        ld (CARTM),a
        jr .turn
.runs:  ld l,(ix+0)
        ld h,(ix+1)
        ld a,(hl)
        call ISROAD
        jr nc,.gone             ; plus de rue sous les roues
        ld a,(ix+3)
        inc a
        and 3
        ld (ix+3),a
        ret nz
        ld a,(ix+2)             ; case suivante
        add a,a
        ld de,DELTAS
        add a,e
        ld e,a
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        ld b,a
        add hl,bc
        ld (ix+0),l
        ld (ix+1),h
.turn:  set 1,h
        ld a,(hl)
        and 15
        jr z,.gone              ; une rue sans issue ni voisine
        ld c,a
        ld a,(ix+2)             ; ne pas faire demi-tour, sauf au bout
        xor 1
        call BITOF
        ld b,a
        cpl
        and c
        jr z,.end
        ld c,a
.pick:
        TICK
        call RND
        and 3
        ld e,a
        call BITOF
        and c
        jr z,.pick
        ld (ix+2),e
        ret
.end:   ld a,(ix+2)
        xor 1
        ld (ix+2),a
        ret
.gone:  ld (ix+4),0
        ld hl,CARTM
        dec (hl)
        ret
; A = 1 decale A fois. Garde le reste.
BITOF:  push bc
        ld b,a
        inc b
        ld a,80H
.l:     rlca
        djnz .l
        pop bc
        ret

; L'image : une rangee de cases de plus, ce qui bouge par-dessus, l'ecran ; puis
; tout ce qui bouge rend sa place.
SHOW:   ld hl,ROWN
        ld a,(hl)
        inc a
        cp 7
        jr c,.in
        xor a
.in:    ld (hl),a
        call DRAWROW
        ld hl,DOTS
        ld (DPTR),hl
        call DRAWTRAIN
        call DRAWCARTS
        call DRAWCURSOR
        call BLIT
GIVEBACK: ld hl,(DPTR)
.l:
        TICK
        REPT 3
        ld a,l
        or a
        ret z
        dec hl
        ld a,(hl)
        dec hl
        ld d,(hl)
        dec hl
        ld e,(hl)
        ld (de),a
        ENDR
        jr .l

; L'octet A va en HL ; ce qu'il cache est garde.
OVER:   ex de,hl
        ld hl,(DPTR)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld c,a
        ld a,(de)
        ld (hl),a
        inc hl
        ld (DPTR),hl
        ld a,c
        ld (de),a
        ex de,hl
        TICK
        ret

DRAWCARTS: ld ix,CARTS
        ld b,CARTN
.l:     push bc
        ld a,(ix+4)
        or a
        call nz,.one
        TICK
        ld de,CARTSZ
        add ix,de
        pop bc
        djnz .l
        ret
.one:   ld l,(ix+0)
        ld h,(ix+1)
        call XY
        ld a,(VX)
        ld b,a
        ld a,d
        sub b
        add a,a
        add a,a
        ld d,a                  ; D : caracteres depuis la gauche de la vue
        ld a,(VY)
        ld b,a
        ld a,e
        sub b
        add a,a
        ld e,a                  ; E : rangees depuis le haut
        ld b,(ix+3)
        ld a,(ix+2)
        or a
        jr z,.right
        dec a
        jr z,.left
        dec a
        jr z,.down
        inc d                   ; vers le haut, a droite de la rue
        inc d
        bit 1,b
        jr nz,.go
        inc e
        jr .go
.down:  bit 1,b
        jr z,.go
        inc e
        jr .go
.right: ld a,d
        add a,b
        ld d,a
        inc e
        jr .go
.left:  ld a,d
        add a,2
        sub b
        ld d,a
.go:    ld a,e
        cp 14
        ret nc
        ld a,d
        cp 63
        ret nc
        call PLACE
        ld a,(ix+2)
        add a,a
        ld de,CARTB
        add a,e
        ld e,a
        call .half
.half:  ld a,(de)               ; par-dessus les bordures
        inc de
        push de
        ld c,a
        ld a,(hl)
        or c
        call OVER
        inc hl
        pop de
        ret
; Colonne D, rangee E de la vue -> HL dans VBUF.
PLACE:  ld l,e
        ld h,0
        REPT 6
        add hl,hl
        ENDR
        ld a,d
        call ADDA
        ld de,VBUF+64
        add hl,de
        ret

DRAWTRAIN: ld a,(TRT)
        or a
        ret nz
        ld a,(VY)
        ld b,a
        ld a,(RAILY)
        sub b
        cp 7
        ret nc
        add a,a
        ld e,a
        ld a,(VX)               ; la vue, en caracteres depuis la colonne 1
        dec a
        add a,a
        add a,a
        ld b,a
        ld a,(TRX)
        sub b
        ld d,a
        ld ix,TRAIN0
        ld b,12
.l:     push bc
        ld a,d
        cp 64
        jr nc,.out
        push de
        call PLACE
        ld a,(ix+0)
        call OVER
        ld de,64
        add hl,de
        ld a,(ix+12)
        call OVER
        pop de
.out:   inc ix
        inc d
        pop bc
        djnz .l
        ld a,(TRX)              ; elle siffle en entrant
        cp 4
        ret nz
        ld hl,XTRAIN
        ld a,1
        jp SAY

DRAWCURSOR: ld a,(FRAME)
        and 8
        ret z
CURSORAT: ld a,(VX)
        ld b,a
        ld a,(CX)
        sub b
        add a,a
        add a,a
        ld d,a
        ld a,(VY)
        ld b,a
        ld a,(CY)
        sub b
        add a,a
        ld e,a
        call PLACE
        ld de,CURB
        call .row
        ld a,60
        call ADDA
.row:   ld b,4
.l:     ld a,(hl)
        rla
        jr nc,.text             ; une lettre reste lisible
        push bc
        push de
        ld a,(de)
        xor (hl)
        call OVER
        pop de
        pop bc
.text:  inc hl
        inc de
        djnz .l
        ret

; Les sept rangees d'un coup.
DRAWALL: xor a
.l:     push af
        call DRAWROW
        pop af
        inc a
        cp 7
        jr c,.l
        ret

; La rangee de cases A de la vue, dans VBUF.
DRAWROW: ld c,a
        rrca
        rrca
        rrca
        ld l,a                  ; 32 cases par ligne
        ld h,0
        ld de,(VIEW)
        add hl,de
        push hl
        ld a,c                  ; et 128 caracteres
        srl a
        ld h,a
        ld l,0
        rr l
        ld de,VBUF+64
        add hl,de
        ex de,hl
        pop hl
        ld b,16
.cell:  push bc
        push hl
        ld a,(hl)
        ex AF,AF'
        ld a,(hl)
        set 1,h
        ld b,(hl)
        ld c,a
        ld a,b
        and 60H
        jr nz,.odd
.plain: ld a,c
        cp WATER
        jr z,.water
        cp ROAD
        jr z,.road
        cp BRIDGE
        jr z,.road
.tile:  add a,a
        add a,a
        add a,a
        ld l,a
        ld h,TILES/256
        jr .copy
.odd:   ld a,(FRAME)            ; sous l'eau, ou en feu : un coup sur deux
        and 32
        jr z,.plain
        bit 6,b
        jr nz,.water
        ld hl,FLAMES
        jr .copy
.water: ld a,(FRAME)
        and 16
        jr z,.tile
        ld a,WATER
        jr .tile
.road:  ld a,b
        and 15
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,ROADS/256
.copy:  ldi
        ldi
        ldi
        ldi
        ex de,hl
        ld bc,60
        add hl,bc
        ex de,hl
        ldi
        ldi
        ldi
        ldi
        ex de,hl
        ld bc,-64
        add hl,bc
        ex AF,AF'               ; un atelier fume
        sub SHOP+1
        cp 3
        jr nc,.next
        ld a,(FRAME)
        rra
        rra
        rra
        add a,e
        and 3
        ld bc,SMOKET
        add a,c
        ld c,a
        ld a,(bc)
        dec hl
        ld (hl),a
        inc hl
.next:  ex de,hl
        pop hl
        pop bc
        inc hl
        TICK
        dec b
        jp nz,.cell
        ret

BLIT:   ld hl,VBUF+64
        ld de,VIDEO+64
        ld bc,896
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

; La rangee du haut : date, habitants, caisse, humeur, prestiges.
HUD:    xor a
        ld (HUDD),a
        ld hl,VIDEO+1
        call DATE
        ld hl,VIDEO+12
        ld de,TPOP
        call COPYS
        ld de,(POP)
        call FIELD
        TICK
        ld hl,VIDEO+22
        ld de,TCASH
        call COPYS
        ld de,(MONEY)
        call FIELD
        ld hl,VIDEO+36
        ld de,TMOOD
        call COPYS
        ld de,(MOOD)
        ld d,0
        call FIELD
        TICK
        ld hl,VIDEO+47
        ld de,TPREST
        call COPYS
        ld de,(PREST)
        call FIELD
        ld hl,VIDEO+60
        ld (hl),'/'
        inc hl
THEIRS: call NEIGHBOR
        jp FIELD
; DE : le prestige du voisin.
NEIGHBOR: push hl
        ld hl,(RIVAL)
        ld b,6
        call SHIFT4__l
        ex de,hl
        pop hl
        ret
; Le mois et l'annee en HL.
DATE:   ld a,(MONTHN)
        add a,a
        add a,a
        ld de,MONTHS
        add a,e
        ld e,a
        jr nc,.nc
        inc d
.nc:    ld bc,4
        ex de,hl
        ldir
        ex de,hl
        inc hl
YEARS:  ld a,(YEAR)
        ld de,1884
        add a,e
        ld e,a
        jr nc,PUTN
        inc d
        jr PUTN
; Nombre DE en HL, puis des blancs a la place d'un ancien plus long.
FIELD:  call PUTN
        ld a,(hl)
        cp '/'
        ret z
        ld (hl),' '
        inc l
        ret z                   ; fin de la rangee
        ld a,(hl)
        cp '0'
        ret c
        cp '9'+1
        ret nc
        ld (hl),' '
        inc l
        ret z
        ld a,(hl)
        cp '0'
        ret c
        cp '9'+1
        ret nc
        ld (hl),' '
        ret

; Nombre DE en HL, sans zeros devant. HL avance.
PUTN:   bit 7,d
        jr z,.pos
        ld (hl),'-'
        inc hl
        ex de,hl
        call NEGHL
        ex de,hl
.pos:   ex de,hl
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

; Message DE, pour quatre secondes, a la place de la rangee du bas.
TELLS:  ld hl,XSAD
        ld a,5
        push de
        call SAY
        pop de
TELL:   call BOTTOM
        ld hl,VIDEO+15*64+1
        call COPYS
        ld a,112
        ld (MSGT),a
        ret
; Vide la rangee du bas. Garde DE.
BOTTOM: ld hl,VIDEO+15*64
.wipe:  ld b,64
.l:     ld (hl),' '
        inc hl
        djnz .l
        TICK
        ret

; La rangee du bas : l'outil en main, et ce qu'il y a sous le curseur.
INFO:   ld hl,MSGT
        ld a,(hl)
        or a
        jr z,.free
        dec (hl)
        ret nz
        xor a
        ld (INFOT),a
.free:  ld hl,INFOT
        ld a,(hl)
        or a
        ret nz
        inc (hl)
        call BOTTOM
        ld hl,VIDEO+15*64+1
        push hl
        call MYTOOL
        ld a,(hl)
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        pop hl
        ld (hl),a
        inc hl
        inc hl
        push de
        ld d,b
        ld e,c
        call COPYS
        inc hl
        pop de
        call PUTN
        inc hl
        ld (hl),'F'
        ld hl,(CUR)
        ld a,(hl)
        push af
        ld c,a
        cp HOUSE
        jr c,.named
        call NEEDS
.named: ld a,c
        ld (WANT),a
        ld a,b
        ld (CAN),a
        pop af
        push af
        ld hl,NAMES
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,VIDEO+15*64+19
        call COPYS
        pop af
        ld bc,(CUR)
        set 1,b
        push af
        ld a,(bc)
        ld de,NFLAMES
        bit 5,a
        jr nz,.last
        ld de,NFLOOD
        bit 6,a
        jr nz,.last
        pop af
        cp HOUSE
        ret c
        push af
        sub HOUSE+1             ; les habitants d'une maison
        cp 3
        jr nc,.need
        ld (hl),','
        inc hl
        inc hl
        add a,POPT+HOUSE+1&255
        ld c,a
        ld b,POPT/256
        ld a,(bc)
        ld e,a
        ld d,0
        call PUTN
        ld de,NHAB
        call COPYS
.need:  ld a,(WANT)
        cp NJOBS
        jr z,.tell
        cp NARMS
        jr z,.tell
        ld a,(CAN)
        ld b,a
        ld a,(LEV)
        cp b
        ld de,NGROWS
        jr c,.last
        ld a,(WANT)
.tell:  add a,a
        push hl
        ld hl,NEEDT
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
.last:  pop af
        ld (hl),'.'
        inc hl
        inc hl
        jp COPYS

; ======================================================================
; PAGES
; ======================================================================
; Vide les rangees 1 a 15 et ecrit la page HL : adresse, texte, ... 0.
PAGE:   push hl
        ld hl,VIDEO+64
        ld b,15
.l:     push bc
        call BOTTOM__wipe
        pop bc
        djnz .l
        pop ix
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

; Retour au jeu : VBUF n'a pas bouge.
BACK:   call RELEASED
        xor a
        ld (OLDL),a
        ld (MSGT),a
        ld (INFOT),a
        inc a
        ld (HUDD),a
        jp BLIT

; Le catalogue : une lettre choisit, ENTER revient.
BOOK:   call QUIET
        ld hl,PBOOK
        call PAGE
        ld ix,TOOLS
        ld hl,VIDEO+64+1
        ld b,TOOLN
.l:     push bc
        push hl
        ld a,(ix+0)
        ld (hl),a
        inc hl
        inc hl
        ld e,(ix+4)
        ld d,(ix+5)
        call COPYS
        pop hl
        push hl
        ld a,15
        call ADDA
        ld e,(ix+2)
        ld d,(ix+3)
        call PUTN
        inc hl
        ld (hl),'F'
        pop hl
        push hl
        ld a,23
        call ADDA
        ld e,(ix+6)
        ld d,(ix+7)
        call COPYS
        ld de,TOOLSZ
        add ix,de
        pop hl
        ld de,64
        add hl,de
        pop bc
        djnz .l
.wait:  ld a,1
        call FREEZE
        ld a,(KEYS)             ; Espace revient aussi
        rla
        jr c,BACK
        call LETTER
        or a
        jr z,.wait
        call CHOOSE
        jr z,BACK
        cp 13
        jr nz,.wait
        jp BACK

; La mairie : les comptes, l'impot, la rumeur.
OFFICE: call QUIET
.draw:  ld hl,POFFICE
        call PAGE
        ld hl,VIDEO+64+38
        call DATE
        ld de,(POP)
        ld hl,VIDEO+3*64+14
        call PUTN
        ld de,(JOBS)
        ld hl,VIDEO+3*64+38
        call PUTN
        ld de,(UPKEEP)
        ld hl,VIDEO+4*64+38
        call PUTN
        ld de,(MOOD)
        ld d,0
        ld hl,VIDEO+8*64+14
        call PUTN
        call NEIGHBOR
        ld hl,VIDEO+12*64+31
        call PUTN
        ld a,(YEAR)             ; la prochaine echeance
        ld b,a
        ld a,(MONTHN)
        cp 4
        ld a,b
        jr c,.soon
        inc a
.soon:  add a,3
        and 0FCH
        ld de,1884
        add a,e
        ld e,a
        jr nc,.nc
        inc d
.nc:    ld hl,VIDEO+13*64+31
        call PUTN
        call WORST              ; ce qu'on reclame le plus
        ld a,c
        ld hl,NEEDT
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,VIDEO+9*64+14
        call COPYS
        ld a,(PROMC)
        or a
        ld de,NOPROM
        ld hl,VIDEO+10*64+14
        jr nz,.sworn
        call COPYS
        jr .none
.sworn:
        ld hl,NEEDT
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,VIDEO+10*64+14
        call COPYS
        ld a,(PROMT)
        ld e,a
        ld d,0
        inc hl
        call PUTN
        ld de,NMONTHS
        call COPYS
.none:  call EARN               ; ce que donnerait cet impot
        ex de,hl
        ld hl,VIDEO+4*64+14
        call FIELD
        ld hl,VIDEO+6*64+14
        ld a,(TAX)
        ld e,a
        ld d,0
        call PUTN
        ld (hl),' '
.wait:  ld a,3
        call FREEZE
        call LETTER
        cp 13
        jp z,BACK
        cp 'B'
        jp z,BACK
        ld a,(KEYS)
        rla
        jp c,BACK
        ld hl,TAX
        rla
        jr nc,.less
        ld a,(hl)
        cp 15
        jr nc,.wait
        inc (hl)
        jr .none
.less:  rla
        jr nc,.wait
        ld a,(hl)
        or a
        jr z,.wait
        dec (hl)
        jr .none

; La plainte la plus frequente dans C, combien dans B.
WORST:  ld hl,WANTS+1
        ld bc,0
        ld d,1
.l:     ld a,(hl)
        cp b
        jr c,.no
        jr z,.no
        ld b,a
        ld c,d
.no:    inc hl
        inc d
        ld a,d
        cp NEEDN
        jr nz,.l
        ret

; ======================================================================
; AFFAIRES : elections, prefet, petition, tutelle
; ======================================================================
AFFAIR: ld b,a
        xor a
        ld (PEND),a
        ld a,(DEMO)             ; la demonstration ne s'arrete pas
        or a
        ret nz
        call QUIET
        djnz .notvote
        ld a,(YEAR)
        cp 20
        jp nc,PREFECT
        jr VOTE
.notvote: dec b
        jp nz,ASK
        ld hl,PRUIN             ; trop de dettes
        jr LOSE

; Le conseil sortant se presente.
VOTE:   ld hl,PVOTE
        call PAGE
        ld hl,VIDEO+2*64+38
        call DATE
        call RND                ; l'humeur fait le vote, a trois points pres
        and 7
        sub 3
        ld b,a
        ld a,(MOOD)
        add a,b
        jp p,.pos
        xor a
.pos:   cp 100
        jr c,.ok
        ld a,99
.ok:    ld e,a
        ld d,0
        ld (LEFT),de
        ld a,100
        sub e
        ld e,a
        ld (OTHER),de
        ld a,1
        call BARS
        ld a,(LEFT)
        cp 50
        jr c,.beaten
        ld de,MELECTED
        ld b,13
        call CENTRE
        ld hl,JWIN
        call PLAYALL
        ld a,9                  ; un peu de repit
        ld (PETT),a
        call SPACE
        jp BACK
.beaten: ld hl,PBEATEN
LOSE:   push hl
        call SCREEN
        pop hl
        call PAGE
        ld hl,(TOWN)            ; et le bourg, tel qu'il le laisse
        call XY
        ld a,d
        ld (CX),a
        ld a,e
        ld (CY),a
        call CENTERED
        call DRAWALL
        ld hl,VBUF+5*64
        ld de,VIDEO+7*64
        ld bc,512
        ldir
        ld hl,JLOSE
        call PLAYALL
        jr FINISH

; Mai 1904 : les deux bourgs sont peses.
PREFECT: ld hl,PPREF
        call PAGE
        ld hl,(PREST)
        ld (LEFT),hl
        call NEIGHBOR
        ld (OTHER),de
        ld a,(LEFT+1)           ; au 8e, ou au 16e pour deux gros bourgs
        or d
        ld a,3
        jr z,.small
        inc a
.small: call BARS
        ld hl,(OTHER)
        ld de,(LEFT)
        or a
        sbc hl,de
        ld de,MCHOSEN
        ld hl,JEND
        jr c,.won
        ld de,MNOTUS
        ld hl,JLOSE
.won:   push hl
        ld b,13
        call CENTRE
        pop hl
        call PLAYALL
FINISH: call RECORD
        call SPACE
        jp TITLE

; Deux barres montent ensemble, jusqu'a LEFT et OTHER, reduits de A bits ; puis
; les nombres.
BARS:   ld (SCALE),a
        ld c,0
.l:     push bc
        ld hl,(LEFT)
        ld b,6
        call .bar
        ld hl,(OTHER)
        ld b,9
        call .bar
        pop bc
        push bc
        ld a,c
        and 3
        jr nz,.still
        ld hl,XCOUNT
        ld a,3
        call SAY
.still: call SOUND
        ld a,20
        call PAUSEB
        pop bc
        inc c
        ld a,c
        cp 50
        jr c,.l
        call QUIET
        ld de,(LEFT)
        ld hl,VIDEO+6*64+57
        call PUTN
        ld de,(OTHER)
        ld hl,VIDEO+9*64+57
        jp PUTN
; Barre de la rangee B : allumee jusqu'a HL, reduit de SCALE bits.
.bar:   push bc
        ld a,(SCALE)
        ld b,a
        call SHIFT4__l
        pop bc
        ld a,h
        or a
        ret nz
        ld a,c
        cp l
        ret nc
        ld a,b
        rrca
        rrca
        ld l,a
        and 0C0H
        add a,5
        add a,c
        ld e,a
        ld a,l
        and 3
        add a,VIDEO/256
        ld d,a
        ld a,0BFH
        ld (de),a
        ret

; Un grincheux demande quelque chose pres de chez lui.
ASK:    ld hl,(ASKP)            ; montrer la maison
        call XY
        ld a,d
        ld (CX),a
        ld a,e
        ld (CY),a
        call CENTERED
        call DRAWALL
        ld hl,DOTS
        ld (DPTR),hl
        call CURSORAT
        call BLIT
        call GIVEBACK
        call BOTTOM
        ld hl,VIDEO+14*64
        call BOTTOM__wipe
        call RND
        and 7
        ld b,a
        ld de,GROUCHES
        ld hl,VIDEO+14*64+1
.skip:  ld a,b
        or a
        jr z,.who
.pass:  ld a,(de)
        inc de
        or a
        jr nz,.pass
        dec b
        jr .skip
.who:   call COPYS
        ld a,(ASKC)
        push hl
        ld hl,NEEDT
        add a,a
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        inc hl
        ld (hl),':'
        inc hl
        inc hl
        call COPYS
        ld hl,VIDEO+15*64+1
        ld de,MASK1
        call COPYS
        ld hl,XASK
        ld a,6
        call SAY
.wait:  call SOUND
        ld a,TICKS
        call PAUSEB
        call LETTER
        cp 'O'
        jr z,.yes
        cp 'N'
        jr nz,.wait
        ld a,-3
        call REPUTE
        call BACK
        ld de,MREFUSED
        jp TELL
.yes:   ld a,(ASKC)
        ld (PROMC),a
        ld hl,(ASKP)
        ld (PROMP),hl
        ld a,12
        ld (PROMT),a
        call BACK
        ld de,MPROMISED
        jp TELL

; Attend Espace.
SPACE:  call RELEASED
.l:     ld a,1
        call FREEZE
        ld a,(KEYS)
        rla
        jr nc,.l
        ret

; Le prestige est-il un record ? Pas celui de la demonstration.
RECORD: ld a,(DEMO)
        or a
        ret nz
        ld hl,(BEST)
        ld de,(PREST)
        ld (PRESTL),de
        or a
        sbc hl,de
        ret nc
        ld (BEST),de
        ret

; ======================================================================
; LA MACHINE JOUE
; ======================================================================
; Elle regarde ce qui manque le plus, cherche une place au hasard pres d'une
; maison qui s'en plaint, y va et batit. Rend les touches dans A.
ROBOT:  ld hl,BOTW              ; elle prend le temps de reflechir
        ld a,(hl)
        or a
        jr z,.awake
        dec (hl)
        xor a
        ret
.awake: ld a,(BOTS)
        or a
        jr z,THINK
        ld a,(BOTX)
        ld hl,CX
        cp (hl)
        jr z,.col
        ld a,20H
        ret c
        ld a,40H
        ret
.col:   inc hl
        ld a,(BOTY)
        cp (hl)
        jr z,.there
        ld a,8
        ret c
        ld a,10H
        ret
.there: xor a
        ld (BOTS),a
        ld a,14
        ld (BOTW),a
        ld a,80H
        ret
THINK:  ld a,(BOTK)             ; un besoin est-il choisi ?
        or a
        jr nz,.search
        call WORST
        ld a,c
        cp NSMOKE
        jr z,.homes
        cp NPEOPLE
        jr z,.homes
        ld a,b
        cp 2
        jr nc,.need
.homes: ld c,NARMS              ; sinon, loger du monde, ou percer une rue
.need:  call RND
        cp 90
        jr nc,.kept
        ld c,NROAD
.kept:  ld a,c
        ld (BOTK),a
        ld hl,NEEDTOOL
        call ADDA
        ld a,(hl)
        ld (TOOL),a
        ld a,40
        ld (BOTN),a
        xor a
        ld (INFOT),a
        ret
.search: call MYTOOL            ; assez d'argent ?
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(MONEY)
        ld bc,-500              ; et de quoi voir venir
        add hl,bc
        or a
        sbc hl,de
        jp p,.rich
        ld a,(BOTK)             ; trop cher : du logement, ou du travail
        cp NARMS
        jp z,.giveup
        cp NJOBS
        jp z,.giveup
        ld c,NARMS
        ld a,(FREE+1)
        rla
        jr nc,.kept
        ld c,NJOBS
        jr .kept
.rich:  ld b,6
.try:   push bc
        ld a,(BOTK)
        cp NROAD
        jr nz,.sample
        ld hl,(CUR)             ; une rue : pres d'ici, ou n'importe ou
        ld a,(FRAME)
        rra
        call c,ANYCELL
        jr .around
.sample:
        add a,a
        ld hl,SAMPLE
        call ADDA
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or h
        jr nz,.around
        ld hl,(TOWN)
.around: call XY
        ld a,9                  ; a quatre cases de la
        call RNDN
        sub 4
        add a,d
        ld b,a
        ld a,9
        call RNDN
        sub 4
        add a,e
        ld e,a
        dec a
        cp 14
        jr nc,.no
        ld a,b
        dec a
        cp 30
        jr nc,.no
        inc a
        ld (BOTX),a
        ld a,e
        ld (BOTY),a
        call CELL
        ld a,(hl)
        cp GRASS
        jr z,.free
        cp WOOD
        jr z,.free
        cp HOUSE+1              ; en dernier recours, demolir une maison
        jr nz,.no
        ld a,(BOTK)
        cp NROAD
        jr nz,.no
        ld a,(BOTN)
        cp 12
        jr nc,.no
        ld a,TOOLN-1
        ld (TOOL),a
        jr .good
.free:  call LINKED
        jr z,.no
        ld a,(BOTK)
        cp NTRAIN
        jr nz,.any
        ld de,-32               ; une gare, contre la voie
        add hl,de
        ld a,(hl)
        ld de,64
        add hl,de
        cp RAIL
        jr z,.good
        ld a,(hl)
        cp RAIL
        jr z,.good
        jr .no
.any:
        ld a,(BOTK)
        cp NROAD
        jr nz,.good
        call .count             ; une rue ne longe pas une autre rue, sauf
        ld c,a                  ; si rien d'autre ne va
        ld a,(BOTN)
        cp 20
        ld a,c
        jr nc,.strict
        sub 2
.strict: cp 4
        jr nc,.no
        jr .good
.no:
        TICK
        pop bc
        dec b
        jp nz,.try
        ld hl,BOTN
        dec (hl)
        ld a,0
        ret nz
        ld a,(BOTK)             ; plus de place : il faut une rue
        ld c,NROAD
        cp c
        jp nz,.kept
.giveup: xor a
        ld (BOTK),a
        ld a,5
        ld (BOTW),a
        xor a
        ret
.good:  pop bc
        xor a
        ld (BOTK),a
        inc a
        ld (BOTS),a
        xor a
        ret
; Combien de rues dans les huit cases autour de la case HL. Garde HL.
.count: push hl
        ld de,-33
        add hl,de
        ld c,0
        ld b,3
.three: call .road
        inc hl
        call .road
        inc hl
        call .road
        ld de,30
        add hl,de
        djnz .three
        pop hl
        ld a,c
        ret
.road:  ld a,(hl)
        call ISROAD
        ret nc
        inc c
        ret

; ======================================================================
; LE TITRE
; ======================================================================
DRAWTITLE: call SCREEN
        call VALLEY
        call LINKS
        call CENSUS
        ld hl,CARTS
        ld de,CARTS+1
        ld bc,CARTN*CARTSZ
        ld (hl),0
        ldir                    ; et CARTM
        ld a,255
        ld (TRT),a
        ld a,(CX)
        sub 7
        ld (VX),a
        ld a,(CY)
        ld (VY),a
        call SETVIEW
        ld hl,VBUF
        call CLEAR
        ld hl,LOGO
        ld de,VBUF+5*64+12
        ld a,3
.row:   ld bc,LOGOW
        ldir
        ex de,hl
        ld bc,64-LOGOW
        add hl,bc
        ex de,hl
        dec a
        jr nz,.row
        ld ix,PTITLE
        call WORDS
        ld hl,VIDEO+10
        ld de,(PRESTL)
        call PUTN
        ld hl,VIDEO+56
        ld de,(BEST)
        call PUTN
SHOWLEVEL: ld a,(LEVEL)
        add a,a
        ld hl,RIVALS
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,VIDEO+15*64+49
        call COPYS
; Au titre, les charrettes roulent dans la grand-rue.
PARADE: ld hl,FRAME
        inc (hl)
        ld a,(FRAME)
        and 1
        push af
        call z,DRAWROW
        pop af
        call nz,DRAWROW
        ld hl,DOTS
        ld (DPTR),hl
        ld b,4
.l:     push bc
        ld a,0
        ld (CARTT),a
        call TRAFFIC__carts
        pop bc
        djnz .l
        call DRAWCARTS
        call BLIT
        jp GIVEBACK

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
XNO:
        DB 2
        DW 150*1024/FS
        DB 0
        DB 3
        DW 110*1024/FS
        DB 0
        DB 0
XBUILD:
        DB 1
        DW 700*1024/FS
        DB 3
        DB 1
        DW 300*1024/FS
        DB 1
        DB 1
        DW 900*1024/FS
        DB 3
        DB 2
        DW 260*1024/FS
        DB 1
        DB 0
XBELL:
        DB 3
        DW 880*1024/FS
        DB 0
        DB 2
        DW 20*1024/FS
        DB 0
        DB 3
        DW 880*1024/FS
        DB 0
        DB 2
        DW 20*1024/FS
        DB 0
        DB 3
        DW 880*1024/FS
        DB 0
        DB 2
        DW 20*1024/FS
        DB 0
        DB 4
        DW 660*1024/FS
        DB 0
        DB 0
XWATER:
        DB 4
        DW 900*1024/FS
        DB 3
        DB 5
        DW 500*1024/FS
        DB 3
        DB 6
        DW 300*1024/FS
        DB 3
        DB 4
        DW 700*1024/FS
        DB 3
        DB 0
XSAD:
        DB 3
        DW 330*1024/FS
        DB 0
        DB 3
        DW 294*1024/FS
        DB 0
        DB 6
        DW 220*1024/FS
        DB 0
        DB 0
XHAPPY:
        DB 2
        DW 523*1024/FS
        DB 0
        DB 2
        DW 659*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 4
        DW 1047*1024/FS
        DB 0
        DB 0
XTRAIN:
        DB 5
        DW 740*1024/FS
        DB 0
        DB 1
        DW 20*1024/FS
        DB 0
        DB 9
        DW 622*1024/FS
        DB 0
        DB 0
XCOUNT:
        DB 1
        DW 1200*1024/FS
        DB 0
        DB 0
XASK:
        DB 2
        DW 440*1024/FS
        DB 0
        DB 1
        DW 20*1024/FS
        DB 0
        DB 2
        DW 440*1024/FS
        DB 0
        DB 4
        DW 587*1024/FS
        DB 0
        DB 0
TUNE:
        DB 4
        DW NC5,NC3
        DB 2
        DW NC5,NC3
        DB 2
        DW ND5,NC3
        DB 8
        DW NE5,NG3
        DB 4
        DW NG5,NC3
        DB 4
        DW NE5,NE3
        DB 8
        DW NC5,NG3
        DB 4
        DW ND5,NG2
        DB 2
        DW ND5,NG2
        DB 2
        DW NE5,NG2
        DB 8
        DW NF5,NB3
        DB 4
        DW NE5,NC3
        DB 4
        DW NC5,NE3
        DB 8
        DW ND5,NG3
        DB 4
        DW NE5,NC3
        DB 2
        DW NE5,NC3
        DB 2
        DW NF5,NC3
        DB 8
        DW NG5,NE4
        DB 4
        DW NA5,NF3
        DB 4
        DW NG5,NC4
        DB 8
        DW NE5,NC3
        DB 4
        DW ND5,NG2
        DB 4
        DW NE5,ND3
        DB 4
        DW ND5,NG3
        DB 4
        DW NB4,NB3
        DB 8
        DW NC5,NC3
        DB 4
        DW NG4,NE3
        DB 10
        DW NC5,NC3
        DB 6
        DW 0,0
        DB 4
        DW NA4,NF2
        DB 4
        DW NC5,NF3
        DB 4
        DW NF5,NA3
        DB 4
        DW NE5,NC4
        DB 4
        DW ND5,NF2
        DB 4
        DW NC5,NF3
        DB 8
        DW NA4,NC4
        DB 4
        DW NG4,NC3
        DB 4
        DW NC5,NE3
        DB 4
        DW NE5,NG3
        DB 4
        DW ND5,NG2
        DB 12
        DW NC5,NC3
        DB 4
        DW 0,0
        DB 0
JSTART:
        DB 2
        DW NG4,NC3
        DB 2
        DW NC5,NE3
        DB 2
        DW NE5,NG3
        DB 5
        DW NG5,NC4
        DB 0
JWIN:
        DB 3
        DW NC5,NC3
        DB 3
        DW NE5,NE3
        DB 3
        DW NG5,NG3
        DB 5
        DW NG5,NC4
        DB 2
        DW NE5,NC4
        DB 9
        DW NG5,NC3
        DB 0
JLOSE:
        DB 6
        DW NE5,NC4
        DB 6
        DW ND5,NB3
        DB 6
        DW NC5,NA3
        DB 8
        DW NB4,NE3
        DB 12
        DW NA4,NA2
        DB 0
JEND:
        DB 4
        DW NC5,NC3
        DB 2
        DW NC5,NC3
        DB 2
        DW ND5,NC3
        DB 8
        DW NE5,NG3
        DB 4
        DW NE5,NC3
        DB 2
        DW NE5,NC3
        DB 2
        DW NF5,NC3
        DB 8
        DW NG5,NE4
        DB 4
        DW NA5,NF3
        DB 4
        DW NG5,NC4
        DB 8
        DW NE5,NC3
        DB 4
        DW ND5,NG2
        DB 4
        DW NG5,NB3
        DB 6
        DW NE5,NC3
        DB 3
        DW NG5,NE3
        DB 14
        DW NC5,NC3
        DB 0

; ======================================================================
; TEXTES, codes par paires : voir TXT dans asm80.py, et COPYS.
; ======================================================================
MONTHS: DB "JANVFEVRMARSAVR MAI JUINJUILAOUTSEPTOCT NOV DEC "
; La mairie, l'eglise, quatre maisons, un atelier et la grand-rue.
VILLAGE: DB HOUSE+1,HOUSE+1,HOUSE+1,CHURCH,HALL,GRASS,GRASS,GRASS,GRASS
        DB ROAD,ROAD,ROAD,ROAD,ROAD,ROAD,ROAD,ROAD,ROAD
        DB HOUSE+1,GRASS,GRASS,GRASS,GRASS,GRASS,GRASS,GRASS,SHOP+1
NAMES:  DW KOUT,KGRASS,KWOOD,KRIVER,KRAIL,KRAILB,KROAD,KBRIDGE
        DW KCROSS,KDIKE,KSQUARE,KCHURCH,KHALL,KFOUNT,KSCHOOL,KCASERN
        DW KKIOSK,KSTAT,KTHEA,KRUIN,KLOT,KHOUS1,KHOUS2,KHOUS3
        DW KLOT,KSHOP1,KSHOP2,KSHOP3,KLOT,KMARK1,KMARK2,KMARK3
NEEDT:  DW WNONE,WROAD,WWATER,WMARKET,WSCHOOL,WGREEN,WSMOKE,WTRAIN
        DW WFIRE,WPEOPLE,WJOBS,WARMS,WMUSIC
RIVALS: DW RIVAL1,RIVAL2,RIVAL3
KOUT:   TXT "",0
KGRASS: TXT "PRE",0
KWOOD:  TXT "BOIS",0
KRIVER: TXT "LA SOUPLE, RIVIERE",0
KRAIL:  TXT "VOIE FERREE",0
KRAILB: TXT "VIADUC",0
KROAD:  TXT "RUE",0
KBRIDGE: TXT "PONT",0
KCROSS: TXT "PASSAGE A NIVEAU",0
KDIKE:  TXT "DIGUE",0
KSQUARE: TXT "SQUARE",0
KCHURCH: TXT "EGLISE",0
KHALL:  TXT "MAIRIE",0
KFOUNT: TXT "FONTAINE",0
KSCHOOL: TXT "ECOLE",0
KCASERN: TXT "CASERNE",0
KKIOSK: TXT "KIOSQUE",0
KSTAT:  TXT "GARE",0
KTHEA:  TXT "THEATRE",0
KRUIN:  TXT "RUINE",0
KRAZE:  TXT "DEMOLIR",0
KLOT:   TXT "TERRAIN A BATIR",0
KHOUS1: TXT "MAISONS",0
KHOUS2: TXT "IMMEUBLE",0
KHOUS3: TXT "BEL IMMEUBLE",0
KSHOP1: TXT "ATELIER",0
KSHOP2: TXT "FABRIQUE",0
KSHOP3: TXT "USINE",0
KMARK1: TXT "ETALS",0
KMARK2: TXT "HALLE",0
KMARK3: TXT "GRANDE HALLE",0
NHAB:   TXT " HAB",0
NGROWS: TXT "LE CHANTIER AVANCE.",0
NFLAMES: TXT "AU FEU !",0
NFLOOD: TXT "SOUS L'EAU.",0
NMONTHS: TXT " MOIS",0
WNONE:  TXT "TOUT VA BIEN.",0
WROAD:  TXT "AUCUNE RUE N'Y MENE.",0
WWATER: TXT "IL FAUT UNE FONTAINE.",0
WMARKET: TXT "IL FAUT UNE HALLE.",0
WSCHOOL: TXT "IL FAUT UNE ECOLE.",0
WGREEN: TXT "IL FAUT DE LA VERDURE.",0
WSMOKE: TXT "TROP DE FUMEE.",0
WTRAIN: TXT "IL FAUT UNE GARE.",0
WFIRE:  TXT "IL FAUT UNE CASERNE.",0
WPEOPLE: TXT "PAS ASSEZ D'HABITANTS.",0
WJOBS:  TXT "PAS DE TRAVAIL.",0
WARMS:  TXT "PERSONNE A EMBAUCHER.",0
WMUSIC: TXT "IL FAUT UN KIOSQUE.",0
STEPS:  DW 100,MSTEP1,250,MSTEP2,500,MSTEP3,1000,MSTEP4,2000,MSTEP5
NOPROM: TXT "AUCUNE.",0
RIVAL1: TXT "ENDORMI  <>",0
RIVAL2: TXT "ACTIF    <>",0
RIVAL3: TXT "ENRAGE   <>",0
; Le catalogue.
EROAD:  TXT "TOUT EN DEPEND. PONT 120 F, VOIE 40 F",0
EHOUSE: TXT "GRANDISSENT SI LE QUARTIER PLAIT",0
ESHOP:  TXT "DU TRAVAIL, DE LA FUMEE A 2 CASES",0
EMARK:  TXT "ON Y FAIT SES COURSES. RAPPORTE UN PEU",0
EFOUNT: TXT "SANS EAU, RIEN NE GRANDIT",0
ESCHOOL: TXT "POUR LES BEAUX QUARTIERS",0
ECASERN: TXT "ARRETE LE FEU",0
EKIOSK: TXT "LA FANFARE, LE DIMANCHE",0
ESQUARE: TXT "VERDURE. LES BOIS AUSSI",0
EDIKE:  TXT "ARRETE L'EAU QUI DEBORDE",0
ESTAT:  TXT "CONTRE LA VOIE. POUR L'INDUSTRIE",0
ETHEA:  TXT "A PARTIR DE 400 HABITANTS. PRESTIGE",0
ERAZE:  TXT "ON EFFACE TOUT",0
PBOOK:  DW VIDEO+14*64+1,TBOOK1
        DW VIDEO+15*64+1,TBOOK2
        DW 0
TBOOK1: TXT "UN SERVICE PORTE A 4 CASES AUTOUR DE LUI.",0
TBOOK2: TXT "UNE LETTRE CHOISIT. ENTER : RETOUR",0
; La mairie.
POFFICE: DW VIDEO+64+6,TECHO
        DW VIDEO+3*64+3,TPEOPLE
        DW VIDEO+3*64+27,TJOBS
        DW VIDEO+4*64+3,TINCOME
        DW VIDEO+4*64+27,TUPKEEP
        DW VIDEO+4*64+44,TPERM
        DW VIDEO+6*64+3,TTAX
        DW VIDEO+6*64+18,TARROWS
        DW VIDEO+8*64+3,TMOOD
        DW VIDEO+9*64+3,TRUMOR
        DW VIDEO+10*64+3,TPROMISE
        DW VIDEO+12*64+3,TTHEIRS
        DW VIDEO+13*64+3,TNEXT
        DW VIDEO+15*64+3,TBACK
        DW 0
TECHO:  TXT "LE PETIT ECHO DE TRIFOUILLY",0
TPEOPLE: TXT "HABITANTS",0
TJOBS:  TXT "EMPLOIS",0
TINCOME: TXT "RECETTES",0
TUPKEEP: TXT "DEPENSES",0
TPERM:  TXT "F PAR MOIS",0
TTAX:   TXT "IMPOT",0
TARROWS: TXT "<> POUR CHANGER. AU-DELA DE 9, ON GRONDE",0
TRUMOR: TXT "RUMEUR",0
TPROMISE: TXT "PROMESSE",0
TTHEIRS: TXT "PRESTIGE DE SAINT-GLINGLIN",0
TNEXT:  TXT "PROCHAINE ECHEANCE, EN MAI",0
TBACK:  TXT "ESPACE : RETOUR",0
TPOP:   TXT "HAB ",0
TCASH:  TXT "CAISSE ",0
TMOOD:  TXT "HUMEUR ",0
TPREST: TXT "PRESTIGE ",0
; Elections, prefet, tutelle.
PVOTE:  DW VIDEO+2*64+11,TVOTE
        DW VIDEO+5*64+5,TME
        DW VIDEO+8*64+5,TGROUCH
        DW 0
TVOTE:  TXT "ELECTIONS MUNICIPALES,",0
TME:    TXT "VOUS",0
TGROUCH: TXT "LE PERE GRINCHE",0
MELECTED: TXT "REELU ! QUATRE ANS DE PLUS. ESPACE",0
PBEATEN: DW VIDEO+3*64+8,TBEAT1
        DW VIDEO+5*64+8,TBEAT2
        DW VIDEO+15*64+8,TEND
        DW 0
TBEAT1: TXT "BATTU ! LE PERE GRINCHE PREND L'ECHARPE.",0
TBEAT2: TXT "IL A PROMIS DE NE RIEN FAIRE. IL TIENDRA PAROLE.",0
TEND:   TXT "ESPACE : FIN",0
PRUIN:  DW VIDEO+3*64+8,TRUIN1
        DW VIDEO+5*64+8,TRUIN2
        DW VIDEO+15*64+8,TEND
        DW 0
TRUIN1: TXT "UN AN DE DETTES : LE PREFET VOUS REMPLACE.",0
TRUIN2: TXT "IL A TROUVE DANS LA CAISSE UN BOUTON DE CULOTTE.",0
PPREF:  DW VIDEO+2*64+11,TPREF
        DW VIDEO+5*64+5,TOURS
        DW VIDEO+8*64+5,TSAINT
        DW VIDEO+15*64+8,TEND
        DW 0
TPREF:  TXT "MAI 1904. LE PREFET PESE LES DEUX BOURGS.",0
TOURS:  TXT "TRIFOUILLY",0
TSAINT: TXT "SAINT-GLINGLIN",0
MCHOSEN: TXT "TRIFOUILLY EST CHEF-LIEU ! LA FANFARE EST DEJA IVRE.",0
MNOTUS: TXT "SAINT-GLINGLIN EST CHEF-LIEU. ILS VONT NOUS LE REPETER.",0
; Les grincheux.
GROUCHES: TXT "MME PIQUEMAL, BOUCHERE",0
        TXT "M. TATILLON, NOTAIRE",0
        TXT "LA VEUVE RONCHON",0
        TXT "LE COLONEL BADERNE",0
        TXT "MLLE POINTILLE, MODISTE",0
        TXT "M. LAGROGNE, CABARETIER",0
        TXT "LE DOCTEUR SANGSUE",0
        TXT "LE BEDEAU",0
MASK1:  TXT "O : PROMIS, DANS L'ANNEE    N : PAS CETTE ANNEE",0
; Messages de la rangee du bas.
MWELCOME: TXT "VOUS VOILA MAIRE. ENTER : CATALOGUE   B : MAIRIE",0
MSLOW:  TXT "LES MOIS PASSENT LENTEMENT.",0
MNORMAL: TXT "LES MOIS PASSENT.",0
MFAST:  TXT "LES MOIS PASSENT VITE.",0
MPAUSE: TXT "PAUSE. ON PEUT BATIR. P : REPRENDRE",0
MRESUME: TXT "LE TEMPS REPREND.",0
MTAKEN: TXT "LA PLACE EST PRISE.",0
MKEEP:  TXT "ON N'Y TOUCHE PAS.",0
MRAILS: TXT "UNE GARE SE POSE AU BORD DE LA VOIE.",0
MONE:   TXT "ON EN A DEJA UN. C'EST BIEN ASSEZ.",0
MFEW:   TXT "UN THEATRE ? QUAND ON SERA 400 HABITANTS.",0
MPOOR:  TXT "LA CAISSE N'Y SUFFIT PAS.",0
MDEBT:  TXT "LA CAISSE EST A DECOUVERT. LE PREFET S'INQUIETE.",0
MFIRE:  TXT "AU FEU ! ET PAS DE CASERNE DANS LE QUARTIER.",0
MSAVED: TXT "AU FEU ! LA CASERNE ARRIVE.",0
MRISING: TXT "LA SOUPLE MONTE. IL RESTE UN MOIS POUR LES DIGUES.",0
MFLOOD: TXT "LA SOUPLE DEBORDE !",0
MDAMAGE: TXT "L'EAU SE RETIRE. DES BATIMENTS ONT SOUFFERT.",0
MVOTE:  TXT "ON VOTE EN MAI. IL FAUT PLUS DE 50 D'HUMEUR.",0
MPREF:  TXT "LE PREFET VIENT EN MAI. SORTEZ LES GERANIUMS.",0
MSTEP1: TXT "100 HABITANTS ! ON DONNE DES NOMS AUX RUES.",0
MSTEP2: TXT "250 HABITANTS ! IL Y A LA QUEUE AU LAVOIR.",0
MSTEP3: TXT "500 HABITANTS ! SAINT-GLINGLIN FAIT SEMBLANT DE RIEN.",0
MSTEP4: TXT "1000 HABITANTS ! ON NE SE DIT PLUS TOUS BONJOUR.",0
MSTEP5: TXT "2000 HABITANTS ! LE BEDEAU DEMANDE UNE CATHEDRALE.",0
MKEPT:  TXT "PROMESSE TENUE. ON EN PARLE JUSQU'AU LAVOIR.",0
MBROKEN: TXT "PROMESSE OUBLIEE. ON S'EN SOUVIENDRA EN MAI.",0
MPROMISED: TXT "C'EST PROMIS. DOUZE MOIS.",0
MREFUSED: TXT "IL S'EN VA EN GRONDANT.",0
; Le titre.
PTITLE: DW VIDEO+1,TPREST
        DW VIDEO+49,TBEST
        DW VBUF+9*64+3,THELP1
        DW VBUF+10*64+3,THELP2
        DW VBUF+12*64+3,THELP3
        DW VBUF+13*64+3,THELP4
        DW VIDEO+15*64+1,TBEGIN
        DW 0
TBEST:  TXT "RECORD",0
THELP1: TXT "1884. VOUS VOILA MAIRE DE TRIFOUILLY. EN 1904, LE PREFET",0
THELP2: TXT "CHOISIRA LE CHEF-LIEU : VOUS, OU SAINT-GLINGLIN, A COTE.",0
THELP3: TXT "FLECHES : ALLER    ESPACE : BATIR    ENTER : CATALOGUE",0
THELP4: TXT "B : MAIRIE   S : VITESSE   P : PAUSE   BREAK : FIN",0
TBEGIN: TXT "ESPACE POUR COMMENCER            LE VOISIN EST",0
PACKED:
        PAIRS
        INCLUDE titre.asm
CODEEND:

; ======================================================================
; VARIABLES
; ======================================================================
        ORG VARS
FRAME:  DS 1
ZEROS:
; Les comptes du mois, puis ceux qui s'accumulent, dans le meme ordre.
POP:    DS 2                    ; habitants
JOBS:   DS 2                    ; emplois
PRESTB: DS 2                    ; prestige des batiments
UPKEEP: DS 2                    ; depenses
COMM:   DS 1                    ; taille des halles
STATN:  DS 1                    ; une gare reliee
MOODS:  DS 2                    ; somme des avis, et leur poids
MOODN:  DS 2
WANTS:  DS NEEDN                ; plaintes de chaque sorte
APOP:   DS 2
AJOBS:  DS 2
APRES:  DS 2
AUPK:   DS 2
ACOMM:  DS 1
ASTAT:  DS 1
AMOOD:  DS 2
AMOODN: DS 2
TALLY:  DS NEEDN
COUNTE:
SAMPLE: DS 2*NEEDN              ; un plaignant par sorte
FREE:   DS 2                    ; emplois libres, ou chomeurs si negatif
INCOME: DS 2
MONEY:  DS 2
PREST:  DS 2
RIVAL:  DS 2                    ; prestige du voisin, x 64
MOOD:   DS 1
TAX:    DS 1
REPUT:  DS 1                    ; promesses tenues ou non, malheurs
MONTHN: DS 1
YEAR:   DS 1                    ; depuis 1884 ; juste apres MONTHN
STEP:   DS 1                    ; prochaine etape, dans STEPS
DEBTM:  DS 1                    ; mois de decouvert
HIGH:   DS 1                    ; la riviere menace
PETT:   DS 1                    ; mois avant la prochaine petition
PROMC:  DS 1                    ; promesse en cours, sa maison, ses mois
PROMP:  DS 2
PROMT:  DS 1
ASKC:   DS 1
ASKP:   DS 2
PEND:   DS 1
SPEED:  DS 1                    ; cases par image
PAUSED: DS 1
SIMP:   DS 2
TOOL:   DS 1
OLDC:   DS 1
BOTW:   DS 1
BOTS:   DS 1
BOTK:   DS 1
BOTN:   DS 1
BOTX:   DS 1
BOTY:   DS 1
TRX:    DS 1
CARTS:  DS CARTN*CARTSZ
CARTM:  DS 1
MSGT:   DS 1
INFOT:  DS 1
MOVED:  DS 1
AGAIN:  DS 1
OLDK:   DS 1
ZEROE:
TRT:    DS 1
CARTT:  DS 1
TOWN:   DS 2                    ; la mairie
CUR:    DS 2                    ; case sous le curseur
CX:     DS 1
CY:     DS 1
VX:     DS 1
VY:     DS 1
VIEW:   DS 2
RAILY:  DS 1
MASK:   DS 1
SMOKES: DS 1
WCOL:   DS 1
LEV:    DS 1
WANT:   DS 1
CAN:    DS 1
PRICE:  DS 2
HELD:   DS 1
OLDL:   DS 1
HUDD:   DS 1
LEAD:   DS 1
ROWN:   DS 1
DPTR:   DS 2
LEFT:   DS 2
OTHER:  DS 2
SCALE:  DS 1
SPARE:  DS 1
LEVEL:  DS 1
BEST:   DS 2
PRESTL: DS 2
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
        ORG 48C0H+100H
MBUF:   DS 65

        END START
