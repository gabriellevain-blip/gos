# Format de paquet GOS (.gos) — version de travail 1

Un fichier `.gos` est une archive ZIP portant l'extension `.gos`. Il contient un manifeste `manifest.json` à sa racine et les fichiers de l'application.

## Manifeste minimal

```json
{
  "id": "exemple.application",
  "name": "Mon application",
  "version": "1.0.0",
  "description": "Description de l'application"
}
```

L'identifiant est stable et composé de minuscules, chiffres, points et tirets. Les champs obligatoires sont des chaînes non vides.

## Structure proposée

```
mon-application.gos
├── manifest.json
├── app/
│   └── ...
└── assets/
    └── ...
```

Le format sera étendu avec les icônes, catégories, version minimale de GOS, point d'entrée, permissions déclarées et signature de publication.

## Règles de sécurité

- Un paquet est une archive de fichiers, pas un exécutable Windows.
- Les chemins absolus, chemins contenant `..`, doublons et liens symboliques sont refusés.
- Le prototype limite le paquet à 2 000 fichiers et 100 Mo décompressés.
- Aucun script d'installation ni code du paquet n'est exécuté.
- L'installation prototype copie les fichiers dans `~/.local/share/gos/apps/<id>`.
- Les signatures des administrateurs, l'authenticité du catalogue, le bac à sable et le moteur d'exécution restent à développer avant de proposer le lancement d'applications.

## Commandes prototype

- `gos app inspect fichier.gos` : vérifier le paquet et lire ses métadonnées.
- `gos app install fichier.gos` : copier ses fichiers sans les exécuter.

Cette première version est volontairement limitée : elle prépare le format sans faire croire que Gos App ou le lancement d'applications sont déjà terminés.
