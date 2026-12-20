# GOS — système d’exploitation

GOS V1 est une première image Debian Live personnalisée, amorçable depuis une clé USB. Elle fournit un bureau XFCE natif et permet de tester GOS sans installer ni effacer Windows.

## Construire l’image ISO

1. Ouvrir l’onglet **Actions** du dépôt GitHub.
2. Sélectionner **Construire GOS ISO**.
3. Cliquer sur **Run workflow** puis confirmer.
4. À la fin, télécharger l’artefact **GOS-ISO** depuis l’exécution terminée.

## Commandes GOS

- `gos status` : afficher les informations de la session.
- `gos update check` : rechercher les mises à jour système sans les installer.
- `gos update install` : installer les mises à jour système après confirmation.
- `gos app inspect fichier.gos` : vérifier les métadonnées d’un paquet GOS.
- `gos app install fichier.gos` : installer un paquet ou remplacer sa version existante, sans exécuter son code.
- `gos off` : demander un redémarrage et afficher le menu de démarrage du PC si le firmware le prend en charge.
- `gos on` : afficher l’état actuel de la fonction de démarrage depuis Windows.

**Mises à jour V1 :** les commandes de mise à jour système sont préparées pour une installation persistante de GOS. Elles détectent la session Live actuelle et refusent d'y modifier le système. Comme la V1 est actuellement démarrée en Live depuis la clé USB, ces commandes ne pourront installer aucune mise à jour avant la création d'un système persistant. Le gestionnaire `.gos` sait maintenant remplacer les fichiers d'une application déjà présente, avec une sauvegarde temporaire en cas d'échec. Le téléchargement automatique depuis Gos App, la signature des paquets et leur exécution sécurisée restent à développer.

**Limite de cette V1 :** le basculement automatique entre GOS et Windows n'est pas encore configuré. Il faudra d'abord tester le démarrage USB sur le PC et identifier précisément les entrées UEFI. Ne pas modifier le démarrage Windows ni les partitions pendant cette phase.

## Interface GOS amorcée dans la V1

La session XFCE sert de base technique, mais son bureau et son panneau d'origine sont masqués au profit du shell GTK natif GOS. Le shell reprend les repères visuels de GOS V1.3 : fond bleu nuit avec logo GOS, sept raccourcis principaux en français, menu Démarrer, barre inférieure, fenêtres ouvertes, horloge et accès rapide. XFWM reste le gestionnaire de fenêtres ; les raccourcis lancent des applications Linux natives.

**GOS Apps** ouvre maintenant le gestionnaire natif qui permet d'installer, lancer et désinstaller des paquets .gos locaux ; la boutique distante avec catalogue administré n'est pas encore implémentée. Cette étape rapproche l'apparence de la référence V1.3 sans faire passer XFCE pour un bureau GOS entièrement réécrit.

## Bureau natif GOS et applications

La session utilisateur lance automatiquement `gos-shell`, un bureau GTK natif. Il reprend le thème bleu nuit, le logo GOS, les raccourcis, le menu Démarrer, une barre inférieure, les boutons des fenêtres ouvertes, l'horloge et l'accès rapide. Les panneaux et le bureau XFCE d'origine sont masqués pour éviter un double bureau ; XFWM reste le gestionnaire de fenêtres qui affiche les applications Linux natives.

Applications fournies : Fichiers (Thunar), centre de Paramètres GOS (écran, clavier, souris, Bluetooth, imprimantes, son, réseau, batterie), Bloc-notes (Mousepad), Calculatrice (Galculator), Calendrier (Orage), Platinium (Firefox ESR), Terminal, Gestionnaire de tâches, GOS Apps et GOS Update.

### GOS Apps et format .gos

Le gestionnaire graphique `gos-app-center` affiche les applications installées et le catalogue système administré (`/usr/share/gos/catalog`). Le build embarque déjà `GosCreator.gos` dans ce catalogue. Il permet d'installer un paquet du catalogue ou de choisir un fichier `.gos`, puis de lancer une application ou de la désinstaller. Un paquet est une archive ZIP contenant `manifest.json` (champs `id`, `name`, `version`, `description`) et éventuellement un champ `entrypoint` pointant vers le programme à lancer. Le point de lancement est exécuté uniquement après confirmation explicite. Les commandes disponibles sont :

- `gos app list`
- `gos app inspect fichier.gos`
- `gos app install fichier.gos`
- `gos app run identifiant`
- `gos app uninstall identifiant`

**Sécurité :** les paquets .gos ne sont pas encore signés et il n'existe pas encore de catalogue distant administré. Un paquet peut exécuter du code avec les droits de l'utilisateur : ne lance que des fichiers de confiance. La boutique avec publication réservée aux administrateurs, la vérification cryptographique et l'isolation des applications restent à réaliser.

### GOS Update

