; LE PLANCHER DES VACHES - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; La riviere deborde. Le troupeau est perche la ou il a pu. Un aeronaute vient
; prendre les vaches une a une, au bout d'une corde, et les ramene au pre.
; Un ballon ne vole pas comme un avion : on chauffe l'air pour monter, on le
; refroidit pour descendre, on pedale pour avancer, et le vent n'est pas le
; meme en haut et en bas. La charge se balance, et entraine le ballon.
; Haut : chauffer. Bas : refroidir. Gauche, droite : pedaler. Espace : lacher
; la vache. P : pause. M : musique. BREAK : fin. Sans joueur, la machine joue
; seule au bout de deux minutes.
;
; Assembler : python jeux/vaches/tableaux.py, puis
;             python jeux/outils/asm80.py jeux/vaches/vaches.asm VACHES
;
; PRINCIPES
; - Positions en 256es de point ; vitesses et accelerations en 2048es de point
;   par image. Un point de l'ecran est deux fois plus haut que large.
; - Le pendule : SW est l'ecart de la charge, SV sa vitesse. Le rappel vaut
;   1/128 de l'ecart ; la charge tire le ballon selon son poids.
; - BUF garde le decor, la crue et les vaches perchees. A chaque image, ce qui
;   bouge y est dessine, BUF est copie a l'ecran, puis on rend ce qui etait
;   cache. Les points se dessinent avant les dessins, et se rendent apres.
; - Tout point allume du decor est solide : le ballon y creve, la charge s'y
;   cogne. CHECKS regarde BUF quand seuls le decor, les ailes et l'eclair y sont.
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

; Une bete : 8 octets.
CS      EQU 0               ; etat, voir ci-dessous
CT      EQU 1               ; 1 veau, 2 vache, 3 taureau
CX      EQU 2               ; bord gauche
CY      EQU 3               ; ligne des pieds
CC      EQU 4               ; compte d'images
CD      EQU 5               ; perchee : 0 dessinee dans BUF, 1 a chaque image
CF      EQU 6               ; 1 tournee a droite
CSIZE   EQU 8
COWN    EQU 6
PERCHED EQU 1
SWIMS   EQU 2
HOOKED  EQU 3
FALLS   EQU 4
WALKS   EQU 5               ; au sec, elle rentre a l'etable

ROPE    EQU 8               ; longueur de la corde, en lignes
SWMAX   EQU 12              ; ecart le plus grand
SOFT    EQU 420             ; vitesse d'une pose en douceur
FREE    EQU 20              ; au-dessus de cette ligne, c'est le vent du haut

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
; Une touche ? Espace commence, les fleches changent de tableau, une autre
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
        ld hl,FIRST             ; tableau 1, 5 ou 9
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
        ld a,(DEMO)
        ld (LISTEN),a
        or a
        ld a,(FIRST)
        jr z,.from
        ld hl,WHICH             ; la demonstration change de tableau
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
        jr c,AGAIN
        ld (hl),1
        call FINALE
        ld hl,ROUND
        inc (hl)
AGAIN:  ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        call BUILD
        call CARD

; Un ballon attend dans le pre.
NEWBALL: ld sp,STACK
        call QUIET
        ld hl,FLIGHT
        ld de,FLIGHT+1
        ld bc,FLIGHTE-FLIGHT-1
        ld (hl),0
        ldir
        ld a,(SIDE)
        or a
        ld a,8
        jr z,.left
        ld a,108
.left:  ld (BX+1),a
        ld a,(MEADY)
        sub 8
        ld (BY+1),a
        call SCREEN
        call HUD
        call SWING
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
        TICK
        ld a,(BST)
        or a
        jr z,.fly
        call WRECK
        jr .flown
.fly:   call FLY
        TICK
        call SWING
        call HOOK
.flown:
        TICK
        call WATER
        call COWS
        TICK
        call GEESE
        call STORM
        TICK
        call SHOW
        call LOWING
        ld hl,MSGT              ; le message laisse la place au score
        ld a,(hl)
        or a
        jr z,.quiet
        dec (hl)
        call z,HUD
.quiet: exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call IDLE

        call DEMOKEY
        ld a,(BST)              ; le ballon est perdu
        cp 55
        jp nc,LOST
        ld a,(AWAY)             ; assez de betes, ou plus assez ?
        ld b,a
        ld a,(SAVED)
        add a,b
        ld hl,QUOTA
        cp (hl)
        jp c,FAILED
        ld a,b
        ld hl,WALKN
        or (hl)
        jp z,CLEARED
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

; Le ballon est perdu ; le troupeau et la crue restent ou ils en sont.
LOST:   ld hl,LIVES
        dec (hl)
        jp nz,NEWBALL
OVER:   ld a,(DEMO)
        or a
        jp nz,TITLE
        call RECORD
        call HUD
        ld hl,VIDEO+7*64+24
        ld de,TOVER
        call PUTSW
        ld hl,JOVER
        call PLAYALL
        ld a,45
        call FREEZE
        jp TITLE

; Trop de betes sont parties avec le courant : un ballon de moins, et on
; reprend le tableau.
FAILED: ld a,(DEMO)
        or a
        jp nz,NEWGAME
        call HUD
        ld de,TFAIL
        ld b,7
        call CENTRE
        ld hl,JOVER
        call PLAYALL
        ld a,30
        call FREEZE
        ld hl,LIVES
        dec (hl)
        jr z,OVER
        ld sp,STACK
        jp AGAIN

; Plus personne a sauver. 200 points, ou 500 si tout le troupeau est la.
CLEARED: call HUD
        ld a,(DEMO)
        or a
        jr nz,.short
        ld a,(SAVED)
        ld hl,HERD
        cp (hl)
        ld de,TCLEAR
        ld bc,200H
        jr nz,.some
        ld de,TALL
        ld bc,500H
.some:  push bc
        ld b,7
        call CENTRE
        pop bc
        call SCOREUP
.short: ld hl,JCLEAR
        call PLAYALL
        ld a,14
        call FREEZE
        ld a,(DEMO)
        or a
        jp nz,NEWGAME           ; la demonstration passe a un autre tableau
        jp NEWSTAGE

; ======================================================================
; TOUCHES
; ======================================================================
; HELD : ce qui est enfonce. TAP : Espace vient de l'etre.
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
        and 80H
        ld (TAP),a
        ret

; HL = HL + A.
ADDA:   add a,l
        ld l,a
        ret nc
        inc h
        ret

; La machine joue. Elle vole haut, s'arrete au-dessus d'une bete, descend,
; remonte, et va au-dessus du pre. Rend les touches dans A.
ROBOT:  ld a,(LOAD)
        or a
        ld a,(MEADX)
        ld c,a
        ld a,(MEADY)
        jr nz,.goal             ; vers le pre, C, ligne A
        ld ix,HERDT             ; la premiere bete qui nage, sinon perchee
        ld b,COWN
        ld d,0
.look:  ld a,(ix+CS)
        cp SWIMS
        jr z,.found
        cp PERCHED
        jr nz,.next
        ld a,d
        or a
        jr nz,.next
        call .aim
.next:  push de
        ld de,CSIZE
        add ix,de
        pop de
        djnz .look
        ld a,d
        or a
        ld a,0
        ret z
        jr .got
.found: call .aim
.got:   ld a,d
        add a,4
        ld c,a
        ld a,e
.goal:  sub 18
        ld b,a                  ; B ligne visee, C colonne visee
        TICK
        ld hl,(VX)              ; ou s'arretera-t-il ?
        add hl,hl
        add hl,hl               ; H = VX / 64
        ld a,(BX+1)
        add a,6
        add a,h
        sub c
        ld d,0
        jr z,.over
        jp p,.right
        cp 254
        jr nc,.over
        ld d,40H
        jr .over
.right: cp 3
        jr c,.over
        ld d,20H
.over:  ld a,(BX+1)             ; loin : d'abord prendre de la hauteur
        add a,6
        sub c
        jr nc,.pos
        neg
.pos:   cp 5
        jr c,.near
        ld b,4
        ld a,(BY+1)
.cruise: cp 12
        jr c,.near
        ld d,0
.near:  ld hl,(VY)
        add hl,hl
        ld a,(BY+1)
        add a,h
        sub b
        jr z,.idle
        jp p,.up
        cp 253
        jr nc,.idle
        ld a,d
        or 10H
        ret
.up:    ld a,d
        or 8
        ret
.idle:  ld a,d
        ret
.aim:   ld d,(ix+CX)
        ld e,(ix+CY)
        ret

; ======================================================================
; LE VOL
; ======================================================================
FLY:    ld a,(LOAD)             ; acceleration voulue, selon la charge
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld a,(HELD)
        rra
        rra
        rra
        and 3                   ; 1 chauffer, 2 refroidir
        cp 3
        jr nz,.one
        xor a
