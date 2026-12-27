; LES OUBLIETTES - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Neuf etages sous un chateau, tires au sort a chaque partie. A chacun, un
; prisonnier oublie attend derriere une grille : la clef est quelque part.
; Delivre, il donne le savoir de son metier. Au fond, le geolier garde le
; dernier oublie. La chandelle eclaire, permet de guerir, et fond a chaque pas.
; Fleches : marcher, frapper. ENTER : le sac. Espace : descendre, ou lancer un
; couteau. A : attendre. E : aller a l'escalier. M : musique. BREAK : fin.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/oubli/oubli.asm OUBLI
;
; PRINCIPES
; - L'etage fait 32 cases sur 24, dans MAP. Une case se designe partout par son
;   adresse : a droite +1, en bas +32. Le bord n'est jamais creuse.
; - Chaque tour, le joueur agit, puis les betes. Rien ne bouge entre deux
;   tours, sauf la flamme et les dessins.
; - Une case vaut 4 caracteres sur 2. RENDER dessine 13 x 9 cases dans VBUF,
;   autour du joueur ; BLIT en montre 11 x 7. Entre deux tours, une image a
;   mi-chemin : tout reste donc cale sur les caracteres, sans masque.
; - SCENT garde le passage du joueur : les betes suivent la trace la plus
;   fraiche quand elles ne le voient pas.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.
; - Un etage ne depend que de SEED0 et de son numero.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; ENTER, BREAK, fleches, Espace
KEYE    EQU 3801H           ; A et E
KEYP    EQU 3804H           ; R
KEYM    EQU 3802H           ; M
KEYN    EQU 3810H           ; chiffres 0 a 7
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
; De 4000 a 4CFF : la memoire du BASIC, libre une fois le jeu lance. Le jeu se
; charge juste au-dessus, plus bas que d'habitude, pour tenir dans 16 Ko.
MAP     EQU 4000H           ; les cases, 768 octets
SCENT   EQU 4300H           ; la trace du joueur, meme disposition
VBUF    EQU 4600H           ; image en preparation, 19 rangees de 64
WAYS    EQU 4600H           ; et entre deux images, recherche d'un chemin
QUEUE   EQU 4900H
VARS    EQU 4AC0H
STACK   EQU 7FF0H

TICKS   EQU 180             ; passages par image
FS      EQU 5000            ; passages par seconde, mesure
FLOORS  EQU 9
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes
WAX     EQU 384             ; une chandelle neuve, en tours

; Une case. Bits 0 a 3 : ce que c'est ; on marche a partir de 6.
ROCK    EQU 0
WALL    EQU 1
GRATE   EQU 2               ; grille
JAR     EQU 3
PILLAR  EQU 4
LOST    EQU 5               ; un oublie
FLOOR   EQU 6
TUNNEL  EQU 7
DOOR    EQU 8
STAIRS  EQU 9
TRAP    EQU 10              ; cachee : trappe, pieux, courant d'air
SHOWN   EQU 13              ; les memes, vues
; Puis : 10H eclairee, 20H un objet, 40H une bete, 80H deja vue.

; Objets. A partir de CANDLE, ils vont dans le sac.
COINS   EQU 1
KEY     EQU 2
BLADE   EQU 3
MAIL    EQU 4
KNIVES  EQU 5
CANDLE  EQU 6
BREAD   EQU 7
ROPE    EQU 8
BELL    EQU 9
FLASK   EQU 10              ; six couleurs
IA      EQU 0               ; adresse, 0 si la place est libre
IK      EQU 2
IV      EQU 3
ITEMN   EQU 26
ISIZE   EQU 4

; Une bete.
MT      EQU 0               ; sorte, 0 si la place est libre
MA      EQU 1               ; adresse
MH      EQU 3               ; vie
MS      EQU 4               ; 0 endormie, 1 eveillee, 2 en fuite
MV      EQU 5               ; 1 a 4 : vient de marcher ; 5 a 8 : a frappe
MC      EQU 6               ; tours de fuite, ou deja relevee
MF      EQU 7               ; bit 0 : vient d'etre touchee ; bit 7 : un tour sur deux
MONN    EQU 16
MSIZE   EQU 8

BAT     EQU 2
SPIDER  EQU 3
SLUG    EQU 4
BONES   EQU 5
WISP    EQU 6
THIEF   EQU 7
ARMOR   EQU 9
JAILER  EQU 11
; Dans MTAB : vie, coup mini, etendue, adresse, experience, allure, etages.
TH      EQU 0
TD      EQU 1
TR      EQU 2
TA      EQU 3
TX      EQU 4
TV      EQU 5               ; 1 lente, 2 vive, 4 fantasque
TF      EQU 6               ; premier etage
TL      EQU 7               ; dernier etage

; Une salle : cases de l'interieur.
RX0     EQU 0
RY0     EQU 1
RX1     EQU 2
RY1     EQU 3
RF      EQU 4               ; bit 0 : eclairee ; bit 1 : simple carrefour
RSIZE   EQU 5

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

        ORG 4D00H               ; debut d'une page : TILES en occupe une
; Les cases, 8 points sur 6 : telles qu'on s'en souvient, puis eclairees.
TILES:
; ROCK
        SEMI "........","........","........"
        SEMI "........","........","........"
; WALL
        SEMI "X..X..X.","........","........"
        SEMI ".X..X..X","........","........"
; GRATE
        SEMI "X.X.X.X.","........","X.X.X.X."
        SEMI "........","X.X.X.X.","........"
; JAR
        SEMI "...XX...","..X..X..",".X....X."
        SEMI ".X....X.","..XXXX..","........"
; PILLAR
        SEMI ".XXXXXX.","..X..X..","..X..X.."
        SEMI "..X..X..","..X..X..",".XXXXXX."
; LOST
        SEMI "...XX...","...XX...","..XXXX.."
        SEMI "...XX...","..X..X..","........"
; FLOOR
        SEMI "........","........","........"
        SEMI "........","........","........"
; TUNNEL
        SEMI "........","........","..X....."
        SEMI "........","......X.","........"
; DOOR
        SEMI "XX....XX","X......X","X......X"
        SEMI "X......X","X......X","X......X"
; STAIRS
        SEMI "XXXXXXXX","X......X","XXX....X"
        SEMI "X.XXX..X","X...XXXX","XXXXXXXX"
; T1
        SEMI "........","........","........"
        SEMI "........","........","........"
; T2
        SEMI "........","........","........"
        SEMI "........","........","........"
; T3
        SEMI "........","........","........"
        SEMI "........","........","........"
; PIT
        SEMI "XXXXXXXX","X......X","X......X"
        SEMI "X......X","X......X","XXXXXXXX"
; SPIKES
        SEMI "........",".X...X..",".X...X.."
        SEMI "XXX.XXX.","........","........"
; WIND
        SEMI "........",".XX...X.","X..XXX.."
        SEMI ".XX...X.","X..XXX..","........"
; VROCK
        SEMI "........","........","........"
        SEMI "........","........","........"
; VWALL
        SEMI "XXXXXXX.","XXXXXXX.","........"
        SEMI "XXX.XXX.","XXX.XXX.","........"
; VGRATE
        SEMI "X.X.X.X.","XXXXXXXX","X.X.X.X."
        SEMI "X.X.X.X.","XXXXXXXX","X.X.X.X."
; VJAR
        SEMI "..XXXX..","...XX...",".XX.XXX."
        SEMI "XX.XXXXX","XXXXXXXX",".XXXXXX."
; VPILLAR
        SEMI "XXXXXXXX",".XX.XXX.",".XX.XXX."
        SEMI ".XX.XXX.",".XX.XXX.","XXXXXXXX"
; VLOST
        SEMI "X..XX..X","X..XX..X",".XXXXXX."
        SEMI "...XX...","..XXXX..",".XX..XX."
; VFLOOR
        SEMI "........",".X......","........"
        SEMI ".....X..","........","........"
; VTUNNEL
        SEMI ".X......","....X...",".......X"
        SEMI "..X.....",".....X..","X......."
; VDOOR
        SEMI "XXXXXXXX","XX....XX","X......X"
        SEMI "X......X","X......X","X......X"
; VSTAIRS
        SEMI "XXXXXXXX","XX.....X","XXXX...X"
        SEMI "XXXXXX.X","XXXXXXXX","........"
; VT1
        SEMI "........",".X......","........"
        SEMI ".....X..","........","........"
; VT2
        SEMI "........",".X......","........"
        SEMI ".....X..","........","........"
; VT3
        SEMI "........",".X......","........"
        SEMI ".....X..","........","........"
; VPIT
        SEMI "XXXXXXXX","X......X","X.X..X.X"
        SEMI "X..XX..X","X.X..X.X","XXXXXXXX"
; VSPIKES
        SEMI ".X...X..",".X...X..","XXX.XXX."
        SEMI "...X...X","...X...X","..XXX.XX"
; VWIND
        SEMI ".XX...XX","X..XXX..","........"
        SEMI ".XX...XX","X..XXX..","........"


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
        ld hl,1980
        ld (SEED),hl
        ld a,1
        ld (HUMON),a
        ld (LEVEL),a
        ld hl,DEMO1
        ld (WAITING),hl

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
        ld hl,LAST              ; la demonstration rend les ecus du joueur
        ld de,GOLD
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

; Une touche ? Espace ou ENTER commence, R reprend les memes oubliettes, les
; fleches changent la difficulte, une autre remet l'attente a zero. Sinon C
; vingtiemes de seconde ont passe ; au bout du compte, la demonstration.
WAITED: ld a,(KEYS)
        and 81H
        jp nz,NEWGAME
        ld a,(KEYP)
        and 4
        jr nz,.same
        ld a,(ANYKEY)
        or a
        jr z,.none
        ld hl,DEMO1
        ld (WAITING),hl
        ld a,(KEYS)
        and 60H
        ret z
        push bc
        and 20H
        ld a,1
        jr z,.right
        inc a
.right: ld hl,LEVEL
        add a,(hl)
        cp 3
        jr c,.ok
        sub 3
.ok:    ld (hl),a
        call SHOWLEVEL
        call RELEASE
        pop bc
        ret
.same:  ld hl,(SEED0)
        ld a,h
        or l
        jp z,NEWGAME            ; il n'y en a pas encore eu
        jp SAMEGAME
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
        ld hl,GOLD
        ld de,LAST
        call COPY3
        ld hl,(SEED0)           ; et les oubliettes du joueur aussi
        ld (SEED1),hl

; ======================================================================
; UNE PARTIE
; ======================================================================
NEWGAME: call RND
        ld hl,(SEED)
        ld a,r
        xor l
        ld l,a
        or h
        jr nz,.ok
        inc l
.ok:    ld (SEED0),hl
SAMEGAME: ld sp,STACK
        ld a,(DEMO)
        ld (LISTEN),a
        ld hl,HERO              ; tout ce qui dure une partie
        ld de,HERO+1
        ld bc,HEROE-HERO-1
        ld (hl),0
        ldir
        ld hl,WAX
        ld (CIRE),hl
        ld a,3
        ld (JETS),a
        ld a,(LEVEL)
        ld hl,LIVES0
        call ADDA
        ld a,(DEMO)
        or a
        ld a,(hl)
        jr z,.life
        ld a,45                 ; la demonstration doit durer
.life:  ld (LIFE),a
        ld (LIFEMAX),a
        ld a,1
        ld (RANK),a
        ld a,BREAD
        call STOW
        ld hl,(SEED)            ; metiers et fioles : au sort des oubliettes
        push hl
        ld hl,(SEED0)
        ld (SEED),hl
        ld hl,TRADES
        ld b,8
        call SHUFFLE
        ld hl,FXS
        ld b,6
        call SHUFFLE
        pop hl
        ld (SEED),hl
        ld a,(DEMO)
        or a
        jr z,NEWFLOOR
        ld hl,WHICH             ; la demonstration commence a l'etage 1, 3 ou 5
        ld a,(hl)
        add a,2
        cp 6
        jr c,.at
        xor a
.at:    ld (hl),a
        ld (DEPTH),a
        ld (EDGE),a             ; avec une arme en rapport
        srl a
        ld (COAT),a

NEWFLOOR: ld sp,STACK
        call QUIET
        ld hl,DEPTH
        inc (hl)
        call CARD               ; tire l'etage pendant qu'on lit la page
        call SCREEN
        call FRAMEWORK
        call LIGHT
        call COUNTSEE
        call HUD
        ld a,(DEPTH)
        cp FLOORS
        ld de,MDEEP
        call z,MSG
        ld a,255
        ld (OLDK),a             ; ce qui est deja enfonce ne compte pas
        ld (OLDL),a
        ld (OLDN),a

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   call PICTURE
        ld a,(DEAD)
        or a
        jp nz,OVER
        ld a,(NEXT)
        dec a
        jr z,NEWFLOOR
        dec a
        jp z,FINALE
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(HELD)
        and 4
        jr nz,.quit
        call CHOOSE
        jr .act
.demo:  ld hl,(DEMOT)
        dec hl
        ld (DEMOT),hl
        bit 7,h
        jr nz,.title
        call ROBOT
.act:   or a
        call nz,TURN
        jr MAIN
.title: ld hl,(SEED1)
        ld (SEED0),hl
        jp TITLE
.quit:  call RECORD
        jp TITLE

; Pendant la demonstration, toute touche ramene au titre.
DEMOKEY: ld a,(DEMO)
        or a
        ret z
        ld a,(ANYKEY)
        or a
        ret z
        ld hl,DEMO1
        ld (WAITING),hl
        ld hl,(SEED1)
        ld (SEED0),hl
        jp TITLE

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

; Attend une touche, 25 secondes au plus.
ANYWAIT: call RELEASE
        ld b,0
.l:     push bc
        ld a,1
        call FREEZE
        ld a,1
        call FREEZE
        ld a,1
        call FREEZE
        pop bc
        ld a,(ANYKEY)
        or a
        ret nz
        djnz .l
        ret

; Les touches, une fois par image. LATCH et les suivantes gardent ce qui a ete
; enfonce, meme pendant un tour.
READKEYS: ld a,(KEYS)
        ld hl,HELD
        cp (hl)
        ld (hl),a
        ld hl,HOLDT
        jr nz,.new
        inc (hl)
        jr nz,.same
        dec (hl)
        jr .same
.new:   ld (hl),0
.same:  ld a,(HELD)
        and 78H                 ; fleches et A relachees : on peut repartir
        ld b,a
        ld a,(KEYE)
        and 2
        or b
        jr nz,.arrow
        ld (NEEDUP),a
.arrow: ld hl,OLDK
        ld a,(HELD)
        call .edge
        ld a,(KEYE)
        and 22H
        ld b,a
        ld a,(KEYM)
        and 20H
        rrca                    ; M : bit 4
        or b
        call .edge
        ld a,(KEYN)
.edge:  ld b,(hl)
        ld (hl),a
        inc hl
        cpl
        or b
        cpl
        or (hl)
        ld (hl),a
        inc hl
        ret

; Ce que veut le joueur : 0 rien, 1 a 4 marcher, 5 descendre ou lancer, 6
; attendre, 8 a 13 se servir du sac.
CHOOSE: ld a,(TRAVEL)
        or a
        jr z,.free
        ld a,(HELD)
        ld b,a
        ld a,(SEENM)
        or b
        jr nz,.stop
        ld a,1
        call FINDWAY
        cp 5                    ; arrive : on ne descend pas sans Espace
        jr z,.stop
        or a
        ret nz
.stop:  xor a
        ld (TRAVEL),a
.free:  ld hl,LATCHL            ; A, E, M
        ld a,(hl)
        ld (hl),0
        bit 1,a
        jr nz,.wait
        bit 5,a
        jr nz,.stairs
        bit 4,a
        jr z,.nomus
        ld hl,HUMON
        ld a,(hl)
        xor 1
        ld (hl),a
.nomus: ld hl,LATCHN            ; 1 a 6 : le sac, sans l'ouvrir
        ld a,(hl)
        ld (hl),0
        and 7EH
        jr z,.nonum
        ld b,7
.num:   inc b
        rrca
        bit 0,a
        jr z,.num
        ld a,b
        ret
.nonum: ld hl,LATCHK
        ld a,(hl)
        ld (hl),0
        bit 0,a
        jp nz,OPENBAG
        bit 7,a
        jr nz,.space
        and 78H
        jr nz,.dir
        ld a,(KEYE)             ; A maintenue : on attend toujours
        and 2
        ld b,a
        ld a,(NEEDUP)
        or a
        jr nz,.none
        ld a,(HOLDT)
        cp 6
        ld a,0
        ret c
        ld a,b
        or a
        jr nz,.rest
        ld a,(HELD)
        and 78H
        ret z
.dir:   ld b,4                  ; haut 08, bas 10, gauche 20, droite 40
        bit 3,a
        jr nz,.got
        dec b
        bit 4,a
        jr nz,.got
        dec b
        bit 5,a
        jr nz,.got
        dec b
.got:   ld a,b
        ret
.space: ld a,5
        ret
.rest:  ld a,(LIFE)             ; guerie : inutile d'user la chandelle
        ld b,a
        ld a,(LIFEMAX)
        cp b
        jr z,.none
.wait:  ld a,6
        ret
.none:  xor a
        ret
.stairs: ld a,1
        ld (TRAVEL),a
        call FINDWAY
        ld de,MSTAIRS
        cp 5
        jr z,.halt
        or a
        ret nz
        ld de,MNOWAY
.halt:  xor a
        ld (TRAVEL),a
.say:   call FRESH
        xor a
        ret

; Le sac s'ouvre : le temps s'arrete. Rend l'action choisie.
OPENBAG: ld a,(BAG)
        or a
        ld de,MEMPTY
        jr z,CHOOSE__say
        ld de,MBAG
        call FRESH
        ld a,1
        ld (CURSOR),a
