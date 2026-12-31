# Bupl Combat

Jeu de baston de slimes en LAN, de 2 à 12 joueurs (bots compris), inspiré de Bopl Battle.
Un coup suffit pour mourir. Le dernier en vie (ou la dernière équipe) gagne la manche. Après 45 s, l'eau monte.

- 29 pouvoirs, plus « Hasard » qui en tire un à chaque manche. Le même peut remplir plusieurs emplacements.
- Chacun pour soi, ou 2 à 4 équipes, avec ou sans tir allié.
- Un slime deux fois plus gros qu'un autre le mange au contact. Entre deux plateformes, on finit écrasé.
- Les plateformes se poussent, sortent de l'écran et se perdent. Les joueurs aussi.
- 10 arènes, chacune avec son décor.
- 7 manches spéciales : sans gravité, turbo, géants, minus, chute de pierres, grande marée, panne de courant.
- 12 chapeaux, émotes, bots à trois niveaux, musique et bruitages synthétisés par le jeu.

## Télécharger

Versions Windows et Linux (x86_64) : [dernière release](https://github.com/DidjeMatMatho/BuplCombat/releases/latest).

- Windows : extraire le zip et lancer `BuplCombat.exe`.
- Linux : `tar xzf BuplCombat-linux.tar.gz && ./BuplCombat.x86_64`

## Lancer depuis les sources

Il faut Godot 4.8 : `winget install GodotEngine.GodotEngine`, puis ouvrir `project.godot` et appuyer sur F5.

## Jouer en LAN

1. Un joueur clique sur « Héberger une partie » et autorise le jeu dans le pare-feu Windows (réseaux privés).
2. Les autres voient la partie dans leur menu. Sinon, ils tapent l'adresse IP affichée dans le salon de l'hôte.
3. En équipes : cliquer sur son slime en bas du salon pour changer de camp. L'hôte peut déplacer tout le monde.

Ports utilisés chez l'hôte : UDP 42420 (jeu) et UDP 42421 (recherche de parties).

## Donner le jeu aux copains

Dans Godot : Éditeur > Gérer les modèles d'exportation > Télécharger (une seule fois),
puis Projet > Exporter > Windows > Exporter le projet. Envoyer `build/BuplCombat.exe`.
Tout le monde doit avoir la même version : augmenter `VERSION` dans `net/net.gd` à chaque changement de règles.

## Commandes

| Action | Clavier et souris | Manette |
| --- | --- | --- |
| Bouger | ZQSD ou flèches | Stick gauche |
| Sauter (maintenir pour aller plus haut) | Espace | A |
| Viser | Souris | Stick droit, sinon gauche |
| Pouvoirs 1, 2, 3 | Clic gauche, clic droit, E | X, B, RB |
| Émotes | 1, 2, 3, 4 | Croix |
| Voir les scores | Tab | Select |
| Menu | Échap | Start |

Tout est modifiable dans Options > Commandes, sauf les sticks et la touche du menu.
Options > Mouvement règle le tremblement du dessin, partie par partie, ou l'arrête.
Le jeu démarre en plein écran fenêtré. F11 : passer en fenêtre et revenir. M : couper le son pendant une manche.

## Code

- `game/world.gd` : physique, déplacements, manches spéciales. `game/sim.gd` : les pouvoirs. Les réglages sont les constantes en haut des fichiers.
- `game/abilities.gd`, `game/maps.gd` : liste des pouvoirs et des arènes. `game/bot.gd` : les bots.
- `game/view.gd` : affichage des joueurs et objets. À côté : `platform_view`, `background`, `water`, `fx`, `post`, `hud`.
- `game/sfx.gd`, `game/music.gd` : sons et musiques, calculés au démarrage.
- `game/snapshot.gd` : ce que l'hôte envoie à chacun, limité à ce que son écran montre. Rien sur les joueurs invisibles, éclipsés ou dans la fumée, ni sur les pouvoirs des autres.
- `ui/ink.gd` : le trait commun (contours, visages, bâtons de comptage). Les palettes sont dans `game/maps.gd`.
- `ui/` : menus. `ui/settings.gd` : réglages enregistrés sur l'ordinateur.
- `net/` : connexion et déroulement du match, calculé uniquement chez l'hôte.
- `icon.png` : icône du jeu. `icon.ico` : la même, pour la barre des tâches et le `.exe` Windows.

Police : Londrina Solid, de Marcelo Magalhães (licence OFL, dans `ui/fonts/OFL.txt`).

## Tests

    godot --headless --path . --script res://tests/test_sim.gd
    godot --headless --path . --script res://tests/test_ui.gd
    powershell -File tests\run_lan_test.ps1 -Godot C:\chemin\godot_console.exe

Pour aller plus vite, `test_sim.gd` se découpe : ajouter `-- --part=base`, `powers`, `rules` ou `bots`.
Ne pas lancer le test LAN et le test d'interface en même temps : ils utilisent le même port.

## Publier une version

    git tag v1.0.0
    git push origin v1.0.0

GitHub Actions lance les tests, construit les versions Windows et Linux, puis crée la release.
Si un test échoue, rien n'est publié. Pour essayer sans publier : onglet Actions > Release > Run workflow.