.one:   add a,e
        ld hl,LIFT
        call ADDA
        ld a,(hl)
        ld hl,ACC               ; l'air met du temps a chauffer
        sub (hl)
        jp m,.less
        add a,7
.less:  sra a
        sra a
        sra a
        add a,(hl)
        ld (hl),a
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(VY)
        add hl,de
        ex de,hl
        call DRAG
        ld (VY),hl
        call SAR3
        ld de,(BY)
        add hl,de
        ld a,h                  ; ni dans le score, ni sous l'ecran
        cp 200
        jr nc,.top
        cp 2
        jr nc,.in
.top:   ld hl,0
        ld (VY),hl
        ld h,2
.in:    ld (BY),hl
        TICK
        ld a,(HELD)
        bit 3,a
        jr z,.cold
        ld hl,XBURN
        ld a,1
        call SAY
.cold:  ld a,(BY+1)             ; le vent de cette hauteur
        cp FREE
        ld a,(WINDHI)
        jr c,.high
        ld a,(WINDLO)
.high:  call TIMES16
        ld b,h
        ld c,l
        ld de,(VX)
        push de
        ex de,hl
        or a
        sbc hl,de               ; vitesse dans l'air
        ex de,hl
        call DRAG
        add hl,bc
        ld a,(HELD)
        and 60H
        jr z,.glide
        cp 60H
        jr z,.glide
        ld de,PEDAL
        cp 40H
        jr z,.push
        ld de,-PEDAL
.push:  add hl,de
.glide: push hl
        TICK
        ld hl,(SW)              ; la charge tire
        ld a,(LOAD)
        or a
        jr z,.free
        ld b,a
        call SAR4
        call SAR2               ; vache : un quart
        dec b
        jr z,.calf
        dec b
        jr z,.pull
        ld d,h                  ; taureau : trois huitiemes
        ld e,l
        sra d
        rr e
        add hl,de
        jr .pull
.calf:  sra h                   ; veau : un huitieme
        rr l
        jr .pull
.free:  ld hl,0
.pull:  pop de
        add hl,de
        ld (VX),hl
        pop de
        push hl
        or a
        sbc hl,de
        ld (DVX),hl
        pop hl
        call SAR3
        ld de,(BX)
        add hl,de
        ld a,h
        ld c,2
        cp c
        jr c,.wall
        ld c,114
        cp c
        jr c,.set
        cp 200
        jr c,.wall
        ld c,2
.wall:  ld h,c
        ld l,0
        ld a,l
        ld (VX),a
        ld (VX+1),a
.set:   ld (BX),hl
        ret

; HL = DE moins un trente-deuxieme.
DRAG:   ld h,d
        ld l,e
        REPT 5
        sra d
        rr e
        ENDR
        or a
        sbc hl,de
        ret

SAR4:   sra h
        rr l
SAR3:   sra h
        rr l
SAR2:   sra h
        rr l
        sra h
        rr l
        ret

; HL = 16 fois A, signe.
TIMES16: ld l,a
        rla
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret

; La charge se balance. LX, LY : le bout de la corde.
SWING:  ld hl,(SW)
        call SAR4
        ex de,hl
        ld hl,(SV)
        or a
        sbc hl,de
        ld de,(DVX)
        or a
        sbc hl,de
        ld d,h                  ; l'air la freine un peu
        ld e,l
        REPT 6
        sra d
        rr e
        ENDR
        or a
        sbc hl,de
        ld (SV),hl
        TICK
        call SAR3
        ld de,(SW)
        add hl,de
        bit 7,h
        jr nz,.left
        ld a,h
        cp SWMAX
        jr c,.set
        ld hl,SWMAX*256
        jr .stop
.left:  ld a,h
        cp 256-SWMAX
        jr nc,.set
        ld hl,-SWMAX*256
.stop:  ld de,0
        ld (SV),de
.set:   ld (SW),hl
PLACE:  ld hl,(SW)              ; arrondi au point
        ld de,128
        add hl,de
        ld b,h
        ld a,(BX+1)
        add a,6
        add a,b
        ld (LX),a
        ld a,b
        or a
        jp p,.pos
        neg
.pos:   ld hl,DROPS
        call ADDA
        ld a,(hl)
        ld (DROP),a
        ld hl,BY+1
        add a,(hl)
        add a,7
        ld (LY),a
        ret

; Le ballon creve tombe ; au bout de 55 images, il est perdu.
WRECK:  ld hl,BST
        inc (hl)
        ld a,(hl)
        cp 4
        ret c
        ld a,(BY+1)
        ld c,a
        ld a,(WLEVEL)
        sub 6
        cp c
        ret c
        ret z
        ld a,c
        add a,8
        ld c,a
        ld a,(BX+1)
        add a,5
        ld b,a
        call PIX
        ret nz
        ld hl,BY+1
        inc (hl)
        ret

; Le ballon est perdu, HL : le message.
BURST:  ld a,(BST)
        or a
        ret nz
        inc a
        ld (BST),a
        push de
        ld hl,XBURST
        ld a,9
        call SAY
        pop de
        call TELL
        ld a,(CARRY)
        or a
        ret z
; La charge tombe. Son enregistrement est a l'adresse CARRYP.
UNHOOK: ld ix,(CARRYP)
        ld (ix+CS),FALLS
        ld (ix+CC),0
        ld a,(LX)
        sub 4
        ld (ix+CX),a
        ld a,(LY)
        add a,5
        ld (ix+CY),a
        xor a
        ld (CARRY),a
        ld (LOAD),a
        ld a,25
        ld (COOL),a
        ret

; Accrocher, lacher.
HOOK:   ld hl,COOL
        ld a,(hl)
        or a
        jr z,.ready
        dec (hl)
        ret
.ready: ld a,(CARRY)
        or a
        jr z,.seek
        ld a,(TAP)
        or a
        ret z
        ld hl,(VY)              ; allege, le ballon bondit
        ld de,-300
        add hl,de
        ld (VY),hl
        ld hl,XDROP
        ld a,4
        call SAY
        jp UNHOOK
.seek:  ld ix,HERDT
        ld b,COWN
.l:     ld a,(ix+CS)
        dec a
        cp 2
        jr nc,.next
        ld c,a
        ld a,(LX)
        sub (ix+CX)
        cp 8
        jr nc,.next
        ld a,(ix+CY)            ; C : 1 si elle nage, plus enfoncee
        sub 4
        ld d,a
        ld a,(LY)
        sub d
        add a,2
        cp 5
        jr c,.catch
.next:  ld de,CSIZE
        add ix,de
        TICK
        djnz .l
        ret
.catch: ld a,(ix+CD)
        or a
        call z,UNPERCH
        ld (ix+CS),HOOKED
        ld (CARRYP),ix
        ld a,1
        ld (CARRY),a
        ld a,(ix+CT)
        ld (LOAD),a
        ld hl,XMOO
        ld a,5
        jp SAY

; ======================================================================
; LE TROUPEAU
; ======================================================================
COWS:   ld hl,0                 ; compte ce qui reste a sauver, et ce qui rentre
        ld (AWAY),hl
        ld ix,HERDT
        ld b,COWN
.l:     push bc
        ld a,(ix+CS)
        or a
        jr z,.next
        cp WALKS
        jr z,.walks
        ld hl,AWAY
        inc (hl)
        dec a
        jr z,.perched
        dec a
        jr z,.swims
        dec a
        jr z,.next
        call FALL
        jr .next
.walks: ld hl,WALKN
        inc (hl)
        call WALK
        jr .next
.perched: ld a,(WLEVEL)         ; l'eau lui touche les pieds
        dec a
        cp (ix+CY)
        jr nc,.next
        ld a,(ix+CD)
        or a
        call z,UNPERCH
        ld (ix+CD),1
        ld (ix+CS),SWIMS
        ld a,(DRIFT)
        ld (ix+CC),a
        call SURFACE
        jr .next
.swims: call SWIM
.next:  ld de,CSIZE
        add ix,de
        pop bc
        TICK
        djnz .l
        ret

; Elle nage, et le courant l'emporte loin du pre. Un mur la retient.
SWIM:   ld a,(WLEVEL)
        inc a
        ld (ix+CY),a
        dec (ix+CC)
        ret nz
        ld a,(DRIFT)
        ld (ix+CC),a
        ld a,(ix+CY)
        sub 3
        ld c,a
        ld a,(SIDE)
        or a
        ld a,(ix+CX)
        jr nz,.left
        cp 119
        jr nc,.gone
        add a,8
        ld b,a
        call PIX
        ret nz
        inc (ix+CX)
        ld (ix+CF),1
        ret