.draw:  call HUDBAG
.wait:  call PICTURE
        ld hl,LATCHN
        ld a,(hl)
        and 7EH
        jp nz,.close            ; un chiffre : CHOOSE le lira
        ld hl,LATCHK
        ld a,(hl)
        ld (hl),0
        or a
        jr z,.wait
        bit 0,a
        jr nz,.use
        bit 3,a
        jr nz,.up
        bit 4,a
        jr nz,.down
.close: xor a
        ld (CURSOR),a
        call HUDBAG
.shut:  call PICTURE            ; BREAK encore enfoncee quitterait la partie
        ld a,(HELD)
        and 4
        jr nz,.shut
        dec a
        ld (NEEDUP),a
        inc a
        ret
.up:    ld hl,CURSOR
        dec (hl)
        jr nz,.draw
        inc (hl)
        jr .draw
.down:  ld a,(CURSOR)           ; le suivant existe-t-il ?
        cp 6
        jr z,.wait
        ld b,a
        add a,a
        ld hl,BAG
        call ADDA
        ld a,(hl)
        or a
        jr z,.wait
        inc b
        ld a,b
        ld (CURSOR),a
        jr .draw
.use:   ld a,(CURSOR)
        push af
        call .close
        pop af
        add a,7
        ret

; ======================================================================
; UN TOUR
; ======================================================================
TURN:   ld (ACT),a
        xor a
        ld (MNEW),a
        ld (PMOVE),a
        ld (PHIT),a
        ld (SPENT),a
        ld ix,MONS
        ld b,MONN
        ld de,MSIZE
.clear: ld (ix+MV),0
        res 0,(ix+MF)
        add ix,de
        djnz .clear
        ld a,(ACT)
        cp 5
        jr nc,.other
        dec a
        call STEP
        jr .done
.other: jr nz,.bag
        call ACTION
        jr .done
.bag:   sub 8
        jr c,.wait
        call USE
        jr .done
.wait:  ld a,1
        ld (SPENT),a
.done:  ld a,(SPENT)
        or a
        jp z,HUD                ; rien n'a compte
        call LIGHT
        call WORLD
        call MONSTERS
        call COUNTSEE
        ld hl,MAGE              ; un vieux message s'efface
        inc (hl)
        ld a,(hl)
        cp 8
        call z,WIPEMSG
        call HUD
        ld a,1
        ld (HALF),a
        call PICTURE
        xor a
        ld (HALF),a
        jp PICTURE

; Marcher vers A, 0 a 3 : droite, gauche, bas, haut.
STEP:   ld (FACE),a
        cp 2
        jr nc,.keep             ; le dessin garde son cote
        ld (SIDE),a
.keep:  call DELTA
        ld hl,(PPOS)
        add hl,de
        ld a,(hl)
        bit 6,a
        jp nz,STRIKE
        and 15
        cp FLOOR
        jr c,.solid
        ld a,(FACE)
        inc a
        ld (PMOVE),a
        ld a,1
        ld (SPENT),a
        call MOVETO
        ld hl,XSTEP
        ld a,1
        call SAY
        ld hl,(PPOS)
        bit 5,(hl)
        call nz,PICKUP
        ld hl,(PPOS)
        ld a,(hl)
        and 15
        cp TRAP
        jp nc,SPRUNG
        cp STAIRS
        ret nz
        ld de,MSTAIRS
        jp MSG
.solid: cp JAR
        jr z,.jar
        cp GRATE
        ret nz
        ld a,(HASKEY)
        or a
        jp nz,FREE
        ld de,MLOCKED
        ld a,(NEEDUP)           ; une seule fois, meme si on insiste
        or a
        ret nz
        dec a
        ld (NEEDUP),a
        jp FRESH
.jar:   ld a,1
        ld (SPENT),a
        ld a,(FACE)
        add a,5
        ld (PMOVE),a
; La jarre HL se brise.
SMASH:  ld a,(hl)
        and 0F0H
        or FLOOR
        ld (hl),a
        push hl
        ld hl,XJAR
        ld a,3
        call SAY
        ld a,3
        call RNDN
        pop hl
        or a
        ld de,MJAR
        jp nz,MSG
        push hl
        call ANYITEM
        pop hl
        call DROP
        ld de,MJAR2
        jp MSG

; Le joueur est en HL.
MOVETO: ld (PPOS),hl
        ld a,l
        and 31
        ld (PX),a
ROWOF:  ld a,h                  ; rangee de la case HL
        sub MAP/256
        ld h,a
        ld a,l
        and 0E0H
        or h
        rlca
        rlca
        rlca
        ld (PY),a
        ret

; Un piege. A : la sorte de case.
SPRUNG: cp SHOWN
        jr nc,.seen
        add a,3
        ld b,a
        ld a,(hl)
        and 0F0H
        or b
        ld (hl),a
        ld a,b
.seen:  sub SHOWN
        jr z,.pit
        dec a
        jr z,.spikes
        ld hl,(CIRE)            ; courant d'air : un tiers de la cire s'en va
        ld d,h
        ld e,l
        srl d
        rr e
        srl d
        rr e
        or a
        sbc hl,de
        ld (CIRE),hl
        ld hl,XWIND
        ld a,5
        call SAY
        ld de,MWIND
        jp MSG
.spikes: ld a,(DEPTH)
        srl a
        add a,4
        call RNDN
        inc a
        inc a
        ld (NUMB),a
        ld c,1
        call HURT
        ld hl,XHURT
        ld a,6
        call SAY
        ld de,MSPIKES
        jp MSG
.pit:   ld a,3
        call RNDN
        inc a
        ld c,2
        call HURT
        ld a,1
        ld (NEXT),a
        ld hl,XFALL
        ld a,9
        call SAY
        ld de,MPIT
        jp MSG

; Le joueur perd A points de vie. C : a cause de quoi, pour la fin.
HURT:   ld b,a
        ld a,(LIFE)
        sub b
        jr c,.dead
        jr z,.dead
        ld (LIFE),a
        ret
.dead:  xor a
        ld (LIFE),a
        ld a,c
        ld (KILLER),a
        ld a,1
        ld (DEAD),a
        ret

; Espace : descendre si on est sur l'escalier, sinon lancer un couteau.
ACTION: ld hl,(PPOS)
        ld a,(hl)
        and 15
        cp STAIRS
        jr nz,THROW
        ld a,1
        ld (NEXT),a
        ld hl,XDOWN
        ld a,9
        jp SAY

THROW:  ld a,(JETS)
        or a
        ld de,MNOJET
        jp z,FRESH
        dec a
        ld (JETS),a
        ld a,1
        ld (SPENT),a
        ld hl,XTHROW
        ld a,4
        call SAY
        ld hl,(PPOS)
        ld (KNIFE),hl
        ld b,6
.fly:   push bc
        ld a,(FACE)
        call DELTA
        ld hl,(KNIFE)
        add hl,de
        ld a,(hl)
        bit 6,a
        jr nz,.hit
        and 15
        cp FLOOR
        jr c,.wall
        ld (KNIFE),hl
        call PICTURE
        pop bc
        djnz .fly
        push bc
.wall:  pop bc
        cp JAR
        call z,SMASH
        ld hl,(KNIFE)
        ld de,0
        ld (KNIFE),de
.land:  ld de,(PPOS)            ; aux pieds du joueur : il le garde
        ld a,h
        cp d
        jr nz,.floor
        ld a,l
        cp e
        jr nz,.floor
        ld hl,JETS
        inc (hl)
        ret
.floor: ld b,KNIVES
        ld c,1
        jp DROP
.hit:   pop bc
        ld de,(KNIFE)
        push de
        ld de,0
        ld (KNIFE),de
        call WHOSAT
        ld a,4
        call RNDN
        add a,2
        ld b,a
        ld a,(JUGGLER)
        add a,b
        call WOUND
        pop hl                  ; il tombe devant, ou se brise une fois sur quatre
        call RND
        cp 64
        ret c
        jr .land

; Frapper la bete de la case HL.
STRIKE: call WHOSAT
        ld a,1
        ld (SPENT),a
        ld a,(FACE)
        add a,5
        ld (PMOVE),a
        call RND
        cp 230
        jr nc,.miss
        ld a,(EDGE)             ; 1 + arme/2 + niveau/2 + force + hasard
        add a,4
        call RNDN
        ld b,a
        ld a,(EDGE)
        srl a
        add a,b
        ld b,a
        ld a,(RANK)
        srl a
        add a,b
        ld b,a
        ld a,(FORCE)
        add a,b
        inc a
        jr WOUND
.miss:  ld (ix+MS),1
        ld hl,XMISS
        ld a,3
        call SAY
        ld de,MMISS
        jp MSG

; La bete IX prend A points.
WOUND:  ld (NUMB),a
        ld b,a
        set 0,(ix+MF)
        ld a,(ix+MS)
        or a
        jr nz,.awake
        ld (ix+MS),1            ; surprise : le coup compte double
        ld a,b
        add a,a
        ld (NUMB),a
        ld b,a
.awake: ld a,(ix+MH)
        sub b
        jr z,.dead
        jr c,.dead
        ld (ix+MH),a
        ld hl,XHIT
        ld a,4
        call SAY
        ld de,MHIT
        jp MSG
.dead:  ld a,(ix+MT)
        cp BONES                ; l'osseux se releve une fois sur trois
        jr nz,.gone
        ld a,(ix+MC)
        or a
        jr nz,.gone
        ld (ix+MC),1
        call RND
        cp 85
        jr nc,.gone
        ld (ix+MH),6
        ld hl,XHIT
        ld a,4
        call SAY
        ld de,MRISE
        jp MSG
.gone:  ld hl,XKILL
        ld a,5
        call SAY
        ld de,MKILL
        call MSG
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        res 6,(hl)
        push hl
        ld a,(ix+MT)
        push af
        call MINFO
        pop af
        ld (ix+MT),0
        pop hl
        cp JAILER
        jr z,.key
        cp THIEF
        jr z,.loot
        push de
        ld a,4
        call RNDN
        pop de
        or a
        jr nz,.xp
        push de
        call PURSE
        call DROP
        pop de
        jr .xp
.key:   push de
        ld b,KEY
        ld c,1
        call DROP
        pop de
        jr .xp
.loot:  push de
        ld bc,(STOLEN)
        ld hl,0
        ld (STOLEN),hl
        call EARN
        pop de
.xp:    ld hl,TX
        add hl,de
        ld e,(hl)
        ld d,0
        ld hl,(XP)
        add hl,de
        ld (XP),hl
; Assez d'experience ? Quatre points de vie de plus.
        ld a,(RANK)
        cp 9
        ret z
        dec a
        add a,a
        ld hl,XPTAB
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(XP)
        or a
        sbc hl,de
        ret c
        ld hl,RANK
        inc (hl)
        ld b,4
        call TOUGHER
        ld hl,XLEVEL
        ld a,8
        call SAY
        ld de,MLEVEL
        jp MSG

; B points de vie de plus, tout de suite aussi.
TOUGHER: ld a,(LIFEMAX)
        add a,b
        cp 100
        jr c,.ok
        ld a,99
.ok:    ld (LIFEMAX),a
; B points de vie regagnes.
HEAL:   ld a,(LIFEMAX)
        ld c,a
        ld a,(LIFE)
        add a,b
        cp c
        jr c,.ok
        ld a,c
.ok:    ld (LIFE),a
        ret

; IX : la bete de la case HL. HL garde.
WHOSAT: ld ix,MONS
.l:     ld a,(ix+MT)
        or a
        jr z,.next
        ld a,(ix+MA)
        cp l
        jr nz,.next
        ld a,(ix+MA+1)
        cp h
        ret z
.next:  ld de,MSIZE
        add ix,de
        jr .l

; DE : ce qu'on sait de la sorte A.
MINFO:  dec a
        add a,a
        add a,a
        add a,a
        ld hl,MTAB
        call ADDA
        ex de,hl
        ret

; ======================================================================
; LE MONDE
; ======================================================================
WORLD:  ld hl,(TURNS)
        inc hl
        ld (TURNS),hl
        ld hl,(TURNF)
        inc hl
        ld (TURNF),hl
        ld hl,TURNC             ; la trace, de plus en plus fraiche
        inc (hl)
        call z,AGE
        ld a,(TURNC)
        ld hl,(PPOS)
        ld de,SCENT-MAP
        add hl,de
        ld (hl),a
        ld hl,(CIRE)            ; la chandelle fond
        ld a,h
        or l
        jr z,.dark
        ld a,(CIRIER)
        ld b,a
        ld a,(TURNS)
        and b
        jr nz,.kept
        dec hl
        ld (CIRE),hl
        ld a,h
        or l
        jr z,.out
        ld de,60
        sbc hl,de
        ld de,MLOW
        call z,MSG
.kept:  ld a,(MEDIC)            ; et la vie revient, avec de la lumiere
        ld b,a
        ld hl,REGEN
        ld a,(hl)
        inc a
        add a,b
        ld (hl),a
        cp 24
        jr c,.poison
        ld (hl),0
        ld b,1
        call HEAL
        jr .poison
.out:   ld de,MOUT
        call MSG
        ld hl,XWIND
        ld a,5
        call SAY
.dark:
.poison: ld hl,VENOM            ; il affaiblit, mais ne tue pas
        ld a,(hl)
        or a
        jr z,.spawn
        dec (hl)
        ld a,(LIFE)
        cp 2
        jr c,.spawn
        dec a
        ld (LIFE),a
.spawn: ld a,(TURNS)            ; de temps en temps, une bete arrive
        and 63
        ret nz
        call NEWBEAST
        ret c
        ld (ix+MS),1
        ret

; Les traces vieillissent, tous les 128 tours.
AGE:    ld (hl),127
        ld hl,SCENT
        ld bc,8002H             ; 384 fois deux octets
.l:     ld a,(hl)
        sub 128
        jr nc,.ok
        xor a
.ok:    ld (hl),a
        inc hl
        bit 0,l
        jr nz,.l
        TICK
        djnz .l
        dec c
        jr nz,.l
        ret

; Combien de betes en vue ? Une nouvelle arrete la marche.
COUNTSEE: ld ix,MONS
        ld bc,MONN*256
.l:     ld a,(ix+MT)
        or a
        jr z,.next
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        bit 4,(hl)
        jr z,.next
        inc c
.next:  ld de,MSIZE
        add ix,de
        djnz .l
        ld hl,SEENM
        ld a,(hl)
        ld (hl),c
        cp c
        ret nc
        ld a,255
        ld (NEEDUP),a
        ld a,c
        ld hl,XALERT
        ld a,2
        jp SAY

; ======================================================================
; LES BETES
; ======================================================================
MONSTERS: ld ix,MONS
        ld b,MONN
.l:     push bc
        TICK
        ld a,(ix+MT)
        or a
        jr z,.next
        call MINFO
        ld hl,TV
        add hl,de
        ld a,(hl)
        ld (PACE),a
        call BEAST
        ld a,(PACE)             ; une vive marche deux fois, ou marche et frappe
        and 2
        jr z,.next
        ld a,(ix+MT)
        or a
        jr z,.next
        ld a,(ix+MV)
        dec a
        cp 4
        call c,BEAST
.next:  pop bc
        ld de,MSIZE
        add ix,de
        ld a,(DEAD)
        or a
        ret nz
        djnz .l
        ret

BEAST:  ld a,(ix+MS)
        or a
        jr nz,.up
        ld l,(ix+MA)            ; elle dort : le joueur la reveille parfois
        ld h,(ix+MA+1)
        bit 4,(hl)
        ret z
        ld a,(ix+MT)
        cp ARMOR                ; l'armure n'attend que d'etre frolee
        jr nz,.stir
        call NEXTTO
        ret nc
        jr .wake
.stir:  call RND
        cp 45
        ret nc
.wake:  ld (ix+MS),1
        ret
.up:    ld a,(PACE)
        rra
        jr nc,.go
        ld a,(ix+MF)            ; une lente : un tour sur deux
        xor 80H
        ld (ix+MF),a
        ret m
.go:    ld a,(ix+MS)
        cp 2
        jr z,.flee
        call NEXTTO
        jp c,BITE
        ld a,(PACE)
        and 4
        jr z,.hunt
        call RND
        rra
        jr nc,.hunt
.any:   call RND                ; un pas au hasard
        and 3
        jp TRYSTEP
.hunt:  call TOWARD
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        bit 4,(hl)              ; elle le voit s'il la voit
        jr z,.smell
        ld a,(DIR1)
        call TRYSTEP
        ret c
        ld a,(DIR2)
        cp 4
        jr nc,.smell
        call TRYSTEP
        ret c
.smell: call SMELL
        cp 4
        jp c,TRYSTEP
        call RND
        cp 64
        jr c,.any
        ret
.flee:  ld a,(ix+MT)
        cp THIEF
        jr z,.run
        dec (ix+MC)
        jr nz,.run
        ld (ix+MS),1
.run:   call TOWARD
        ld a,(DIR1)
        xor 1
        call TRYSTEP
        ret c
        ld a,(DIR2)
        cp 4
        jr nc,.side
        xor 1
        call TRYSTEP
        ret c
.side:  call RND
        and 3
        call TRYSTEP
        ret c
        ld a,(ix+MT)            ; acculee, elle mord
        cp THIEF
        ret z
        call NEXTTO
        ret nc
        jp BITE

; Retenue si le joueur est a cote ; A : de quel cote.
NEXTTO: ld hl,(PPOS)
        ld e,(ix+MA)
        ld d,(ix+MA+1)
        or a
        sbc hl,de
        ld b,0
        ld de,DELTAS
.l:     ld a,(de)
        inc de
        cp l
        ld a,(de)
        inc de
        jr nz,.no
        cp h
        jr z,.yes
.no:    inc b
        bit 2,b
        jr z,.l
        or a
        ret
.yes:   ld a,b
        scf
        ret

; DIR1 et DIR2 : vers le joueur, le plus grand ecart d'abord ; 255 s'il n'y a
; pas d'ecart dans l'autre sens.
TOWARD: ld e,(ix+MA)
        ld d,(ix+MA+1)
        ld a,e
        and 31
        ld b,a
        ld a,(PX)
        sub b
        ld bc,0                 ; B cote, C distance
        jr nc,.right
        neg
        inc b