L'application graphique GOS Update ouvre les commandes de mise à jour dans un terminal afin que les demandes d'autorisation restent visibles. Pour le moment, elle utilise les dépôts APT de Debian via `gos update check` et `gos update install`. Elle ne fournit pas encore un serveur central de versions GOS, des mises à jour signées des applications .gos, un historique GOS ou un mécanisme de retour arrière. En session Live USB, les mises à jour système sont refusées car elles ne seraient pas conservées.

### GosCreator

GosCreator est ajouté au menu et au bureau. Il fournit un éditeur HTML/CSS/JavaScript, un aperçu en direct et une palette d'éléments (titre, texte, bouton, champ, image et carte) qui insèrent du code dans l'éditeur. L'export fabrique un paquet `.gos` avec un manifeste, le projet `index.html` et un lanceur qui ouvre le projet dans Firefox ESR.

Cette première version ne prétend pas prendre en charge tous les langages : l'aperçu intégré est réservé au HTML, au CSS et au JavaScript. L'édition visuelle modifie le code en insérant des composants prédéfinis ; l'édition libre du code est disponible à côté. Les projets exportés sont des applications web locales ouvertes par Firefox, pas encore des applications natives GTK.

### Limites actuelles de cette étape

Cette version est un premier bureau natif GOS construit au-dessus de XFCE/Linux, pas encore un système entièrement indépendant. Le gestionnaire de fenêtres XFWM et plusieurs applications restent des composants Linux standards. La persistance USB/installation, la synchronisation de comptes, l'éditeur visuel natif complet, le magasin distant administré, la signature des paquets et le mécanisme de mise à jour GOS indépendant restent à développer. GosCreator est disponible en première version pour HTML/CSS/JavaScript. Aucune partition Windows ni entrée UEFI n'est modifiée par cette mise à jour.

## Vision de GOS V2

L’objectif est de créer une expérience GOS complète, avec sa propre interface, ses applications, ses paramètres et ses outils. Linux restera la base technique qui gère le noyau et le matériel, mais l’utilisateur devra retrouver un environnement GOS cohérent plutôt qu’un bureau Debian générique. Cette évolution sera développée progressivement à partir de la base amorçable V1.

### Format d’applications `.gos`

- `.gos` sera le format de paquet officiel des applications GOS, destiné à l’installation et à l’utilisation d’applications.
- **Gos App** affichera uniquement les paquets `.gos` publiés par un administrateur autorisé.
- L’administrateur pourra téléverser et publier les applications. Chaque fiche devra présenter au minimum le nom, l’icône, la description et la version.
- Les paquets devront être vérifiés avant installation (intégrité, provenance et permissions). Un paquet ne devra pas pouvoir exécuter des actions privilégiées sans autorisation explicite.
- Le format devra être documenté et versionné pour permettre les mises à jour et la désinstallation propre des applications.

### GosCreator

GosCreator sera une application proposée dans Gos App. Elle permettra de créer des applications GOS à travers deux espaces liés :

1. **Éditeur de code** : une zone où l’utilisateur peut écrire ou modifier le code dans le langage de son choix, dans la mesure où GOS dispose d’un moteur d’exécution compatible.
2. **Espace de création / aperçu** : une interface visuelle avec des éléments prêts à l’emploi. L’utilisateur pourra construire ou modifier l’interface et voir le code correspondant à côté. Les changements devront rester synchronisés entre le code et l’aperçu lorsque c’est techniquement possible.
3. **Export** : l’utilisateur pourra exporter son projet sous forme de paquet `.gos`. Le fichier sera enregistré dans l’application **Fichiers**.

GosCreator devra expliquer clairement les langages et composants pris en charge. L’exécution de code créé par l’utilisateur devra être isolée autant que possible et demander une confirmation avant toute opération sensible.

### Autres objectifs V2

- Bureau et menu de lancement propres à GOS, barre des tâches, fond d’écran, icônes et thèmes.
- Applications de base GOS, dont Fichiers, Terminal, navigateur, calculatrice et éditeur de texte.
- Paramètres système unifiés : écran, son, réseau, Bluetooth, périphériques, batterie et comptes.
- Gestionnaire de mises à jour GOS, avec recherche manuelle, notifications, historique et installation contrôlée.
- Préservation des fichiers personnels et des paramètres pendant les mises à jour.

Ces éléments décrivent la feuille de route : ils ne sont pas encore tous implémentés dans l’image V1.

GOS V1 est basé sur Debian Linux ; ce n'est pas encore un noyau développé de zéro.


## Comptes utilisateurs et démarrage GOS

Sur une installation persistante de GOS, l'écran de connexion est fourni par LightDM. Les comptes sont des comptes Linux locaux : ils disposent chacun de leur session et de leur dossier personnel. La commande `gos user list` affiche les comptes locaux, `gos user add IDENTIFIANT` crée un compte avec saisie interactive du mot de passe, et `gos user delete IDENTIFIANT` supprime un compte après confirmation. La gestion des comptes est volontairement désactivée en session Live USB non persistante, car les comptes seraient perdus à l'extinction. Il ne s'agit pas encore d'un compte GOS en ligne ou synchronisé entre plusieurs appareils.

