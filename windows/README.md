# GOS — vérification Windows (sans modification)

Ce dossier prépare la future installation de GOS depuis Windows, sans clé USB.
La première étape est volontairement **en lecture seule** : elle vérifie les prérequis
du PC avant de développer une procédure de démarrage UEFI.

## Vérifications

Le script `GOS-Check.ps1` affiche :
- mode de démarrage (UEFI ou BIOS) ;
- état de Secure Boot quand Windows le permet ;
- état du chiffrement BitLocker des lecteurs ;
- espace libre des volumes ;
- informations du disque système ;
- présence de Windows Boot Manager dans le magasin BCD.

## Exécution

Dans PowerShell, depuis ce dossier :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\\GOS-Check.ps1
```

Le script ne nécessite pas les droits administrateur pour la plupart des contrôles.
Certains résultats peuvent être indiqués « non disponible » si Windows refuse l'accès.

## Sécurité

Cette version ne modifie **rien** :
- aucune partition n'est créée, réduite ou formatée ;
- aucun fichier ISO n'est monté ou extrait ;
- aucune entrée BCD/UEFI n'est créée ou supprimée ;
- BitLocker, Secure Boot et Windows ne sont pas modifiés.

Ne lancez pas une installation sur le disque interne avec cette version.
La procédure de démarrage sans USB et l'installateur dual-boot doivent encore être
développés et testés dans une machine virtuelle avant toute utilisation réelle.