.right: ld c,a
        ld a,d
        sub MAP/256
        ld d,a
        ld a,e
        and 0E0H
        or d
        rlca
        rlca
        rlca
        ld e,a
        ld a,(PY)
        sub e
        ld d,2
        jr nc,.down
        neg
        inc d
.down:  ld e,a                  ; D cote, E distance
        cp c
        jr c,.wide
        ld a,b                  ; le plus haut d'abord
        ld b,d
        ld d,a
        ld a,c
        ld c,e
        ld e,a
.wide:  ld a,b
        ld (DIR1),a
        ld a,e
        or a
        ld a,d
        jr nz,.two
        ld a,255
.two:   ld (DIR2),a
        ret

; La trace la plus fraiche autour, plus fraiche qu'ici. A : le cote, ou 255.
SMELL:  ld l,(ix+MA)
        ld h,(ix+MA+1)
        ld bc,SCENT-MAP
        add hl,bc
        ld c,(hl)               ; a battre
        ld b,255
        inc hl
        ld a,(hl)
        cp c
        jr c,.a
        jr z,.a
        ld bc,0
        ld c,a
.a:     dec hl
        dec hl
        ld a,(hl)
        cp c
        jr c,.b
        jr z,.b
        ld b,1
        ld c,a
.b:     ld de,33
        add hl,de
        ld a,(hl)
        cp c
        jr c,.c
        jr z,.c
        ld b,2
        ld c,a
.c:     ld de,-64
        add hl,de
        ld a,(hl)
        cp c
        jr c,.d
        jr z,.d
        ld b,3
.d:     ld a,b
        ret

; La bete IX va du cote A si elle le peut : retenue.
TRYSTEP: ld c,a
        call DELTA
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        push hl
        add hl,de
        ld a,(hl)
        bit 6,a
        jr nz,.no
        and 15
        cp FLOOR
        jr c,.no
        ld de,(PPOS)
        ld a,l
        cp e
        jr nz,.yes
        ld a,h
        cp d
        jr z,.no
.yes:   set 6,(hl)
        ld (ix+MA),l
        ld (ix+MA+1),h
        pop hl
        res 6,(hl)
        inc c
        ld (ix+MV),c
        scf
        ret
.no:    pop hl
        or a
        ret

; Elle frappe du cote A.
BITE:   add a,5
        ld (ix+MV),a
        ld a,(ix+MT)
        call MINFO
        ld hl,TA
        add hl,de
        ld b,(hl)
        ld a,(COAT)             ; chaque degre de cotte detourne un coup sur 13
        add a,a
        add a,a
        ld c,a
        add a,a
        add a,a
        add a,c
        ld c,a
        ld a,b
        sub c
        ld b,a
        call RND
        cp b
        jr c,.hit
        ld hl,XMISS
        ld a,3
        call SAY
        ld de,MMISSED
        jp MSG
.hit:   ld a,1
        ld (PHIT),a
        push de
        ld hl,XHURT
        ld a,6
        call SAY
        pop hl
        ld a,(ix+MT)
        cp WISP
        jr z,.wisp
        inc hl
        ld b,(hl)               ; le coup : mini + hasard
        inc hl
        ld a,(hl)
        call RNDN
        add a,b
        ld b,a
        ld a,(LEVEL)            ; au plus facile, un quart de moins
        or a
        ld a,b
        jr nz,.full
        srl a
        srl a
        ld c,a
        ld a,b
        sub c
.full:  ld (NUMB),a
        ld c,(ix+MT)
        set 7,c
        call HURT
        ld de,MBITTEN
        call MSG
        ld a,(ix+MT)
        cp SPIDER
        jr z,.venom
        cp SLUG
        jr z,.slime
        cp THIEF
        ret nz
        ld (ix+MS),2            ; il prend les ecus et file
        call RND
        and 7
        ld b,0
        rlca
        rlca
        rlca
        rlca
        add a,10H
        ld c,a                  ; de 10 a 80
        call SPEND
        ld hl,(STOLEN)
        ld a,l
        add a,c
        daa
        ld l,a
        ld a,h
        adc a,b
        daa
        ld h,a
        ld (STOLEN),hl
        ld de,MSTOLEN
        jp MSG
.venom: ld a,5
        ld (VENOM),a
        ld de,MVENOM
        jp MSG
.slime: ld hl,COAT
        ld a,(hl)
        or a
        ret z
        call RND
        cp 80
        ret nc
        dec (hl)
        ld de,MSLIME
        jp MSG
.wisp:  ld hl,(CIRE)            ; il boit la flamme et disparait
        ld de,120
        or a
        sbc hl,de
        jr nc,.left
        ld hl,0
.left:  ld (CIRE),hl
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        res 6,(hl)
        ld de,MWISP
        call MSG
        ld (ix+MT),0
        ret

; ======================================================================
; LUMIERE
; ======================================================================
; Marque les cases eclairees. La chandelle porte a trois cases, puis deux,
; puis une ; elle ne traverse que les cases claires : voir RAYS. Une salle a
; torches se voit tout entiere.
LIGHT:  ld hl,MAP
        ld b,96
.wipe:
        REPT 8
        res 4,(hl)
        inc hl
        ENDR
        TICK
        djnz .wipe
        ld hl,(CIRE)
        ld a,h
        or l
        ld b,8                  ; cases autour, sans compter celle du joueur
        jr z,.far
        ld b,20
        ld de,120
        or a
        sbc hl,de
        jr c,.far
        ld b,36
.far:   ld a,b
        ld (REACH),a
        ld hl,(PPOS)
        ld a,(hl)
        or 90H
        ld (hl),a
        ld a,1
        ld (CLEARV),a           ; d'ici, on voit
        ld hl,RAYS
        ld de,CLEARV+1
        ld a,(REACH)
        ld b,a
.ray:   push bc
        ld c,(hl)               ; ecart
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)               ; la case d'ou vient la lumiere
        inc hl
        push hl
        ld hl,CLEARV
        call ADDA
        ld a,(hl)
        or a
        jr z,.black
        ld hl,(PPOS)
        add hl,bc
        ld a,(hl)
        or 90H
        ld (hl),a
        and 15
        cp TRAP
        jr c,.plain
        cp SHOWN
        jr nc,.open
        ld a,e                  ; dans les huit premieres seulement
        sub CLEARV&255
        cp 9
        jr nc,.open
        call RND
        cp 50
        jr nc,.open
        ld a,(hl)               ; vu !
        add a,3
        ld (hl),a
        jr .open
.plain: cp DOOR
        jr z,.shut
        cp FLOOR
        jr nc,.open
        cp GRATE
        jr z,.open
        cp JAR
        jr z,.open
.shut:  xor a
        jr .black
.open:  ld a,1
.black: ld (de),a
        inc de
        pop hl
        pop bc
        TICK
        djnz .ray
; Dans une salle a torches ?
        ld iy,ROOMS
        ld b,9
.room:  bit 0,(iy+RF)
        jr z,.next
        ld a,(PX)
        inc a
        cp (iy+RX0)
        jr c,.next
        dec a
        dec a
        jp m,.inx
        cp (iy+RX1)
        jr z,.inx
        jr nc,.next
.inx:   ld a,(PY)
        inc a
        cp (iy+RY0)
        jr c,.next
        dec a
        dec a
        jp m,.torch
        cp (iy+RY1)
        jr z,.torch
        jr c,.torch
.next:  ld de,RSIZE
        add iy,de
        djnz .room
        ret
.torch: ld b,(iy+RX0)           ; toute la salle, murs compris
        ld c,(iy+RY0)
        dec b
        dec c
        call CELL
        ld a,(iy+RY1)
        sub (iy+RY0)
        add a,3
        ld c,a
.row:   ld a,(iy+RX1)
        sub (iy+RX0)
        add a,3
        ld b,a
        push hl
.cell:  ld a,(hl)
        or 90H
        ld (hl),a
        inc hl
        djnz .cell
        TICK
        pop hl
        ld de,32
        add hl,de
        dec c
        jr nz,.row
        ret

; HL : la case de colonne B, de rangee C.
CELL:   ld a,c
        rrca
        rrca
        rrca
        ld l,a
        and 1FH
        add a,MAP/256
        ld h,a
        ld a,l
        and 0E0H
        add a,b
        ld l,a
        ret

; DE : l'ecart d'un pas du cote A.
DELTA:  push hl
        add a,a
        ld hl,DELTAS
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ret

ADDA:   add a,l
        ld l,a
        ret nc
        inc h
        ret

; ======================================================================
; CHERCHER UN CHEMIN
; ======================================================================
; Le premier pas, 1 a 4, vers le but le plus proche ; 0 s'il n'y en a pas ; 5
; si on y est. A : 0 explorer (objet, case jamais vue, jarre, grille quand on a
; la clef), 1 l'escalier, 2 une bete, meme hors de vue. Ne passe que par ce
; qu'on a vu.
FINDWAY: ld (GOAL),a
        ld hl,WAYS
        ld b,96
        xor a
.wipe:
        REPT 8
        ld (hl),a
        inc hl
        ENDR
        TICK
        xor a
        djnz .wipe
        ld a,QUEUE&255
        ld (QHEAD),a
        ld hl,(PPOS)
        ld (QUEUE),hl
        ld de,WAYS-MAP
        add hl,de
        ld (hl),5
        ld a,2
        ld (QTAIL),a
.next:  ld hl,QHEAD
        ld a,(QTAIL)
        cp (hl)
        ld a,0
        ret z                   ; tout est vu : pas de but
        ld l,(hl)
        ld h,QUEUE/256
        ld e,(hl)
        inc l
        ld d,(hl)
        inc l
        ld a,l
        ld (QHEAD),a
        ex de,hl                ; HL la case
        ld de,WAYS-MAP
        push hl
        add hl,de
        ld a,(hl)
        ld (FIRST),a            ; par ou on est parti
        pop hl
        TICK
        ld a,(GOAL)
        or a
        ld a,(hl)
        jr nz,.stairs
        bit 5,a                 ; un objet, si le sac n'est pas plein
        jr z,.spread
        ld a,(BAG+10)
        or a
        jr nz,.spread
        jr .found
.stairs: and 15
        cp STAIRS
        jr z,.found
.spread: ld c,0                 ; les quatre voisines, dans l'ordre de DELTAS
        inc hl
        call .look
        dec hl
        dec hl
        call .look
        ld de,33
        add hl,de
        call .look
        ld de,.next
        push de
        ld de,-64
        add hl,de
; Une voisine, HL ; C compte les cotes. HL est rendu.
.look:  inc c
        ld a,(hl)
        or a
        jp p,.unseen
        bit 6,a
        jr z,.nobody
        ld a,(GOAL)
        cp 2
        jr z,.quarry
.nobody: ld a,(hl)
        and 15
        cp FLOOR
        jr c,.solid
        cp SHOWN+1              ; les pieux et les courants d'air : s'il le faut
        jr c,.safe
        ld a,(BRAVE)
        dec a
        jr z,.safe
        ld a,2                  ; un piege barre peut-etre la route
        ld (BRAVE),a
        jr .no
.safe:
        ld de,WAYS-MAP
        ex de,hl
        add hl,de
        ld a,(hl)
        or a
        jr nz,.back
        ld a,(FIRST)
        cp 5
        jr nz,.on
        ld a,c
.on:    ld (hl),a
        ld hl,QTAIL
        ld a,(hl)
        inc (hl)
        inc (hl)
        ld l,a
        ld h,QUEUE/256
        ld (hl),e
        inc l
        ld (hl),d
.back:  ex de,hl
.no:
        TICK
        ret
.unseen: ld a,(GOAL)
        or a
        jr nz,.no
.quarry: pop hl                 ; ne plus revenir a la recherche
.found: ld a,(FIRST)
        ret
.solid: ld d,a
        ld a,(GOAL)
        or a
        jr nz,.no
        ld a,d
        cp JAR
        jr z,.push
        cp GRATE
        jr nz,.no
        ld a,(HASKEY)
        or a
        jr z,.no
.push:  pop hl
        ld a,(FIRST)
        cp 5
        ret nz
        ld a,c                  ; on est devant : la pousser
        ret

; ======================================================================
; LA MACHINE JOUE
; ======================================================================
; Pour la demonstration et les essais. Rend une action, comme CHOOSE.
ROBOT:  xor a
        ld (BRAVE),a
        ld a,(LIFEMAX)          ; mal en point ?
        ld b,a
        ld a,(LIFE)
        ld c,a
        add a,a
        add a,c
        jr c,.strong
        cp b
        jr nc,.strong
        ld a,BREAD
        call HAVE
        ret c
        ld a,FLASK
.cure:  push af
        call KNOWNFX            ; une fiole de guerison connue
        jr nc,.nocure
        or a
        jr nz,.nocure
        pop af
        push af
        call HAVE
        jr c,.drink
.nocure: pop af
        inc a
        cp FLASK+6
        jr nz,.cure
        ld a,(SEENM)
        or a
        jr z,.strong
        ld a,BELL
        call HAVE
        ret c
        call MYSTERY            ; perdu pour perdu
        ret c
        ld a,(DEPTH)
        cp FLOORS
        jr z,.strong
        ld a,ROPE
        call HAVE
        ret c
        jr .strong
.drink: inc sp
        inc sp
        ret
.strong: ld a,(SEENM)
        or a
        jr z,.quiet
        ld ix,MONS              ; quelqu'un a cote : frapper
        ld b,MONN
.l:     push bc
        ld a,(ix+MT)
        or a
        call nz,NEXTTO
        pop bc
        jr nc,.next
        xor 1                   ; NEXTTO part de la bete
        inc a
        ret
.next:  ld de,MSIZE
        add ix,de
        djnz .l
        ld a,(JETS)
        or a
        jr z,.quiet
        ld ix,MONS              ; en ligne et en vue : lancer
        ld b,MONN
.m:     push bc
        ld a,(ix+MT)
        or a
        jr z,.far
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        bit 4,(hl)
        jr z,.far
        ld a,(ix+MS)            ; seulement si elle vient
        or a
        jr z,.far
        call TOWARD
        ld a,(DIR2)
        inc a
        jr nz,.far
        pop bc
        ld a,(DIR1)
        xor 1
        ld (FACE),a
        call DELTA              ; pas contre un pilier
        ld hl,(PPOS)
        add hl,de
        ld a,(hl)
        and 15
        cp PILLAR
        jr z,.quiet
        ld a,5
        ret
.far:   pop bc
        ld de,MSIZE
        add ix,de
        djnz .m
.quiet: ld hl,(CIRE)
        ld de,60
        or a
        sbc hl,de
        jr nc,.lit
        ld a,CANDLE
        call HAVE
        ret c
.lit:   ld a,(SEENM)
        or a
        jr nz,.walk
        ld a,(BAG+10)           ; le sac est plein : il faut y puiser
        or a
        jr nz,.taste
        ld a,(LIFEMAX)
        ld b,a
        ld a,(LIFE)
        add a,a
        cp b
        jr nc,.fit
        ld hl,(CIRE)            ; souffler un peu
        ld a,h
        or a
        jr z,.fit
        ld a,6
        ret
.fit:   ld a,(LIFE)
        inc a
        cp b
        jr c,.walk
.taste: call MYSTERY
        ret c
        ld a,(BAG+10)
        or a
        jr z,.walk
        cp ROPE                 ; la corde ne sert pas partout
        ld a,13
        ret nz
        dec a
        ret
.walk:  ld a,(TURNF+1)          ; trop longtemps ici : l'escalier
        cp 3
        jr c,.look
        ld a,(STSEEN)
        or a
        jr nz,.leave
.look:  xor a
        call FINDWAY
        cp 5
        jr z,.leave             ; un objet qu'on ne peut pas prendre
        or a
        ret nz
        ld a,(BRAVE)
        sub 2
        jr nz,.leave            ; aucun piege en travers, ou deja brave
        inc a
        ld (BRAVE),a
        jr .look
.leave: ld a,1
        call FINDWAY
        or a
        ret nz                  ; 5 : on est dessus, descendre
        ld a,2                  ; rien d'autre a faire : chasser
        call FINDWAY
        or a
        ret nz
        call RND
        and 3
        inc a
        ret

; Retenue si le sac contient A ; A : comment s'en servir.
HAVE:   ld c,a
        ld hl,BAG
        ld b,8
.l:     ld a,(hl)
        cp c
        jr z,.yes
        inc hl
        inc hl
        inc b
        ld a,b
        cp 14
        jr nz,.l
        or a
        ret
.yes:   ld a,b
        scf
        ret

; De meme, une fiole inconnue.
MYSTERY: ld a,FLASK
.l:     push af
        call KNOWNFX
        jr c,.no
        pop af
        push af
        call HAVE
        jr c,.yes
.no:    pop af
        inc a
        cp FLASK+6
        jr nz,.l
        or a
        ret
.yes:   inc sp
        inc sp
        ret

; Retenue si l'effet de la fiole A est connu ; A : lequel.
KNOWNFX: sub FLASK
        ld hl,KNOWN
        call ADDA
        ld a,(hl)
        or a
        ret z
        ld de,FXS-KNOWN
        add hl,de
        ld a,(hl)
        scf
        ret

; ======================================================================
; OBJETS
; ======================================================================
; Pose l'objet B, de valeur C, en HL ou juste a cote. HL garde.
DROP:   ld a,(hl)
        bit 5,a
        jr z,.here
        push hl
        xor a
.l:     push af
        push hl
        call DELTA
        add hl,de
        ld a,(hl)
        and 2FH
        cp FLOOR
        jr c,.no
        cp STAIRS
        jr c,.yes
.no:    pop hl
        pop af
        inc a
        cp 4
        jr nz,.l
        pop hl
        ret                     ; aucune place : perdu
.yes:   pop de
        pop de
        call .here
        pop hl
        ret
.here:  ld iy,ITEMS
        ld de,ISIZE
        ld a,ITEMN
        push bc
        ld b,a
