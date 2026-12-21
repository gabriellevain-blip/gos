# GOS — test Windows sans redemarrage

## Preparation

Lance `GOS-Setup.exe` et clique sur **Preparer GOS (sans redemarrage)**. L'assistant telecharge et verifie l'ISO, installe QEMU, puis installe les commandes Windows dans `C:\Program Files\GOS`.

Par defaut, la case **Lancer GOS automatiquement a l'ouverture de ma session Windows** est cochee. GOS s'ouvrira alors dans une fenetre apres ta connexion a Windows. Il ne peut pas demarrer avant le deverrouillage de ta session.

## Commandes

Dans une nouvelle fenetre Invite de commandes ou Terminal Windows :

- `gos on` : lance GOS Live dans une fenetre QEMU.
- `gos off` : ferme la machine virtuelle GOS.
- `gos status` : indique si GOS est en cours d'execution et si le demarrage automatique est actif.
- `gos autostart-off` : desactive le lancement automatique a l'ouverture de session.
- `gos autostart-on` : reactive le lancement automatique.
- `gos autostart-status` : indique l'etat du lancement automatique.

## Limites

- GOS tourne dans une machine virtuelle ; Windows continue de fonctionner normalement.
- Le lancement automatique se fait apres ouverture de la session Windows, pas avant le mot de passe.
- La session est Live et temporaire : les fichiers crees dans GOS sont perdus a la fermeture.
- Aucun disque Windows n'est present dans la machine virtuelle.
- Aucun changement de partition, de BCD, de menu UEFI ou de Secure Boot n'est effectue par ce parcours.
- Cette methode sert a tester GOS ; ce n'est pas encore une installation permanente sur le PC.

## Ancien parcours de double demarrage

Les scripts `Install-GOS-Boot.ps1` et `Remove-GOS-Boot.ps1` sont conserves comme prototypes historiques. Ils ne sont plus utilises par GOS Setup.
