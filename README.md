# GOS — système d’exploitation

GOS V1 est une première image Debian Live personnalisée, amorçable depuis une clé USB. Elle fournit un bureau XFCE natif et permet de tester GOS sans installer ni effacer Windows.

## Construire l’image ISO

1. Ouvrir l’onglet **Actions** du dépôt GitHub.
2. Sélectionner **Construire GOS ISO**.
3. Cliquer sur **Run workflow** puis confirmer.
4. À la fin, télécharger l’artefact **GOS-ISO** depuis l’exécution terminée.

## Commandes GOS

- `gos status` : afficher les informations de la session.
- `gos off` : demander un redémarrage et afficher le menu de démarrage du PC si le firmware le prend en charge.
- `gos on` : afficher l’état actuel de la fonction de démarrage depuis Windows.

**Limite de cette V1 :** le basculement automatique entre GOS et Windows n'est pas encore configuré. Il faudra d'abord tester le démarrage USB sur le PC et identifier précisément les entrées UEFI. Ne pas modifier le démarrage Windows ni les partitions pendant cette phase.

GOS V1 est basé sur Debian Linux ; ce n'est pas encore un noyau développé de zéro.
