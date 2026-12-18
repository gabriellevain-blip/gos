# GOS — préparation du démarrage depuis Windows

Le projet contient maintenant les premiers composants d'un démarrage de GOS sans clé USB :
- un chargeur UEFI GRUB autonome, intégré à la future ISO sous **EFI/GOS/GOSBOOT.EFI** ;
- une configuration qui recherche **C:\GOS-V1-amd64.iso** sur un volume NTFS et démarre la session Live ;
- un script de vérification Windows en lecture seule ;
- un script d'installation de l'entrée de démarrage Windows, encore expérimental ;
- un script de retour arrière qui retire uniquement l'entrée GOS vérifiée.

## État actuel — expérimental, non validé

Le chargeur est généré pendant la compilation de l'ISO. Il n'est pas signé pour Secure Boot.
Le script d'installation refuse donc de continuer si Secure Boot est activé ou si son état ne peut pas être vérifié. **Ne désactive pas Secure Boot pour essayer cette version.**

La méthode doit encore être validée en machine virtuelle avec plusieurs configurations UEFI/NTFS, puis sur du matériel de test. L'ISO doit être reconstruite après cette modification. Le fichier ISO actuellement téléchargé ne contient pas forcément ce chargeur.

## Vérification sans modification

GOS-Check.ps1 affiche le mode firmware, Secure Boot, BitLocker, l'espace libre, les disques et l'état de Windows Boot Manager. Il ne modifie aucun paramètre.

Commande PowerShell :
powershell -NoProfile -ExecutionPolicy Bypass -File .\GOS-Check.ps1

## Script d'installation — ne pas exécuter pour le moment

Install-GOS-Boot.ps1 est une première ébauche de l'intégration au menu Windows Boot Manager. S'il est exécuté avec les droits administrateur sur une configuration compatible, il :
- copie l'ISO vers C:\GOS-V1-amd64.iso ;
- copie le chargeur dans la partition EFI ;
- exporte une sauvegarde du magasin BCD ;
- ajoute une entrée « GOS » au menu Windows Boot Manager.

Il ne réduit, ne crée et ne formate aucune partition. Il modifie toutefois la partition EFI et le magasin de démarrage Windows. **Ne l'exécute pas : la procédure n'a pas encore été validée et ne doit pas être utilisée sur le PC principal.**

Remove-GOS-Boot.ps1 sert au retour arrière : il vérifie que l'entrée BCD pointe bien vers le chargeur GOS, demande une confirmation et retire cette entrée ainsi que le fichier GOSBOOT.EFI. Il conserve l'ISO et les partitions Windows.

La session Live GOS ne constitue pas encore une installation permanente. L'installateur Calamares et le scénario « installer à côté de Windows » restent à configurer et à tester. Ce travail est distinct du démarrage de l'ISO.

## Objectif final

L'objectif est de proposer un programme GOS Setup pour Windows, sans demander à l'utilisateur d'installer Grub2Win ou de laisser une clé USB branchée. Il devra effectuer des contrôles préalables, sauvegarder le démarrage Windows, ajouter proprement GOS au menu, offrir un retour arrière et ne jamais modifier les partitions sans consentement explicite.