.free:  ld a,(iy+IA+1)
        or a
        jr z,.put
        add iy,de
        djnz .free
        pop bc
        ret
.put:   pop bc
        ld (iy+IA),l
        ld (iy+IA+1),h
        ld (iy+IK),b
        ld (iy+IV),c
        set 5,(hl)
        ret

; IY : l'objet de la case HL. Il y en a un.
ITEMAT: ld iy,ITEMS
        ld de,ISIZE
.l:     ld a,(iy+IA)
        cp l
        jr nz,.next
        ld a,(iy+IA+1)
        cp h
        ret z
.next:  add iy,de
        jr .l

; Le joueur est sur un objet.
PICKUP: call ITEMAT
        ld a,(iy+IK)
        ld (THING),a
        cp CANDLE
        jr nc,.bag
        ld c,(iy+IV)
        dec a
        jr z,.coins
        dec a
        jr z,.key
        dec a
        jr z,.blade
        dec a
        jr z,.mail
        ld hl,JETS              ; des couteaux, neuf au plus
        ld a,(hl)
        add a,c
        cp 10
        jr c,.few
        ld a,9
.few:   ld (hl),a
        ld de,MKNIVES
        jr .take
.coins: ld h,0                  ; valeur x 10
        ld l,c
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        call EARN
        ld a,(iy+IV)
        ld (NUMB),a
        ld de,MCOINS
        jr .take
.key:   ld a,1
        ld (HASKEY),a
        ld de,MKEY
        call MSG
        ld hl,XKEY
        ld a,8
        call SAY
        jr GONE
.blade: ld hl,EDGE
        ld de,MBLADE
        jr .best
.mail:  ld hl,COAT
        ld de,MMAIL
.best:  ld a,(hl)
        cp c
        jr nc,.worse
        ld (hl),c
        jr .take
.worse: ld bc,30H               ; pas mieux : quelques ecus
        call EARN
        ld de,MWORSE
        jr .take
.bag:   call STOW
        jr nc,.ok
        ld de,MFULL
        jp MSG
.ok:    ld de,MTAKE
.take:  push de
        ld hl,XITEM
        ld a,4
        call SAY
        pop de
        call MSG
GONE:   ld l,(iy+IA)
        ld h,(iy+IA+1)
        res 5,(hl)
        ld (iy+IA+1),0
        ret

; Met A dans le sac. Retenue s'il n'y a pas de place.
STOW:   ld c,a
        ld hl,BAG
        ld b,6
.same:  ld a,(hl)
        inc hl
        cp c
        jr z,.more
        inc hl
        djnz .same
        ld hl,BAG
        ld b,6
.empty: ld a,(hl)
        or a
        jr z,.put
        inc hl
        inc hl
        djnz .empty
        scf
        ret
.put:   ld (hl),c
        inc hl
        ld (hl),1
        ret
.more:  ld a,(hl)
        cp 9                    ; au-dela de neuf : perdu
        ret z
        inc (hl)
        or a
        ret

; Se servir de la place A du sac.
USE:    ld (SLOT),a
        add a,a
        ld hl,BAG
        call ADDA
        ld a,(hl)
        or a
        ret z
        ld (THING),a
        cp ROPE
        jr nz,.can
        ld a,(DEPTH)            ; au fond, pas de corde
        cp FLOORS
        ld de,MNOROPE
        jp z,FRESH
        ld a,ROPE
.can:   push af
        ld a,1
        ld (SPENT),a
        inc hl                  ; un de moins ; les suivants se serrent
        dec (hl)
        jr nz,.kept
        ld a,(SLOT)
        ld c,a
        ld a,5
        sub c
        jr z,.last
        add a,a
        ld c,a
        ld b,0
        ld d,h
        ld e,l
        dec de
        inc hl
        ldir
.last:  ld hl,BAG+10
        ld (hl),0
.kept:  ld hl,XUSE
        ld a,7
        call SAY
        pop af
        sub CANDLE
        jr z,.candle
        dec a
        jr z,.bread
        dec a
        jr z,.rope
        dec a
        jr z,.bell
        dec a
        jr .flask
.candle: ld hl,WAX
        ld (CIRE),hl
        ld de,MCANDLE
        jp MSG
.bread: ld a,(LIFEMAX)          ; le tiers de la vie, et 6
        ld b,0
.third: inc b
        sub 3
        jr nc,.third
        ld a,b
        add a,6
        ld b,a
        call HEAL
        ld de,MBREAD
        jp MSG
.rope:  ld a,1
        ld (NEXT),a
        ld hl,XDOWN
        ld a,9
        call SAY
        ld de,MROPE
        jp MSG
.bell:  ld hl,XBELL
        ld a,8
        call SAY
        ld c,2                  ; tout ce qui est en vue s'enfuit
        call .spell
        ld de,MBELL
        jp MSG
.flask: push af
        ld hl,KNOWN
        call ADDA
        ld (hl),1
        pop af
        ld hl,FXS
        call ADDA
        ld a,(hl)
        or a
        jr z,.heal
        dec a
        jr z,.force
        dec a
        jr z,.poison
        dec a
        jr z,.vision
        dec a
        jr z,.sleep
        ld hl,MAP               ; l'oubli : le plan s'efface
        ld b,192
.forget:
        REPT 4
        res 7,(hl)
        inc hl
        ENDR
        TICK
        djnz .forget
        ld de,MFORGET
        jp MSG
.heal:  ld b,2                  ; en pleine forme, elle endurcit
        ld a,(LIFEMAX)
        ld hl,LIFE
        cp (hl)
        call z,TOUGHER
        ld b,99
        call HEAL
        xor a
        ld (VENOM),a
        ld de,MHEAL
        jp MSG
.force: ld hl,FORCE
        inc (hl)
        ld de,MFORCE
        jp MSG
.poison: ld a,8
        ld (VENOM),a
        ld de,MPOISON
        jp MSG
.vision: call REVEAL
        ld de,MVISION
        jp MSG
.sleep: ld c,0
        call .spell
        ld de,MSLEEP
        jp MSG
; Toutes les betes en vue passent a l'etat C. Le geolier n'ecoute rien.
.spell: ld ix,MONS
        ld b,MONN
.beast: ld a,(ix+MT)
        or a
        jr z,.next
        cp JAILER
        jr z,.next
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        bit 4,(hl)
        jr z,.next
        ld (ix+MS),c
        ld a,(ix+MT)
        cp BONES
        jr z,.next
        ld (ix+MC),12
.next:  ld de,MSIZE
        add ix,de
        djnz .beast
        ret

; Tout le plan : ce qui est creuse, et ce qui l'entoure.
REVEAL: ld hl,MAP+33
.l:     ld a,(hl)
        and 15
        cp GRATE
        jr c,.no
        push hl
        ld de,-33
        add hl,de
        ld de,30
        ld b,3
.three: set 7,(hl)
        inc hl
        set 7,(hl)
        inc hl
        set 7,(hl)
        add hl,de
        djnz .three
        pop hl
.no:    inc hl
        TICK
        ld a,h
        cp MAP/256+2
        jr nz,.l
        ld a,l
        cp 0DFH
        jr nz,.l
        ret

; Un oublie est delivre : la grille HL s'ouvre sur lui.
FREE:   ld a,1
        ld (SPENT),a
        ld (hl),90H+DOOR
        ld a,(FACE)
        push hl
        call DELTA
        pop hl
        add hl,de
        ld (hl),90H+TUNNEL
        xor a
        ld (HASKEY),a
        ld hl,FREED
        inc (hl)
        ld bc,250H
        call EARN
        ld a,(DEPTH)
        cp FLOORS
        jr nz,.trade
        ld a,2
        ld (NEXT),a
        ret
.trade: ld hl,XFREE
        ld a,8
        call SAY
        ld a,(DEPTH)
        ld hl,TRADES-1
        call ADDA
        ld a,(hl)
        ld b,a
        ld a,(DEPTH)            ; pour la page entre deux etages
        ld hl,FREEDT-1
        call ADDA
        ld (hl),b
        inc (hl)
        ld a,b
        add a,a
        ld b,a
        ld hl,TRADET
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de
        ld a,b
        ld hl,GIFTS
        call ADDA
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,.told
        push de
        jp (hl)
.told:  pop de
        jp FRESH

GIFTS:  DW GSMITH,GMAIL,GHERBS,GWAX,GCOOK,GJUGGLE,GMAPS,GMEDIC
GSMITH: ld hl,EDGE
        inc (hl)
        ret
GMAIL:  ld hl,COAT
        ld a,(hl)
        cp 6
        ret z
        inc (hl)
        ret
GHERBS: ld hl,KNOWN             ; toutes les fioles, et une a boire
        ld b,6
.l:     ld (hl),1
        inc hl
        djnz .l
        ld a,99
        ld b,a
        jp HEAL
GWAX:   ld a,1
        ld (CIRIER),a
        ld hl,WAX
        ld (CIRE),hl
        ret
GCOOK:  ld b,8
        call TOUGHER
        ld b,99
        jp HEAL
GJUGGLE: ld a,3
        ld (JUGGLER),a
        ld a,9
        ld (JETS),a
        ret
GMAPS:  ld a,1
        ld (MAPPER),a
        jp REVEAL
GMEDIC: ld a,1
        ld (MEDIC),a
        ld b,99
        jp HEAL

; BC en decimal code, en plus ou en moins. C et B gardes.
EARN:   ld hl,GOLD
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
        ret
SPEND:  ld hl,GOLD
        ld a,(hl)
        sub c
        daa
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,0
        daa
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,0
        daa
        ld (hl),a
        ret nc
        xor a                   ; il n'y en avait pas tant
        ld (hl),a
        dec hl
        ld (hl),a
        dec hl
        ld (hl),a
        ret

; ======================================================================
; TIRER UN ETAGE
; ======================================================================
; Neuf secteurs de 10 x 8. Chacun a une salle, ou un simple carrefour. Des
; galeries les relient toutes, plus quelques-unes au hasard. Puis tout le
; reste : piliers, joueur, escalier, oublie, clef, objets, betes, pieges.
BUILD:  ld hl,(SEED)
        push hl
        ld a,(DEPTH)            ; graine de l'etage : SEED0 + 7919 x numero
        ld b,a
        ld hl,(SEED0)
        ld de,7919
.seed:  add hl,de
        djnz .seed
        ld a,h
        or l
        jr nz,.ok
        inc l
.ok:    ld (SEED),hl
.again: call TRYBUILD
        jr c,.again
        pop hl
        ld (SEED),hl
        ld a,(MAPPER)
        or a
        call nz,REVEAL
        ld hl,(PPOS)
        jp MOVETO

; Retenue si l'oublie n'a pas trouve de place : on recommence.
TRYBUILD: ld hl,MAP
        ld de,MAP+1
        ld bc,1535              ; et la trace
        ld (hl),0
        ldir
        ld hl,FLOORV            ; tout ce qui ne dure qu'un etage
        ld de,FLOORV+1
        ld bc,FLOORVE-FLOORV-1
        ld (hl),0
        ldir
        ld ix,ROOMS
        ld bc,0                 ; B colonne, C rangee du secteur
.room:  push bc
        call DIGROOM
        ld de,RSIZE
        add ix,de
        pop bc
        inc b
        ld a,b
        cp 3
        jr nz,.room
        ld b,0
        inc c
        ld a,c
        cp 3
        jr nz,.room
; Les galeries : partir d'un secteur, en joindre toujours un nouveau.
        ld a,9
        call RNDN
        ld hl,JOINED
        call ADDA
        ld (hl),1
        ld b,8
.join:  push bc
.pick:  ld a,12
        call RNDN
        call EDGEAB
        ld a,(hl)
        ex de,hl
        cp (hl)
        jr z,.pick              ; deja joints, ou aucun ne l'est
        ld (hl),1
        ld (de),a
        ld a,1
        ld (de),a
        call DIG
        pop bc
        djnz .join
        ld a,3
        call RNDN
        inc a
        ld b,a
.more:  push bc
        ld a,12
        call RNDN
        call EDGEAB
        call DIG
        pop bc
        djnz .more
; Des piliers dans les grandes salles, jamais contre un mur.
        ld ix,ROOMS
        ld b,9
.pil:   push bc
        ld a,(ix+RX1)
        sub (ix+RX0)
        cp 4
        jr c,.nopil
        ld a,(ix+RY1)
        sub (ix+RY0)
        cp 2
        jr c,.nopil
        ld c,a
        call RND
        cp 130
        jr nc,.nopil
        ld b,(ix+RX0)
        inc b
        ld a,(ix+RY0)
        inc a
        ld c,a
        call CELL
        ld (hl),PILLAR
        ld b,(ix+RX1)
        dec b
        ld c,(ix+RY1)
        dec c
        call CELL
        ld (hl),PILLAR
.nopil: ld de,RSIZE
        add ix,de
        pop bc
        djnz .pil
; Le joueur.
        call ROOMRND
        ld (HOME),a
        call FLOORCELL
        ld (PPOS),hl
; L'oublie : derriere une grille, dans le rocher.
        ld b,120
.niche: push bc
        call ROOMRND
        call NICHE
        pop bc
        jr c,.found
        djnz .niche
        scf
        ret
.found: ld a,(DEPTH)
        cp FLOORS
        jr z,.deep
; L'escalier, de preference loin ; la clef.
        ld b,12
.stair: push bc
        call ROOMRND
        pop bc
        ld c,a
        ld a,(HOME)
        sub c
        jr z,.stair
        jr nc,.pos
        neg
.pos:   dec b
        jr z,.near
        jp m,.near
        cp 1
        jr z,.stair
        cp 3
        jr z,.stair
.near:  call FLOORCELL
        ld (hl),STAIRS
        ld b,KEY
        ld c,1
        call SCATTER
        jr .goods
.deep:  call NEWCELL            ; au fond, le geolier a la clef
        ld ix,MONS
        ld (ix+MT),JAILER
        ld (ix+MA),l
        ld (ix+MA+1),h
        set 6,(hl)
        ld (ix+MH),90
.goods: ld b,CANDLE
        call SCATTER
        ld b,BREAD
        call SCATTER
        ld a,3
        call RNDN
        add a,3
        ld b,a
.purse: push bc
        call PURSE
        call SCATTER
        pop bc
        djnz .purse
        ld a,2
        call RNDN
        add a,2
        ld b,a
.any:   push bc
        call ANYITEM
        call SCATTER
        pop bc
        djnz .any
        ld a,3                  ; une arme ou une cotte
        call RNDN
        ld b,a
        ld a,(DEPTH)
        add a,b
        ld c,a
        ld b,MAIL
        call RND
        rra
        jr c,.mail
        dec b
        inc c
.mail:  srl c
        ld a,c
        or a
        jr nz,.some
        inc c
.some:  call SCATTER
        ld a,3
        call RNDN
        add a,2
        ld b,a
.jar:   push bc
        call NEWCELL
        ld (hl),JAR
        pop bc
        djnz .jar
        ld a,(DEPTH)            ; les pieges
        srl a
        inc a
        ld b,a
.trap:  push bc
        call NEWCELL
        ld a,3
        call RNDN
        add a,TRAP
        cp TRAP
        jr nz,.set
        ld a,(DEPTH)            ; pas de trappe au fond
        cp FLOORS
        ld a,TRAP
        jr nz,.set
        inc a
.set:   ld (hl),a
        pop bc
        djnz .trap
        ld a,(LEVEL)            ; les betes
        ld b,a
        ld a,3
        call RNDN
        add a,b
        ld b,a
        ld a,(DEPTH)
        srl a
        add a,b
        add a,3
        ld b,a
.beast: push bc
        call NEWBEAST
        pop bc
        djnz .beast
        or a
        ret

; L'objet B, de valeur C, quelque part.
SCATTER: call NEWCELL
        jp DROP

; La salle IX du secteur (B, C).
DIGROOM: ld a,b                 ; coin du secteur : 1 + 10 x colonne, 8 x rangee
        add a,a
        ld e,a
        add a,a
        add a,a
        add a,e
        inc a
        ld d,a
        ld a,c
        add a,a
        add a,a
        add a,a
        ld e,a
        ld a,(DEPTH)            ; un carrefour ? jamais aux deux premiers etages
        cp 3
        jr c,.room
        ld a,(CROSSN)
        cp 2
        jr z,.room
        call RND
        cp 40
        jr nc,.room
        ld hl,CROSSN
        inc (hl)
        ld a,5
        call RNDN
        add a,d
        add a,2
        ld (ix+RX0),a
        ld (ix+RX1),a
        ld b,a
        ld a,3
        call RNDN
        add a,e
        add a,2
        ld (ix+RY0),a
        ld (ix+RY1),a
        ld c,a
        ld (ix+RF),2
        call CELL
        ld (hl),TUNNEL
        ret
.room:  ld a,5                  ; largeur 3 a 7
        call RNDN
        add a,3
        ld b,a
        ld a,4                  ; hauteur 2 a 5
        call RNDN
        add a,2
        ld c,a
        ld a,8
        sub b
        call RNDN
        add a,d
        inc a
        ld (ix+RX0),a
        add a,b
        dec a
        ld (ix+RX1),a
        ld a,6
        sub c
        call RNDN
        add a,e
        inc a
        ld (ix+RY0),a
        add a,c
        dec a
        ld (ix+RY1),a
        ld a,11                 ; plus on descend, moins il y a de torches
        call RNDN
        ld l,a
        ld a,(DEPTH)
        cp l
        jr z,.torch
        jr nc,.dim
.torch: ld (ix+RF),1
.dim:   push bc
        ld b,(ix+RX0)
        ld c,(ix+RY0)
        dec b
        dec c
        call CELL               ; d'abord un bloc de mur
        pop bc
        push bc
        inc b
        inc b
        inc c
        inc c
        ld a,WALL
        push hl
        call FILL
        pop hl
        ld de,33
        add hl,de
        pop bc
        ld a,FLOOR
; Remplit de A le rectangle HL, B colonnes, C rangees.
FILL:   ld de,32
.row:   push bc
        push hl
