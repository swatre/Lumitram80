; LE PHARE NE REPOND PLUS - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Novembre 1911. Un phare s'est eteint, et son gardien ne repond plus. On tape
; ses ordres en francais : PRENDRE LA LAMPE, DONNER LE PAIN A LA CHEVRE. Un
; navire passe a 21 h 30 : quatre heures pour comprendre, et choisir le bon feu.
; Sans joueur, la machine joue seule les premiers pas au bout de deux minutes.
;
; Assembler : python jeux/phare/histoire.py et python jeux/phare/dessins.py,
;             puis python jeux/outils/asm80.py jeux/phare/phare.asm PHARE
;
; PRINCIPES
; - Les lieux, les objets, les mots, les regles et les textes sont dans
;   histoire.txt, traduit en tables dans histoire.asm. Ici, le moteur seul.
; - Un ordre : PARSE en tire un verbe et deux noms, DOIT cherche la premiere
;   regle qui convient (RUN), sinon donne la reponse habituelle du verbe. Puis
;   TICK fait passer le temps, une minute a la fois.
; - En haut, le lieu, redessine apres chaque ordre. Dessous, le dialogue, qui
;   defile. Tout le texte passe par PUTC, qui coupe les lignes entre les mots.
; - STATE est toute la partie : ANNULER la recopie, SAUVER l'ecrit sur cassette.
;
; UNE REGLE : longueur ; verbe et complement, repetes, bit 7 sur le dernier
; verbe ; puis des codes. 1 a 9, conditions, bit 7 de l'operande pour le
; contraire ; 10 a 19, actions ; a partir de 32, un texte, jusqu'a 0.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; ENTER, CLEAR, BREAK, fleches, Espace
SHIFT   EQU 3880H
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
STACK   EQU 42E9H           ; la pile et les variables : memoire de la ROM

DEMO1   EQU 2400            ; attente avant la demonstration, en 1/20 s
DEMO2   EQU 600             ; puis entre deux demonstrations
WIDE    EQU 64
HELD    EQU 127             ; place d'un objet porte
ANY     EQU 127
MARK    EQU 1               ; change quand l'histoire change : partie refusee
SLOW    EQU 160             ; attente apres un caractere

KENTER  EQU 0B0H
KCLEAR  EQU 0B1H
KBREAK  EQU 0B2H
KUP     EQU 0B3H
KLEFT   EQU 0B5H

        ORG 42E9H

START:  di
        ld sp,STACK
        ld hl,STATE
        ld de,STATE+1
        ld bc,VAREND-STATE-1
        ld (hl),0
        ldir
        ld a,0C3H               ; la ROM renvoie RST 8 en 4000, RST 10 en 4003
        ld (4000H),a
        ld (4003H),a
        ld hl,MSGI
        ld (4001H),hl
        ld hl,PUTC
        ld (4004H),hl
        ld hl,DEMO1
        ld (WAITING),hl

; ======================================================================
; LE TITRE
; ======================================================================
TITLE:  ld sp,STACK
        xor a
        ld (DEMO),a
        ld (ROOM),a
        call CLS
        ld de,VIDEO+WIDE
        ld hl,LOGO
        call UNPACK
        ld de,VIDEO+5*WIDE
        ld hl,ISLAND
        call UNPACK
        ld a,M_SOUS_TITRE
        ld hl,VIDEO+4*WIDE+18
        call PUTAT
        ld a,M_COMMENCER
        ld hl,VIDEO+15*WIDE+5
        call PUTAT
        call RELEASE
        ld hl,SWEEP
.frame: ld a,(WAITING+1)        ; il s'allume, puis ne repond plus
        and 1
        ld (BEAM),a
        ld de,VIDEO+5*WIDE
        call SHINE
        ld b,5
.look:  push hl
        push bc
        call SCAN
        pop bc
        cp ' '
        jr z,BEGIN
        cp 'C'
        jp z,LOAD
        or a
        ld hl,DEMO1
        jr nz,.set
        dec b
        jr nz,.more
        ld hl,(WAITING)
        dec hl
.set:   ld (WAITING),hl
        ld a,h
        or l
        jr z,ALONE
        pop hl
        jr .frame
.more:  pop hl
        jr .look

; La machine joue seule : ses ordres sont deroules d'avance dans SCRIPT.
ALONE:  ld hl,DEMO2
        ld (WAITING),hl
        ld hl,SCRIPT
        ld (CUR),hl
        ld (NEXTC),hl
        ld a,2
        ld (MODE),a
        ld (DEMO),a
        ld a,M_DEMO
        call MSGRAW
        ld hl,(CUR)
        ld (hl),0

        jr NEWGAME

BEGIN:  ld hl,DEMO1
        ld (WAITING),hl
NEWGAME: ld sp,STACK
        ld hl,STATE
        ld de,STATE+1
        ld bc,LOCS-STATE-1
        ld (hl),0
        ldir
        ld hl,OSTART
        ld bc,NOBJ
        ldir
        ld a,MARK
        ld (STATE),a
        ld a,R_CALE
        ld (ROOM),a
        call FRESH
        rst 8
        DB M_INTRO
        jr TURN

; Ecran neuf, pour une partie neuve ou reprise.
FRESH:  call CLS
        xor a
        ld (UNDOOK),a
        ld (LEN),a
        ld (LASTV),a
        ld (LASTN),a
        ld (ENDING),a
        inc a
        ld (TOP),a
        call BOTTOM
        jp PANEL

; ======================================================================
; UN TOUR
; ======================================================================
TURN:   ld sp,STACK
        call READLINE
        xor a
        ld (LINES),a
.again: ld (CONT),a
        call PARSE
        jr c,TURN
        call ORDER
        call PANEL
        ld a,(ENDING)
        or a
        jp nz,FINALE
        ld a,(MORE)
        or a
        jr nz,.again
        jr TURN

; Une fois l'ordre compris.
ORDER:  ld a,(VERB)
        cp V_SAUVER
        jr c,.act
        ld c,a
        ld a,(N1)
        or a
        ld a,c
        jr nz,.act              ; AIDER ANSELME n'est pas AIDE
        sub V_SAUVER
        jp z,SAVE
        dec a
        jp z,LOAD
        dec a
        jp z,UNDO
        dec a
        jp z,POINTS
        dec a
        ld c,M_AIDE
        jr z,.msg
        dec a
        jp nz,QUIT
        ld hl,HINTS
        inc (hl)
        ld a,V_INDICE
        jp EVERY
