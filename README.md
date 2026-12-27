# Lumitram 80

**Un émulateur de TRS-80 Model I pour Windows, à utiliser comme la vraie machine.**

On allume avec le bouton Power, on glisse une cassette dans le magnétophone, on appuie sur PLAY et on attend que les étoiles clignotent. Comme en 1978, mais en plus rapide si on le souhaite.

![Lumitram 80 : le moniteur, le clavier et le magnétophone à cassettes, avec le jeu LA NUÉE à l'écran](docs/images/accueil.jpg)

> [!IMPORTANT]
> Le programme est complet, mais il a besoin des **deux ROM du TRS-80**, qui ne sont pas fournies. Voir [Les deux ROM](#les-deux-rom).

## Ce qu'il fait

- **La machine :** un TRS-80 Model I Level II de 48 Ko, avec son BASIC, ses graphismes en 128 x 48 points et le son de sa prise cassette.
- **L'image est l'interface :** Power, les boutons du moniteur et les six touches du magnétophone se cliquent. Les bobines tournent pendant la lecture.
- **Les cassettes :** lecture et enregistrement, à la vitesse d'époque (500 bits par seconde) ou en quelques secondes.
- **Le processeur :** Z80 à 1,77 MHz comme l'original, ou aussi vite que possible.
- **L'écran :** effet de tube cathodique, blanc ou vert, avec un zoom.
- **Le clavier :** AZERTY pris en charge, chaque touche donne le caractère attendu.
- **Une aide complète** à l'écran, en français, avec la touche `F1`.
- **Quinze jeux originaux offerts :** LA NUÉE, FOND DE CALE, QUI S'Y FROTTE, GARE AU GRISOU, MONTE-EN-L'AIR, MÈCHE COURTE, LES OUBLIETTES, CASSE-CARREAUX, DU TAC AU TAC, À PAS DE LOUP, LE PHARE NE RÉPOND PLUS, LE PLANCHER DES VACHES, CHEF-LIEU, LACETS et DERNIER RANG, un jeu d'échecs.

| Écrire en BASIC | Dessiner, en phosphore vert |
|---|---|
| ![Un jeu de devinette écrit en BASIC](docs/images/basic.jpg) | ![Deux courbes tracées par un programme BASIC, écran agrandi](docs/images/dessin.jpg) |

## Installer

Il faut Windows 10 ou 11, en 64 bits. Deux fichiers au choix, dans les versions publiées (*Releases*) du projet :

| Fichier | Pour qui |
|---|---|
| `Lumitram80-Setup.exe` | Installation classique, avec raccourcis. Aucun droit administrateur demandé |
| `Lumitram80-portable.zip` | Sans installation : décompresser, puis lancer `Lumitram80.exe`. Convient à une clé USB |

Au premier lancement :

- **Windows peut afficher « éditeur inconnu »**, car le programme n'est pas signé par un certificat payant. Choisir *Informations complémentaires*, puis *Exécuter quand même*.
- **Un antivirus peut l'essayer à l'abri :** une première fenêtre s'ouvre, se ferme, puis la vraie apparaît jusqu'à 30 secondes plus tard.

## Les deux ROM

Les ROM contiennent le BASIC et le système du TRS-80. On en trouve des copies en ligne, mais elles restent protégées par le droit d'auteur : ce projet ne les fournit pas et n'indique pas où les télécharger. Si vous avez la machine, vous pouvez lire le contenu de ses puces. Dans tous les cas, vérifiez ce que la loi de votre pays autorise.

| ROM | Taille | Place sur la carte mère | Adresse | CRC-32 de la version 1.3 |
|---|---|---|---|---|
| **ROM 1**, ou ROM A | 8 Ko | Support **Z33** | `0000` à `1FFF` | `8D7C283C` |
| **ROM 2**, ou ROM B | 4 Ko | Support **Z34** | `2000` à `2FFF` | `55B3AD13` |

Sans elles, le programme montre la carte mère avec ses deux supports vides :

![La carte mère avec les supports Z33 et Z34 vides, et la marche à suivre](docs/images/carte.jpg)

Pour les mettre en place, au choix :

- cliquer sur un support et choisir le fichier ;
- glisser les fichiers sur la fenêtre ;
- les copier dans le dossier `ROM` : `Documents\TRS-80\ROM` pour la version installée, à côté de `Lumitram80.exe` pour la version portable.

Le nom des fichiers est libre : chaque ROM est reconnue à son contenu. Un fichier unique de 12 Ko qui contient les deux convient aussi, comme un fichier ROM B de 8 Ko, dont seule la première moitié sert.

La version 1.3 du Level II est celle qui a été essayée. Les autres versions Level II sont acceptées, sans garantie. Les ROM Level I sont refusées.

## Premiers pas

1. Cliquer sur **Power**, ou taper `ENTER`.
2. À la question `MEM SIZE?`, taper encore `ENTER`.
3. Le BASIC répond `READY`. Essayer `PRINT 2+2`.

Pour lancer un programme : `F2`, choisir la cassette, `ENTER`, puis `F3`.

### Les touches

| Touche | Action | Touche | Action |
|---|---|---|---|
| `F1` | Aide | `F7` | Effet de tube cathodique |
| `F2` | Liste des cassettes | `F8` | Processeur : époque ou rapide |
| `F3` | Charger et lancer | `F9` | Carte mère et ROM |
| `F4` | Cassette : époque ou rapide | `F10` | Écran blanc ou vert |
| `F5` | Rembobiner | `F11` | Zoom sur l'écran |
| `F6` | Son | `F12` | Redémarrer la machine |

`Échap` sert de touche BREAK et `Début` de touche CLEAR. Le clavier dessiné est un décor : il faut taper sur le vôtre.

![Le menu de l'aide, affiché dans l'écran](docs/images/aide.jpg)

### Ajouter des programmes

Copier les fichiers dans `Documents\TRS-80\Cassettes`, ou dans le dossier `Cassettes` de la version portable, puis taper `F2`. On peut aussi glisser un fichier sur la fenêtre.

Formats acceptés : `.cas`, `.bas`, `.cmd`, `.dsk`, `.dmk` et `.zip`. Un programme BASIC écrit dans le Bloc-notes et enregistré en `.bas` fonctionne directement.

Beaucoup de programmes de l'époque sont encore protégés. Aucun n'est fourni ici.

### Enregistrer ses programmes

Cliquer sur **REC**, taper `CSAVE"A"`, puis `ENTER`. Une nouvelle cassette `.cas` est créée, sans jamais en effacer une autre.

## LA NUÉE

![Une partie de LA NUÉE : un canon tire sur des rangées d'insectes](docs/images/nuee.gif)

Des insectes géants fondent sur la récolte. Un canon à eau et quatre meules de foin la défendent, mais le foin s'use. Toucher la reine le fait repousser.

LA NUÉE a été écrite pour ce projet, en assembleur Z80. La cassette fait 5 Ko et vise aussi un vrai Model I Level II de 16 Ko, où elle n'a pas encore été essayée.

Lancer : `F2`, `NUEE.CAS`, `ENTER`, `F3`. Flèches pour se déplacer, `Espace` pour tirer, `P` pour la pause, `Échap` pour abandonner.

## FOND DE CALE

![Une partie de FOND DE CALE : une grue empile des colis dans la cale d'un navire](docs/images/cale.gif)

Une grue charge un navire. Un rang complet est arrimé et disparaît ; huit rangs font un voyage, et le suivant va plus vite. Mais le poids compte : si le chargement penche trop, les colis glissent vers le côté lourd. Un rang arrimé quand le navire est à plat rapporte le double.

Ce jeu a aussi été écrit pour ce projet, en assembleur Z80, pour 16 Ko. Lui non plus n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `CALE.CAS`, `ENTER`, `F3`. Flèches gauche et droite pour déplacer, haut pour tourner, bas pour descendre, `Espace` pour lâcher, `P` pour la pause, `M` pour la musique, `Échap` pour abandonner.

## QUI S'Y FROTTE

![Une partie de QUI S'Y FROTTE : un hérisson ramasse des graines dans un labyrinthe de haies, poursuivi par quatre bêtes](docs/images/frotte.gif)

Un hérisson ramasse les graines d'un jardin de haies. Quatre bêtes le poursuivent, chacune à sa façon : le renard fonce droit sur lui, la fouine lui coupe la route, le blaireau le prend à revers et le matou se ravise au dernier moment. Une châtaigne lui hérisse les piquants : pendant quelques secondes, ce sont les bêtes qui fuient. Un passage sous la haie mène d'un bord à l'autre, et les bêtes y peinent.

C'est un jeu de poursuite dans l'esprit des salles de 1980, avec ses propres personnages, son labyrinthe et sa musique. Il est écrit en assembleur Z80 et tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `FROTTE.CAS`, `ENTER`, `F3`. Flèches pour se diriger, `P` pour la pause, `M` pour le bruit de fond, `Échap` pour abandonner.

## GARE AU GRISOU

![Une partie de GARE AU GRISOU : un mineur creuse des galeries entre les rochers pour ramasser des lampes](docs/images/grisou.gif)

Un mineur descend dans seize puits éboulés pour en remonter les lampes. Les rochers tombent dès qu'on creuse dessous et roulent les uns sur les autres. Le grisou monte, glisse sous les voûtes et saute à l'approche d'une flamme ou sous un choc. L'eau envahit les galeries, des rats rôdent, et l'air est compté. Quelques étais, qu'on pose et qu'on reprend, retiennent ce qui menace.

C'est un jeu de réflexion et d'adresse dans l'esprit des années 80, avec ses propres règles, ses puits, ses dessins et sa musique. Une solution de chaque puits a été trouvée et rejouée dans le jeu. Il est écrit en assembleur Z80 et tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `GRISOU.CAS`, `ENTER`, `F3`. Flèches pour avancer et creuser, `Espace` avec une flèche pour creuser, prendre une lampe ou poser un étai sans avancer, `P` pour la pause, `R` pour recommencer, `Échap` pour abandonner. Au titre, gauche et droite choisissent le puits de départ : 1, 5, 9 ou 13.

## MONTE-EN-L'AIR

![Une partie de MONTE-EN-L'AIR : un ramoneur grimpe aux échelles d'une façade et saute par-dessus des pots de fleurs](docs/images/monte.gif)

Une pie a volé la brosse d'or d'un ramoneur. Il la poursuit de façade en façade, d'échelle en échelle, sous les pots de fleurs qu'elle fait rouler. Les fils à linge l'emportent et changent de sens, les nacelles d'un échafaudage montent et descendent dans le vide, des chats et des pigeons lui barrent la route. À la fin de chaque quartier, il faut ramoner toutes les cheminées, entre deux bouffées de suie.

C'est un jeu d'adresse dans l'esprit des salles d'arcade des années 80, avec ses propres personnages, ses huit façades, ses dessins et sa musique. Chaque façade a été gagnée dans le jeu par un robot. Il est écrit en assembleur Z80 et tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `MONTE.CAS`, `ENTER`, `F3`. Flèches pour marcher et grimper, `Espace` pour sauter, `P` pour la pause, `M` pour la musique, `Échap` pour abandonner. Au titre, gauche et droite choisissent la façade de départ : 1 ou 5.

## MÈCHE COURTE

![Une partie de MÈCHE COURTE : quatre artificiers posent des marrons d'air entre les maisons d'une place de village](docs/images/meche.gif)

Des artificiers rivaux se disputent la place du village. Chacun pose des marrons d'air, qui éclatent en croix, font sauter les caisses et barrent le passage en attendant. La poudre au sol porte le feu de case en case, les barils partent à la première flamme, et les caisses cachent du matériel : marrons en plus, portée, chaussures, seau d'eau, sac de poudre percé, mèche plus courte. Au bout de 90 secondes, le bouquet final tombe du ciel. Le dernier debout gagne.

On joue seul contre un à trois rivaux, sur huit places, ou à deux sur le même clavier, avec ou sans rivaux : le premier à trois manches gagne le concours. Les rivaux prévoient les éclats, coupent la route et vérifient qu'ils ont une sortie avant de poser.

C'est un jeu dans l'esprit des années 80, avec ses propres personnages, ses places, ses dessins et sa musique. Il est écrit en assembleur Z80 et tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `MECHE.CAS`, `ENTER`, `F3`. Seul : flèches pour marcher, `Espace` ou `Entrée` pour poser. À deux : flèches et `Entrée` contre `E` `S` `D` `F` et `Espace`. `P` pour la pause, `M` pour la musique, `Échap` pour abandonner. Au titre, gauche et droite choisissent le jeu.

## LES OUBLIETTES

![Une partie de LES OUBLIETTES : un prisonnier explore un souterrain à la lueur d'une chandelle](docs/images/oubli.gif)

Neuf étages de souterrains, neuf prisonniers oubliés, une seule chandelle. À chaque étage, une clef cachée ouvre la grille d'un oublié, qui vous apprend son métier : le forgeron affûte votre arme, l'herboriste reconnaît les fioles, le portier connaît les plans. Tout en bas, le geôlier garde la dernière clef.

La chandelle fond à chaque tour. Elle éclaire autour de vous et soigne vos blessures ; plus elle est courte, moins vous voyez. Rien ne bouge tant que vous ne bougez pas. Dix sortes de bêtes et de gardes rôdent ou dorment, et une bête surprise dans son sommeil souffre deux fois plus. Des fioles sans étiquette, des armes, des cottes et des pièges sont semés au hasard.

Les souterrains sont tirés au sort à chaque partie, et la mort y est définitive. `R`, à la page de titre, redonne les mêmes. Trois niveaux de difficulté.

C'est un jeu dans l'esprit des explorations de souterrains des années 80, avec ses propres règles, ses personnages, ses dessins et sa musique. Il est écrit en assembleur Z80 et tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `OUBLI.CAS`, `ENTER`, `F3`. Flèches pour marcher et frapper, `Entrée` pour ouvrir le sac, `1` à `6` pour se servir d'un objet, `Espace` pour descendre ou lancer un couteau, `A` pour attendre, `E` pour rejoindre l'escalier déjà vu, `M` pour la musique, `Échap` pour abandonner. Au titre, gauche et droite choisissent la difficulté.

## CASSE-CARREAUX

![Une partie de CASSE-CARREAUX : un vitrier et son apprenti renvoient une balle vers une verrière avec leur planche](docs/images/verre.gif)

Un vitrier n'a plus d'ouvrage : la nuit, il va casser les carreaux de la ville. Son apprenti et lui courent sous les verrières avec une planche, qui renvoie la balle.

Un carreau se fend, puis casse, et ses éclats fendent ceux du dessous. Un pan qui ne tient plus à rien s'effondre d'un bloc : mieux vaut couper l'attache d'un lustre que casser ses carreaux un à un. Le fer ne casse pas, et porte ce qui l'entoure. Un concurrent descend au bout d'une corde pour reposer des vitres, des papillons de nuit dévient la balle, et les vitraux cachent des cadeaux : rallonge, mastic, diamant de vitrier, trois balles. Vingt-quatre éclats ramassés font une bâche, qui sauve la balle une fois.

C'est un jeu d'adresse dans l'esprit des salles d'arcade, avec ses propres règles, ses personnages, ses douze verrières, ses dessins et sa musique. Il est écrit en assembleur Z80 et tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `VERRE.CAS`, `ENTER`, `F3`. Flèches pour courir, `Espace` pour lancer la balle, ou lever la planche au bon moment et frapper fort, `P` pour la pause, `M` pour la musique, `Échap` pour abandonner. Au titre, gauche et droite choisissent la verrière de départ : 1, 5 ou 9.

## DU TAC AU TAC

![Un échange de DU TAC AU TAC : deux raquettes, un filet pointillé, une balle carrée et le score en gros chiffres](docs/images/tac.gif)

Une balle, deux raquettes, un filet : un jeu dans l'esprit des premières bornes des années 70, avec leur écran noir, leurs gros chiffres et trois sons pour toute musique. Vous êtes à gauche, la machine à droite.

Le bord de la raquette renvoie la balle de biais, le milieu tout droit, et la balle accélère au fil de l'échange. Le premier à onze points gagne.

La machine a neuf niveaux. Elle ne triche pas : elle met un temps à réagir, court plus ou moins vite et juge mal la chute de la balle, de moins en moins à mesure que le niveau monte. Battez-la, et elle passe au niveau suivant. Entre deux points, elle donne son avis.

Écrit en assembleur Z80, il tient en un peu plus de 4 Ko et tourne à 60 images par seconde à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `TAC.CAS`, `ENTER`, `F3`. Flèches haut et bas pour la raquette, `P` pour la pause, `Échap` pour abandonner. Au titre, gauche et droite choisissent le niveau.

## À PAS DE LOUP

![Une nuit de À PAS DE LOUP : les haies du labyrinthe en 3D, la lune au bout d'une allée, puis la gueule du loup](docs/images/loup.gif)

La nuit, vos agneaux se sont égarés dans un labyrinthe de haies. Vous le parcourez en 3D, à la première personne. Un loup y marche aussi.

Il chasse à l'oreille, et parfois au flair. Courir s'entend de loin, marcher presque pas, rester immobile pas du tout. Vous l'entendez aussi : une flèche, en bas de l'écran, montre d'où viennent ses pas. Un caillou lancé au loin l'envoie voir ailleurs. S'il vous voit au bout d'une allée, il accourt : il faut le semer, et le souffle est compté.

Quand tous les agneaux sont retrouvés, le portail s'ouvre. Il est toujours au nord, sous la lune. Les haies sont tirées au sort à chaque nouvelle nuit. Il y a huit nuits, puis elles recommencent avec un loup plus vif. Une nuit passée sans être vu vaut un berger de plus.

La vue tourne librement, à environ dix images par seconde, à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Écrit en assembleur Z80, le jeu n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `LOUP.CAS`, `ENTER`, `F3`. Flèches pour marcher et tourner, `Espace` et haut pour courir, `Espace` et bas pour faire demi-tour, `ENTER` pour lancer un caillou, `P` pour la pause, `Échap` pour abandonner. Au titre, gauche et droite choisissent la nuit de départ : 1, 3 ou 5.

## LE PHARE NE RÉPOND PLUS

![Le début de LE PHARE NE RÉPOND PLUS : la cale, la lande et sa chèvre, la cour du phare, et les premiers ordres tapés](docs/images/phare.gif)

Novembre 1911. Le phare de La Sourde est éteint depuis deux nuits, et son gardien ne répond plus. On vous envoie voir. La mer vient de casser votre canot, et un paquebot passe à neuf heures et demie du soir.

C'est une aventure en texte : on lit, on tape ce que l'on veut faire. Le jeu comprend des phrases entières, « DONNER LE PAIN A LA CHEVRE », et plusieurs ordres sur une ligne. L'horloge avance d'une minute à chaque ordre, et la marée n'attend pas.

`ANNULER` défait le dernier ordre, même après la fin. `INDICE` donne un coup de pouce. `SAUVER` garde la partie sur une cassette. Il y a dix-sept lieux et cinq fins.

Les textes, compressés, tiennent avec le jeu dans un Model I de 16 Ko, à la vitesse d'origine. Écrit en assembleur Z80, le jeu n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `PHARE.CAS`, `ENTER`, `F3`. Le chargement demande plus de quatre minutes à la vitesse d'époque ; `F4` l'accélère. `Espace` commence, `C` reprend une partie sauvée. `AIDE` rappelle l'essentiel.

## LE PLANCHER DES VACHES

![Une partie de LE PLANCHER DES VACHES : le ballon descend son crochet, soulève une vache qui se balance et la ramène au pré](docs/images/vaches.gif)

La rivière déborde. Le troupeau s'est perché où il a pu : sur une butte, un toit, un wagon. Vous le ramenez au pré, une bête à la fois, au bout de la corde d'un ballon.

Le ballon a de l'inertie, et la vache se balance dessous. Si elle cogne trop fort, elle se décroche. Le vent change avec l'altitude : des brins de paille le montrent. Pendant ce temps, l'eau monte. Une vache rattrapée nage et part avec le courant ; on peut encore la repêcher. Posée en douceur, elle rapporte 150 points. Lâchée de haut, elle est vexée, et n'en vaut que 50.

Il y a douze tableaux, avec un clocher, un moulin, un pont coupé, des oies et un orage. Ils recommencent ensuite avec une crue plus vive.

Le jeu tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Écrit en assembleur Z80, il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `VACHES.CAS`, `ENTER`, `F3`. Haut pour chauffer, bas pour refroidir, gauche et droite pour pédaler, `Espace` pour lâcher la vache, `P` pour la pause, `M` pour la musique, `Échap` pour abandonner. Au titre, gauche et droite choisissent le tableau de départ : 1, 5 ou 9.

## CHEF-LIEU

![Une partie de CHEF-LIEU : le maire trace des rues et bâtit, les charrettes roulent, le bourg grandit](docs/images/chef.gif)

Mai 1884 : vous voilà maire de Trifouilly. En mai 1904, le préfet choisira le chef-lieu : vous, ou Saint-Glinglin, le bourg d'à côté.

Tracez des rues, donnez des terrains à bâtir, du travail, de l'eau, une halle, une école. Les maisons poussent d'elles-mêmes là où le quartier leur plaît, et déclinent là où il leur déplaît. Les ateliers donnent du travail, mais leur fumée chasse les beaux quartiers. En bas de l'écran, on lit ce qui manque à la case sous le curseur.

Il faut aussi tenir la caisse, régler l'impôt, se méfier du feu et des crues, et répondre aux grincheux : une promesse tenue réjouit le bourg, une promesse oubliée se paie en mai. On vote tous les quatre ans, et les habitants deviennent plus exigeants avec le temps.

La vallée est nouvelle à chaque partie. Le voisin est endormi, actif ou enragé. Sans compter les pauses, les vingt ans durent un quart d'heure, et la moitié en vitesse rapide.

Le jeu tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Écrit en assembleur Z80, il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `CHEF.CAS`, `ENTER`, `F3`. Les flèches déplacent le curseur, une lettre choisit quoi bâtir, `Espace` bâtit. `ENTER` ouvre le catalogue, `B` la mairie, `S` change la vitesse, `P` met en pause, `Échap` abandonne. Au titre, gauche et droite choisissent le voisin.

## LACETS

![Une partie de LACETS : un autocar vu de dos monte une route de gorge, entre la paroi et le vide](docs/images/lacets.gif)

Un soir de 1931, le dernier autocar doit passer le col avant la neige. Douze voyageurs, une poule sur le toit, six étapes.

La route défile en relief. Les parois cachent la sortie des virages : fiez-vous aux panneaux. On croise des autos, des charrettes, des cyclistes, des rochers, et des bêtes que le klaxon fait fuir.

Trop lentement, la neige ferme la route. Trop vite, les voyageurs ont mal au cœur et finissent à pied. En montée, forcer fait bouillir le radiateur ; en descente, ce sont les freins qui brûlent. Au relais, chaque voyageur encore à bord et chaque seconde d'avance rapportent des points.

Après le terminus, un nouveau voyage commence, avec moins de temps. Un voyage dure environ huit minutes.

Le jeu tourne à la vitesse d'origine, 1,77 MHz, sur un Model I de 16 Ko. Écrit en assembleur Z80, il n'a pas encore été essayé sur une vraie machine.

Lancer : `F2`, `LACETS.CAS`, `ENTER`, `F3`. Gauche et droite tournent le volant, haut accélère, bas freine, `Espace` klaxonne. `P` met en pause, `M` coupe le bruit du moteur, `Échap` abandonne. Au titre, gauche et droite choisissent l'étape de départ : 1, 3 ou 5.

## DERNIER RANG

![Une partie de DERNIER RANG : l'échiquier, les derniers coups et la réflexion de la machine](docs/images/rang.gif)

Un jeu d'échecs complet, écrit pour ce projet en assembleur Z80 : roque, prise en passant, promotion au choix, nulles par répétition, par les 50 coups ou par manque de matériel.

Sept niveaux : deux faciles, puis 2, 5, 15, 30 ou 60 secondes de réflexion au plus par coup. **La durée est la même sur tous les PC :** le jeu demande à Lumitram 80 d'accélérer le processeur pendant qu'il réfléchit, et lui seul. Le bandeau affiche alors « Z80 RAPIDE ». Un PC plus rapide n'attend pas moins, il joue mieux.

Lancer : `F2`, `RANG.CAS`, `ENTER`, `F3`. Choisir une pièce puis sa case avec les flèches et `ENTER`, ou au clavier : `E2` `ENTER` `E4` `ENTER`. `I` donne une idée, `R` reprend un coup, `J` fait jouer la machine à votre place, `T` tourne l'échiquier, `N` change de niveau. Pendant la réflexion, `J` fait jouer tout de suite. `Échap`, deux fois, pour abandonner.

**Garder une partie :** quand c'est à vous de jouer, `S`, un clic sur **REC**, puis `ENTER`. Une cassette `PARTIE-RANG-01.cas` est créée. Pour la reprendre, même un autre jour : charger le jeu, taper `L` à la page de titre, choisir la partie avec `F2`, puis `F3`. Elle revient avec tous ses coups. Une cassette abîmée est refusée.

Il demande 48 Ko. Il n'a pas été essayé sur une vraie machine, où il jouerait bien plus faiblement.

Les quinze jeux ont un mode démonstration : sans joueur, la machine joue seule au bout de deux minutes. Une touche l'arrête.

## Limites connues

- Windows seulement, interface en français seulement.
- Pas de lecteur de disquettes. Les fichiers `.dsk` et `.dmk` servent à en extraire un programme, et n'ont été essayés que sur des images fabriquées pour les tests.
- Pas d'imprimante, ni d'interface d'extension, ni de minuscules : c'est un Model I d'origine.
- Seules les cassettes à 500 bits par seconde sont lues.

## Compiler

Avec [Rust](https://www.rust-lang.org/fr) et les outils C++ de Visual Studio :

```sh
cargo run --release -p trs80-app
```

| Dossier | Contenu |
|---|---|
| `crates/trs80-core` | Processeur, mémoire, vidéo, clavier, cassette et son, sans dépendance |
| `crates/trs80-media` | Lecture et conversion des fichiers de programmes |
| `crates/trs80-app` | La fenêtre, l'image et l'aide |
| `crates/trs80-headless` | Version texte, pour les essais |
| `jeux` | LA NUÉE, FOND DE CALE, QUI S'Y FROTTE, GARE AU GRISOU, MONTE-EN-L'AIR, MÈCHE COURTE, LES OUBLIETTES, CASSE-CARREAUX, DU TAC AU TAC, À PAS DE LOUP, LE PHARE NE RÉPOND PLUS, LE PLANCHER DES VACHES, CHEF-LIEU, LACETS, DERNIER RANG et leur assembleur |
| `installer` | Fabrication des fichiers à distribuer |

Le processeur réussit les 67 épreuves de zexdoc et les 67 de zexall, avec le nombre de cycles exact. `cargo test` vérifie le cœur de l'émulateur. Les essais qui demandent les ROM ou des programmes protégés ne sont pas publiés.

## Licence

Lumitram 80, LA NUÉE, FOND DE CALE, QUI S'Y FROTTE, GARE AU GRISOU, MONTE-EN-L'AIR, MÈCHE COURTE, LES OUBLIETTES, CASSE-CARREAUX, DU TAC AU TAC, À PAS DE LOUP, LE PHARE NE RÉPOND PLUS, LE PLANCHER DES VACHES, CHEF-LIEU, LACETS et DERNIER RANG sont gratuits, sous [licence MIT](LICENSE.txt). Vous pouvez les utiliser, les modifier et les redistribuer, à condition de garder le texte de la licence. Ils sont fournis sans garantie. [DROITS.txt](DROITS.txt) précise ce que cette licence ne couvre pas.

Les bibliothèques utilisées ont leurs propres licences, jointes à chaque version distribuée.

L'image de la machine et celles de la carte mère ont été créées avec ChatGPT. Le code Rust et les quinze jeux ont été écrits avec l'aide de Claude.

TRS-80 et Radio Shack sont des marques de leurs propriétaires. Ces noms ne servent ici qu'à dire quelle machine est imitée. Lumitram 80 est un projet indépendant, sans lien avec eux ni approuvé par eux.