.l:     ld (hl),a
        inc hl
        djnz .l
        pop hl
        add hl,de
        pop bc
        dec c
        jr nz,.row
        ret

; La galerie A, 0 a 11 : HL et DE montrent si ses deux bouts sont joints, IX et
; IY leurs salles, EDGEN vaut A.
EDGEAB: ld (EDGEN),a
        ld hl,EDGES
        call ADDA
        ld b,(hl)
        ld c,1                  ; six galeries en largeur, six en hauteur
        ld a,(EDGEN)
        cp 6
        jr c,.wide
        ld c,3
.wide:  ld a,b
        call .room
        push ix
        push hl
        ld a,b
        add a,c
        call .room
        push ix
        pop iy
        ex de,hl
        pop hl
        pop ix
        ret
.room:  ld ix,ROOMS
        push bc
        ld b,a
        ld de,RSIZE
        inc b
        jr .in
.l:     add ix,de
.in:    djnz .l
        pop bc
        ld hl,JOINED
        jp ADDA

EDGES:  DB 0,1,3,4,6,7, 0,1,2,3,4,5

; Creuse de la salle IX a la salle IY.
DIG:    ld a,(EDGEN)
        cp 6
        jr nc,.tall
        call .rows
        ld c,a
        ld b,(ix+RX1)
        bit 1,(ix+RF)
        jr nz,.a
        inc b
.a:     call CELL
        push hl
        push iy
        ex (sp),ix              ; l'autre salle, pour .rows
        call .rows
        pop ix
        sub c
        ld (CROSS),a
        ld a,(iy+RX0)
        bit 1,(iy+RF)
        jr nz,.b
        dec a
.b:     sub b
        dec a
        ld hl,1
        ld de,32
        jr .go
.tall:  call .cols
        ld b,a
        ld c,(ix+RY1)
        bit 1,(ix+RF)
        jr nz,.c
        inc c
.c:     call CELL
        push hl
        push iy
        ex (sp),ix
        call .cols
        pop ix
        sub b
        ld (CROSS),a
        ld a,(iy+RY0)
        bit 1,(iy+RF)
        jr nz,.d
        dec a
.d:     sub c
        dec a
        ld hl,32
        ld de,1
; A cases entre les deux portes, HL le pas en avant, DE le pas de cote.
.go:    ld (AHEAD),hl
        ld (ASIDE),de
        ld c,a
        call RNDN
        inc a
        ld b,a
        ld a,c
        sub b
        ld c,a                  ; B cases, le coude, puis C cases
        pop hl
        call .door
        ld de,(AHEAD)
        call .run
        ld a,(CROSS)
        or a
        jr z,.straight
        ld de,(ASIDE)
        jp p,.plus
        neg
        push hl
        ld hl,0
        or a
        sbc hl,de
        ex de,hl
        pop hl
.plus:  ld b,a
        call .run
.straight: ld de,(AHEAD)
        ld b,c
        inc b
        dec b
        call nz,.run
        add hl,de
.door:  ld a,(hl)
        cp WALL
        ret nz
        ld (hl),DOOR
        ret
.run:   add hl,de
        ld a,(hl)
        or a
        jr nz,.kept
        ld (hl),TUNNEL
.kept:  djnz .run
        ret
.rows:  ld a,(ix+RY1)           ; une rangee de la salle IX
        sub (ix+RY0)
        inc a
        call RNDN
        add a,(ix+RY0)
        ret
.cols:  ld a,(ix+RX1)
        sub (ix+RX0)
        inc a
        call RNDN
        add a,(ix+RX0)
        ret

; Une vraie salle au hasard : A, IX.
ROOMRND: ld a,9
        call RNDN
        ld c,a
        ld ix,ROOMS
        ld de,RSIZE
        ld b,a
        inc b
        jr .in
.l:     add ix,de
.in:    djnz .l
        bit 1,(ix+RF)
        jr nz,ROOMRND
        ld a,c
        ret

; HL : une case libre de la salle IX. Elle en a toujours une.
FLOORCELL: call DIG__cols
        ld b,a
        call DIG__rows
        ld c,a
        call CELL
        ld a,(hl)
        cp FLOOR
        jr nz,FLOORCELL
        ret

; HL : une case libre, hors de la salle de depart et de la vue. BC garde.
NEWCELL: push bc
.again: call ROOMRND
        ld b,a
        ld a,(HOME)
        cp b
        jr z,.again
        ld b,12
.try:   push bc
        call DIG__cols
        ld b,a
        call DIG__rows
        ld c,a
        call CELL
        pop bc
        ld a,(hl)
        and 7FH
        cp FLOOR
        jr z,.ok
        djnz .try
        jr .again
.ok:    pop bc
        ret

; Essaie une niche dans un mur de la salle IX. Retenue si c'est fait.
NICHE:  ld a,4
        call RNDN
        ld (FACE),a
        cp 2
        jr nc,.tall
        push af
        call DIG__rows
        ld c,a
        pop af
        ld b,(ix+RX1)
        inc b
        or a
        jr z,.at
        ld b,(ix+RX0)
        dec b
        jr .at
.tall:  push af
        call DIG__cols
        ld b,a
        pop af
        ld c,(ix+RY1)
        inc c
        cp 2
        jr z,.at
        ld c,(ix+RY0)
        dec c
.at:    call CELL
        ld a,(hl)
        cp WALL
        jr nz,.no
        ex de,hl
        ld a,(FACE)             ; devant : le sol
        xor 1
        call .side
        cp FLOOR
        jr nz,.no
        ld a,(FACE)
        call .side
        or a
        jr nz,.no
        ld a,h                  ; dans le plan, bord exclu
        cp MAP/256
        jr nz,.in
        ld a,l
        cp 32
        jr c,.no
.in:    ld a,h
        cp MAP/256+2
        jr c,.low
        ld a,l
        cp 0E0H
        jr nc,.no
.low:   ld a,l
        and 31
        jr z,.no
        cp 31
        jr z,.no
        push de
        ex de,hl
        xor a                   ; autour de lui, ni galerie ni salle
.l:     push af
        call .side
        cp GRATE
        jr nc,.bad
        pop af
        inc a
        cp 4
        jr nz,.l
        ex de,hl
        ld (hl),LOST
        pop hl
        ld (hl),GRATE
        xor a
        ld (FACE),a
        scf
        ret
.bad:   pop af
        pop de
.no:    or a
        ret
; HL et A : la case du cote A de DE.
.side:  push de
        call DELTA
        ex de,hl
        pop de
        add hl,de
        ld a,(hl)
        ret

; Une bourse : B, C.
PURSE:  ld a,(DEPTH)
        ld b,a
        inc a
        inc a
        call RNDN
        add a,b
        ld c,0
.ten:   sub 10
        jr c,.unit
        ld b,a
        ld a,c
        add a,16
        ld c,a
        ld a,b
        jr .ten
.unit:  add a,10
        add a,c
        ld c,a
        ld b,COINS
        ret

; Un objet au hasard : B, C. HL garde.
ANYITEM: push hl
        call RND
        and 15
        ld hl,GOODS
        call ADDA
        ld b,(hl)
        pop hl
        ld c,1
        ld a,b
        cp COINS
        jr z,PURSE
        cp KNIVES
        jr z,.few
        cp FLASK
        ret nz
        ld a,6
        call RNDN
        add a,FLASK
        ld b,a
        ret
.few:   ld a,3
        call RNDN
        inc a
        ld c,a
        ret
GOODS:  DB COINS,COINS,COINS,COINS,KNIVES,KNIVES,CANDLE,CANDLE
        DB BREAD,ROPE,BELL,FLASK,FLASK,FLASK,FLASK,FLASK

; Une bete de l'etage, endormie : IX. Retenue s'il n'y a plus de place.
NEWBEAST: ld ix,MONS
        ld de,MSIZE
        ld b,MONN
.free:  ld a,(ix+MT)
        or a
        jr z,.slot
        add ix,de
        djnz .free
        scf
        ret
.slot:  ld a,10
        call RNDN
        inc a
        ld c,a
        call MINFO
        ld hl,TF
        add hl,de
        ld a,(DEPTH)
        cp (hl)
        jr c,.slot
        inc hl
        ld b,a
        ld a,(hl)
        cp b
        jr c,.slot
        ld a,(de)
        ld b,a
        push ix
.cell:  call NEWCELL            ; change IX
        bit 4,(hl)
        jr nz,.cell
        pop ix
        set 6,(hl)
        ld (ix+MA),l
        ld (ix+MA+1),h
        ld (ix+MH),b
        ld (ix+MT),c
        xor a
        ld (ix+MS),a
        ld (ix+MV),a
        ld (ix+MC),a
        ld (ix+MF),a
        ret

; ======================================================================
; DESSIN
; ======================================================================
; Une image : la vue, puis deux rangees du plan, la chandelle, le son. Dure
; TICKS passages, davantage si elle est chargee.
PICTURE: exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call READKEYS
        call RENDER
        call DRAWBEASTS
        call DRAWHERO
        call BLIT
        ld a,(FRAME)
        rlca
        and 6
        call MINIROW
        ld a,(FRAME)
        rlca
        and 6
        inc a
        call MINIROW
        call DRAWCANDLE
        ld a,(LIFEMAX)          ; en danger, VIE clignote
        ld b,a
        ld a,(LIFE)
        add a,a
        add a,a
        cp b
        ld hl,VIDEO+9
        ld de,TLIFE
        jr nc,.well
        ld a,(FRAME)
        and 8
        jr z,.well
        ld de,TBLANK
.well:  call PUTSW
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call RND                ; le hasard depend du temps que met le joueur
        call IDLE
        jp DEMOKEY

; Les 13 x 9 cases autour du joueur, dans VBUF.
RENDER: ld a,(PY)
        sub 4
        ld (ROWY),a
        ld de,VBUF
        ld b,9
.row:   push bc
        ld hl,MAP
        ld c,100                ; hors du plan : tout est noir
        ld a,(ROWY)
        cp 24
        jr nc,.go
        ld c,a
        ld b,0
        call CELL
        ld a,(PX)
        sub 6
        ld c,a
        jr nc,.plus
        dec h                   ; colonne negative
.plus:  add a,l
        ld l,a
        jr nc,.go
        inc h
.go:    ld b,13
.cell:  push bc
        ld a,c
        cp 32
        jr nc,.dark
        ld a,(hl)
        or a
        jp p,.dark
        push hl
        bit 5,a
        jr nz,.item
        add a,a
        add a,a
        add a,a
        ld l,a
.got:   ld h,TILES/256
.copy:  ldi
        ldi
        ldi
        ldi
        ld a,e
        add a,60
        ld e,a
        ldi
        ldi
        ldi
        ldi
        res 6,e
        TICK
        pop hl
        pop bc
        inc hl
        inc c
        djnz .cell
        ld hl,76
        add hl,de
        ex de,hl
        ld hl,ROWY
        inc (hl)
        pop bc
        djnz .row
        ret
.dark:  push hl
        ld l,FLOOR*8            ; un sol qu'on n'eclaire plus : noir
        jr .got
.item:  push de
        call ITEMAT
        ld a,(iy+IK)
        cp FLASK
        jr c,.kind
        ld a,FLASK
.kind:  add a,a
        add a,a
        add a,a
        ld hl,ITEMP-8
        call ADDA
        pop de
        jr .copy

; Les betes eclairees. Entre deux tours, a mi-chemin de leur case, ou penchees
; vers le joueur qu'elles frappent.
DRAWBEASTS: ld ix,MONS
        ld b,MONN
.l:     push bc
        ld a,(ix+MT)
        or a
        jr z,.next
        ld l,(ix+MA)
        ld h,(ix+MA+1)
        bit 4,(hl)
        jr z,.next
        call SPOT
        jr nc,.next
        ld a,(HALF)
        or a
        jr z,.still
        ld a,(ix+MV)
        call LEAN
.still: ld a,(HALF)
        and (ix+MF)
        rra
        ld hl,IMPACT
        jr c,.draw
        ld a,(ix+MT)            ; seize octets par bete : deux poses
        dec a
        add a,a
        ld b,a
        ld a,(ix+MS)
        or a
        jr z,.pose              ; endormie, elle ne bouge pas
        ld a,(FRAME)
        rrca
        rrca
        rrca
        and 1
.pose:  add a,b
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,BEASTP
        add hl,bc
.draw:  call STAMP
.next:
        TICK
        ld de,MSIZE
        add ix,de
        pop bc
        djnz .l
        ret

; Le joueur, au milieu ; et le couteau qui vole.
DRAWHERO: ld hl,(KNIFE)
        ld a,h
        or l
        jr z,.nofly
        call SPOT
        jr nc,.nofly
        ld hl,FLYH
        ld a,(FACE)
        cp 2
        jr c,.fly
        ld hl,FLYV
.fly:   call STAMP
.nofly: ld de,VBUF+536
        ld a,(HALF)
        or a
        ld b,0
        jr z,.still
        ld a,(PMOVE)
        call LEAN
        ld b,8
.still: ld a,(PHIT)
        ld c,a
        ld a,(HALF)
        and c
        ld hl,IMPACT
        jr nz,STAMP
        ld a,(PMOVE)
        or a
        jr nz,.step
        ld b,a
.step:  ld a,(SIDE)
        add a,a
        add a,a
        add a,a
        add a,a
        add a,b
        ld hl,HEROP
        call ADDA
; Pose le dessin HL en DE.
STAMP:  ldi
        ldi
        ldi
        ldi
        ld a,e
        add a,60
        ld e,a
        jr nc,.ok
        inc d
.ok:    ldi
        ldi
        ldi
        ldi
        ret

; DE : la place de la case HL dans VBUF. Retenue si elle y est.
SPOT:   ld a,l
        and 31
        ld b,a
        ld a,(PX)
        sub 6
        ld c,a
        ld a,b
        sub c
        cp 13
        ret nc
        add a,a
        add a,a
        ld e,a
        ld a,h
        sub MAP/256
        ld h,a
        ld a,l
        and 0E0H
        or h
        rlca
        rlca
        rlca
        ld b,a
        ld a,(PY)
        sub 4
        ld c,a
        ld a,b
        sub c
        cp 9
        ret nc
        rra                     ; rangee x 128 ; la retenue etait mise
        and 7
        ld d,a
        ld a,b
        sub c
        rrca
        and 80H
        add a,e
        ld e,a
        ld a,d
        add a,VBUF/256
        ld d,a
        scf
        ret

; Decale DE d'une demi-case. A : 1 a 4, elle vient de marcher, il lui reste
; donc une demi-case ; 5 a 8, elle frappe de ce cote.
LEAN:   or a
        ret z
        dec a
        add a,a
        ld hl,HALVES
        call ADDA
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        add hl,de
        ex de,hl
        ret

; La vue : 44 caracteres sur 14 rangees, au milieu de VBUF. Quand le joueur
; marche, elle glisse d'une demi-case avec lui.
BLIT:   ld de,VBUF+132
        ld a,(HALF)
        or a
        jr z,.still
        ld a,(PMOVE)
        cp 5
        call c,LEAN
.still: ex de,hl
        ld de,VIDEO+64
        ld a,14
.row:   push af
        REPT 22
        ldi
        ENDR
        TICK
        REPT 22
        ldi
        ENDR
        ld bc,20
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        STIR
        TICK
        pop af
        dec a
        jr nz,.row
        ret

; La rangee A du plan, 0 a 7 : une case par point.
MINIROW: push ix
        ld (ROWM),a
        ld b,a
        ld ix,MAP
        ld hl,VIDEO+64+48
        or a
        jr z,.top
.down:  ld de,96
        add ix,de
        ld de,64
        add hl,de
        djnz .down
.top:   push hl
        ld b,16
.char:  ld c,0
        ld a,(ix+65)
        and 8FH
        cp GRATE+80H
        rl c
        ld a,(ix+64)
        and 8FH
        cp GRATE+80H
        rl c
        ld a,(ix+33)
        and 8FH
        cp GRATE+80H
        rl c
        ld a,(ix+32)
        and 8FH
        cp GRATE+80H
        rl c
        ld a,(ix+1)
        and 8FH
        cp GRATE+80H
        rl c
        ld a,(ix+0)
        and 8FH
        cp GRATE+80H
        rl c
        ld a,c
        xor 0BFH
        ld (hl),a
        inc hl
        inc ix
        inc ix
        TICK
        djnz .char
        pop hl
        ld de,(PX)              ; E colonne, D rangee : le joueur clignote
        ld a,(FRAME)
        and 8
        call .dot
        ld de,(STX)             ; l'escalier aussi, moins vite, s'il est vu
        ld a,(STSEEN)
        or a
        jr z,.done
        ld a,(FRAME)
        and 16
        call .dot
.done:  pop ix
        ret
.dot:   ld c,a
        push hl
        ld a,(ROWM)             ; dans cette rangee ?
        ld b,a
        add a,a
        add a,b
        ld b,a
        ld a,d
        sub b
        cp 3
        jr nc,.not
        add a,a                 ; le point : 2 x ligne + parite
        ld b,a
        ld a,e
        and 1
        add a,b
        ld b,a
        ld a,e
        srl a
        call ADDA
        inc b
        ld a,1
        jr .in
.shift: add a,a
.in:    djnz .shift
        inc c
        dec c
        jr z,.off
        or (hl)
        ld (hl),a
        pop hl
        ret
.off:   cpl
        and (hl)
        ld (hl),a
.not:   pop hl
        ret

; La chandelle : sept rangees, un bougeoir, la cire qui reste, la flamme.
DRAWCANDLE: ld a,(FRAME)
        and 3
        ret nz
        ld hl,(CIRE)            ; hauteur : une ligne pour 28 tours
        ld de,28
        ld b,0
        ld a,h
        or l
        jr z,.dead
.div:   inc b
        or a
        sbc hl,de
        jr z,.lit
        jr nc,.div
.lit:   ld a,b
.dead:  ld (TALL),a
        ld hl,LINES             ; 21 lignes de 4 points, de haut en bas
        ld b,21