.left:  or a
        jr z,.gone
        dec a
        ld b,a
        call PIX
        ret nz
        dec (ix+CX)
        ld (ix+CF),0
        ret
.gone:  ld (ix+CS),0
        ld hl,XGONE
        ld a,6
        call SAY
        ld de,TGONE
        jp TELL

; Elle tombe, une ligne par image.
FALL:   inc (ix+CC)
        ld a,(ix+CY)
        inc a
        ld hl,WLEVEL
        cp (hl)
        jr c,.dry
        ld (ix+CS),SWIMS        ; a l'eau
        ld (ix+CD),1
        ld a,(DRIFT)
        ld (ix+CC),a
        ld hl,XSPLASH
        ld a,5
        jp SAY
.dry:   ld c,a
        ld a,(ix+CX)
        add a,2
        ld b,a
        call PIX
        jr nz,LANDED
        ld a,(ix+CX)
        add a,5
        ld b,a
        call PIX
        jr nz,LANDED
        inc (ix+CY)
        ret
LANDED: ld a,(ix+CX)
        add a,4
        call INMEAD
        jr c,.home
        ld (ix+CS),PERCHED
        ld (ix+CD),1
        ld hl,XDROP
        ld a,4
        jp SAY
.home:  ld a,(ix+CC)            ; tombee de haut : vexee
        cp 6
        ld de,TVEXED
        ld bc,50H
        jp nc,DELIVER
        ld de,TSAFE
        ld bc,100H
        jp DELIVER

; La colonne A est-elle au-dessus du pre ? C si oui.
INMEAD: ld b,a
        ld a,(SIDE)
        or a
        ld a,b
        jr nz,.right
        cp 28
        ret
.right: cp 100
        ccf
        ret

; La bete IX est au sec. BC : points d'une vache, DE : ce qu'on en dit.
DELIVER: ld (ix+CS),WALKS
        push de
        ld a,(MEADY)
        dec a
        ld (ix+CY),a
        ld a,(SIDE)
        ld (ix+CF),a
        ld hl,SAVED
        inc (hl)
        ld a,(ix+CT)            ; le taureau compte triple
        cp 3
        push af
        push bc
        call SCOREUP
        pop bc
        pop af
        jr nz,.said
        push bc
        call SCOREUP
        pop bc
        call SCOREUP
.said:  ld hl,XSAFE
        ld a,7
        call SAY
        ld de,TCALF
        ld a,(ix+CT)
        cp 2
        jr c,.name
        ld de,TBULL
        jr nz,.name
        ld hl,NAMEN             ; les vaches ont un nom
        ld a,(hl)
        inc a
        cp 10
        jr c,.in
        xor a
.in:    ld (hl),a
        ld b,a
        inc b
        ld de,NAMES
        jr .first
.skip:  call PASS
.first: djnz .skip
.name:  call TELL
        inc hl
        pop de
        call PUTSW
        ret

; Elle rentre.
WALK:   ld a,(FRAME)
        rra
        ret c
        ld a,(ix+CF)
        or a
        jr nz,.right
        ld a,(ix+CX)
        or a
        jr z,.in
        dec (ix+CX)
        ret
.right: ld a,(ix+CX)
        cp 119
        jr nc,.in
        inc (ix+CX)
        ret
.in:    ld (ix+CS),0
        ret

; Dessine dans BUF, pour de bon, une bete perchee. X pair.
PERCH:  ld hl,UNDO
        ld (UPTR),hl
        call COWPIC
        ld b,(ix+CX)
        ld c,(ix+CY)
        jp DRAW

; L'y efface : cinq lignes de quatre cases.
UNPERCH: ld c,(ix+CY)
        ld b,5
.row:   push bc
        ld b,(ix+CX)
        call LINEAT
        cpl
        ld c,a
        ld b,4
.c:     ld a,(hl)
        and c
        or 80H
        ld (hl),a
        inc l
        djnz .c
        pop bc
        dec c
        TICK
        djnz .row
        ret

; HL : le dessin de la bete IX. A : son sens.
COWPIC: ld a,(ix+CT)
        ld hl,ICALF
        ld de,IBULL-ICOW
        dec a
        jr z,.got
        ld hl,ICOW
        dec a
        jr z,.got
        add hl,de
.got:   ld a,(ix+CF)
        ret

; De temps en temps, une vache perchee tourne la tete, ou meugle.
LOWING: ld a,(FRAME)
        and 31
        ret nz
        call RND
        and 7
        cp COWN
        ret nc
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld ix,HERDT
        add ix,de
        ld a,(ix+CS)
        dec a
        ret nz
        ld a,(ix+CF)
        xor 1
        ld (ix+CF),a
        ld a,(ix+CD)
        or a
        jr nz,.moo
        call UNPERCH
        call PERCH
.moo:   call RND
        and 3
        ret nz
        ld hl,XMOO
        ld a,2
        jp SAY

; ======================================================================
; LA CRUE
; ======================================================================
WATER:  ld a,(FRAME)
        ld b,a
        and 3
        ret nz
        ld a,b
        and 7
        jr nz,SURFACE
        ld hl,WTIMER
        dec (hl)
        jr nz,SURFACE
        ld a,(PERIOD)
        ld (hl),a
        ld hl,WLEVEL
        ld a,(WMIN)
        cp (hl)
        jr nc,SURFACE
        ld a,(hl)
        dec (hl)
        call DEEP
; La surface, qui ondule.
SURFACE: ld a,(FRAME)
        rra
        rra
        and 7
        ld e,a
        ld a,(WLEVEL)
        ld hl,WAVES
        jr WAVE
; L'eau profonde, a la ligne A.
DEEP:   ld e,a
        ld hl,DEPTHS
; Ligne A de 100 points, hors du pre : motif HL de huit cases, decale de E.
WAVE:   push hl
        ld c,a
        ld b,0
        ld a,(SIDE)
        or a
        jr nz,.side
        ld b,28
.side:  ld a,e
        push af
        call LINEAT
        ld b,a                  ; masque de la ligne : 3, 12 ou 48
        pop af
        pop de                  ; motif
        push hl
        and 7
        ld c,a
        ld hl,WPAT
        TICK
        push bc
.p:     ld a,c
        and 7
        push de
        add a,e
        ld e,a
        jr nc,.nc
        inc d
.nc:    ld a,(de)
        pop de
        and b
        ld (hl),a
        inc c
        inc l
        ld a,l
        and 7
        jr nz,.p
        pop bc
        TICK
        ld a,b
        cpl
        ld c,a
        ld de,WPAT
        pop hl
        ld b,50
.l:     ld a,(de)
        ex AF,AF'
        ld a,(hl)
        and c
        ld (hl),a
        ex AF,AF'
        or (hl)
        ld (hl),a
        inc hl
        inc e
        res 3,e
        ld a,b
        and 3
        jr nz,.no
        TICK
.no:    djnz .l
        ret

; ======================================================================
; LES OIES ET L'ORAGE
; ======================================================================
; Quatre octets chacune : etat (0 absente, 1 vole, 2 tombe), attente, X, Y.
GEESE:  ld ix,GOOSE
        ld a,(GEESEN)
        or a
        ret z
        ld b,a
.l:     push bc
        call GOOSE1
        pop bc
        ld de,4
        add ix,de
        TICK
        djnz .l
        ret
GOOSE1: ld a,(ix+0)
        or a
        jr z,.wait
        dec a
        jp nz,.fall
        ld a,(FRAME)
        and 3
        jr z,.near
        ld a,(SIDE)             ; elle vole vers le pre
        or a
        jr nz,.right
        dec (ix+2)
        jp z,.leave
        jr .near
.right: inc (ix+2)
        ld a,(ix+2)
        cp 119
        jr nc,.leave
.near:  ld a,(BST)
        or a
        ret nz
        ld a,(ix+2)             ; la toile ?
        ld hl,BX+1
        sub (hl)
        add a,6
        cp 17
        jr nc,.cow
        ld a,(ix+3)
        ld hl,BY+1
        sub (hl)
        cp 7
        jr nc,.cow
        ld de,TGOOSE
        jp BURST
.cow:   ld a,(CARRY)            ; une vache lancee ?
        or a
        ret z
        ld a,(LX)
        sub (ix+2)
        add a,3
        cp 14
        ret nc
        ld a,(ix+3)
        ld hl,LY
        sub (hl)
        cp 7
        ret nc
        ld (ix+0),2
        ld hl,XGOOSE
        ld a,6
        call SAY
        ld bc,50H
        jp SCOREUP
.wait:  dec (ix+1)
        ret nz
        ld a,(SIDE)
        or a
        ld a,118
        jr z,.from
        xor a