.msg:   ld a,c
        jp MSG
.act:   cp V_INVENTAIRE
        jp z,CARRIED
        cp V_SORTIR             ; MONTER L'ESCALIER : le sens suffit
        jr z,.way
        cp V_ENTRER
        jr nc,.see
.way:   ld hl,0
        ld (N1),hl
.see:
        cp V_REGARDER
        jr nz,.check
        ld a,(N1)
        or a
        ret z                   ; le lieu est redessine de toute facon
        ld a,(DEEP)
        or a
        ld a,V_EXAMINER
        jr z,.look
        inc a                   ; REGARDER DANS : FOUILLER
.look:  ld (VERB),a
.check: ld a,(N1)
        call HERE
        ret nc
        ld a,(N2)
        call HERE
        ret nc
        ld hl,STATE             ; de quoi ANNULER
        ld de,OLD
        ld bc,STATELEN
        ldir
        ld a,1
        ld (UNDOOK),a
        ld a,(VERB)
        cp V_ATTENDRE
        ld b,10
        jr nz,.do
        ld a,(N1)
        or a
        jr nz,.do
        ld a,(FLAGS+F_ALLUME)   ; plus rien ne presse
        or a
        jr z,.sit
        ld b,30
.sit:   push bc
        rst 8
        DB M_TEMPS
        pop bc
        jr .wait
.do:    call DOIT
        ld b,1
.wait:  ld a,(LINES)
        ld c,a
        push bc
        call LIGHTS
        call TICK
        pop bc
        ld a,(ENDING)
        or a
        ret nz
        ld a,(LINES)            ; un evenement interrompt l'attente
        cp c
        ret nz
        djnz .wait
        ret

; Le nom A est-il a portee ? Sinon, le dire.
HERE:   or a
        scf
        ret z
        cp ANY
        scf
        ret z
        ld c,a
        call SEEN
        ret c
        ld a,(DARK)
        or a
        ld a,M_ABSENT
        jr z,.say
        ld a,M_NOIR
.say:   call MSG
        or a
        ret

POINTS: ld a,M_SCORE
        call MSG
        ld a,(SCORE)
        call SPNUM
        ld a,','
        rst 10H
        ld a,M_INDICES
        call MSGON
        ld a,(HINTS)
SPNUM:  push af
        call SPACE
        pop af
NUM:    ld d,0                  ; A, sans zeros devant
        ld b,100
        call .digit
        ld b,10
        call .digit
        add a,'0'
        jp PUTC
.digit: ld c,'0'-1
.sub:   inc c
        sub b
        jr nc,.sub
        add a,b
        push af
        ld a,c
        sub '0'
        or d
        jr z,.none
        ld d,a
        ld a,c
        rst 10H
.none:  pop af
        ret

; Une ligne : ce qu'on porte.
CARRIED: ld a,M_PORTEZ
        call MSG
        ld a,HELD
        call LIST
        ret nz
        ld a,M_RIEN
        jp MSGON

; Les objets places en A, separes par des virgules. NZ s'il y en a.
LIST:   ld (WHERE),a
        xor a
        ld (FOUND),a
        ld c,1
.obj:   push bc
        ld b,0
        call PLACE
        ld b,a                  ; bit 7 : deja pris une fois
        and 7FH
        ld hl,WHERE
        cp (hl)
        jr nz,.next
        ld a,c
        cp NSHOW+1
        jr c,.show
        bit 7,b
        jr z,.next              ; le texte du lieu en parle deja
.show:  ld hl,FOUND
        ld a,(hl)
        ld (hl),1
        or a
        jr nz,.comma
        ld a,(MODE)
        or a
        ld a,M_VOYEZ
        call z,MSGNL
        jr .name
.comma: ld a,','
        rst 10H
.name:  ld a,' '
        rst 10H
        pop bc
        push bc
        ld a,c
        call NAME
        pop bc
        push bc
        ld a,c
        cp O_LAMPE
        jr nz,.next
        ld a,(FLAGS+F_LUMIERE)
        or a
        ld a,M_ALLUMEE
        call nz,MSGON
.next:  pop bc
        inc c
        ld a,c
        cp NTAKE+1
        jr c,.obj
        ld a,(FOUND)
        or a
        ret z
        ld a,'.'
        rst 10H
        call FLUSH
        inc a
        ret

NAME:   ld hl,ONAMES-1
        jp NTHSAY

QUIT:   ld a,M_ABANDON
        call MSG
.key:   call WAITKEY
        cp 'O'
        jp z,TITLE
        cp 'N'
        jr nz,.key
        ret

RESTORE: ld hl,OLD
        ld de,STATE
        ld bc,STATELEN
        ldir
        ret

UNDO:   ld hl,UNDOOK
        ld a,(hl)
        ld (hl),0
        or a
        ld a,M_PAS_ANNULE
        jp z,MSG
        call RESTORE
        rst 8
        DB M_ANNULE
        ret

; ======================================================================
; LES ORDRES
; ======================================================================
; Lit un ordre a partir de NEXTW. MORE : il en reste un autre sur la ligne.
; Retenue mise si l'ordre n'est pas compris : c'est deja dit.
PARSE:  xor a
        ld hl,VERB
        ld b,6                  ; VERB, N1, N2, DEEP, SHORT, MORE
.zero:  ld (hl),a
        inc hl
        djnz .zero
.word:  call GETWORD
        jp c,.done
        ld a,(VERB)
        or a
        jr nz,.noun
        ld hl,VERBS
        call LOOKUP
        jr z,.noun
        ld (VERB),a
        jr .word
.noun:  ld hl,NOUNS
        call LOOKUP
        jr z,.small
        ld hl,N1
        cp (hl)                 ; BLAGUE A TABAC : une seule chose
        jr z,.word
        ld c,a
        ld a,(hl)
        or a
        jr z,.first
        inc hl
.first: ld (hl),c
        jr .word