.l:     push bc
        ld a,(TALL)
        ld c,a
        ld a,b                  ; B : 21 en haut, 1 en bas
        cp 4
        ld a,0FH
        jr c,.put               ; le bougeoir
        ld a,b
        sub 4
        cp c
        ld a,0FH                ; la cire
        jr c,.put
        ld a,c
        or a
        jr z,.put               ; eteinte
        ld a,b
        sub 4
        sub c                   ; 0 a 3 au-dessus de la cire : la flamme
        cp 4
        jr nc,.none
        ld de,FLAMES
        add a,e
        ld e,a
        jr nc,.fl
        inc d
.fl:    ld a,(FRAME)
        and 8
        jr z,.one
        ld a,e
        add a,4
        ld e,a
        jr nc,.one
        inc d
.one:   ld a,(de)
        jr .put
.none:  xor a
.put:   ld (hl),a
        inc hl
        TICK
        pop bc
        djnz .l
        ld hl,LINES             ; trois lignes font deux caracteres
        ld de,VIDEO+64+45
        ld b,7
.row:   push bc
        ld c,0
        ld b,3
        push hl
.left:  ld a,(hl)               ; points de gauche : bits 3 et 2
        inc hl
        rrca
        rrca
        and 3
        call .add
        djnz .left
        ld a,c
        rrca
        rrca
        or 80H
        ld (de),a
        inc de
        pop hl
        ld c,0
        ld b,3
.right: ld a,(hl)
        inc hl
        and 3
        call .add
        djnz .right
        ld a,c
        rrca
        rrca
        or 80H
        ld (de),a
        ld a,e
        add a,63
        ld e,a
        jr nc,.nc
        inc d
.nc:
        TICK
        pop bc
        djnz .row
        ret
; Ajoute a C, par le haut, les points de A : bit 1 a gauche, bit 0 a droite.
.add:   srl c
        srl c
        rra
        jr nc,.nr
        set 7,c
.nr:    rra
        ret nc
        set 6,c
        ret
FLAMES: DB 6,15,6,4, 6,15,6,2

SCREEN: ld hl,VIDEO
CLEAR:  ld d,h
        ld e,l
        inc de
        ld bc,1023
        ld (hl),80H
        ldir
        ret

; Ce qui ne change pas a l'ecran, pour un etage.
FRAMEWORK: ld ix,PANELS
        call WORDS
        ld hl,VIDEO+6
        ld a,(DEPTH)
        add a,'0'
        ld (hl),a
        ld hl,VIDEO+15
        ld (hl),'/'
        ld hl,VIDEO+7*64+44     ; les bords du bougeoir
        ld (hl),0AAH
        ld hl,VIDEO+7*64+47
        ld (hl),95H
        ret

; Les nombres du haut, et le sac.
HUD:    ld hl,VIDEO+13
        ld a,(LIFE)
        call PUT2
        ld hl,VIDEO+16
        ld a,(LIFEMAX)
        call PUT2
        ld a,(RANK)
        ld hl,VIDEO+27
        call .one
        ld a,(EDGE)
        ld hl,VIDEO+35
        call .one
        ld a,(COAT)
        ld hl,VIDEO+44
        call .one
        ld a,(JETS)
        ld hl,VIDEO+51
        call .one
        ld hl,VIDEO+58
        ld de,GOLD+2
        call PUT6
        ld a,(HASKEY)
        or a
        ld de,TKEY
        jr nz,.key
        ld de,TBLANK4
.key:   ld hl,VIDEO+8*64+44
        call PUTSW
        ld a,(STSEEN)           ; ou est l'escalier, s'il est vu
        or a
        call z,SEEKST
HUDBAG: ld hl,VIDEO+9*64+45
        ld de,BAG
        ld bc,601H              ; C le numero
.slot:  push bc
        push hl
        ld a,(de)
        or a
        jr z,.empty
        ld a,c
        add a,'0'
        ld (hl),a
        inc hl
        ld a,(CURSOR)
        cp c
        ld (hl),' '
        jr nz,.name
        ld (hl),'>'
.name:  inc hl
        ld a,(de)
        push de
        call THINGNAME
        pop de
.empty: pop bc                  ; des blancs jusqu'au bout
        push bc
        ld a,c
        add a,18
        ld c,a
.pad:   ld a,l
        cp c
        jr z,.full
        ld (hl),' '
        inc hl
        jr .pad
.full:  inc de
        ld a,(de)
        dec de
        ld b,a
        ld a,(de)
        or a
        ld (hl),' '
        jr z,.next
        ld a,b
        cp 2
        jr c,.next
        add a,'0'
        ld (hl),a
.next:
        TICK
        inc de
        inc de
        pop hl
        ld bc,64
        add hl,bc
        pop bc
        inc c
        djnz .slot
        ret
HUD__one: add a,'0'
        ld (hl),a
        ret

; L'escalier vient-il d'etre vu ?
SEEKST: ld hl,MAP
        ld bc,8002H             ; 384 fois deux cases
.l:     ld a,(hl)
        and 8FH
        cp STAIRS+80H
        jr z,.here
        inc hl
        ld a,(hl)
        and 8FH
        cp STAIRS+80H
        jr z,.here
        inc hl
        TICK
        djnz .l
        dec c
        jr nz,.l
        ret
.here:  ld a,1
        ld (STSEEN),a
        ld a,l
        and 31
        ld (STX),a
        ld a,(PY)
        push af
        call ROWOF
        ld (STX+1),a
        pop af
        ld (PY),a
        ret

; ======================================================================
; TEXTES
; ======================================================================
; Message DE, en bas. Un code y met : 1 la bete IX, 2 NUMB, 3 l'objet THING, 4
; NUMB en decimal code et un zero, 5 l'arme, 6 la cotte. IX, IY, HL et BC
; gardes. Au premier d'un tour, la ligne s'efface ; les autres suivent.
FRESH:  xor a
        ld (MNEW),a
MSG:    push hl
        push bc
        ld a,(MNEW)
        or a
        call z,WIPEMSG
        ld a,1
        ld (MNEW),a
        ld hl,MBUF
.c:     ld a,(de)
        inc de
        or a
        jr z,.end
        cp 7
        jr nc,.plain
        push de
        call .code
        pop de
        jr .c
.plain: call COPYS__put
        jr .c
.end:   ld (hl),a
        ld a,l
        sub MBUF&255
        ld b,a
        ld a,(MCOL)
        add a,b
        cp 65
        call nc,WIPEMSG         ; plus de place : on efface
        ld a,(MCOL)
        ld hl,VIDEO+15*64
        ld c,a
        call ADDA
        ld a,c
        add a,b
        inc a
        ld (MCOL),a
        xor a
        ld (MAGE),a
        ld de,MBUF
        call PUTSW
        pop bc
        pop hl
        ret
.code:  dec a
        jr z,.beast
        dec a
        jr z,.num
        dec a
        jr z,.thing
        dec a
        jr z,.gold
        dec a
        jr z,.blade
        ld a,(COAT)
        ld de,MAILS
        jp NTH
.blade: ld a,(EDGE)
        ld de,BLADES
        jp NTH
.beast: ld a,(ix+MT)
        ld de,NAMES
        jp NTH
.thing: ld a,(THING)
        jr THINGNAME
.num:   ld a,(NUMB)
        cp 10
        jp nc,PUT2
        add a,'0'
        ld (hl),a
        inc hl
        ret
.gold:  ld a,(NUMB)
        rrca
        rrca
        rrca
        rrca
        and 15
        jr z,.unit
        add a,'0'
        ld (hl),a
        inc hl
.unit:  ld a,(NUMB)
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        ld (hl),'0'
        inc hl
        ret

; Le nom de l'objet A, en HL, qui avance. Une fiole inconnue n'a que sa
; couleur.
THINGNAME: sub CANDLE-1
        ld de,THINGS
        cp FLASK-CANDLE+1
        jr c,NTH
        sub FLASK-CANDLE+1
        push bc
        ld c,a
        ld de,TFLASK
        call COPYS
        push hl
        ld a,c
        add a,FLASK
        call KNOWNFX
        pop hl
        ld de,EFFECTS
        jr c,.known
        ld a,c
        ld de,COLOURS
.known: pop bc
        inc a
; Le nom numero A de la liste DE, a partir de 1.
NTH:    push bc
        ld b,a
.l:     dec b
        jr z,.found
.skip:  ld a,(de)
        inc de
        or a
        jr nz,.skip
        jr .l
.found: pop bc
; Ecrit le texte DE en HL ; HL avance, DE passe au suivant.
PUTSW:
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

WIPEMSG: push bc
        push hl
        ld hl,VIDEO+15*64
        ld b,64
.l:     ld (hl),' '
        inc hl
        djnz .l
        xor a
        ld (MCOL),a
        pop hl
        pop bc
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

; Nombre A sur deux chiffres. BC garde.
PUT2:   ld (hl),'0'
.tens:  sub 10
        jr c,.unit
        inc (hl)
        jr .tens
.unit:  add a,'0'+10
        inc hl
        ld (hl),a
        inc hl
        ret

; Nombre DE, cinq chiffres.
PUT5:   ex de,hl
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
        ret
.digit: ld a,'0'-1
.sub:   inc a
        add hl,bc
        jr c,.sub
        sbc hl,bc
        ld (de),a
        inc de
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

; Les nombres de 0 a B-1, melanges, en HL.
SHUFFLE: ld c,0
        push hl
        push bc
.fill:  ld (hl),c
        inc hl
        inc c
        djnz .fill
        pop bc
        pop hl
.l:     ld a,b                  ; le dernier prend la place d'un autre
        call RNDN
        ld e,a
        ld d,0
        push hl
        push hl
        add hl,de
        ex de,hl
        pop hl
        ld a,b
        dec a
        call ADDA
        ld c,(hl)
        ld a,(de)
        ld (hl),a
        ld a,c
        ld (de),a
        pop hl
        djnz .l
        ret

; Les ecus de la partie font-ils un record ? Pas ceux de la demonstration.
RECORD: ld a,(DEMO)
        or a
        ret nz
        ld hl,GOLD+2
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
.better: ld hl,GOLD
        ld de,BEST
COPY3:  ld bc,3
        ldir
        ret

; ======================================================================
; PAGES
; ======================================================================
; Avant un etage : la liste de ceux qu'on a vus, et des oublies delivres.
CARD:   call SCREEN
        ld b,1
        ld de,TNUMBER
        call CENTRE
        ld hl,VIDEO+64+38
        ld de,(SEED0)
        call PUT5
        ld de,FLOORT
        ld hl,VIDEO+3*64+12
        ld bc,901H              ; C l'etage
.l:     push bc
        push hl
        ld a,c
        add a,'0'
        ld (hl),a
        inc hl
        inc hl
        inc hl
        ld a,(DEPTH)
        cp c
        jr c,.later
        call COPYS
        jr .freed
.later: push hl
        ld b,8
.dots:  ld (hl),'.'
        inc hl
        inc hl
        djnz .dots
        pop hl
.skip:  ld a,(de)
        inc de
        or a
        jr nz,.skip
.freed: pop hl
        push hl
        ld a,c
        push de
        ld de,FREEDT-1
        add a,e
        ld e,a
        jr nc,.nc
        inc d
.nc:    ld a,(de)               ; le metier de l'oublie, plus un ; 0 : reste la
        or a
        jr z,.none
        ld de,32
        add hl,de
        ld de,TRADEN
        call NTH
.none:  pop de
        pop hl
        ld a,(DEPTH)
        cp c
        push hl
        jr nz,.nohere
        dec hl
        dec hl
        dec hl
        ld (hl),'='
        inc hl
        ld (hl),'>'
.nohere: pop hl
        ld bc,64
        add hl,bc
        pop bc
        inc c
        djnz .l
        ld a,(DEPTH)            ; un conseil par etage
        ld de,HINTS
        ld b,a
        call .nth
        ld b,14
        call CENTRE
        call BUILD
        ld hl,JCARD
        jp PLAYALL
.nth:   dec b
        ret z
.n:     ld a,(de)
        inc de
        or a
        jr nz,.n
        jr .nth

; Perdu : une grille tombe sur l'ecran.
OVER:   ld a,(DEMO)
        or a
        jp nz,.demo
        call RECORD
        call HUD
        ld hl,XDEATH
        ld a,10
        call SAY
        ld b,24
.last:  push bc
        call PICTURE
        pop bc
        djnz .last
        call QUIET
        ld hl,VIDEO             ; des barreaux, rangee par rangee
        ld b,16
.row:   push bc
        push hl
        ld b,8
.bar:   ld (hl),0AAH
        inc hl
        ld (hl),95H
        inc hl
        ld (hl),80H
        inc hl
        ld (hl),80H
        inc hl
        ld (hl),80H
        inc hl
        ld (hl),80H
        inc hl
        ld (hl),80H
        inc hl
        ld (hl),80H
        inc hl
        djnz .bar
        exx
        ld de,60*1024/FS
        ld c,3
        exx
        ld a,TICKS/4
        call PAUSEB
        call QUIET
        ld a,TICKS/2
        call PAUSEB
        pop hl
        ld de,64
        add hl,de
        pop bc
        djnz .row
        ld hl,VIDEO+4*64        ; deux traverses, et le texte entre elles
        call .beam
        ld hl,VIDEO+12*64
        call .beam
        ld hl,VIDEO+5*64
        ld de,VIDEO+5*64+1
        ld bc,447
        ld (hl),' '
        ldir
        ld hl,MBUF
        ld de,TKEEP
        call COPYS
        ld (hl),0
        ld a,(DEPTH)
        add a,'0'
        ld (MBUF+8),a
        ld b,6
        ld de,MBUF
        call CENTRE
        ld hl,MBUF              ; par la faute de qui
        ld de,TBY
        call COPYS
        ld a,(KILLER)
        ld de,TSPIKES
        cp 1
        jr z,.who
        ld de,TFALL
        cp 2
        jr z,.who
        and 7FH
        ld de,NAMES
        call NTH
        jr .end
.who:   call COPYS
.end:   ld (hl),0
        ld b,8
        ld de,MBUF
        call CENTRE
        call TALLY
        ld b,10
        call CENTRE
        ld hl,JOVER
        call PLAYALL
        call ANYWAIT
        jp TITLE
.demo:  ld a,20
        call FREEZE
        ld hl,(SEED1)
        ld (SEED0),hl
        jp TITLE
.beam:  ld b,64
.b:     ld (hl),0B3H
        inc hl
        djnz .b
        ret

; DE : "OUBLIES DELIVRES : n    ECUS : n"
TALLY:  ld hl,MBUF
        ld de,TTALLY
        call COPYS
        ld (hl),0
        ld a,(FREED)
        add a,'0'
        ld (MBUF+19),a
        ld hl,MBUF+31
        ld de,GOLD+2
        call PUT6
        ld de,MBUF
        ret

; Le dernier oublie est libre : l'aube.
FINALE: call RECORD
        ld hl,XFREE
        ld a,10
        call SAY
        ld b,30
.last:  push bc
        call PICTURE
        pop bc
        djnz .last
        call SCREEN
        ld de,TWIN
        ld b,0
        call CENTRE
        ld b,2
        call CENTRE
        ld b,3
        call CENTRE
        call TALLY
        ld b,5
        call CENTRE
        ld hl,VIDEO+12*64       ; l'herbe
        ld b,64
.grass: ld (hl),8FH
        inc hl
        djnz .grass
        ld hl,SUN
        ld de,VIDEO+7*64+44
        ld a,5
.sun:   ld bc,16
        ldir
        ex de,hl
        ld bc,48
        add hl,bc
        ex de,hl
        dec a
        jr nz,.sun
        call .parade
        ld hl,JEND
.play:  ld a,(hl)
        or a
        jr z,.over
        call PLAY
        push hl
        ld hl,FRAME
        ld a,(hl)
        add a,8
        ld (hl),a
        call .parade
        pop hl
        jr .play
.over:  call ANYWAIT
        jp TITLE
; Le joueur, puis ceux qu'il a delivres, sautent de joie.
.parade: ld hl,VIDEO+9*64       ; efface, sans toucher au soleil
        ld b,3
.wipe:  push bc
        ld b,44
.w:     ld (hl),80H
        inc hl
        djnz .w
        ld de,20
        add hl,de
        pop bc
        djnz .wipe
        ld a,(FREED)
        inc a
        ld b,a
        ld c,0
.one:   push bc
        ld a,c
        add a,a
        add a,a
        ld hl,VIDEO+10*64+1
        call ADDA
        ex de,hl
        ld a,(FRAME)            ; un sur deux est en l'air
        rrca
        rrca
        rrca
        xor c
        rra
        jr nc,.down
        ld hl,-64
        add hl,de
        ex de,hl
.down:  ld a,c
        or a
        ld hl,HEROP
        jr z,.who
        ld hl,JOYP
.who:   call STAMP
        pop bc
        inc c
        djnz .one
        ret

DRAWTITLE: call SCREEN
        ld hl,LOGO
        ld de,VIDEO+128
        ld bc,192
        ldir
        ld ix,TITLEW
        call WORDS
        ld hl,VIDEO+9
        ld de,GOLD+2
        call PUT6
        ld hl,VIDEO+55
        ld de,BEST+2
        call PUT6
SHOWLEVEL: ld a,(LEVEL)
        inc a
        ld de,TLEVELS
        ld hl,VIDEO+9*64+14
        jp NTH

; Sur la page de titre, les betes gesticulent.
PARADE: ld hl,FRAME
        ld a,(hl)
        add a,8
        ld (hl),a
        and 8
        ld hl,BEASTP
        call ADDA
        ld de,VIDEO+6*64+5
        ld b,11
.l:     push bc
        push de
        call STAMP
        ld de,8
        add hl,de
        pop de
        inc de
        inc de
        inc de
        inc de
        inc de
        pop bc
        djnz .l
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

