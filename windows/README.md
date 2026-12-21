# GOS — test Windows sans redemarrage

## Preparation

Lance `GOS-Setup.exe` et clique sur **Preparer GOS (sans redemarrage)**. L'assistant telecharge l'ISO, verifie son SHA-256 et installe les commandes Windows dans `C:\Program Files\GOS`.

## Commandes

Dans une nouvelle fenetre Invite de commandes ou Terminal Windows :

- `gos on` : lance GOS Live dans une fenetre QEMU.
- `gos off` : ferme la machine virtuelle GOS.
- `gos status` : indique si GOS est en cours d'execution.

Au premier `gos on`, QEMU est installe une seule fois via WinGet. Cette installation peut demander l'autorisation Windows. Elle ne demande pas de redemarrer le PC.

## Limites de cette version

- GOS tourne dans une machine virtuelle ; Windows continue de fonctionner normalement.
- La session est Live et temporaire : les fichiers crees dans GOS sont perdus a la fermeture.
- Aucun disque Windows n'est present dans la machine virtuelle.
- Aucun changement de partition, de BCD, de menu UEFI ou de Secure Boot n'est effectue par ce parcours.
- La machine doit avoir Windows 64 bits, au moins 4 Go de RAM et 6 Go libres sur le disque systeme.
- Cette methode sert a tester GOS ; ce n'est pas encore une installation permanente sur le PC.

## Ancien parcours de double demarrage

Les scripts `Install-GOS-Boot.ps1` et `Remove-GOS-Boot.ps1` sont conserves comme prototypes historiques. Ils ne sont plus utilises par GOS Setup. Ne les lance pas pour le test en machine virtuelle.