.small: ld hl,SMALLS
        call LOOKUP
        jr z,.other
        dec a
        jr z,.word
        dec a
        jr z,.all
        dec a
        ld hl,DEEP
        jr z,.set
        inc hl                  ; SHORT : LE, LA, LES
        dec a
        jr z,.set
        ld a,1                  ; ET, PUIS
        ld (MORE),a
        ld a,(VERB)
        ld hl,N1
        or (hl)
        jr nz,.done
        jr .word
.all:   ld a,ANY
        ld (N1),a
        jr .word
.set:   inc (hl)
        jr .word
.other: ld hl,VERBS             ; ALLER AU NORD
        call LOOKUP
        jr z,.what
        ld c,a
        ld a,(VERB)
        cp V_ALLER
        jr nz,.word
        ld a,c
        ld (VERB),a
        jr .word
.what:  ld a,M_INCONNU
        call MSG
        call SPACE
        ld hl,WBUF
.spell: ld a,(hl)
        inc hl
        or a
        jr z,.stop
        push hl
        rst 10H
        pop hl
        jr .spell
.stop:  ld a,'.'
        rst 10H
        call FLUSH
.fail:  scf
        ret

.done:  ld hl,(VERB)            ; L : verbe, H : nom
        ld a,l
        or h
        jr z,.empty
        ld a,l
        or a
        jr nz,.verb
        ld a,(LASTV)            ; un nom seul complete l'ordre d'avant
        or a
        jr z,.empty
        ld l,a
.verb:  ld a,h
        or a
        jr nz,.named
        ld a,(SHORT)            ; PRENDS-LA
        or a
        jr z,.named
        ld a,(LASTN)
        ld h,a
.named: ld (VERB),hl
        ld a,l
        ld (LASTV),a
        ld a,h
        or a
        jr z,.lone
        ld (LASTN),a
        cp ANY
        jr nz,.good
        ld a,l
        cp V_PRENDRE
        jr z,.good
        cp V_POSER
        jr z,.good
.ask:   ld a,M_QUOI
        jr .no
.lone:  ld a,l
        call ANSWER
        bit 7,a                 ; ce verbe demande un nom
        jr nz,.ask
.good:  or a
        ret
.empty: ld a,(CONT)
        or a
        jr nz,.fail
        ld a,M_PARDON
.no:    call MSG
        jr .fail

; Reponse habituelle du verbe A, avec son bit 7.
ANSWER: ld hl,VSAYS-1
        ld c,a
        ld b,0
        add hl,bc
        ld a,(hl)
        ret

; Mot suivant de la ligne, dans WBUF, termine par 0. Retenue mise s'il n'y en a
; plus dans cet ordre. T.S.F. ne fait qu'un mot.
GETWORD: ld hl,(NEXTW)
.skip:  ld a,(hl)
        or a
        jr z,.end
        inc hl
        cp ','
        jr z,.cut
        cp '.'
        jr z,.cut
        call LETTER
        jr nc,.skip
        ld de,WBUF
        ld b,15
.copy:  ld (de),a
        inc de
.next:  ld a,(hl)
        cp '.'
        jr nz,.in
        inc hl
        ld a,(hl)
        call LETTER
        jr c,.in
        dec hl
        ld a,(hl)
.in:    call LETTER
        jr nc,.stop
        inc hl
        djnz .copy
        inc b                   ; mot trop long : la suite est ignoree
        jr .next
.stop:  xor a
        ld (de),a
        ld (NEXTW),hl
        ret
.cut:   ld a,(VERB)
        ld b,a
        ld a,(N1)
        or b
        jr z,.skip
        ld a,1
        ld (MORE),a
.end:   ld (NEXTW),hl
        scf
        ret

LETTER: cp 'A'
        ccf
        ret nc
        cp 'Z'+1
        ret

; Cherche WBUF dans la liste HL. A : rang de son groupe, 0 et Z si absent. Le mot
; le plus long l'emporte ; a egalite, celui dont l'objet est a portee.
LOOKUP: xor a
        ld (BEST),a
        ld b,a                  ; longueur du meilleur
        ld c,a                  ; groupe en cours
.stem:  ld a,(hl)
        or a
        jr nz,.go
        ld a,(BEST)
        or a
        ret
.go:    bit 5,a
        jr z,.same
        inc c
.same:  push bc
        ld de,WBUF
        ld b,0
.char:  ld a,(de)
        xor (hl)
        and 1FH
        jr nz,.fail
        inc de
        inc b
        ld a,(hl)
        inc hl
        rla
        jr nc,.char
        rla                     ; bit 6 : un debut de mot suffit
        jr c,.fits
        ld a,(de)
        or a
        jr nz,.miss
.fits:  ld a,b
        pop bc
        cp b
        jr c,.stem
        jr nz,.take
        push hl
        push bc
        ld b,0
        call SEEN
        pop bc
        pop hl
        jr nc,.stem
        ld a,b
.take:  ld b,a
        ld a,c
        ld (BEST),a
        jr .stem
.fail:  ld a,(hl)
        inc hl
        rla
        jr nc,.fail
.miss:  pop bc
        jr .stem

; ======================================================================
; FAIRE
; ======================================================================
DOIT:   ld hl,(VERB)
        ld (RV),hl
        call RUN
        ret c
        ld a,(VERB)
        cp 9
        jr c,GO
        cp V_PRENDRE
        jr z,TAKE
        cp V_POSER
        jp z,DROP
        cp V_EXAMINER
        jr nz,ANSAY
        ld a,(N1)
        ld hl,OTEXTS-1
        jp NTHSAYNL
ANSAY:  call ANSWER
        and 7FH
        inc a
        ld hl,SAYS-1
        jp NTHSAYNL

; Marche dans le sens A, de 1 a 8.
GO:     ld c,a
        call EXITS
.exit:  ld a,(hl)
        inc hl
        call WAY
        inc a
        cp c
        jr z,.found
        djnz .exit
        rst 8
        DB M_MUR
        ret
.found: dec hl
        ld a,(hl)
        and 1FH
        ld c,a
        ld a,(DARK)             ; sans lumiere, on ne peut que revenir
        or a
        jr z,.walk
        ld a,(PREV)
        cp c
        ld a,M_NOIR
        jp nz,MSG
.walk:  ld a,c
; Le joueur passe en A. Garde BC et HL.
MOVETO: push hl
        ld hl,(ROOM)
        ld h,l
        ld l,a
        ld (ROOM),hl            ; et PREV
        pop hl
        ret