.from:  ld (ix+2),a
        call RND
        and 15
        add a,6
        ld (ix+3),a
        ld (ix+0),1
        ld hl,XHONK
        ld a,3
        jp SAY
.fall:  inc (ix+3)
        ld a,(WLEVEL)
        cp (ix+3)
        ret nc
.leave: ld (ix+0),0
        call RND
        and 63
        add a,60
        ld (ix+1),a
        ret

; Le nuage va et vient, clignote, puis la foudre tombe.
STORM:  ld a,(STORMY)
        or a
        ret z
        ld a,(FRAME)
        and 3
        jr nz,.time
        ld hl,SX
        ld a,(SDIR)
        add a,(hl)
        ld (hl),a
        cp 38
        jr z,.turn
        cp 78
        jr nz,.time
.turn:  ld a,(SDIR)
        neg
        ld (SDIR),a
.time:  ld hl,STIME
        ld a,(hl)
        or a
        jr nz,.count
        ld (hl),170
        ret
.count: dec (hl)
        ld a,(hl)
        cp 30
        jr nz,.clap
        ld hl,XRUMBLE
        ld a,3
        jp SAY
.clap:  cp 5
        jr nz,.touch
        ld hl,XCLAP
        ld a,8
        jp SAY
.touch: ld a,(BST)              ; le nuage lui-meme foudroie
        or a
        ret nz
        ld a,(SX)
        add a,8
        ld hl,BX+1
        sub (hl)
        sub 6
        jr nc,.pos
        neg
.pos:   ld c,a
        ld a,(STIME)
        cp 5
        jr nc,.cloud
        ld a,c
        cp 7
        ret nc
        jr .hit
.cloud: ld a,(BY+1)
        cp 8
        ret nc
        ld a,c
        cp 12
        ret nc
.hit:   ld de,TBOLT
        jp BURST

; ======================================================================
; A L'ECRAN
; ======================================================================
SHOW:   ld hl,UNDO
        ld (UPTR),hl
        ld hl,DOTS
        ld (DPTR),hl
        call SAILS
        call BOLT
        TICK
        ld a,(BST)
        or a
        call z,CHECKS
        call LINE
        TICK
        call SPECKS
        TICK
        ld a,(STORMY)
        or a
        call nz,CLOUD
        call FLOCK
        call BEASTS
        call BALLOON
        call BLIT
GIVEBACK: call ERASE
        ld hl,(DPTR)            ; les points rendent leur place, en remontant
.dots:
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
        jr .dots

; Allume le point B, C.
SPOT:   ld a,c
        sub 3
        cp 45
        ret nc
        call LINEAT
        ld c,a
        ld a,b
        rra
        ld a,15H
        jr nc,.even
        ld a,2AH
.even:  and c
        ld c,a
        ex de,hl
; Allume les points C de la case DE, et retient ce qu'elle etait. Garde C, DE.
DOT:    ld hl,(DPTR)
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
        ret

; Le point B, C de BUF est-il allume ? NZ si oui. Garde B, C, IX.
PIX:    ld a,c
        cp 48
        jr nc,.no
        call LINEAT
        ld d,a
        ld a,b
        rra
        ld a,15H
        jr nc,.even
        ld a,2AH
.even:  and d
        and (hl)
        ret
.no:    xor a
        ret

; Ce que touche le ballon, puis la charge.
CHECKS: ld hl,HULL
        ld b,8
.l:     push bc
        ld a,(BX+1)
        add a,(hl)
        inc hl
        ld b,a
        ld a,(BY+1)
        add a,(hl)
        inc hl
        ld c,a
        push hl
        call PIX
        pop hl
        pop bc
        ld de,TTORN
        jp nz,BURST
        TICK
        djnz .l
        ld hl,(BY)              ; la nacelle a l'eau ?
        ld a,h
        add a,8
        ld hl,WLEVEL
        cp (hl)
        ld de,TWET
        jp nc,BURST             ; sinon, la nacelle se pose
        ld c,a
        ld a,(BX+1)
        add a,4
        ld b,a
        call PIX
        jr nz,.land
        ld a,b
        add a,3
        ld b,a
        call PIX
        jr z,.load
.land:  ld hl,(VX)              ; au sol, il n'avance presque plus
        call SAR2
        ld (VX),hl
        ld hl,(VY)
        bit 7,h
        jr nz,.load
        ld hl,0
        ld (VY),hl
        ld a,l
        ld (ACC),a
        ld (BY),a
        dec c                   ; pas plus bas
        call PIX
        jr z,.load
        ld hl,BY+1
        ld a,(hl)
        cp 3
        jr c,.load
        dec (hl)
        call PLACE
.load:
        TICK
        ld a,(CARRY)
        or a
        ret z
        ld a,(LY)
        add a,6                 ; sous les sabots
        ld c,a
        ld a,(LX)
        sub 2
        ld b,a
        call PIX
        jr nz,.down
        ld a,b
        add a,3
        ld b,a
        call PIX
        jr z,.sides
.down:  ld a,(LX)
        call INMEAD
        jr nc,.rest
        ld a,(MEADY)            ; au pre, et par le dessus
        inc a
        cp c
        jr c,.rest
        ld hl,(VY)
        bit 7,h
        jr nz,.soft
        ld de,SOFT
        or a
        sbc hl,de
.soft:  ld de,TSAFE
        ld bc,100H
        jr nc,.home
        ld de,TSOFT
        ld bc,150H
.home:  push de
        push bc
        call UNHOOK
        pop bc
        pop de
        jp DELIVER
.rest:  ld hl,BY+1              ; ailleurs, elle se pose, et la corde tient
        ld a,(hl)
        cp 3                    ; sans sortir du ciel
        jr c,.sides
        dec (hl)
        ld hl,(VY)
        bit 7,h
        jr nz,.sides
        ld hl,0
        ld (VY),hl
.sides:
        TICK
        ld a,(LY)
        add a,3
        ld c,a
        ld a,(LX)
        sub 4
        jr c,.right             ; bord gauche de l'ecran
        ld b,a
        cp 2
        jr c,.right
        call PIX
        jr nz,.right
        ld a,b
        add a,7
        ld b,a
        cp 126
        jr nc,.left
        call PIX
        ret z
; Mur a droite : elle rebondit vers la gauche.
.left:  ld hl,(SV)
        ld de,(VX)
        push hl
        add hl,de
        bit 7,h
        pop hl
        ld de,-256
        jr nz,.off              ; elle s'en ecarte deja
        ld de,(VX)
        call KNOCK
        ld de,-200
        add hl,de
        ld (SV),hl
        ld de,-256
        jr .off
.right: ld hl,(SV)              ; mur a gauche
        ld de,(VX)
        push hl
        add hl,de
        bit 7,h
        pop hl
        ld de,256
        jr z,.off
        ld de,(VX)
        call KNOCK
        ld de,200
        add hl,de
        ld (SV),hl
        ld de,256
.off:   ld hl,(SW)
        add hl,de
        ld (SW),hl
        jp PLACE

; Le choc renverse l'elan du ballon et celui de la charge, moitie moins vifs.
; Trop fort, la corde lache.
KNOCK:  push hl
        add hl,de
        bit 7,h
        jr z,.pos
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
.pos:   ld de,SLIP
        or a
        sbc hl,de
        pop hl
        jr c,.held
        pop af                  ; sort de CHECKS
        call UNHOOK
        ld hl,XDROP
        ld a,4
        call SAY
        ld de,TSLIP
        jp TELL
.held:  push hl
        ld hl,(VX)
        call HALFBACK
        ld (VX),hl
        ld hl,XKNOCK
        ld a,3
        call SAY
        pop hl
; HL = - HL / 2
HALFBACK: xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        sra h
        rr l
        ret

; La corde, huit points, et le crochet s'il est libre.
LINE:   ld a,(BST)
        or a
        ret nz
        ld hl,(SW)
        call SAR3
        ld (.dx+1),hl
        ld a,(DROP)
        rrca
        rrca
        rrca
        and 0E0H
        ld (.dy+1),a            ; ligne par ligne, en 256es
        ld a,(BX+1)
        add a,6
        ld h,a
        ld l,128
        ld a,(BY+1)
        add a,7
        ld d,a
        ld e,128
        ld b,ROPE
.l:     push bc
.dx:    ld bc,0
        add hl,bc
        push hl
.dy:    ld a,0
        or a
        jr z,.whole             ; huit lignes : une de plus a chaque point
        add a,e
        ld e,a
        jr nc,.same
