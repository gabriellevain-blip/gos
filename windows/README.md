# GOS — installation et double démarrage

## Installateur intégré à GOS

Depuis la session Live, le raccourci **Installer GOS** ouvre l'assistant GOS puis lance Calamares, fourni par les paquets Debian de GOS.

L'assistant affiche un avertissement avant d'ouvrir l'outil de partitionnement. Le choix de partitionnement n'est pas préselectionné : l'utilisateur doit choisir explicitement une méthode. Pour conserver Windows, il faut sélectionner **Installer à côté** lorsqu'il est proposé, puis vérifier le résumé des partitions avant de confirmer.

Le fichier `config/includes.chroot/etc/calamares/modules/partition.conf` définit le système de fichiers ext4 et évite de préselectionner une opération sur le disque. Cela ne remplace pas une validation réelle du scénario Windows : sauvegarde les données importantes avant toute installation.

## État du parcours Windows sans clé USB

Le dépôt contient aussi un chargeur UEFI expérimental et des scripts PowerShell pour ajouter ou retirer une entrée GOS dans Windows Boot Manager.

- `GOS-Check.ps1` : vérification Windows en lecture seule.
- `Install-GOS-Boot.ps1` : ajout expérimental d'une entrée de démarrage depuis une ISO locale.
- `GOS-Control.ps1` : commandes `on`, `off` et `status` pour afficher ou masquer l'entrée GOS.
- `Remove-GOS-Boot.ps1` : retrait de l'entrée expérimentale.

Ce parcours Windows n'est pas encore validé sur du matériel réel. Le chargeur n'est pas signé pour Secure Boot ; ne désactive pas Secure Boot pour essayer cette version. N'exécute pas les scripts de démarrage sur le PC principal.

## Tests obligatoires avant installation réelle

1. Vérifier le démarrage UEFI dans VirtualBox.
2. Tester Calamares sur un disque virtuel contenant une installation Windows de test.
3. Vérifier que le choix « Installer à côté » conserve Windows et ses partitions de récupération.
4. Redémarrer plusieurs fois sur Windows et GOS.
5. Répéter uniquement ensuite sur le Lenovo de test, après sauvegarde de ses données.

La session Live n'est pas une installation permanente. Le scénario d'installation doit être validé avant de le considérer prêt pour les utilisateurs.