Un thème Plymouth GOS bleu nuit a été ajouté à l'image, avec le logo textuel GOS et le message de démarrage. Les paramètres de démarrage Live demandent désormais l'affichage du splash. Son affichage réel dépendra du comportement du firmware et du chargement de Plymouth sur la machine.

## Démarrage depuis Windows sans clé USB — expérimental

Le dépôt prépare un démarrage de l'ISO depuis le disque interne avec une chaîne EFI Debian signée (shim Microsoft + GRUB signé Debian), une configuration de démarrage ISO et des scripts Windows. La branche `secure-boot-test` remplace le chargeur autonome non signé par ces binaires signés et adapte l'entrée Windows Boot Manager.

**Cette méthode reste expérimentale et n'est pas validée sur une machine réelle.** La présence de signatures ne garantit pas que tous les firmwares accepteront les binaires ni que GRUB trouvera correctement sa configuration et l'ISO. Ne désactive pas Secure Boot pour essayer cette version. Le script modifie la partition EFI et le magasin BCD Windows ; il doit d'abord être construit et testé en machine virtuelle, puis sur le Lenovo de test. Il ne faut pas utiliser cette branche comme installateur prêt à l'emploi.

La session lancée depuis l'ISO reste une session Live. Elle ne constitue pas encore une installation permanente et le parcours Calamares de conservation de Windows n'est pas activé.


### Applications Windows (.exe)

GOS fournit Wine pour permettre de lancer certains programmes Windows. Après téléchargement dans Platinium, l'utilisateur peut ouvrir le dossier Téléchargements puis double-cliquer sur un fichier .exe : le type de fichier est associé à « Ouvrir avec Wine (GOS) ». GOS demande une confirmation avant chaque lancement. Wine n'est pas une machine virtuelle et la compatibilité n'est pas garantie ; certains logiciels, pilotes, jeux ou installateurs peuvent ne pas fonctionner. Les exécutables téléchargés depuis Internet doivent être considérés comme potentiellement dangereux : ne lance que des fichiers provenant d'une source fiable. Cette fonction est indépendante de GOS Apps et du format natif .gos.


## Stockage persistant sur clé USB

Le démarrage Live accepte maintenant l'option `persistence` de live-boot. Pour conserver les fichiers et les changements entre les redémarrages, la clé USB doit aussi contenir une partition de stockage distincte, formatée en ext4 et portant l'étiquette `persistence`. À la racine de cette partition, créer un fichier texte nommé `persistence.conf` contenant exactement :

```text
/ union
```

L'option de démarrage seule ne crée pas cette partition. Sans elle, la session reste temporaire. La préparation de cette partition doit être faite après vérification de la taille réelle de l'ISO et de l'espace libre restant sur la clé. Ne jamais modifier les partitions du disque interne Windows. Le support des mises à jour GOS en ligne sera activé seulement après validation de ce mode persistant et mise en place d'un mécanisme de mise à jour vérifié ; cette étape ne prétend pas encore fournir un updater complet.

## Installation sur le disque interne — préparation

Le projet prépare un installateur graphique basé sur Calamares, disponible dans Debian trixie. Les composants `calamares` et `calamares-settings-debian` sont ajoutés à l'image de développement comme base technique.

**Important : l'installation sur disque n'est pas encore activée dans cette version.** La configuration GOS, la détection et la protection du démarrage Windows, le parcours de partitionnement « installer à côté de Windows », la configuration UEFI et les tests en machine virtuelle doivent être terminés avant de proposer un bouton d'installation. Aucun script de ce projet ne doit réduire, formater ou modifier une partition Windows automatiquement. Ne pas installer cette version sur le disque interne.

Objectif de conception : réserver un espace Linux distinct, conserver les partitions EFI et Windows, installer GOS sur la seule partition choisie explicitement, puis ajouter une entrée de démarrage GOS sans supprimer Windows Boot Manager. La taille et la faisabilité devront être vérifiées sur le disque réel avant toute opération.

### Assistant de préparation à l'installation

Le raccourci **Installer GOS** ouvre un assistant GTK de diagnostic. Il inventorie les disques et partitions via `lsblk`, lit les zones non allouées avec `parted`, repère les partitions NTFS et EFI, et tente de détecter Windows avec `os-prober`. Ces vérifications sont en lecture seule : elles ne réduisent aucune partition, ne formatent aucun volume et ne modifient pas le chargeur d'amorçage. Le véritable parcours d'installation Calamares, la préservation vérifiée de Windows et la configuration UEFI doivent encore être configurés et testés en machine virtuelle. Aucun bouton d'installation n'est donc proposé à ce stade. L'espace libre de C: ne doit jamais être confondu avec de l'espace non alloué sur le disque.