.whole: inc d
.same:  push de
        ld b,h
        ld c,d
        push bc
        call PIX                ; elle s'arrete au sol
        pop bc
        jr nz,.floor
        call SPOT
        TICK
        pop de
        pop hl
        pop bc
        djnz .l
        ld a,(CARRY)
        or a
        ret nz
        ld a,(LY)
        inc a
        ld c,a
        push bc
        ld a,(LX)
        ld b,a
        call SPOT
        pop bc
        ld a,(LX)
        dec a
        ld b,a
        call SPOT
        ld a,(LX)
        sub 2
        ld b,a
        ld a,(LY)
        ld c,a
        jp SPOT

.floor: pop de
        pop hl
        pop bc
        ret

; Des brins de paille montrent le vent : quatre en haut, quatre en bas.
SPECKS: ld hl,STRAW
        ld b,8
.l:     push bc
        ld a,b
        cp 5
        ld a,(WINDHI)
        jr nc,.got
        ld a,(WINDLO)
.got:   or a
        jr z,.next
        push hl
        ld l,a                  ; deux fois, en 256es de point par image
        rla
        sbc a,a
        ld h,a
        add hl,hl
        ex de,hl
        pop hl
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        and 127
        ld (hl),a
        inc hl
        push hl
        ld d,a
        ld a,b
        add a,a
        add a,a
        add a,b                 ; de 5 a 40
        ld c,a
        ld a,45
        sub c
        ld c,a
        ld b,d
        TICK
        call LINEAT
        ld c,a
        and (hl)
        jr nz,.hid              ; derriere le decor
        ex de,hl
        bit 0,b                 ; deux points, dans une case ou dans deux
        jr z,.one
        ld b,c
        ld a,c
        and 2AH
        ld c,a
        call DOT
        inc de
        ld a,b
        and 15H
        ld c,a
        ld a,e
        and 63
        jr z,.hid               ; bord de l'ecran
.one:   call DOT
.hid:   pop hl
        jr .done
.next:  inc hl
        inc hl
.done:  pop bc
        TICK
        djnz .l
        ret

; Les ailes du moulin : quatre bras de six points, six positions par quart de
; tour. BLADES garde leurs cases ; un bras est recalcule par image, quatre
; images sur huit.
SAILS:  ld a,(MILLY)
        or a
        ret z
        ld a,(FRAME)
        and 7
        jr nz,.same
        ld hl,MILLT
        inc (hl)
        ld a,(hl)
        cp 6
        jr c,.same0
        ld (hl),0
.same0: xor a
.same:  cp 4
        call c,ARM
        ld hl,BLADES
        ld b,8
.l:
        REPT 3
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld a,d
        or a                    ; nul : pas encore calcule
        push hl
        call nz,DOT
        pop hl
        ENDR
        TICK
        djnz .l
        ret
NEGHL:  xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        ret
; Calcule le bras A, de 0 a 3 : les pairs sont dans ANGLES, un impair est a
; l'oppose du precedent.
ARM:    ld c,a
        and 2
        add a,a
        ld b,a
        ld a,(MILLT)
        add a,a
        add a,a
        add a,a
        add a,b
        ld hl,ANGLES
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        bit 0,c
        jr z,.plus
        call NEGHL
        ex de,hl
        call NEGHL
        ex de,hl
.plus:  ld (.dy+1),hl
        ld (.dx+1),de
        TICK
        ld a,c                  ; 18 octets par bras
        add a,a
        ld b,a
        add a,a
        add a,a
        add a,a
        add a,b
        ld hl,BLADES
        call ADDA
        push hl
        pop ix
        ld a,(MILLX)
        ld h,a
        ld a,(MILLY)
        ld d,a
        ld l,128
        ld e,l
        ld b,6
.l:     push bc
.dx:    ld bc,0
        add hl,bc
        push hl
        ex de,hl
.dy:    ld bc,0
        add hl,bc
        push hl
        ld b,d
        ld c,h
        call LINEAT
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),a
        inc ix
        inc ix
        inc ix
        TICK
        pop de
        pop hl
        pop bc
        djnz .l
        ret

; La foudre, du nuage au premier obstacle.
BOLT:   ld a,(STORMY)
        or a
        ret z
        ld a,(STIME)
        dec a
        cp 4
        ret nc
        ld a,(SX)
        add a,8
        ld b,a
        ld c,8
.l:     ld a,(WLEVEL)
        cp c
        ret c
        call PIX
        ret nz
        push bc
        call SPOT
        TICK
        pop bc
        inc b
        ld a,c                  ; en zigzag
        and 4
        jr z,.down
        dec b
        dec b
.down:  inc c
        jr .l

CLOUD:  ld a,(STIME)            ; il clignote avant l'eclair
        cp 30
        jr nc,.lit
        and 2
        ret nz
.lit:   ld a,(SX)
        ld b,a
        ld c,7
        ld hl,ICLOUD
        xor a
        push bc
        call DRAW
        pop bc
        ld a,b
        add a,8
        ld b,a
        ld hl,ICLOUD2
        jp SEAMED

FLOCK:  ld a,(GEESEN)
        or a
        ret z
        ld b,a
        ld ix,GOOSE
.l:     push bc
        ld a,(ix+0)
        or a
        jr z,.next
        ld hl,IGOOSE
        dec a
        jr nz,.pic
        ld a,(FRAME)
        and 4
        jr z,.pic
        ld hl,IGOOSE2
.pic:   ld b,(ix+2)
        ld c,(ix+3)
        ld a,(SIDE)
        call DRAW
.next:  pop bc
        ld de,4
        add ix,de
        djnz .l
        ret

; Les betes qui ne sont pas dans BUF.
BEASTS: ld ix,HERDT
        ld b,COWN
.l:     push bc
        ld a,(ix+CS)
        or a
        jr z,.next
        cp SWIMS
        jr z,.swims
        cp HOOKED
        jr z,.hooked
        ld a,(ix+CD)
        or a
        jr nz,.here
        ld a,(ix+CS)
        dec a
        jr z,.next
.here:  ld b,(ix+CX)
        ld c,(ix+CY)
        jr .draw
.hooked: ld a,(LX)
        sub 4
        jr nc,.x
        xor a
.x:     ld b,a
        ld a,(LY)
        add a,5
        ld c,a
.draw:  push bc
        call COWPIC
        pop bc
        call DRAW
        jr .next
; La tete et le dos hors de l'eau.
.swims: call COWPIC
        inc hl
        push af
        ld a,(FRAME)
        rra
        rra
        rra
        rra
        and 1
        ld b,a
        ld a,(WLEVEL)
        dec a
        sub b
        ld c,a
        ld b,(ix+CX)
        ld a,3
        ld (DROWS),a
        pop af
        call DRAWN
.next:  pop bc
        ld de,CSIZE
        add ix,de
        djnz .l
        ret

; La toile et la nacelle, en deux moities.
BALLOON: ld a,(BX+1)
        ld b,a
        ld a,(BY+1)
        add a,7
        ld c,a
        ld a,(BST)
        or a
        jr nz,.rag
        ld hl,IBAL
        ld a,(HELD)             ; la flamme
        bit 3,a
        jr z,.cold
        ld a,(FRAME)
        and 2
        jr z,.cold
        ld hl,IBALF
.cold:  push bc
        xor a
        call DRAW
        pop bc
        ld a,b
        add a,8
        ld b,a
        ld hl,IBAL2
        jr SEAMED
.rag:   cp 3
        ld hl,IBANG
        jr c,.one
        ld hl,IRAG
        ld a,(FRAME)
        and 4
        jr z,.one
        ld a,1
.one:   inc b
        inc b
        jp DRAW
; Le dessin de droite d'une paire : sans lisere sur son voisin.
SEAMED: ld a,1
        ld (SEAM),a
        dec a
        call DRAW
        xor a
        ld (SEAM),a
        ret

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


; Dessin HL (nombre de lignes, puis un octet par ligne, tourne a gauche), X en B,
; pieds en C ; A : 0 tel quel, 1 pour le retourner.
; Un lisere noir d'un point le detache du decor. Ce qu'il cache va dans UNDO :
; trois rangees de cinq caracteres, l'adresse. Donc sept lignes au plus.
DRAW:   push af
        ld a,(hl)
        inc hl
        ld (DROWS),a
        pop af
; De meme, mais DROWS lignes.
DRAWN:  ld (DFACE),a
        ld a,(DROWS)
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
        ld a,(SEAM)
        or a
        jr z,.whole
        ld a,b
        and 0FEH
        or e
        ld b,a