; Le sens d'une sortie A, de 0 a 7.
WAY:    rlca
        rlca
        rlca
        and 7
        ret

; Les sorties du lieu : HL, B, et ses traits dans A.
EXITS:  ld a,(ROOM)
        ld hl,ROOMS
        ld d,0
.room:  ld e,(hl)
        dec a
        jr z,.here
        add hl,de
        jr .room
.here:  ld b,e
        dec b
        dec b
        inc hl
        ld a,(hl)
        inc hl
        ret

; TOUT : chaque objet visible, l'un apres l'autre.
TAKE:   ld a,(N1)
        cp ANY
        jr nz,.one
        ld hl,ROOM
        ld a,(DARK)
        or a
        ld a,(hl)
        jr z,EACH
        rst 8
        DB M_NOIR
        ret
.one:   ld c,a
        call HASIT
        ld a,M_DEJA
        jp z,MSG
        ld a,c
        cp NTAKE+1
        jr nc,REFUSE
GRAB:   ld b,0
        call ATAKE
        ld a,M_PRIS
TELL:   push bc
        call MSG
        call SPACE
        pop bc
        ld a,c
        call NAME
        ld a,'.'
        rst 10H
        jp FLUSH

DROP:   ld a,(N1)
        cp ANY
        ld b,a
        ld a,HELD
        jr z,EACH
        ld c,b
        call HASIT
        jr nz,REFUSE
PUTDOWN: ld b,0
        ld a,(ROOM)
        or 80H
        call PUTOBJ
        ld a,M_POSE
        jr TELL

REFUSE: ld a,(VERB)
        jp ANSAY

; Prend ou pose tout ce qui est place en A.
EACH:   ld (WHERE),a
        ld hl,(LINES)
        push hl
        call .all
        pop hl
        ld a,(LINES)
        cp l
        ret nz
        rst 8                   ; aucune ligne ecrite
        DB M_RIEN
        ret
.all:   ld c,1
.obj:   call PLACE
        ld b,a
        and 7FH
        ld hl,WHERE
        cp (hl)
        jr nz,.next
        ld a,c
        cp NSHOW+1
        jr c,.do
        bit 7,b
        jr z,.next
.do:    push bc
        ld a,(hl)
        cp HELD
        push af
        call z,PUTDOWN
        pop af
        call nz,GRAB
        pop bc
.next:  inc c
        ld a,c
        cp NTAKE+1
        jr c,.obj
        ret

; Une minute passe.
TICK:   ld hl,MINS
        inc (hl)
        ld a,V_CHAQUE
; Toutes les regles de A, l'une apres l'autre.
EVERY:  ld l,a
        ld h,0
        ld (RV),hl

; Cherche une regle pour RV et RN, et l'applique. Retenue mise si elle a repondu.
RUN:    ld hl,RULES
RULE:   ld a,(hl)
        or a
        ret z
        ld c,a
        ld b,0
        push hl
        add hl,bc
        ex (sp),hl              ; la regle suivante, sur la pile
.pat:   inc hl
        ld b,(hl)
        inc hl
        ld a,(RV)
        xor b
        add a,a
        jr nz,.no
        ld a,(hl)
        cp ANY
        jr z,RYES
        ld a,(RN)
        cp (hl)
        jr z,RYES
.no:    bit 7,b
        jr z,.pat
RNEXT:  pop hl
        jr RULE
RSKIP:  inc hl
        ld b,(hl)
        inc hl
RYES:   bit 7,b
        jr z,RSKIP
        inc hl
.op:    pop de                  ; fin de la regle ?
        push de
        or a
        sbc hl,de
        add hl,de
        jr z,.done
        ld a,(hl)
        cp 32
        jr nc,.text
        inc hl
        push hl
        ld hl,OPS-2
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        cp 20
        ld bc,.op
        jr nc,.call
        ld bc,.test
.call:  push bc
        push de
        ld a,(hl)
        inc hl
        ex AF,AF'
        dec hl
        ld a,(hl)
        inc hl
        and 7FH
        ld c,a
        ld b,0
        ret                     ; vers l'action, puis .op ou .test
.test:  sbc a,a                 ; retenue : vrai ; bit 7 : le contraire
        ld b,a
        ex AF,AF'
        xor b
        rla
        jr nc,RNEXT
        jr .op
.text:  push hl
        call NEWPARA
        pop hl
        call SAY
        push hl
        ld a,(MODE)
        or a
        call nz,FLUSH
        pop hl
        jr .op
; Pour DECRIRE et CHAQUE, les derniers verbes, toutes les regles servent.
.done:  ld a,(RV)
        cp V_DECRIRE
        jr nc,RNEXT
        pop de
        scf
        ret

OPS:    DW CROOM,CFLAG,CHELD,SEEN,CWITH,CPLACE,CTIME,CRND,COUT
        DW ASET,ACLR,AMOVE,ATAKE,MOVETO,APOINTS,PLAY,AEND,AAGAIN,ANOUN

; Conditions : C, ou BC, l'operande. Retenue mise si c'est vrai.
CROOM:  ld a,(ROOM)
        cp c
TRUEZ:  scf
        ret z
        or a
        ret
CFLAG:  ex de,hl
        ld hl,FLAGS
        add hl,bc
        ld a,(hl)
        ex de,hl
        rra
        ret
CHELD:  call HASIT
        jr TRUEZ
CWITH:  ld a,(N2)
        cp c
        jr TRUEZ
CPLACE: call PLACE
        and 7FH
        cp (hl)
        inc hl
        jr TRUEZ
CTIME:  ld a,c                  ; en cinq minutes
        add a,a
        add a,a
        add a,c
        ld c,a
        ld a,(MINS)
        cp c
        jr TRUEZ
CRND:   call RND
        cp c
        ret
COUT:   call TRAITS
        rra
        ret

; L'objet C est-il visible ? Une place au-dela de 120 dit quels lieux.
SEEN:   call HASIT
        jr z,TRUEZ
        ld b,a
        ld a,(DARK)
        or a
        ret nz
        ld a,(ROOM)
        cp b
        jr z,TRUEZ
        ld a,b
        sub 120
        ccf
        ret nc
        ld b,a
        call TRAITS
        and b
        ret z
        scf
        ret

