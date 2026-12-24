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
- **Un jeu original offert :** LA NUÉE.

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
| `jeux` | LA NUÉE et son assembleur |
| `installer` | Fabrication des fichiers à distribuer |

Le processeur réussit les 67 épreuves de zexdoc et les 67 de zexall, avec le nombre de cycles exact. `cargo test` vérifie le cœur de l'émulateur. Les essais qui demandent les ROM ou des programmes protégés ne sont pas publiés.

## Licence

Lumitram 80 et LA NUÉE sont gratuits, sous [licence MIT](LICENSE.txt). Vous pouvez les utiliser, les modifier et les redistribuer, à condition de garder le texte de la licence. Ils sont fournis sans garantie. [DROITS.txt](DROITS.txt) précise ce que cette licence ne couvre pas.

Les bibliothèques utilisées ont leurs propres licences, jointes à chaque version distribuée.

L'image de la machine et celles de la carte mère ont été créées avec ChatGPT. Le code Rust et LA NUÉE ont été écrits avec l'aide de Claude.

TRS-80 et Radio Shack sont des marques de leurs propriétaires. Ces noms ne servent ici qu'à dire quelle machine est imitée. Lumitram 80 est un projet indépendant, sans lien avec eux ni approuvé par eux.