.whole: ld a,d                  ; cinquieme caractere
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
        REPT 3
        ld a,e                  ; E la ou B le permet, le fond ailleurs
        xor (hl)
        and b
        and c
        xor (hl)
        ld (hl),a
        inc l
        rrc e
        rrc e
        rrc b
        rrc b
        ENDR
        ld a,e
        xor (hl)
        and b
        and c
        xor (hl)
        ld (hl),a
        inc l
        ld a,(DHI)
        and c
        jr z,.four
        cpl
        and (hl)
        ld (hl),a
        ld a,d
        and c
        or (hl)
        ld (hl),a
.four:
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
        ld a,3
.r:     ld bc,59
        REPT 5
        ldi
        ENDR
        ld c,59                 ; B est reste nul
        ex de,hl
        add hl,bc
        ex de,hl
        dec a
        jr nz,.r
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
        ld a,(SCORE+1)          ; un ballon de plus tous les 5000 points
        cp 50H
        ccf
        ld a,(SCORE+2)
        adc a,a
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
        ld (VIDEO+36),a
        TICK
        call STAGENO
        ld hl,VIDEO+59
        call PUT2
        ld hl,VIDEO+46
        ld a,(SAVED)
        add a,'0'
        ld (hl),a
        inc hl
        ld (hl),'/'
        inc hl
        ld a,(QUOTA)
        add a,'0'
        ld (hl),a
        ret

; Le numero du tableau, d'un tour a l'autre.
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
; UN TABLEAU
; ======================================================================
; STAGETAB, dans tableaux.asm : nom et conseil ; cote du pre, sa ligne ; eau au
; depart, au plus haut, et duree d'une ligne en huit images ; vents du haut et du
; bas ; oies, orage ; moyeu du moulin ; betes a sauver ; courant ; nombre de
; betes, puis nature, X et pieds de chacune ; enfin le decor, voir UNPACK.
STAGEAT: ld a,(STAGE)
        dec a
        add a,a
        ld hl,STAGETAB
        call ADDA
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

; DE apres le texte.
PASS:   ld a,(de)
        inc de
        or a
        jr nz,PASS
        ret

BUILD:  call STAGEAT
        call PASS
        call PASS
        ex de,hl
        ld de,SIDE
        ld bc,13
        ldir
        ld a,(hl)               ; combien de betes
        ld (HERD),a
        inc hl
        ld b,a
        ld de,HERDT
.beast: ld a,PERCHED
        ld (de),a
        inc de
        REPT 3
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ENDR
        ex de,hl
        inc hl
        inc hl
        push de
        call RND
        and 1
        pop de
        ld (hl),a
        inc hl
        inc hl
        ex de,hl
        djnz .beast
        call UNPACK
        ld a,(ROUND)            ; a chaque tour, une crue plus vive
        or a
        jr z,.first
        ld b,a
        cp 4
        jr c,.r
        ld b,3
.r:     ld a,(PERIOD)
        ld c,a
        srl c
        srl c
        sub c
        ld (PERIOD),a
        djnz .r
        ld hl,GEESEN            ; et une oie de plus
        ld a,(hl)
        cp 2
        jr nc,.first
        inc (hl)
.first: ld a,(PERIOD)
        add a,a                 ; la premiere ligne laisse le temps de partir
        ld (WTIMER),a
        ld a,(SIDE)
        or a
        ld a,14
        jr z,.left
        ld a,114
.left:  ld (MEADX),a
        ld a,50
        ld (GOOSE+1),a
        ld a,130
        ld (GOOSE+5),a
        ld a,150
        ld (STIME),a
        ld a,58
        ld (SX),a
        ld a,1
        ld (SDIR),a
        ld hl,STRAW
        ld b,8
.straw: call RND
        ld (hl),a
        inc hl
        call RND
        and 127
        ld (hl),a
        inc hl
        djnz .straw
        ld ix,HERDT
        ld a,(HERD)
        ld b,a
.perch: push bc
        call PERCH
        ld de,CSIZE
        add ix,de
        pop bc
        djnz .perch
        ld a,(WLEVEL)
.deep:  inc a
        cp 48
        jp nc,SURFACE
        push af
        call DEEP
        pop af
        jr .deep

; Le decor : 80 a BF, une case ; 0 a 3F, n+1 cases recopiees de la rangee du
; dessus ; 40 a 7F, la case precedente n+1 fois de plus.
UNPACK: push hl
        ld hl,BUF
        call CLEAR
        pop hl
        ld de,BUF+64
.l:     ld a,(hl)
        inc hl
        or a
        jp m,.one
        bit 6,a
        jr nz,.same
        inc a
        ld b,a
        push hl
        ld hl,-64
        add hl,de
.copy:  ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz .copy
        pop hl
        jr .more
.same:  and 63
        inc a
        ld b,a
        dec de
        ld a,(de)
        inc de
.fill:  ld (de),a
        inc de
        djnz .fill
        jr .more
.one:   ld (de),a
        inc de
.more:  ld a,d
        cp BUF/256+4
        jr c,.l
        ret

CARD:   call SCREEN
        ld hl,VIDEO+3*64+27
        ld de,TNUM
        call PUTSW
        inc hl
        call STAGENO
        call PUT2
        call STAGEAT
        ld b,5
        call CENTRE
        ld b,8
        call CENTRE
        ld hl,VIDEO+11*64+20
        ld a,(HERD)
        add a,'0'
        ld (hl),a
        inc hl
        ld de,THERD
        call PUTSW
        ld a,(QUOTA)
        add a,'0'
        ld (VIDEO+11*64+40),a
        ld hl,JCARD
        call PLAYALL
        ld a,50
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
        ld a,6
.row:   ld bc,LOGOW
        ldir
        ex de,hl
        ld bc,64-LOGOW
        add hl,bc
        ex de,hl
        dec a
        jr nz,.row
        ld ix,TITLEW
        call WORDS
        ld hl,VIDEO+8
        ld de,SCORE+2
        call PUT6
        ld hl,VIDEO+56
        ld de,BEST+2
        call PUT6
        ld hl,ZEROS             ; un ballon, une vache et pas de decor
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld a,HOOKED
        ld (HERDT+CS),a
        ld a,2
        ld (HERDT+CT),a
        ld (LOAD),a
        ld (CARRY),a
        ld a,108
        ld (BX+1),a
        ld hl,5*256
        ld (SW),hl
SHOWFIRST: ld hl,BUF+15*64+57
        ld a,(FIRST)
        call PUT2
; Au titre, une vache se balance.
PARADE: ld hl,FRAME
        ld a,(hl)
        add a,6
        ld (hl),a
        ld b,6                  ; la page n'est dessinee que par moments
.l:     push bc
        ld hl,0
        ld (DVX),hl
        ld hl,(SV)              ; rien ne la freine
        ld de,(SV)
        REPT 6
        sra d
        rr e
        ENDR
        add hl,de
        ld (SV),hl
        call SWING
        pop bc
        djnz .l
        ld a,(FRAME)            ; il monte et descend un peu
        rlca
        jr nc,.up
        cpl
.up:    rra
        rra
        rra
        rra
        rra
        and 3
        add a,3
        ld (BY+1),a
        call PLACE
        ld hl,UNDO
        ld (UPTR),hl
        ld hl,DOTS
        ld (DPTR),hl
        call LINE
        call BEASTS
        call BALLOON
        call BLIT
        jp GIVEBACK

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

; ======================================================================
; DONNEES
; ======================================================================
        ORG ($+255)//256*256
; Ligne de points -> rangee x 4, plus la ligne dans la rangee, de 0 a 2.
DIV3:   DB 0,1,2,4,5,6,8,9,10,12,13,14,16,17,18,20,21,22,24,25,26,28,29,30
        DB 32,33,34,36,37,38,40,41,42,44,45,46,48,49,50,52,53,54,56,57,58,60,61,62

PEDAL   EQU 48
SLIP    EQU 2000                ; choc qui decroche une bete
; Acceleration voulue : rien, chauffer, refroidir. Sans charge, puis veau,
; vache et taureau.
LIFT:   DB 10,-64,60, 14,-56,62, 18,-50,64, 24,-42,70
; Hauteur de la corde selon son ecart, de 0 a 12 points.
DROPS:  DB 8,8,8,8,8,8,7,7,7,7,6,6,5
; Points de la toile qui craignent un choc.
HULL:   DB 4,1, 7,1, 1,2, 10,2, 0,3, 11,3, 2,5, 9,5
; Par position : pas en X, en Y d'un bras, puis du suivant.
ANGLES:
        DW 638,28,-56,319
        DW 601,109,-219,301
        DW 524,184,-367,262
        DW 411,245,-490,206
        DW 270,290,-580,135
        DW 111,315,-630,56
WAVES:  DB 3FH,3FH,3FH,15H,2AH,3FH,3FH,0
DEPTHS: DB 15H,0,0,0,2AH,15H,0,0
DEMOS:  DB 1,5,2,6              ; tableaux de la demonstration