TRAITS: push hl
        push bc
        push de
        call EXITS
        pop de
        pop bc
        pop hl
        ret

; Actions. HL avance dans la regle, a garder.
ASET:   ld a,1
        jr SETF
ACLR:   xor a
SETF:   push hl
        ld hl,FLAGS
        add hl,bc
        ld (hl),a
        pop hl
        ret
AMOVE:  ld a,(hl)
        inc hl
        jr PUTOBJ
ATAKE:  ld a,HELD+80H
PUTOBJ: push hl                 ; l'objet C passe en A
        ld hl,LOCS-1
        add hl,bc
        ld (hl),a
        pop hl
        ret
; A : place de l'objet C, avec son bit 7. HASIT : sans lui, et Z s'il est porte.
HASIT:  call PLACE
        and 7FH
        cp HELD
        ret
PLACE:  push hl
        push bc
        ld b,0
        ld hl,LOCS-1
        add hl,bc
        ld a,(hl)
        pop bc
        pop hl
        ret
APOINTS: ld a,(SCORE)
        add a,c
        ld (SCORE),a
        ret
AEND:   ld a,c
        ld (ENDING),a
        ret
ANOUN:  ld a,c
        ld (N1),a
        ret
AAGAIN: ld a,c                  ; le meme ordre, avec un autre verbe
        ld (VERB),a
        pop bc
        pop bc
        pop bc
        jp DOIT

; DARK : lieu noir, et pas de lampe allumee.
LIGHTS: call TRAITS
        and 2
        ld (DARK),a
        ret z
        ld a,(FLAGS+F_LUMIERE)
        or a
        ret z
        xor a
        ld (DARK),a
        ld c,O_LAMPE
        call SEEN
        ret c
        ld a,2
        ld (DARK),a
        ret

; ======================================================================
; LES TEXTES
; ======================================================================
; RST 8 : le message dont le numero suit l'appel.
MSGI:   ex (sp),hl
        ld a,(hl)
        inc hl
        ex (sp),hl
; Le message A, sur une ligne neuve. MSGON : a la suite.
MSG:    ld hl,MSGS-1
        inc a
NTHSAYNL: push hl
        push af
        call NEWPARA
        pop af
        pop hl
        call NTHSAY
        jp FLUSH
MSGNL:  push af
        call FLUSH
        call NEWLINE
        pop af
        jr MSGRAW
MSGON:  push af
        call SPACE
        pop af
MSGRAW: ld hl,MSGS-1
        inc a
NTHSAY: call NTH
; Le texte code en HL ; HL passe apres.
SAY:    ld a,(hl)
        inc hl
        or a
        ret z
        push hl
        call CODE
        pop hl
        jr SAY

; Le texte A de la liste HL+1, a partir de 1.
NTH:    inc hl
        ld d,a
.next:  dec d
        ret z
        xor a
        ld b,a
        ld c,a
        cpir
        jr .next

; Un code : une paire de codes, sauf de 32 a 90.
CODE:   cp 32
        jr c,.low
        cp 91
        jr c,PUTC
        sub 91+PAIRLOW
.low:   add a,PAIRLOW
        ld l,a
        ld h,0
        add hl,hl
        ld de,PAIRTAB
        add hl,de
        ld a,(hl)
        inc hl
        push hl
        call CODE
        pop hl
        ld a,(hl)
        jr CODE

SPACE:  ld a,' '
; Un caractere. Les mots attendent dans WORD de savoir s'ils tiennent sur la
; ligne ; % est une espace qui ne coupe pas, @ va a la ligne.
PUTC:   ld c,a
        ld a,(MODE)
        cp 2
        ld a,c
        jr nz,.text
        cp '%'
        jr nz,.script
        ld a,' '
        jr .script
.text:  cp ' '
        jr z,.space
        cp '@'
        jr z,.line
        cp '%'
        jr nz,.put
        ld a,' '
.put:   ld hl,WLEN
        ld c,(hl)
        inc (hl)
        ld b,0
        inc hl                  ; WORD
        add hl,bc
        ld (hl),a
        ret
.space: call FLUSH
        ld hl,COL
        ld a,(hl)
        or a
        ret z
        cp WIDE-1
        ret nc
        inc (hl)
        ld a,' '
.script: ld hl,(CUR)
        ld (hl),a
        inc hl
        ld (CUR),hl
        ret
.line:  call FLUSH
        jr NEWLINE

; Un nouveau paragraphe : a la ligne dans le dialogue, a la suite en haut.
NEWPARA: ld a,(MODE)
        or a
        ld a,' '
        jr z,PUTC
        call FLUSH
        ld a,(COL)
        or a
        ret z
NEWLINE: ld a,(MODE)
        or a
        jr z,PADROW
        ld hl,LINES             ; plus rien a perdre de vue ?
        inc (hl)
        ld a,(TOP)
        add a,(hl)
        cp 17
        call nc,PAGE
        ld a,(TOP)
        call ROWADR
        push hl
        ld de,WIDE
        add hl,de
        pop de
        ld a,(TOP)              ; (15 - TOP) x 64 octets
        cpl
        add a,16
        push hl
        call ROWADR
        ld b,h
        ld c,l
        ld a,b
        sub VIDEO/256
        ld b,a
        pop hl
        ldir
BOTTOM: ld hl,VIDEO+15*WIDE
        ld (CUR),hl
CLRROW: ld b,WIDE
.clear: ld (hl),' '
        inc hl
        djnz .clear
        xor a
        ld (COL),a
        ret
PADROW: ld hl,(CUR)
.pad:   ld (hl),' '
        inc hl
        ld a,l
        and WIDE-1
        jr nz,.pad
        ld (COL),a
        ld a,h                  ; le haut ne prend jamais plus de 11 rangees
        cp VIDEO/256+2
        jr c,.fits
        ld a,l
        cp 0C0H
        jr c,.fits
        ld l,80H
.fits:  ld (CUR),hl
        ret

; HL : debut de la rangee A.
ROWADR: ld l,0
        ld h,a
        srl h
        rr l
        srl h
        rr l
        ld a,h
        add a,VIDEO/256
        ld h,a
        ret

