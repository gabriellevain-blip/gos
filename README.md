# GOS — système d’exploitation

GOS V1 est une première image Debian Live personnalisée, amorçable depuis une clé USB. Elle permet de tester un véritable environnement Linux avec un bureau XFCE configuré pour GOS, sans installer ni effacer Windows.

## Construire l’image ISO

1. Ouvrir l’onglet **Actions** du dépôt GitHub.
2. Sélectionner **Construire GOS ISO**.
3. Cliquer sur **Run workflow** puis confirmer.
4. À la fin, télécharger l’artefact **GOS-ISO** depuis l’exécution terminée.

La première version est destinée au démarrage USB de test. La commande `gos off` redémarre la session GOS ; le retour direct à Windows via une sélection de démarrage sécurisée sera ajouté après validation du démarrage sur le matériel réel.

**Important :** ne pas installer GOS sur le disque interne et ne pas modifier les partitions Windows pendant cette phase.