; Les dessins : nombre de lignes, puis huit points par ligne.
ICALF:  DB 5                    ; le veau, tourne a gauche
        GFX "........"
        GFX ".XX....."
        GFX "XXXXXX.."
        GFX ".XX.XXX."
        GFX "..X..X.."
ICOW:   DB 5                    ; la vache
        GFX "X.X....."
        GFX "XXX....X"
        GFX "XXXX.XXX"
        GFX "..XXXX.X"
        GFX "..X..X.."
IBULL:  DB 5                    ; le taureau
        GFX "X..X...."
        GFX "XXXXXX.X"
        GFX "X.XXXXXX"
        GFX "XXXXXXXX"
        GFX "..XX..XX"
IBAL:   DB 7                    ; le ballon, moitie gauche
        GFX "...XXXXX"
        GFX ".XXX.XX."
        GFX "XXX..XX."
        GFX ".XXX.XX."
        GFX "...XXXXX"
        GFX "....X..X"
        GFX "....XXXX"
IBALF:  DB 7                    ; quand on chauffe
        GFX "...XXXXX"
        GFX ".XXX.XX."
        GFX "XXX..XX."
        GFX ".XXX.XX."
        GFX "...XXXXX"
        GFX "....XXXX"
        GFX "....XXXX"
IBAL2:  DB 7                    ; et moitie droite
        GFX "X......."
        GFX "XXX....."
        GFX ".XXX...."
        GFX "XXX....."
        GFX "X......."
        GFX "........"
        GFX "........"
IBANG:  DB 7
        GFX "X..X..X."
        GFX ".X.X.X.."
        GFX "XX...XX."
        GFX "........"
        GFX ".X.X.X.."
        GFX "X.XXX..X"
        GFX "..XXXX.."
IRAG:   DB 7                    ; la toile vide
        GFX "...X...."
        GFX "...XX..."
        GFX "..XX...."
        GFX "...XX..."
        GFX "...X...."
        GFX "..X..X.."
        GFX "..XXXX.."
IGOOSE: DB 3                    ; une oie, tournee a gauche
        GFX "XX...XX."
        GFX ".XXXXX.."
        GFX "..XXXX.."
IGOOSE2: DB 3
        GFX "XX......"
        GFX ".XXXXXX."
        GFX "..XXX..."
ICLOUD: DB 5
        GFX "...XXXXX"
        GFX ".XXXXXXX"
        GFX "XXXXXXXX"
        GFX "XXXXXXXX"
        GFX ".XXX.XXX"
ICLOUD2: DB 5
        GFX "XX......"
        GFX "XXXXX..."
        GFX "XXXXXXX."
        GFX "XXXXXXXX"
        GFX "XX.XXXX."

PANELS: DW VIDEO+1,TSCORE
        DW VIDEO+14,TBEST
        DW VIDEO+28,TLIVES
        DW VIDEO+39,TDRY
        DW VIDEO+51,TNUM
        DW 0
TITLEW: DW VIDEO+2,TSCORE
        DW VIDEO+49,TBEST
        DW BUF+9*64+2,TT1
        DW BUF+10*64+2,TT2
        DW BUF+11*64+2,TT3
        DW BUF+12*64+2,TK1
        DW BUF+13*64+2,TK2
        DW BUF+15*64+1,TBEGIN
        DW BUF+15*64+61,TARROW
        DW 0
ENDW:   DW VIDEO+4*64+8,TE1
        DW VIDEO+6*64+8,TE2
        DW VIDEO+8*64+8,TE3
        DW VIDEO+11*64+8,TE4
        DW 0
TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TLIVES: DB "BALLONS",0
TDRY:   DB "AU SEC",0
TNUM:   DB "TABLEAU",0
TT1:    DB "LA RIVIERE DEBORDE. LE TROUPEAU S'EST PERCHE OU IL A PU.",0
TT2:    DB "ACCROCHEZ LES VACHES PAR LE DOS, RAMENEZ-LES AU PRE.",0
TT3:    DB "LA CHARGE SE BALANCE, L'EAU MONTE : DU CALME, MAIS VITE.",0
TK1:    DB "HAUT : CHAUFFER   BAS : REFROIDIR   GAUCHE, DROITE : PEDALER",0
TK2:    DB "ESPACE : LACHER   P : PAUSE   M : MUSIQUE   BREAK : FIN",0
TE1:    DB "TOUT LE TROUPEAU EST SUR LE PLANCHER DES VACHES.",0
TE2:    DB "LA RIVIERE RENTRE DANS SON LIT. LE BALLON, AU HANGAR.",0
TE3:    DB "LES VACHES DEMANDENT DEJA QUAND ON REMONTE.",0
TE4:    DB "LA PROCHAINE CRUE SERA PLUS VIVE.",0
TBEGIN: DB "ESPACE POUR COMMENCER                 DEPART : TABLEAU",0
TARROW: DB "<>",0
TOVER:  DB " FIN DE PARTIE ",0
TPAUSE: DB "   PAUSE   ",0
THERD:  DB " BETES. IL EN FAUT   AU SEC.",0
TCLEAR: DB " LE COMPTE Y EST. 200 ",0
TALL:   DB " TROUPEAU AU COMPLET ! 500 ",0
TFAIL:  DB " TROP DE BETES A L'EAU. ON RECOMMENCE. ",0
TTORN:  DB "LA TOILE EST PERCEE !",0
TGOOSE: DB "UN COUP DE BEC !",0
TBOLT:  DB "FOUDROYE !",0
TWET:   DB "PLOUF.",0
TSLIP:  DB "CHOC TROP FORT : ELLE S'EST DECROCHEE.",0
TGONE:  DB "ELLE EST PARTIE AU FIL DE L'EAU. ON LA REPECHERA EN AVAL.",0
TSAFE:  DB "EST AU SEC. 100",0
TSOFT:  DB "EST AU SEC, POSEE EN DOUCEUR. 150",0
TVEXED: DB "EST AU SEC, MAIS VEXEE. 50",0
TCALF:  DB "LE VEAU",0
TBULL:  DB "LEON, LE TAUREAU (TRIPLE),",0
NAMES:  DB "MARGUERITE",0,"DUCHESSE",0,"ROUSSETTE",0,"CAPUCINE",0
        DB "BLANCHETTE",0,"JONQUILLE",0,"PAQUERETTE",0,"BARONNE",0
        DB "FLEURETTE",0,"MIRABELLE",0

        INCLUDE tableaux.asm

; Bruitages : duree en images, pas de l'onde, bruit.
XBURN:
        DB 1
        DW 900*1024/FS
        DB 1
        DB 1
        DW 700*1024/FS
        DB 1
        DB 0
XMOO:
        DB 2
        DW 170*1024/FS
        DB 0
        DB 4
        DW 196*1024/FS
        DB 0
        DB 6
        DW 185*1024/FS
        DB 0
        DB 5
        DW 165*1024/FS
        DB 0
        DB 4
        DW 139*1024/FS
        DB 0
        DB 0
XDROP:
        DB 2
        DW 150*1024/FS
        DB 1
        DB 2
        DW 100*1024/FS
        DB 1
        DB 0
XKNOCK:
        DB 1
        DW 130*1024/FS
        DB 0
        DB 1
        DW 90*1024/FS
        DB 1
        DB 0
XSPLASH:
        DB 2
        DW 1200*1024/FS
        DB 3
        DB 3
        DW 800*1024/FS
        DB 3
        DB 4
        DW 500*1024/FS
        DB 3
        DB 0
XGONE:
        DB 5
        DW 196*1024/FS
        DB 0
        DB 5
        DW 175*1024/FS
        DB 0
        DB 9
        DW 131*1024/FS
        DB 0
        DB 0
XSAFE:
        DB 2
        DW 1319*1024/FS
        DB 0
        DB 2
        DW 988*1024/FS
        DB 0
        DB 2
        DW 1319*1024/FS
        DB 0
        DB 4
        DW 1568*1024/FS
        DB 0
        DB 0
XBURST:
        DB 3
        DW 1800*1024/FS
        DB 3
        DB 2
        DW 1400*1024/FS
        DB 0
        DB 2
        DW 1100*1024/FS
        DB 0
        DB 2
        DW 880*1024/FS
        DB 0
        DB 2
        DW 700*1024/FS
        DB 0
        DB 2
        DW 560*1024/FS
        DB 0
        DB 3
        DW 440*1024/FS
        DB 0
        DB 3
        DW 350*1024/FS
        DB 0
        DB 4
        DW 262*1024/FS
        DB 0
        DB 0