; Pose le mot en attente.
FLUSH:  ld a,(WLEN)
        or a
        ret z
        ld b,a
        ld a,(COL)
        add a,b
        cp WIDE
        push bc
        call nc,NEWLINE
        pop bc
        ld hl,COL
        ld a,(hl)
        add a,b
        ld (hl),a
        ld hl,WORD
        ld de,(CUR)
.char:  ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(MODE)
        or a
        jr z,.fast
        push bc
        ld b,SLOW
.slow:  djnz .slow
        pop bc
.fast:  djnz .char
        ld (CUR),de
        xor a
        ld (WLEN),a
        ret

; La fenetre est pleine : une touche pour la suite.
PAGE:   ld a,(TOP)
        dec a
        push af
        call ROWADR
        ex de,hl
        ld hl,TMORE
        ld bc,TMOREE-TMORE
        ldir
        call WAITKEY
        pop af
        ld hl,LINES
        ld (hl),1
; Le trait de la rangee A.
RULER:  call ROWADR
        ld b,WIDE
.dash:  ld (hl),8CH
        inc hl
        djnz .dash
        ret
TMORE:  DB " SUITE... "
TMOREE:

; Le message A, tel quel, en HL.
PUTAT:  ld (CUR),hl
        ld hl,MODE
        ld (hl),2
        call MSGRAW
        ret

; ======================================================================
; LE HAUT DE L'ECRAN
; ======================================================================
PANEL:  call FLUSH
        call LIGHTS
        ld hl,(CUR)
        push hl
        ld hl,(COL)             ; WLEN est nul
        push hl
        ld hl,VIDEO
        ld (CUR),hl
        ld hl,0
        ld (COL),hl
        xor a
        ld (MODE),a
        ld a,(ROOM)
        ld hl,RNAMES-1
        call NTHSAY
        call FLUSH
        call NEWLINE
        call CLOCK
        ld a,(DARK)
        or a
        jr z,.lit
        ld a,M_LIEU_NOIR
        call MSGRAW
        call FLUSH
        jr .rule
.lit:   ld a,(ROOM)
        ld hl,RTEXTS-1
        call NTHSAY
        ld a,V_DECRIRE
        call EVERY
        ld a,(ROOM)
        call LIST
        ld a,M_SORTIES
        call MSGNL
        call EXITS
.exit:  ld a,(hl)
        inc hl
        call WAY
        cp 6
        jr nc,.skip
        push hl
        push bc
        ld hl,DIRS-1
        inc a
        push af
        push hl
        call SPACE
        pop hl
        pop af
        call NTHSAY
        pop bc
        pop hl
.skip:  djnz .exit
        call FLUSH
.rule:  call NEWLINE
        ld hl,(CUR)
        add hl,hl               ; sa rangee
        add hl,hl
        ld a,h
        sub VIDEO*4/256
        push af
        call RULER
        pop af
        inc a
        ld hl,TOP
        ld b,(hl)               ; le haut a raccourci : effacer dessous
        ld (hl),a
        sub b
        jr nc,.same
        neg
        ld b,a
        ld a,(hl)
        call ROWADR
.clear: push bc
        call CLRROW
        pop bc
        djnz .clear
.same:  pop hl
        ld (COL),hl
        pop hl
        ld (CUR),hl
        ld a,1
        ld (MODE),a
        ret

DIRS:   DB "NORD",0,"SUD",0,"EST",0,"OUEST",0,"HAUT",0,"BAS",0

; L'heure et les points, a droite de la premiere rangee.
CLOCK:  ld hl,(CUR)
        push hl
        ld hl,VIDEO+45
        ld (CUR),hl
        ld a,2
        ld (MODE),a
        ld a,(MINS)
        ld c,18
        sub 30
        jr nc,.hour
        add a,60
        dec c
.hour:  cp 60
        jr c,.min
        sub 60
        inc c
        jr .hour
.min:   push af
        ld a,c
        call NUM
        ld a,'H'
        rst 10H
        pop af
        cp 10
        push af
        ld a,'0'
        call c,PUTC
        pop af
        call NUM
        ld a,M_POINTS
        call MSGON
        ld a,(SCORE)
        call SPNUM
        xor a
        ld (MODE),a
        pop hl
        ld (CUR),hl
        ret

CLS:    ld hl,VIDEO
        ld de,VIDEO+1
        ld bc,1023
        ld (hl),' '
        ldir
        ret

; ======================================================================
; LE CLAVIER
; ======================================================================
; La ligne tapee, dans LINE. Haut rappelle la precedente.
READLINE: call NEWPARA
        ld a,'>'
        call .echo
        ld a,' '
        call .echo
        ld a,1                  ; la reponse ira a la ligne
        ld (COL),a
        ld a,(LEN)
        ld d,a                  ; longueur de l'ancienne
        ld e,0
.key:   ld hl,(CUR)
        ld (hl),5FH
        push de
        call KEY
        pop de
        cp KLEFT
        jr z,.back
        cp KENTER
        jr z,.enter
        cp KBREAK
        jr z,.quit
        cp KUP
        jr z,.last
        cp 5BH
        jr nc,.key
        ld c,a
        ld a,e
        cp 58
        jr nc,.key
        call .at
        ld (hl),c
        ld a,c
        inc e
        call .echo
        jr .key
.back:  ld a,e
        or a
        jr z,.key
        dec e
        ld hl,(CUR)
        ld (hl),' '
        dec hl
        ld (CUR),hl
        jr .key
.last:  ld a,e
        or a
        jr nz,.key
        ld a,d
        or a
        jr z,.key
.redo:  call .at
        ld a,(hl)
        inc e
        call .echo
        ld a,e
        cp d
        jr c,.redo
        jr .key
.quit:  call QUIT
        call NEWPARA
        jr READLINE
.enter: ld a,e
        or a
        jr z,.key
        ld (LEN),a
        call .at
        ld (hl),0
        ld hl,(CUR)
        ld (hl),' '
        ld hl,LINE
        ld (NEXTW),hl
        ret
.at:    ld hl,LINE
        ld b,l
        ld a,e
        add a,b
        ld l,a
        ret
.echo:  ld hl,(CUR)
        ld (hl),a
        inc hl
        ld (CUR),hl
        ret

