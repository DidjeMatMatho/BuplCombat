# Bupl Combat

Jeu de baston de slimes en LAN, de 2 à 12 joueurs (bots compris), inspiré de Bopl Battle.
Un coup suffit pour mourir. Le dernier en vie gagne la manche. Après 45 s, l'eau monte.

## Lancer

Il faut Godot 4.8 : `winget install GodotEngine.GodotEngine`, puis ouvrir `project.godot` et appuyer sur F5.

## Jouer en LAN

1. Un joueur clique sur « Héberger une partie » et autorise le jeu dans le pare-feu Windows (réseaux privés).
2. Les autres voient la partie dans leur menu. Sinon, ils tapent l'adresse IP affichée dans le salon de l'hôte.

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
| Menu | Échap | Start |

F11 : plein écran. M : couper le son pendant une manche.

## Code

- `game/sim.gd` : toutes les règles et la physique. Les réglages sont les constantes en haut du fichier.
- `game/abilities.gd`, `game/maps.gd` : pouvoirs et arènes.
- `game/view.gd` : affichage. `game/snapshot.gd` : format envoyé aux clients.
- `net/` : connexion et déroulement du match, calculé uniquement chez l'hôte.

## Tests

    godot --headless --path . --script res://tests/test_sim.gd
    powershell -File tests\run_lan_test.ps1 -Godot C:\chemin\godot_console.exe