XHONK:
        DB 2
        DW 392*1024/FS
        DB 0
        DB 1
        DW 311*1024/FS
        DB 0
        DB 1
        DW 0*1024/FS
        DB 0
        DB 3
        DW 370*1024/FS
        DB 0
        DB 0
XGOOSE:
        DB 2
        DW 494*1024/FS
        DB 0
        DB 2
        DW 392*1024/FS
        DB 0
        DB 3
        DW 311*1024/FS
        DB 0
        DB 0
XRUMBLE:
        DB 4
        DW 90*1024/FS
        DB 1
        DB 4
        DW 60*1024/FS
        DB 1
        DB 4
        DW 110*1024/FS
        DB 1
        DB 6
        DW 50*1024/FS
        DB 1
        DB 0
XCLAP:
        DB 4
        DW 2200*1024/FS
        DB 3
        DB 5
        DW 900*1024/FS
        DB 3
        DB 6
        DW 300*1024/FS
        DB 3
        DB 0
XLIFE:
        DB 2
        DW 523*1024/FS
        DB 0
        DB 2
        DW 659*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 5
        DW 1047*1024/FS
        DB 0
        DB 0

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
; La musique du jeu : 0 pour un silence.
SONG:
        DB 27,0,54,0,40,0,54,68
        DB 27,0,54,0,40,0,0,0
        DB 18,0,45,0,27,0,45,54
        DB 27,0,54,0,40,0,0,0
        DB 20,0,51,0,30,0,51,60
        DB 27,0,68,0,40,0,54,0
        DB 30,0,45,0,20,0,51,0
        DB 27,40,54,40,27,0,0,0
SONGE:
TUNE:
        DB 6
        DW NG4,NC3
        DB 5
        DW NC5,NG3
        DB 5
        DW NE5,NE4
        DB 6
        DW ND5,NA2
        DB 5
        DW NC5,NE3
        DB 5
        DW NA4,NC4
        DB 6
        DW NB4,NG2
        DB 5
        DW ND5,ND3
        DB 5
        DW NG4,NB3
        DB 6
        DW NC5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NG4,NE4
        DB 6
        DW NA4,NF2
        DB 5
        DW NC5,NC4
        DB 5
        DW NF5,NA3
        DB 6
        DW NE5,NC3
        DB 5
        DW ND5,NG3
        DB 5
        DW NC5,NE4
        DB 6
        DW NB4,NG2
        DB 5
        DW NA4,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NC5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW 0,0
        DB 6
        DW NE5,NC3
        DB 5
        DW NE5,NG3
        DB 5
        DW NF5,NE4
        DB 6
        DW NG5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NE5,NE4
        DB 6
        DW ND5,NG2
        DB 5
        DW ND5,ND3
        DB 5
        DW NE5,NB3
        DB 6
        DW NF5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW ND5,NB3
        DB 6
        DW NC5,NA2
        DB 5
        DW NE5,NE3
        DB 5
        DW NA4,NC4
        DB 6
        DW ND5,ND3
        DB 5
        DW NC5,NA3
        DB 5
        DW NA4,NF4
        DB 6
        DW NG4,NG2
        DB 5
        DW NA4,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NC5,NC3
        DB 5
        DW 0,NG2
        DB 5
        DW 0,NC3
        DB 4
        DW NG3,NG2
        DB 6
        DW NA3,NA2
        DB 7
        DW NG3,NG2
        DB 5
        DW NF3,NF2
        DB 9
        DW NE3,NC3
        DB 0
JGO:
        DB 2
        DW NC5,NC3
        DB 2
        DW NE5,NG3
        DB 2
        DW NG5,NC4
        DB 4
        DW NC5,NE4
        DB 0
JCARD:
        DB 6
        DW NG4,NC3
        DB 5
        DW NC5,NG3
        DB 5
        DW NE5,NE4
        DB 6
        DW ND5,NA2
        DB 5
        DW NC5,NE3
        DB 5
        DW NA4,NC4
        DB 6
        DW NB4,NG2
        DB 5
        DW ND5,ND3
        DB 5
        DW NF5,NB3
        DB 6
        DW NE5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NC5,NE4
        DB 4
        DW NA3,NA2
        DB 8
        DW NG3,NG2
        DB 0
JCLEAR:
        DB 2
        DW NC5,NC3
        DB 2
        DW NE5,NC3
        DB 2
        DW NG5,NE4
        DB 2
        DW NE5,NE4
        DB 2
        DW NA5,NF3
        DB 2
        DW NG5,NF3
        DB 3
        DW NF5,NG3
        DB 2
        DW ND5,NG3
        DB 8
        DW NC5,NC3
        DB 0
JOVER:
        DB 6
        DW NE5,NC4
        DB 5
        DW ND5,NB3
        DB 5
        DW NC5,NA3
        DB 6
        DW NB4,NG3
        DB 5
        DW NA4,NF3
        DB 5
        DW NF4,ND3
        DB 5
        DW NG3,NG2
        DB 7
        DW NA3,NA2
        DB 12
        DW NG3,NC3
        DB 0
JEND:
        DB 6
        DW NE5,NC3
        DB 5
        DW NE5,NG3
        DB 5
        DW NF5,NE4
        DB 6
        DW NG5,NC3
        DB 5
        DW 0,NG3
        DB 5
        DW NE5,NE4
        DB 6
        DW ND5,NG2
        DB 5
        DW ND5,ND3
        DB 5
        DW NE5,NB3
        DB 6
        DW NF5,NG2
        DB 5
        DW 0,ND3
        DB 5
        DW ND5,NB3
        DB 6
        DW NC5,NF2
        DB 5
        DW NF5,NC4
        DB 5
        DW NA5,NA3
        DB 6
        DW NG5,NC3
        DB 5
        DW NE5,NG3
        DB 5
        DW NC5,NE4
        DB 6
        DW ND5,NG2
        DB 5
        DW NE5,ND3
        DB 5
        DW NB4,NB3
        DB 6
        DW NC5,NC3
        DB 5
        DW 0,NG2
        DB 5
        DW 0,NC3
        DB 4
        DW NG3,NG2
        DB 6
        DW NA3,NA2
        DB 10
        DW NG3,NC3
        DB 0

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
WPAT:   DS 8                    ; motif de l'eau ; aligne sur 8
; Remis a zero a chaque tableau.
ZEROS:
FRAME:  DS 1
HERDT:  DS COWN*CSIZE
GOOSE:  DS 8
SAVED:  DS 1                    ; betes au sec
MILLT:  DS 1
BLADES: DS 72                   ; ailes du moulin : 24 fois case, points
; Et a chaque ballon.
FLIGHT:
BX:     DS 2                    ; le ballon : bord gauche et haut
BY:     DS 2
VX:     DS 2
VY:     DS 2
DVX:    DS 2
ACC:    DS 1
SW:     DS 2                    ; ecart de la charge, et sa vitesse
SV:     DS 2
LX:     DS 1                    ; le bout de la corde
LY:     DS 1
DROP:   DS 1
CARRY:  DS 1
LOAD:   DS 1                    ; nature de la charge
COOL:   DS 1                    ; images avant de pouvoir raccrocher
BST:    DS 1                    ; creve : images depuis
HELD:   DS 1
TAP:    DS 1
MUSN:   DS 1
MUSI:   DS 1
FLIGHTE:
ZEROE:
CARRYP: DS 2
AWAY:   DS 1                    ; betes a sauver encore, puis
WALKN:  DS 1                    ; betes qui rentrent
NAMEN:  DS 1
SEAM:   DS 1
; Recopie du tableau, dans cet ordre.
SIDE:   DS 1                    ; le pre : 0 a gauche, 1 a droite
MEADY:  DS 1
WLEVEL: DS 1                    ; ligne de la surface
WMIN:   DS 1
PERIOD: DS 1
WINDHI: DS 1
WINDLO: DS 1
GEESEN: DS 1
STORMY: DS 1
MILLX:  DS 1
MILLY:  DS 1
QUOTA:  DS 1
DRIFT:  DS 1
HERD:   DS 1
MEADX:  DS 1
WTIMER: DS 1
STIME:  DS 1
SX:     DS 1
SDIR:   DS 1
STRAW:  DS 16
MSGT:   DS 1                    ; images restantes du message
UPTR:   DS 2
DPTR:   DS 2
DFACE:  DS 1
DROWS:  DS 1
DODD:   DS 1
DHI:    DS 1
OLDK:   DS 1
OLDM:   DS 1
HUMON:  DS 1                    ; musique pendant le jeu
SPARE:  DS 1                    ; passages restants, pour les essais
FIRST:  DS 1                    ; tableau de depart
STAGE:  DS 1
ROUND:  DS 1                    ; tours complets
LIVES:  DS 1
EXTRA:  DS 1                    ; ballons gagnes au score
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