; Attend une touche, dans A. En demonstration, la tape a la place du joueur.
KEY:    ld a,(DEMO)
        or a
        jr nz,.robot
        ld hl,KEYS              ; retour arriere tenu : il se repete
        ld a,(hl)
        and 20H
        ld hl,HOLDC
        jr z,.free
        inc (hl)
        ld a,(hl)
        cp 40
        jr c,.scan
        ld (hl),35
        ld a,KLEFT
        ret
.free:  ld (hl),a
.scan:  call SCAN
        or a
        jr z,KEY
        ret
.robot: ld b,8
        call STILL
        ld hl,(NEXTC)
        ld a,(hl)
        or a
        jp z,TITLE
        inc hl
        ld (NEXTC),hl
        cp '@'
        ret nz
        ld b,0                  ; cinq secondes pour lire
        call STILL
        call STILL
        ld a,KENTER
        ret

; Une touche, ou un repos pendant la demonstration.
WAITKEY: ld a,(DEMO)
        or a
        jr z,KEY
        ld b,255
; Attend B centiemes ; pendant la demonstration, une touche rend le titre.
STILL:  push bc
        call SCAN
        pop bc
        or a
        jp nz,TITLE
        djnz STILL
        ret

RELEASE: call SCAN
        ld a,(ANYKEY)
        or a
        jr nz,RELEASE
        ret

; Touche qui vient d'etre enfoncee, dans A, ou 0. Dure 1/100 s.
SCAN:   ld bc,640
.wait:  dec bc
        ld a,b
        or c
        jr nz,.wait
        ld a,(SEED)             ; le hasard vient du temps que prend le joueur
        inc a
        ld (SEED),a
        ld hl,3801H
        ld de,MATRIX
.row:   ld a,(de)
        cpl
        and (hl)
        ld c,a
        ld a,(hl)
        ld (de),a
        ld a,c
        or a
        jr nz,.hit
        inc de
        ld a,b
        add a,8
        ld b,a
        sla l
        jp p,.row
        xor a
        ret
.hit:   rrca
        jr c,.code
        inc b
        jr .hit
.code:  ld a,b                  ; 0 a 26 : @ a Z ; 32 : chiffres, signes ; 48...
        cp 55
        jr z,.blank
        cp 48
        jr c,.char
        add a,KENTER-48
        ret
.blank: ld a,' '
        ret
.char:  add a,40H
        cp 60H
        ret c
        sub 30H
        cp 3CH
        jr c,.shift
        xor 10H
.shift: ld b,a
        ld a,(SHIFT)
        rra
        ld a,b
        ret nc
        xor 10H
        ret

RND:    push hl
        ld hl,SEED
        ld a,r
        add a,(hl)
        rlca
        ld (hl),a
        pop hl
        ret

; ======================================================================
; LA CASSETTE
; ======================================================================
; A 500 bauds, comme la ROM : zeros, A5, puis TMAGIC (PARTIE et six lettres pour
; le jeu), STATE et la somme.
SAVE:   ld a,M_REC
        call MSG
        call WAITKEY
        cp KENTER
        ret nz
        rst 8
        DB M_ECRIT
        ld de,0
        ld b,d
.lead:  call WBYTE
        djnz .lead
        ld e,0A5H
        call WBYTE
        ld hl,TMAGIC
        ld b,12
        call .block
        ld hl,STATE
        ld b,STATELEN
        call .block
        ld e,d
        call WBYTE
        xor a
        out (0FFH),a
        rst 8
        DB M_SAUVE
        ret
.block: ld e,(hl)
        inc hl
        call SUM
        call WBYTE
        djnz .block
        ret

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

; Lit dans OLD, et ne remplace la partie que si tout est juste.
LOAD:   ld sp,STACK
        call CLS
        ld a,1
        ld (MODE),a
        ld (TOP),a
        dec a
        ld (LINES),a
        call BOTTOM
        rst 8
        DB M_PLAY
        ld a,4
        out (0FFH),a
        ld de,0
.sync:  call RBIT
        ld a,e
        cp 0A5H
        jr nz,.sync
        ld hl,TMAGIC
        ld b,12
.name:  call RBYTE
        call SUM
        ld a,e
        cp (hl)
        jr nz,.bad
        inc hl
        djnz .name
        ld hl,OLD
        ld b,STATELEN
.read:  call RBYTE
        call SUM
        ld (hl),e
        inc hl
        djnz .read
        call RBYTE
        ld a,d
        cp e
        jr nz,.bad
        ld hl,OLD               ; meme histoire, lieu possible
        ld a,(hl)
        cp MARK
        jr nz,.bad
        inc hl
        ld a,(hl)
        dec a
        cp NROOM
        jr nc,.bad
        xor a
        out (0FFH),a
        call RESTORE
        call FRESH
        rst 8
        DB M_CHARGE
        jp TURN
.bad:   xor a
        out (0FFH),a
        rst 8
        DB M_ILLISIBLE
        call WAITKEY
GIVEUP: ld a,(ROOM)             ; une partie etait en cours
        or a
        jp z,TITLE
        call FRESH
        jp TURN

; Lit E, garde tout sauf A.
RBYTE:  push bc
        ld c,8
.bit:   call RBIT
        dec c
        jr nz,.bit
        pop bc
        ret

; Attend une impulsion et fait entrer le bit suivant dans E. BREAK abandonne.
RBIT:   ld a,(KEYS)
        and 4
        jr nz,.quit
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
.quit:  xor a
        out (0FFH),a
        ld sp,STACK
        jr GIVEUP

TMAGIC: DB "PARTIEPHARE "

; ======================================================================
; LA FIN
; ======================================================================
FINALE: call CLS
        ld de,VIDEO
        ld hl,ISLAND
        call UNPACK
        ld a,8
        call RULER
        ld a,9
        ld (TOP),a
        xor a
        ld (LINES),a
        call BOTTOM
        ld a,(ENDING)
        add a,M_FIN1-1
        call MSG
        call POINTS
        rst 8
        DB M_RECOMMENCER
        ld hl,SWEEP
.frame: ld a,(ENDING)           ; le feu de cette fin-la
        dec a
        ld (BEAM),a
        ld de,VIDEO
        cp 4
        call c,SHINE
        ld b,6