; La musique du jeu : des notes graves et espacees, une toutes les dix images.
; Quand une bete est en vue, le meme air, deux fois plus vite.
MUSIC:  ld a,(HUMON)
        or a
        ret z
        ld a,(SEENM)
        or a
        ld b,10
        jr z,.calm
        ld b,5
.calm:  ld hl,MUSN
        inc (hl)
        ld a,(hl)
        cp b
        jr c,.hold
        ld (hl),0
        ld hl,MUSI
        ld a,(hl)
        inc a
        and 63
        ld (hl),a
.hold:  ld a,(MUSN)
        inc a
        inc a
        cp b                    ; les notes sont detachees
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

; Air a deux voix, hors du jeu. HL : duree, note de la voix 1, de la voix 2.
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
        push af
        call .step
        push bc
        call .step
        ld d,b
        ld e,c
        pop bc
        pop af
        push hl
        push de
        push bc
        pop de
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

; BC : le pas de la note numero (HL). HL avance.
.step:  ld a,(hl)
        inc hl
        push hl
        ld hl,NOTES
        call ADDA
        ld c,(hl)
        inc hl
        ld b,(hl)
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
; Les objets poses.
ITEMP:
; COINS
        SEMI "........","...XX...","..X..X.."
        SEMI "...XX...",".XX..XX.",".XX..XX."
; KEY
        SEMI ".XXX....","XX.XX...","XX.XXXXX"
        SEMI "XX.XXXXX","XX.XX.X.",".XXX..X."
; BLADE
        SEMI "......XX",".....XX.","X...XX.."
        SEMI ".X.XX...","..XX....",".XX.X..."
; MAIL
        SEMI "XX.XX.XX","XXXXXXXX",".XXXXXX."
        SEMI "..XXXX..","..XXXX..","..XXXX.."
; KNIVES
        SEMI "...X....","..XX....","..XX..X."
        SEMI "..XX.XX.","..X..XX.","..X..X.."
; CANDLE
        SEMI "...X....","...XX...","........"
        SEMI "...XX...","...XX...",".XXXXXX."
; BREAD
        SEMI "........","..XXXX..",".X.X.XX."
        SEMI "XX.X.XXX","XXXXXXXX",".XXXXXX."
; ROPE
        SEMI "..XXXX..",".X....X.",".XXXXXX."
        SEMI ".X....X.",".XXXXXX.","......XX"
; BELL
        SEMI "...XX...","..XXXX..","..XXXX.."
        SEMI ".XXXXXX.","XXXXXXXX","...XX..."
; FLASK
        SEMI "...XX...","...XX...","..X..X.."
        SEMI ".X....X.",".XXXXXX.","..XXXX.."
; Les betes, deux poses chacune.
BEASTP:
; RAT1
        SEMI "........","........",".XX....."
        SEMI "XXXXXXX.",".XXXXX.X","..X.X..X"
; RAT2
        SEMI "........","........",".XX....X"
        SEMI "XXXXXXXX",".XXXXX..",".X..X..."
; BAT1
        SEMI "XX....XX","XXX..XXX",".XXXXXX."
        SEMI "..XXXX..","...XX...","........"
; BAT2
        SEMI "........","...XX...",".XXXXXX."
        SEMI "XXXXXXXX","X..XX..X","X......X"
; SPI1
        SEMI "X......X",".X.XX.X.","..XXXX.."
        SEMI "XXXXXXXX","..XXXX..","XX....XX"
; SPI2
        SEMI ".X....X.","X..XX..X",".XXXXXX."
        SEMI "..XXXX..","XXXXXXXX","X.....X."
; SLUG1
        SEMI "........","X.X.....",".XX....."
        SEMI "XXX.XX..","XXXXXXXX","XXXXXXXX"
; SLUG2
        SEMI "........",".X.X....",".XX....."
        SEMI "XXX..XX.","XXXXXXXX",".XXXXXXX"
; BON1
        SEMI "..XXXX..","..X.X.X.","..XXXX.."
        SEMI ".X.XX.X.","X..XX..X","..X..X.."
; BON2
        SEMI "..XXXX..","..X.X.X.","..XXXX.."
        SEMI "X..XX..X",".X.XX.X.",".X....X."
; WIS1
        SEMI "...X....","..XX.X..",".XXXXX.."
        SEMI ".X.X.XX.",".XXXXXX.","..XXXX.."
; WIS2
        SEMI "....X...","..X.XX..","..XXXXX."
        SEMI ".XX.X.X.",".XXXXXX.","..XXXX.."
; THI1
        SEMI "..XXXX..",".XX.X.X.",".XXXXXX."
        SEMI "..XXXXXX","..XXX.XX",".XX.XX.."
; THI2
        SEMI "..XXXX..",".XX.X.X.",".XXXXXX."
        SEMI "XXXXXX..","XX.XXX..","..XX.XX."
; GUA1
        SEMI ".XXXX..X",".X.X.X.X",".XXXXX.X"
        SEMI "XXXXXXXX",".XXXX..X",".XX.XX.X"
; GUA2
        SEMI ".XXXX.X.",".X.X.XX.",".XXXXXX."
        SEMI "XXXXXXX.",".XXXX.X.","XX...XX."
; ARM1
        SEMI ".XXXXXX.",".X....X.",".XXXXXX."
        SEMI "XX.XX.XX","XX.XX.XX",".XX..XX."
; ARM2
        SEMI ".XXXXXX.",".X.X..X.",".XXXXXX."
        SEMI "XX.XX.XX",".X.XX.X.","XX....XX"
; HEA1
        SEMI "..XX.XXX",".XXXXXXX",".X.X.XXX"
        SEMI ".XXXXX.X","XXXXXXXX",".XX.XX.X"
; HEA2
        SEMI "..XX....",".XXXXXXX",".X.X.XXX"
        SEMI ".XXXXXXX","XXXXXX.X","XX...XXX"
; JAI1
        SEMI "X.XXXX.X","XXXXXXXX",".X.XX.X."
        SEMI ".XXXXXX.","XXXXXXXX",".XXX.XX."
; JAI2
        SEMI ".XXXXXX.","XXXXXXXX","XX.XX.XX"
        SEMI ".XXXXXX.","XXXXXXXX",".XX.XXX."
; Le joueur, a droite puis a gauche.
HEROP:
; HER1
        SEMI "..XXX..X","..XXX...","...X..XX"
        SEMI ".XXXXXX.","..XXX...",".XX.XX.."
; HER2
        SEMI "..XXX...","..XXX..X","...X..XX"
        SEMI ".XXXXXX.","..XXX...","..X.X..."
; HEL1
        SEMI "X..XXX..","...XXX..","XX..X..."
        SEMI ".XXXXXX.","...XXX..","..XX.XX."
; HEL2
        SEMI "...XXX..","X..XXX..","XX..X..."
        SEMI ".XXXXXX.","...XXX..","...X.X.."
JOYP:
; JOY
        SEMI "X..XX..X","X..XX..X",".XXXXXX."
        SEMI "...XX...","..XXXX..",".XX..XX."
IMPACT:
; IMPACT
        SEMI "X..X...X",".X.X..X.","..XXXX.."
        SEMI "XXXXXXXX","..XXXX..",".X..X..X"
FLYH:
; FLYH
        SEMI "........","........",".X......"
        SEMI ".XXXXXXX",".X......","........"
FLYV:
; FLYV
        SEMI "...X....","...X....","...X...."
        SEMI "...X....","..XXX...","...X...."
LOGO:
        SEMI ".....XXXXXXXX...XXX....XXX..XXXXXXXXX...XXX.........XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX...XXXXXXXXX......","....XXXXXXXXXX..XXX....XXX..XXXXXXXXXX..XXX.........XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX......","....XXX....XXX..XXX....XXX..XXX....XXX..XXX............XXXX.....XXX............XXXX........XXXX.....XXX.........XXX............."
        SEMI "....XXX....XXX..XXX....XXX..XXX....XXX..XXX............XXXX.....XXX............XXXX........XXXX.....XXX.........XXX.............","....XXX....XXX..XXX....XXX..XXXXXXXXX...XXX............XXXX.....XXXXXXXX.......XXXX........XXXX.....XXXXXXXX.....XXXXXXXX.......","....XXX....XXX..XXX....XXX..XXX....XXX..XXX............XXXX.....XXX............XXXX........XXXX.....XXX................XXX......"
        SEMI "....XXX....XXX..XXX....XXX..XXX....XXX..XXX............XXXX.....XXX............XXXX........XXXX.....XXX................XXX......","....XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX.....XXXX........XXXX.....XXXXXXXXXX..XXXXXXXXXX......",".....XXXXXXXX....XXXXXXXX...XXXXXXXXX...XXXXXXXXXX..XXXXXXXXXX..XXXXXXXXXX.....XXXX........XXXX.....XXXXXXXXXX..XXXXXXXXX......."
; Le soleil de la fin.
SUN:
        SEMI "................................","..........XX........XX..........","..........XXX......XXX.........."
        SEMI ".XXX.......XX......XX.......XXX.","...XX......XX......XX......XX...","....XX......XX....XX......XX...."
        SEMI ".....XX.....XX....XX.....XX.....","......XX.....X....X.....XX......","XX............................XX"
        SEMI "..XX......XXXXXXXXXXXX......XX..",".......XXXXXXXXXXXXXXXXXX.......","......XXXXXXXXXXXXXXXXXXXX......"
        SEMI "XX...XXXXXXXXXXXXXXXXXXXXXX...XX","....XXXXXXXXXXXXXXXXXXXXXXXX....","....XXXXXXXXXXXXXXXXXXXXXXXX...."
; La lumiere : ecart de la case, et numero de celle qui l'eclaire. Des plus
; proches aux plus lointaines ; le joueur est le numero 0.
RAYS:
        DW -1
        DB 0
        DW -32
        DB 0
        DW 32
        DB 0
        DW 1
        DB 0
        DW -33
        DB 0
        DW 31
        DB 0
        DW -31
        DB 0
        DW 33
        DB 0
        DW -2
        DB 1
        DW -64
        DB 2
        DW 64
        DB 3
        DW 2
        DB 4
        DW -34
        DB 5
        DW 30
        DB 6
        DW -65
        DB 5
        DW 63
        DB 6
        DW -63
        DB 7
        DW 65
        DB 8
        DW -30
        DB 7
        DW 34
        DB 8
        DW -66
        DB 5
        DW 62
        DB 6
        DW -62
        DB 7
        DW 66
        DB 8
        DW -3
        DB 9
        DW -96
        DB 10
        DW 96
        DB 11
        DW 3
        DB 12
        DW -35
        DB 13
        DW 29
        DB 14
        DW -97
        DB 15
        DW 95
        DB 16
        DW -95
        DB 17
        DW 97
        DB 18
        DW -29
        DB 19
        DW 35
        DB 20
DELTAS: DW 1,-1,32,-32
; Une demi-case dans VBUF : ce qui reste a faire apres un pas, puis l'elan d'un
; coup.
HALVES: DW -2,2,-64,64, 2,-2,64,-64
LIVES0: DB 36,28,18
; Les betes : vie, coup mini, hasard, adresse sur 255, experience, allure (1
; lente, 2 vive, 4 fantasque), premier et dernier etage.
MTAB:   DB 5,1,3,175,1,0,1,4            ; rat
        DB 5,1,3,170,2,6,1,5            ; chauve-souris
        DB 9,2,4,180,4,0,2,6            ; araignee
        DB 16,3,4,180,5,1,3,7           ; limace
        DB 16,3,6,190,7,0,3,9           ; osseux
        DB 5,0,1,200,5,2,3,8            ; feu follet
        DB 14,3,4,195,7,0,4,9           ; tire-laine
        DB 24,5,7,205,12,0,5,9          ; garde maudit
        DB 36,8,9,215,18,1,6,9         ; armure vide
        DB 38,6,10,210,22,0,7,9         ; bourreau
        DB 90,7,11,220,60,0,10,10       ; geolier : pose par TRYBUILD
XPTAB:  DW 8,20,40,70,110,160,230,320

PANELS: DW VIDEO,TFLOOR
        DW VIDEO+20,TRANK
        DW VIDEO+30,TEDGE
        DW VIDEO+38,TCOAT
        DW VIDEO+47,TJETS
        DW VIDEO+53,TGOLD
        DW 0
TITLEW: DW VIDEO+4,TGOLD
        DW VIDEO+48,TBEST
        DW VIDEO+64+30,TLES
        DW VIDEO+5*64+2,TPITCH
        DW VIDEO+11*64+3,THELP1
        DW VIDEO+12*64+3,THELP2
        DW VIDEO+13*64+3,THELP3
        DW VIDEO+15*64+1,TBEGIN
        DW 0
; Les textes, codes par paires : voir TXT dans asm80.py, et COPYS.
TFLOOR: TXT "ETAGE",0
TLIFE:  TXT "VIE",0
TBLANK: TXT "   ",0
TBLANK4:TXT "    ",0
TKEY:   TXT "CLEF",0
TRANK:  TXT "NIVEAU",0
TEDGE:  TXT "ARME",0
TCOAT:  TXT "COTTE",0
TJETS:  TXT "JET",0
TGOLD:  TXT "ECUS",0
TBEST:  TXT "RECORD",0
TLES:   TXT "LES",0
TPITCH: TXT "NEUF ETAGES, NEUF PRISONNIERS OUBLIES. UNE SEULE CHANDELLE.",0
THELP1: TXT "FLECHES : MARCHER ET FRAPPER.    ENTER : OUVRIR LE SAC.",0
THELP2: TXT "ESPACE : DESCENDRE, OU LANCER UN COUTEAU.    A : ATTENDRE.",0
THELP3: TXT "E : ALLER A L'ESCALIER.    M : MUSIQUE.    BREAK : FIN.",0
TBEGIN: TXT "ESPACE POUR COMMENCER          R : ENCORE LES MEMES OUBLIETTES",0
TLEVELS:TXT "<  PRISONNIER ROBUSTE : FACILE    >",0
        TXT "<  PRISONNIER ORDINAIRE           >",0
        TXT "<  PRISONNIER AFFAIBLI : DIFFICILE >",0
TNUMBER:TXT "OUBLIETTES NUMERO 00000",0
TKEEP:  TXT "L'ETAGE   VOUS GARDE.",0
TBY:    TXT "PERDU PAR ",0
TSPIKES:TXT "LES PIEUX",0
TFALL:  TXT "UNE CHUTE",0
TTALLY: TXT "OUBLIES DELIVRES : 0    ECUS : 000000",0
TWIN:   TXT "L'AUBE, ENFIN !",0
        TXT "LE DERNIER OUBLIE ETAIT LE SEIGNEUR DU CHATEAU,",0
        TXT "ENFERME PAR SON PROPRE GEOLIER. IL VOUS DOIT LA LUMIERE.",0
FLOORT: TXT "LES CAVES",0
        TXT "LE CELLIER",0
        TXT "LES CACHOTS",0
        TXT "LA SALLE DES GARDES",0
        TXT "LE CHARNIER",0
        TXT "LA CITERNE",0
        TXT "LA SALLE AUX FERS",0
        TXT "LE PUITS SANS FOND",0
        TXT "LE FOND DES OUBLIETTES",0
HINTS:  TXT "LA CLEF EST QUELQUE PART. LA GRILLE AUSSI.",0
        TXT "UNE BETE ENDORMIE PREND UN COUP DOUBLE.",0
        TXT "SANS LUMIERE, LES BLESSURES NE SE FERMENT PLUS.",0
        TXT "TUER LE TIRE-LAINE REND LES ECUS VOLES.",0
        TXT "UNE TRAPPE FAIT MAL, MAIS ELLE DESCEND VITE.",0
        TXT "LES ARMURES VIDES NE BOUGENT QUE SI ON LES FROLE.",0
        TXT "GARDEZ UNE CLOCHE POUR LE BOURREAU.",0
        TXT "PLUS BAS, IL N'Y A PLUS D'ESCALIER.",0
        TXT "LE GEOLIER PORTE LA DERNIERE CLEF. IL N'ENTEND PAS LA CLOCHE.",0
TRADEN: TXT "LE FORGERON",0
        TXT "L'ARMURIER",0
        TXT "L'HERBORISTE",0
        TXT "LE CIRIER",0
        TXT "LA CUISINIERE",0
        TXT "LE JONGLEUR",0
        TXT "LE PORTIER",0
        TXT "LE BARBIER",0
TRADET: DW TT1,TT2,TT3,TT4,TT5,TT6,TT7,TT8
TT1:    TXT "LE FORGERON EST LIBRE ! IL AFFUTE VOTRE ARME.",0
TT2:    TXT "L'ARMURIER EST LIBRE ! IL RENFORCE VOTRE COTTE.",0
TT3:    TXT "L'HERBORISTE EST LIBRE ! ELLE VOUS APPREND LES FIOLES.",0
TT4:    TXT "LE CIRIER EST LIBRE ! VOS CHANDELLES DURERONT LE DOUBLE.",0
TT5:    TXT "LA CUISINIERE EST LIBRE ! SA SOUPE DONNE 8 POINTS DE VIE.",0
TT6:    TXT "LE JONGLEUR EST LIBRE ! IL VOUS APPREND A LANCER.",0
TT7:    TXT "LE PORTIER EST LIBRE ! IL VOUS DIRA LE PLAN DES ETAGES.",0
TT8:    TXT "LE BARBIER EST LIBRE ! VOUS GUERIREZ DEUX FOIS PLUS VITE.",0
NAMES:  TXT "LE RAT",0
        TXT "LA CHAUVE-SOURIS",0
        TXT "L'ARAIGNEE",0
        TXT "LA LIMACE",0
        TXT "L'OSSEUX",0
        TXT "LE FEU FOLLET",0
        TXT "LE TIRE-LAINE",0
        TXT "LE GARDE MAUDIT",0
        TXT "L'ARMURE VIDE",0
        TXT "LE BOURREAU",0
        TXT "LE GEOLIER",0
THINGS: TXT "CHANDELLE",0
        TXT "PAIN",0
        TXT "CORDE",0
        TXT "CLOCHE",0
