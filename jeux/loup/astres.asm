; Cree par dessins.py : ne pas modifier a la main.
; La lune, 7 cases sur 3.
MOON:
        SEMI ".....XXX......","...XXX........","..XXX........."
        SEMI ".XXXX.........",".XXXX.........",".XXXXX........"
        SEMI "..XXXXX.......","...XXXXXX.....",".....XXXXX...."
; Etoiles : angle en 4 pas, rangee x 64, dessin.
STARS:  DB 6,64,90H,20,0,82H,33,128,84H,47,64,81H,62,0,0A0H,75,192,82H
        DB 88,64,88H,104,128,81H,121,0,84H,137,64,90H,152,192,82H,168,64,81H
        DB 176,0,88H,207,64,0A0H,222,128,82H,240,0,81H
STARN   EQU 16