.look:  push hl
        push bc
        call SCAN
        pop bc
        pop hl
        cp 'A'
        jr z,.undo
        cp ' '
        jp z,TITLE
        ld a,(DEMO)
        or a
        jp nz,TITLE
        djnz .look
        jr .frame
.undo:  call RESTORE
        call FRESH
        rst 8
        DB M_ANNULE
        jp TURN

; Une image du faisceau : HL dans SWEEP, avance ; DE, haut du dessin de l'ile.
; BEAM : 0 eteint, 1 blanc, au-dela rouge, donc plus sombre.
SHINE:  ld a,(hl)
        inc hl
        cp 0FFH
        jr nz,.on
        ld hl,SWEEP
        ld a,(hl)
        inc hl
.on:    push hl
        ld b,a                  ; longueur du faisceau
        ex de,hl
        ld de,WIDE+48
        add hl,de               ; la lanterne
        ld a,(BEAM)
        dec a
        ld c,0BFH
        jr z,.lit
        ld c,99H
        jp p,.lit
        ld c,80H
.lit:   ld d,1                  ; distance
.cell:  ld a,b
        cp d
        ld a,c
        jr nc,.in
        ld a,80H
.in:    ld (hl),a
        ld e,a
        ld a,d
        cp 14
        jr c,.thin
        push hl
        push bc
        ld a,d
        cp 30
        ld bc,8FBCH
        jr nc,.edge
        ld bc,83B0H
.edge:  push de
        ld de,-64
        add hl,de
        pop de
        ld a,e
        and c
        or 80H
        ld (hl),a
        push de
        ld de,128
        add hl,de
        pop de
        ld a,e
        and b
        or 80H
        ld (hl),a
        pop bc
        pop hl
.thin:  dec hl
        inc d
        ld a,d
        cp 49
        jr nz,.cell
        pop hl
        ret

; Longueurs du faisceau, image par image.
SWEEP:  DB 0,0,0,2,5,10,18,30,48,48,30,18,10,5,2,0,0,0FFH

; Deplie en DE le dessin HL.
UNPACK: ld a,(hl)
        inc hl
        or a
        ret z
        jp p,.blank
        cp 0C0H
        jr nc,.run
        ld (de),a
        inc de
        jr UNPACK
.blank: ld b,a
        ld a,80H
        jr .fill
.run:   sub 0C0H
        ld b,a
        ld a,(hl)
        inc hl
.fill:  ld (de),a
        inc de
        djnz .fill
        jr UNPACK

; ======================================================================
; LES SONS
; ======================================================================
; Le son C. Chaque note : demi-periode de 1 a 127, plus 128 pour un souffle,
; puis nombre de demi-periodes ; 0 pour finir. Une demi-periode vaut 50 cycles.
PLAY:   push hl
        ld a,c
        inc a
        ld hl,SOUNDS-1
        call NTH
.note:  ld a,(hl)
        inc hl
        or a
        jr z,.end
        ld c,a
        ld b,(hl)
        inc hl
        ld d,1
.half:  ld a,c
        add a,a
        ld a,d
        jr nc,.tone
        ld a,0                  ; 128 : silence
        call nz,RND
.tone:  and 3
        out (0FFH),a
        ld a,d
        xor 3
        ld d,a
        ld a,c
        and 7FH
        ld e,a
.wait:  ex (sp),hl
        ex (sp),hl
        dec e
        jr nz,.wait
        djnz .half
        jr .note
.end:   out (0FFH),a
        pop hl
        ret

SOUNDS: DB 90,30,80,30,140,60,0                                         ; porte
        DB 9,120,8,60,9,120,0                                           ; cloche
        DB 40,40,37,40,40,40,34,40,0                                    ; poulie
        DB 130,250,131,120,130,250,0                                    ; allumette
        DB 132,200,133,200,132,200,0                                    ; tissu
        DB 100,30,127,30,160,60,0                                       ; trappe
        DB 60,20,50,20,60,20,50,20,60,20,0                              ; machine
        DB 136,200,40,60,30,80,24,100,20,160,0                          ; feu
        DB 160,60,142,200,134,250,146,200,160,90,0                      ; vague
        DB 127,250,127,250,128,20,127,250,0                              ; sirene
        DB 18,100,128,8,18,100,128,8,18,100,128,24              ; morse
        DB 18,250,128,8,18,250,128,8,18,250,128,24
        DB 18,100,128,8,18,100,128,8,18,250,0

        INCLUDE dessins.asm
        INCLUDE histoire.asm
CODEEND:

; ======================================================================
; LES VARIABLES, dans la memoire de la ROM
; ======================================================================
        ORG 4006H
STATE:  DS 1                ; la partie : MARK
ROOM:   DS 1
PREV:   DS 1                ; lieu precedent, juste apres ROOM
MINS:   DS 1                ; minutes depuis 17 h 30
SCORE:  DS 1
HINTS:  DS 1
FLAGS:  DS NFLAG
LOCS:   DS NOBJ             ; bit 7 : l'objet a ete pris une fois
STATEE:
STATELEN EQU STATEE-STATE
OLD:    DS STATEE-STATE
UNDOOK: DS 1
RV:     DS 1                ; verbe et nom cherches par RUN
RN:     DS 1
VERB:   DS 1                ; l'ordre compris, dans cet ordre
N1:     DS 1
N2:     DS 1
DEEP:   DS 1
SHORT:  DS 1
MORE:   DS 1
CONT:   DS 1                ; suite d'une ligne deja commencee
LASTV:  DS 1
LASTN:  DS 1
BEST:   DS 1
NEXTW:  DS 2
CUR:    DS 2                ; place du curseur
COL:    DS 1                ; sa colonne, juste avant WLEN
WLEN:   DS 1
WORD:   DS 40
MODE:   DS 1                ; 0 en haut, 1 dialogue, 2 tel quel
TOP:    DS 1                ; premiere rangee du dialogue
LINES:  DS 1
DARK:   DS 1
FOUND:  DS 1
WHERE:  DS 1
ENDING: DS 1
BEAM:   DS 1
DEMO:   DS 1
NEXTC:  DS 2
WAITING: DS 2
SEED:   DS 1
HOLDC:  DS 1
MATRIX: DS 7
LEN:    DS 1
WBUF:   DS 16
LINE:   DS 60               ; dans une seule page
SCRIPT: DS 200
VAREND:

        END START