TFLASK: TXT "FIOLE ",0
COLOURS:TXT "ROUGE",0
        TXT "BLEUE",0
        TXT "VERTE",0
        TXT "DOREE",0
        TXT "NOIRE",0
        TXT "LAITEUSE",0
EFFECTS:TXT "GUERISON",0
        TXT "FORCE",0
        TXT "POISON",0
        TXT "VOYANCE",0
        TXT "SOMMEIL",0
        TXT "OUBLI",0
BLADES: TXT "UN COUTEAU",0
        TXT "UNE SERPE",0
        TXT "UNE HACHE",0
        TXT "UNE EPEE",0
        TXT "UNE MASSE",0
        TXT "UNE HALLEBARDE",0
MAILS:  TXT "UN GILET DE CUIR",0
        TXT "UNE COTTE CLOUTEE",0
        TXT "UNE COTTE DE MAILLES",0
        TXT "UN PLASTRON",0
        TXT "UN HARNOIS COMPLET",0

MHIT:   TXT "VOUS TOUCHEZ ",1," : ",2,".",0
MMISS:  TXT "VOUS MANQUEZ ",1,".",0
MKILL:  TXT "VOUS TUEZ ",1," !",0
MRISE:  TXT "L'OSSEUX TOMBE... ET SE RELEVE !",0
MBITTEN:TXT 1," VOUS FRAPPE : ",2,".",0
MMISSED:TXT 1," VOUS MANQUE.",0
MLEVEL: TXT "NIVEAU DE PLUS !",0
MVENOM: TXT "LE VENIN BRULE.",0
MSLIME: TXT "VOTRE COTTE FOND !",0
MWISP:  TXT "LE FEU FOLLET BOIT VOTRE FLAMME !",0
MSTOLEN:TXT "VOS ECUS !",0
MCOINS: TXT 4," ECUS.",0
MKEY:   TXT "LA CLEF DE LA GRILLE !",0
MBLADE: TXT "VOUS PRENEZ ",5,".",0
MMAIL:  TXT "VOUS ENFILEZ ",6,".",0
MWORSE: TXT "VOUS AVEZ MIEUX : VENDU 30 ECUS.",0
MKNIVES:TXT "DE QUOI LANCER.",0
MTAKE:  TXT "DANS LE SAC : ",3,".",0
MFULL:  TXT "LE SAC EST PLEIN : ",3,".",0
MEMPTY: TXT "VOTRE SAC EST VIDE.",0
MBAG:   TXT "HAUT ET BAS : CHOISIR.   ENTER : S'EN SERVIR.   BREAK : FERMER",0
MJAR:   TXT "LA JARRE EST VIDE.",0
MJAR2:  TXT "LA JARRE CACHAIT QUELQUE CHOSE !",0
MLOCKED:TXT "UN OUBLIE, DERRIERE LA GRILLE. IL FAUT LA CLEF.",0
MSTAIRS:TXT "L'ESCALIER. ESPACE POUR DESCENDRE.",0
MNOWAY: TXT "PAS D'ESCALIER CONNU, OU PAS DE CHEMIN.",0
MNOJET: TXT "PLUS DE COUTEAU A LANCER.",0
MNOROPE:TXT "PLUS BAS, IL N'Y A RIEN.",0
MWIND:  TXT "UN COURANT D'AIR ! LA CIRE COULE.",0
MSPIKES:TXT "DES PIEUX ! ",2," POINTS DE VIE.",0
MPIT:   TXT "UNE TRAPPE ! VOUS TOMBEZ...",0
MLOW:   TXT "LA CHANDELLE VACILLE.",0
MOUT:   TXT "LA CHANDELLE S'ETEINT !",0
MCANDLE:TXT "UNE CHANDELLE NEUVE.",0
MBREAD: TXT "LE PAIN EST DUR, MAIS IL NOURRIT.",0
MROPE:  TXT "VOUS DESCENDEZ PAR LA CORDE.",0
MBELL:  TXT "LA CLOCHE SONNE : TOUT S'ENFUIT !",0
MHEAL:  TXT "VOS BLESSURES SE FERMENT.",0
MFORCE: TXT "VOS BRAS SONT PLUS FORTS !",0
MPOISON:TXT "DU POISON !",0
MVISION:TXT "VOUS VOYEZ A TRAVERS LES MURS.",0
MSLEEP: TXT "TOUT S'ENDORT AUTOUR DE VOUS.",0
MFORGET:TXT "OU ETES-VOUS ? VOUS AVEZ OUBLIE LE PLAN.",0
MDEEP:  TXT "LE GEOLIER A LA CLEF. LE DERNIER OUBLIE VOUS ATTEND.",0

PACKED:
        PAIRS
; La musique du jeu : 0 pour un silence. Air original.
SONG:   DB 30,0,0,45,0,0,0,0,36,0,0,0,34,0,0,0
        DB 30,0,0,45,0,0,48,0,45,0,0,0,0,0,0,0
        DB 40,0,0,30,0,0,0,0,48,0,0,0,45,0,0,0
        DB 36,0,0,34,0,0,28,0,30,0,0,0,0,0,0,0

; Bruitages : images, pas, bruit ; 0 a la fin.
; Un pas.
XSTEP:
        DB 1
        DW 90*1024/FS
        DB 1
        DB 0
; Manque.
XMISS:
        DB 1
        DW 900*1024/FS
        DB 3
        DB 1
        DW 600*1024/FS
        DB 3
        DB 0
; Un coup porte.
XHIT:
        DB 1
        DW 400*1024/FS
        DB 3
        DB 2
        DW 220*1024/FS
        DB 3
        DB 0
; La bete tombe.
XKILL:
        DB 1
        DW 500*1024/FS
        DB 3
        DB 1
        DW 350*1024/FS
        DB 3
        DB 2
        DW 240*1024/FS
        DB 3
        DB 3
        DW 150*1024/FS
        DB 1
        DB 0
; Le joueur est touche.
XHURT:
        DB 2
        DW 180*1024/FS
        DB 3
        DB 2
        DW 110*1024/FS
        DB 3
        DB 0
; Un objet.
XITEM:
        DB 1
        DW 700*1024/FS
        DB 0
        DB 2
        DW 1050*1024/FS
        DB 0
        DB 0
; La clef.
XKEY:
        DB 2
        DW 880*1024/FS
        DB 0
        DB 2
        DW 1100*1024/FS
        DB 0
        DB 2
        DW 1320*1024/FS
        DB 0
        DB 4
        DW 1760*1024/FS
        DB 0
        DB 0
; Une jarre se brise.
XJAR:
        DB 1
        DW 1500*1024/FS
        DB 7
        DB 1
        DW 900*1024/FS
        DB 7
        DB 2
        DW 500*1024/FS
        DB 3
        DB 0
; Le sac.
XUSE:
        DB 2
        DW 520*1024/FS
        DB 0
        DB 2
        DW 660*1024/FS
        DB 0
        DB 3
        DW 780*1024/FS
        DB 0
        DB 0
; La cloche.
XBELL:
        DB 5
        DW 1320*1024/FS
        DB 0
        DB 3
        DW 1318*1024/FS
        DB 0
        DB 5
        DW 1320*1024/FS
        DB 0
        DB 6
        DW 1316*1024/FS
        DB 0
        DB 0
; Un couteau vole.
XTHROW:
        DB 1
        DW 900*1024/FS
        DB 1
        DB 1
        DW 1100*1024/FS
        DB 1
        DB 1
        DW 1300*1024/FS
        DB 1
        DB 0
; Un courant d'air.
XWIND:
        DB 3
        DW 700*1024/FS
        DB 7
        DB 3
        DW 1000*1024/FS
        DB 7
        DB 4
        DW 600*1024/FS
        DB 7
        DB 0
; La trappe.
XFALL:
        DB 2
        DW 900*1024/FS
        DB 0
        DB 2
        DW 750*1024/FS
        DB 0
        DB 2
        DW 600*1024/FS
        DB 0
        DB 2
        DW 450*1024/FS
        DB 0
        DB 2
        DW 330*1024/FS
        DB 0
        DB 4
        DW 90*1024/FS
        DB 3
        DB 0
; L'escalier.
XDOWN:
        DB 2
        DW 520*1024/FS
        DB 1
        DB 2
        DW 440*1024/FS
        DB 1
        DB 2
        DW 390*1024/FS
        DB 1
        DB 2
        DW 330*1024/FS
        DB 1
        DB 3
        DW 260*1024/FS
        DB 1
        DB 0
; Une bete en vue.
XALERT:
        DB 1
        DW 330*1024/FS
        DB 0
        DB 1
        DW 350*1024/FS
        DB 0
        DB 0
; Un niveau de plus.
XLEVEL:
        DB 2
        DW 520*1024/FS
        DB 0
        DB 2
        DW 660*1024/FS
        DB 0
        DB 2
        DW 780*1024/FS
        DB 0
        DB 5
        DW 1040*1024/FS
        DB 0
        DB 0
; Un oublie est libre.
XFREE:
        DB 3
        DW 590*1024/FS
        DB 0
        DB 3
        DW 740*1024/FS
        DB 0
        DB 3
        DW 880*1024/FS
        DB 0
        DB 3
        DW 740*1024/FS
        DB 0
        DB 8
        DW 1175*1024/FS
        DB 0
        DB 0
; La fin.
XDEATH:
        DB 4
        DW 440*1024/FS
        DB 1
        DB 4
        DW 370*1024/FS
        DB 1
        DB 4
        DW 310*1024/FS
        DB 1
        DB 5
        DW 260*1024/FS
        DB 1
        DB 7
        DW 150*1024/FS
        DB 3
        DB 0

; Les notes : leur place dans NOTES.
N0      EQU 0
ND2     EQU 2
NG2     EQU 4
NA2     EQU 6
NAS2    EQU 8
NC3     EQU 10
ND3     EQU 12
NE3     EQU 14
NF3     EQU 16
NFS3    EQU 18
NG3     EQU 20
NA3     EQU 22
NAS3    EQU 24
NB3     EQU 26
NC4     EQU 28
NCS4    EQU 30
ND4     EQU 32
NE4     EQU 34
NF4     EQU 36
NFS4    EQU 38
NG4     EQU 40
NA4     EQU 42
NB4     EQU 44
NCS5    EQU 46
ND5     EQU 48
; Leur pas dans l'onde de PLAY.
NOTES:  DW 0
        DW 73.42*65536/12672
        DW 98.00*65536/12672
        DW 110.00*65536/12672
        DW 116.54*65536/12672
        DW 130.81*65536/12672
        DW 146.83*65536/12672
        DW 164.81*65536/12672
        DW 174.61*65536/12672
        DW 185.00*65536/12672
        DW 196.00*65536/12672
        DW 220.00*65536/12672
        DW 233.08*65536/12672
        DW 246.94*65536/12672
        DW 261.63*65536/12672
        DW 277.18*65536/12672
        DW 293.66*65536/12672
        DW 329.63*65536/12672
        DW 349.23*65536/12672
        DW 369.99*65536/12672
        DW 392.00*65536/12672
        DW 440.00*65536/12672
        DW 493.88*65536/12672
        DW 554.37*65536/12672
        DW 587.33*65536/12672
; Airs a deux voix : duree en vingtiemes, voix 1, voix 2. Tous originaux.
TUNE:
        DB 6,ND4,ND3
        DB 2,NE4,NA3
        DB 4,NF4,ND3
        DB 4,NE4,NA2
        DB 4,ND4,NAS2
        DB 4,NA3,NF3
        DB 8,NAS3,NG2
        DB 6,NG4,NE3
        DB 2,NF4,NA3
        DB 4,NE4,NC3
        DB 4,ND4,NA2
        DB 4,NCS4,NA2
        DB 4,NE4,NE3
        DB 8,NA3,NA2
        DB 6,ND4,ND3
        DB 2,NE4,NF3
        DB 4,NF4,NA3
        DB 4,NA4,NC4
        DB 4,NG4,NAS2
        DB 4,NF4,ND3
        DB 4,NE4,NG2
        DB 4,NG4,NAS3
        DB 4,NF4,ND3
        DB 4,NE4,NA2
        DB 4,ND4,NF3
        DB 2,NCS4,NA3
        DB 2,NE4,NA2
        DB 12,ND4,ND3
        DB 4,N0,ND3
        DB 0
JCARD:
        DB 3,ND4,ND3
        DB 3,N0,NA2
        DB 3,NF4,ND3
        DB 3,NE4,NA2
        DB 6,ND4,ND3
        DB 3,NA3,NF3
        DB 9,NA3,NA2
        DB 0
JOVER:
        DB 6,NA4,NF3
        DB 6,NG4,NE3
        DB 6,NF4,ND3
        DB 6,ND4,NAS2
        DB 4,NE4,NG2
        DB 4,ND4,NA2
        DB 4,NCS4,NA2
        DB 14,ND4,ND2
        DB 0
JEND:
        DB 4,ND4,ND3
        DB 2,NE4,ND3
        DB 2,NFS4,NA3
        DB 6,NA4,NFS3
        DB 2,NFS4,ND3
        DB 4,NG4,NG3
        DB 2,NA4,NB3
        DB 2,NB4,ND4
        DB 8,NA4,NFS3
        DB 4,NB4,NG3
        DB 4,NA4,ND4
        DB 4,NFS4,ND3
        DB 4,ND4,NA3
        DB 4,NE4,NA2
        DB 2,NFS4,NCS4
        DB 2,NG4,NE3
        DB 8,NE4,NA3
        DB 4,ND4,ND3
        DB 2,NE4,ND3
        DB 2,NFS4,NA3
        DB 6,NA4,NFS3
        DB 2,NB4,NG3
        DB 4,ND5,NB3
        DB 2,NCS5,NA3
        DB 2,NB4,NG3
        DB 4,NA4,ND3
        DB 4,NFS4,ND4
        DB 4,NG4,NE3
        DB 4,NE4,NA2
        DB 14,ND4,ND3
        DB 0
CODEEND:

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
FLOORV:                 ; remis a zero a chaque etage
MONS:   DS MONN*MSIZE
ITEMS:  DS ITEMN*ISIZE
ROOMS:  DS 9*RSIZE
JOINED: DS 9
CROSSN: DS 1            ; carrefours deja places
HOME:   DS 1            ; salle de depart
HASKEY: DS 1
STX:    DS 2            ; l'escalier : colonne, rangee, et s'il est vu
STSEEN: DS 1
TURNF:  DS 2            ; tours passes a cet etage
TURNC:  DS 1            ; force de la trace
SEENM:  DS 1            ; betes en vue
STOLEN: DS 2
NEXT:   DS 1            ; 1 : a l'etage suivant ; 2 : gagne
KNIFE:  DS 2            ; le couteau qui vole
TRAVEL: DS 1            ; en route pour l'escalier
CURSOR: DS 1            ; le sac est ouvert, a cette place
MAGE:   DS 1
PMOVE:  DS 1            ; comme MV
PHIT:   DS 1
HALF:   DS 1            ; image a mi-chemin
FLOORVE:
HERO:                   ; remis a zero a chaque partie
DEPTH:  DS 1
LIFE:   DS 1
LIFEMAX:DS 1
RANK:   DS 1
EDGE:   DS 1
COAT:   DS 1
FORCE:  DS 1
JETS:   DS 1
XP:     DS 2
GOLD:   DS 3
CIRE:   DS 2
CIRIER: DS 1            ; ce que les oublies ont donne
MEDIC:  DS 1
JUGGLER:DS 1
MAPPER: DS 1
FREED:  DS 1
FREEDT: DS FLOORS
BAG:    DS 12           ; six fois : quoi, combien
KNOWN:  DS 6            ; fioles connues
VENOM:  DS 1
REGEN:  DS 1
TURNS:  DS 2
DEAD:   DS 1
KILLER: DS 1
HEROE:
FXS:    DS 6            ; l'effet de chaque couleur
TRADES: DS 8            ; le metier de chaque etage
PPOS:   DS 2
PX:     DS 1
PY:     DS 1            ; juste apres PX
FACE:   DS 1
SIDE:   DS 1
ACT:    DS 1
SPENT:  DS 1            ; l'action a pris un tour
SEED0:  DS 2            ; numero des oubliettes
SEED1:  DS 2            ; celles du joueur, pendant la demonstration
SEED:   DS 2
LEVEL:  DS 1
BEST:   DS 3
LAST:   DS 3
DEMO:   DS 1
DEMOT:  DS 2
WHICH:  DS 1
WAITING:DS 2
LISTEN: DS 1
TPTR:   DS 2
SPTR:   DS 2
SCNT:   DS 1
PRIO:   DS 1
NOISE:  DS 1
HUMON:  DS 1
MUSN:   DS 1
MUSI:   DS 1
FRAME:  DS 1
SPARE:  DS 1            ; passages en reserve, pour les essais
HELD:   DS 1            ; touches enfoncees, et depuis combien d'images
HOLDT:  DS 1
NEEDUP: DS 1            ; ne plus rien repeter avant de relacher
OLDK:   DS 1            ; trois rangees : l'etat, puis ce qui vient d'etre
LATCHK: DS 1            ; enfonce
OLDL:   DS 1
LATCHL: DS 1
OLDN:   DS 1
LATCHN: DS 1
MNEW:   DS 1
MCOL:   DS 1
MBUF:   DS 68
NUMB:   DS 1
THING:  DS 1
SLOT:   DS 1
PACE:   DS 1
DIR1:   DS 1
DIR2:   DS 1
REACH:  DS 1
CLEARV: DS 37
GOAL:   DS 1
BRAVE:  DS 1            ; passer par les pieges vus
FIRST:  DS 1
QHEAD:  DS 1
QTAIL:  DS 1            ; juste apres QHEAD
EDGEN:  DS 1
CROSS:  DS 1
AHEAD:  DS 2
ASIDE:  DS 2
ROWY:   DS 1
ROWM:   DS 1
TALL:   DS 1
LINES:  DS 21
VAREND:
        END START
