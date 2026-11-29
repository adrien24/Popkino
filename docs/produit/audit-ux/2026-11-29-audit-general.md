# Audit UX général de Popkino (TV)

Date : 2026-11-29 · Auteur : agent `ergonome` · Version observée : celle installée sur la Fire TV Stick (192.168.1.173),
branche `feat/recherche-seerr` pour le code.

Méthode : parcours déduits du code (`lib/screens/`, `lib/fork/`, `lib/widgets/`), puis vérifiés sur la Fire TV Stick
pour ce que le code ne tranchait pas (focus réel via uiautomator, 9 captures réduites). Grille : skill `design-tv`.
Aucune demande Overseerr envoyée, aucun réglage modifié.

Effets de bord sur la TV (à signaler honnêtement) : pendant la navigation, un appui a lancé par erreur la lecture de
The Handmaid's Tale S3E8 depuis « Continuer à regarder » (environ 20 s, reprise à 3:08, quittée par Retour) ; la
position de reprise a pu avancer de quelques secondes. Une lettre « a » tapée par erreur dans la recherche a été
effacée (la saisie est revenue à « lost »).

Rappel des mesures : la Fire TV Stick rend l'interface Flutter à 2 pixels physiques par point. Les tailles de texte
du code (13 pt pour les titres de cartes, 11 pt pour les badges) donnent donc 26 px et 22 px à l'écran : la taille
des textes n'est pas le problème principal. Ce qui gêne, ce sont les boutons sans texte, les menus au focus discret
et quelques parcours trop longs.

## 1. Tableau récapitulatif

Appuis comptés depuis l'endroit où l'on se trouve naturellement (D-pad, OK, Retour, Menu).

| # | Parcours | Fréquence | Appuis aujourd'hui | Verdict | Gravité |
|---|---|---|---|---|---|
| P1 | Lancer l'app et reprendre ce qu'on regardait | quotidienne | 1 (OK, le focus est déjà sur la 1re carte « Continuer à regarder ») | OK | — |
| P2 | Pendant la lecture, changer les sous-titres ou la langue audio | quotidienne | ~8 (Bas, 6 × Droite, OK) + choix | **à revoir** | gênant |
| P3 | Mettre en pause et lire les sous-titres pendant que le bandeau est affiché | quotidienne | 1 | **à revoir** | gênant |
| P4 | Passer l'intro ou le récapitulatif | quotidienne | 1 (OK) | OK | — |
| P5 | Quitter la lecture et retrouver sa place | quotidienne | 1 (Retour, focus restauré sur la carte) | OK | — |
| P6 | Aller de la lecture vers la fiche de la série ou du film | hebdo | ~5 (Bas, 4 × Droite, OK) | OK (livré `fiche-depuis-lecture`) | — |
| P7 | Choisir un autre épisode ou un nouveau titre dans une bibliothèque | quotidienne | 7 pour ouvrir « Séries » (Gauche, 5 × Bas, OK) puis navigation | améliorable | mineur |
| P8 | Chercher un titre (serveur + Overseerr) | hebdo | 9 pour atteindre la saisie depuis l'accueil (Gauche, 7 × Bas, OK) + saisie | améliorable | gênant |
| P9 | Demander un film ou une série absent du serveur | hebdo | 3 depuis le résultat (OK, OK, OK) | améliorable | gênant (icône trompeuse) |
| P10 | Demander les saisons manquantes d'une série partielle | rare | ~7 depuis la fiche (Droite × 5-6 vers la cloche, OK, OK) | améliorable | mineur |
| P11 | Suivre ses demandes (« Demandes récentes ») | hebdo | 2-3 (Bas vers la rangée, OK) | OK | — |
| P12 | Actions sur un titre (menu « ⋮ » ou touche Menu ≡) | hebdo | 1 (Menu) + choix | améliorable | gênant |
| P13 | Parcourir une bibliothèque (onglets, grille, tri, lettres) | hebdo | variable | améliorable | mineur |
| P14 | Découvrir des titres dans Explorer | hebdo | 5 (Gauche, 3 × Haut/Bas, OK) | OK | — |
| P15 | Changer de profil, Regarder ensemble, Télécommande (barre du haut) | rare | ~4-6 | améliorable | mineur |
| P16 | Installer une mise à jour de l'app | rare | 2-3 (Haut, Droite, OK) | OK (livré `bouton-mise-a-jour`) | — |
| P17 | Régler l'app (langues, sous-titres, apparence) | rare | 11 pour ouvrir Paramètres depuis l'accueil (Gauche, 9 × Bas, OK) | améliorable | mineur |
| P18 | Première installation : connexion Plex/Jellyfin et Overseerr | rare | non mesuré | non audité | — |

Bilan : **18 parcours** — 7 OK, 8 améliorables, 2 à revoir, 1 non audité (P18 : on ne change ni de compte ni de
serveur sur la TV ; à faire sur un appareil de test vierge).

## 2. Fiches des parcours améliorables ou à revoir

### P2 — Changer les sous-titres ou la langue audio pendant la lecture (à revoir)

| Champ | Contenu |
|---|---|
| Parcours | En tant que spectateur, je veux activer ou changer les sous-titres en cours d'épisode, pour suivre sans interrompre le visionnage longtemps. |
| Fréquence | quotidienne (même avec `langues-preferees`, on corrige souvent à la main : sous-titres forcés, mauvaise piste) |
| Point de départ | vidéo en cours, bandeau masqué |
| Étapes | Bas (le bandeau apparaît, focus sur Pause) → Droite × 6 (+10 s, chapitre suivant, épisode suivant, « i » fiche, réglages, puis le bouton sous-titres) → OK → choisir la piste. **≈ 8 appuis + choix.** |
| Frictions | 1) Les 8 boutons de droite sont des icônes seules : à 3 m, rien ne dit lequel est « Audio et sous-titres » ; les libellés existent dans le code (infobulles) mais une infobulle ne s'affiche pas au focus sur TV. 2) La télécommande Fire TV n'a pas de touche sous-titres, et la touche Menu (≡) ne fait rien dans le lecteur. 3) Le bouton visé est l'avant-dernier de la rangée, loin de Pause. |
| Gravité | gênant |
| Amélioration proposée | a) **Touche Menu (≡) dans le lecteur = ouvrir directement « Audio et sous-titres »** : 2 appuis (Menu, choix). b) Afficher le nom du bouton sous l'icône quand il a le focus (voir T1). c) Option : placer le bouton sous-titres juste à droite des boutons de transport. |
| Effort estimé | a) S, b) M (transverse), c) S |
| Upstream | touche du lecteur dans `lib/widgets/video_controls/parts/key_events.dart` (upstream, diff de quelques lignes, `// FORK:`), l'action elle-même peut vivre dans `lib/fork/` comme `player_details`. |

### P3 — Lire les sous-titres quand le bandeau du lecteur est affiché (à revoir)

| Champ | Contenu |
|---|---|
| Parcours | En tant que spectateur, je veux mettre en pause ou vérifier l'heure de fin sans perdre la réplique en cours. |
| Fréquence | quotidienne |
| Point de départ | vidéo en cours |
| Étapes | Bas ou OK : le bandeau du bas apparaît (barre de progression, « Se termine à 21:39 », boutons). |
| Frictions | Constaté sur la TV : les sous-titres restent à leur place et **passent sous la barre de progression et le texte « Se termine à… »**, les deux textes se superposent et deviennent illisibles. Le code ne remonte pas les sous-titres quand le bandeau est visible (position fixe `sub-pos` des réglages). |
| Gravité | gênant |
| Amélioration proposée | Quand le bandeau est affiché, remonter les sous-titres au-dessus de lui (et les redescendre quand il disparaît). À défaut, assombrir davantage le bas de l'écran sous le bandeau. |
| Effort estimé | M |
| Upstream | lecteur upstream (`video_player_screen.dart` / contrôles) ; bon candidat à proposer à Plezy. |

### P7 — Choisir un autre épisode ou un nouveau titre dans une bibliothèque (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant que spectateur, je veux ouvrir ma bibliothèque Séries pour choisir quoi regarder. |
| Fréquence | quotidienne |
| Point de départ | accueil, focus sur « Continuer à regarder » |
| Étapes | Gauche (menu latéral, focus sur Accueil) → Bas × 5 (Bibliothèques, Films, FilmsTests, Animés, Séries) → OK. **7 appuis.** La bibliothèque s'ouvre sur « Recommandé », focus sur « Continuer à regarder » (bon). |
| Frictions | 1) En revenant au menu depuis une bibliothèque, le focus arrive sur « Bibliothèques » et non sur la bibliothèque ouverte (« Séries ») : un appui de plus pour en changer. 2) Depuis la barre d'onglets (Recommandé, Parcourir…), Haut part vers les icônes en haut à droite (crayon, aléatoire) : déplacement imprévisible. 3) Les titres sous les affiches sont souvent coupés (« Menteurs Parfa… », « Juste une illusi… »). |
| Gravité | mineur |
| Amélioration proposée | Focus du menu latéral sur l'élément actif (la bibliothèque ouverte) ; Haut depuis les onglets ne fait rien (ou va au premier onglet) ; titre complet de la carte affiché dans le bandeau du haut quand elle a le focus (c'est déjà le cas pour le résumé : vérifier que le titre y figure toujours). |
| Effort estimé | S |
| Upstream | upstream (`side_navigation_rail.dart`, `libraries_screen.dart`). |

### P8 — Chercher un titre (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant que spectateur, je veux trouver un titre par son nom, sur le serveur ou à demander. |
| Fréquence | hebdo |
| Point de départ | accueil |
| Étapes | Gauche → Bas × 7 (les 4 bibliothèques dépliées allongent le menu) → OK (focus sur la saisie, bien) → OK ouvre le clavier Fire TV (alphabétique, avec saisie vocale par appui long sur le micro) → saisie lettre par lettre → Retour ferme le clavier et pose le focus sur le 1er résultat (bien). **9 appuis avant de taper.** |
| Frictions | 1) Accès long à « Recherche » quand les bibliothèques sont dépliées dans le menu. 2) Résultats en **liste détaillée imposée** : chaque ligne prend un tiers de l'écran (affiche + résumé de 3 lignes), seuls 2,5 résultats sont visibles. 3) Pas d'historique des recherches récentes. 4) Un titre Overseerr jamais demandé n'a aucun badge : son absence est le seul indice qu'il n'est pas sur le serveur (les titres du serveur portent « Disponible »). 5) Le clavier couvre les résultats pendant la frappe. |
| Gravité | gênant |
| Amélioration proposée | a) Résultats en grille d'affiches compacte (comme les bibliothèques) : ~10 titres visibles au lieu de 2,5. b) Rappeler les 5 dernières recherches sous le champ quand il est vide (1 appui au lieu d'une saisie). c) Rendre « Recherche » accessible plus vite : Haut depuis le haut du menu latéral qui boucle vers le bas, ou laisser l'utilisateur replier les bibliothèques (c'est déjà possible par OK sur « Bibliothèques », mais peu découvrable). d) Optionnel : badge neutre « À demander » sur les titres Overseerr jamais demandés (voir questions). |
| Effort estimé | a) S (le code force `ViewMode.list` dans `search_screen.dart`), b) M, c) S, d) S |
| Upstream | a) et c) upstream, petits diffs ; b) et d) peuvent vivre dans `lib/fork/search_seerr/`. |

### P9 — Demander un film ou une série absent du serveur (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant que membre du foyer, je veux demander un titre qui n'est pas encore sur le serveur. |
| Fréquence | hebdo |
| Point de départ | résultat de recherche (ex. « Lost : Les Disparus », titre Overseerr) |
| Étapes | OK (fiche Explorer, focus d'emblée sur « Demander », bien) → OK (fenêtre de demande, focus sur « Demander ») → OK. **3 appuis**, avec confirmation : le nombre d'appuis est bon. |
| Frictions | Sur la fiche Explorer, « Demander » est **une flèche de téléchargement sans texte** (constaté sur la TV), alors que sur la fiche d'une série du serveur la même action est une **cloche** (`bouton-demande-cloche`) et que la flèche y veut dire « Télécharger sur l'appareil ». Même icône, deux sens ; même sens, deux icônes. |
| Gravité | gênant |
| Amélioration proposée | Cloche partout pour « Demander » (fiche Explorer comprise), flèche réservée à « Télécharger » ; libellé « Demander » visible au focus (T1). |
| Effort estimé | S |
| Upstream | une ligne dans `catalog_item_detail_screen.dart` (upstream, `// FORK:`). |

### P10 — Demander les saisons manquantes d'une série partielle (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant que spectateur, je veux compléter une série partielle sans passer par Overseerr. |
| Fréquence | rare |
| Point de départ | fiche de la série (focus sur Lire/Reprendre) |
| Étapes | Droite × 5-6 (bande-annonce, aléatoire, télécharger, vu, liste de suivi…) jusqu'à la cloche, juste avant « ⋮ » → OK → choix des saisons → OK. |
| Frictions | Rangée de 6-7 icônes sans texte ; la cloche se repère, mais il faut la chercher. |
| Gravité | mineur |
| Amélioration proposée | Libellé au focus (T1). Pas de changement de place : la position « juste avant ⋮ » est cohérente. |
| Effort estimé | inclus dans T1 |
| Upstream | T1 |

### P12 — Actions sur un titre via le menu (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant que spectateur, je veux marquer comme vu, retirer de « Continuer à regarder » ou voir les détails d'un titre. |
| Fréquence | hebdo |
| Point de départ | une carte (ex. « Continuer à regarder ») |
| Étapes | Menu (≡) ouvre le menu de la carte (bien) → Bas jusqu'à l'action → OK. |
| Frictions | 1) **Le focus dans ce menu n'est qu'une bande gris foncé sur fond gris** (constaté) : à 3 m on voit mal sur quelle ligne on est, alors qu'on y trouve « Supprimer de la liste "Continuer à regarder" » et « Marquer comme vu », sans confirmation. 2) Ligne en anglais : « Show link ». 3) La touche Menu est la seule façon rapide d'y accéder, et rien ne l'indique. |
| Gravité | gênant |
| Amélioration proposée | Focus des menus contrasté (fond clair et texte foncé, comme le focus des cartes) ; traduire « Show link » (T4) ; petit rappel « ≡ Options » dans le bandeau du titre ayant le focus, ou au moins dans l'écran d'aide. |
| Effort estimé | S (couleur de focus des menus) |
| Upstream | thème des menus (`media_context_menu.dart` / thème), upstream. |

### P13 — Parcourir une bibliothèque (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant que spectateur, je veux parcourir toute une bibliothèque, trier, filtrer, sauter à une lettre. |
| Fréquence | hebdo |
| Point de départ | bibliothèque ouverte sur « Recommandé » |
| Étapes | Haut vers les onglets → Droite (Parcourir) → OK → grille ; barre des lettres disponible (`alpha_jump_bar.dart`). Non déroulé en entier sur la TV. |
| Frictions | Icône « aléatoire » annoncée en anglais (« Shuffle library ») ; icônes crayon / aléatoire / rafraîchir sans texte ; Haut depuis les onglets va vers ces icônes (voir P7). |
| Gravité | mineur |
| Amélioration proposée | T1 et T4 ; un second audit ciblé pourra mesurer tri, filtres et saut par lettre. |
| Effort estimé | S |
| Upstream | upstream |

### P15 — Barre du haut : profils, Regarder ensemble, télécommande, tâches (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant qu'utilisateur, je veux changer de profil ou lancer « Regarder ensemble ». |
| Fréquence | rare |
| Point de départ | accueil |
| Étapes | Haut vers la barre du haut → Droite jusqu'à l'icône → OK. |
| Frictions | 5 icônes sans texte côte à côte (rafraîchir, groupe, téléphone, activité, avatar) ; seul le bouton de mise à jour du fork affiche son nom au focus. |
| Gravité | mineur |
| Amélioration proposée | T1 (même comportement que le bouton de mise à jour). |
| Effort estimé | inclus dans T1 |
| Upstream | upstream (`discover_screen.dart`) |

### P17 — Ouvrir les réglages (améliorable)

| Champ | Contenu |
|---|---|
| Parcours | En tant qu'utilisateur, je veux régler mes langues ou l'apparence. |
| Fréquence | rare |
| Point de départ | accueil |
| Étapes | Gauche → Bas × 9 → OK : **11 appuis** quand les bibliothèques sont dépliées dans le menu. |
| Frictions | Menu latéral long ; « Général » est décrit « Langue, démarrage et comportement de la fenêtre » (la fenêtre n'a pas de sens sur TV) ; « Téléchargements » occupe une place dans le menu sur une Fire TV Stick où l'on télécharge peu. |
| Gravité | mineur |
| Amélioration proposée | Boucle Haut/Bas dans le menu latéral (Haut depuis Accueil = Paramètres : 2 appuis) ; description adaptée à la TV. |
| Effort estimé | S |
| Upstream | upstream (`side_navigation_rail.dart`) |

## 3. Améliorations visuelles transverses

- **T1 — Le nom du bouton apparaît sous l'icône quand il a le focus.** C'est le défaut le plus répandu : rangées
  d'icônes seules sur la fiche (bande-annonce, aléatoire, télécharger, vu, liste de suivi, cloche, ⋮), dans le lecteur
  (8 boutons à droite), dans la barre du haut (5 icônes) et dans les bibliothèques. Les libellés existent déjà dans le
  code (infobulles), mais une infobulle ne s'affiche pas au focus sur TV. Le fork a déjà le bon modèle : le bouton
  « Mise à jour » (`lib/fork/update/fork_update_action.dart`) affiche son nom sous lui au focus. Généraliser ce
  comportement là où les boutons sont construits (`FocusableActionBar`, boutons du lecteur) : diff upstream localisé,
  effort M.
- **T2 — Focus des menus et listes plus visible.** Le focus des cartes (contour blanc) est excellent ; celui des menus
  (bande gris foncé) est trop discret à 3 m. Aligner les menus sur le contraste des cartes.
- **T3 — Une icône par action, partout.** Cloche = Demander ; flèche = Télécharger sur l'appareil ; mêmes mots
  partout (« Demander », « Demandé »). Seul écart constaté : la fiche Explorer (P9).
- **T4 — Plus aucune phrase en anglais.** 27 phrases n'ont pas de traduction française dans `lib/i18n/fr.i18n.json`
  (dont « Show link », « Shuffle library », « Genres », « Select version », les messages des liens `popkino://`). Elles
  s'affichent en anglais. Les traduire (idéalement aussi proposées à l'upstream, sinon via la surcharge du fork).
- **T5 — Sous-titres jamais masqués par l'interface** (P3).
- **T6 — Densité des listes de résultats** : la liste détaillée de la Recherche est la seule vue où l'on voit moins de
  3 titres à la fois (P8).
- **Points vérifiés et satisfaisants** : focus initial utile sur l'accueil (1re carte « Continuer à regarder »), sur la
  fiche Explorer (« Demander ») et dans la fenêtre de demande ; Retour restaure toujours le focus (recherche, lecteur,
  bibliothèque) ; Retour depuis un onglet ramène à l'accueil ; marges de sécurité respectées (≈ 48 px à gauche) ;
  badges « Demandes récentes » texte + couleur ; tailles de texte suffisantes (≥ 22 px effectifs).
- **À vérifier plus tard** : le badge rouge « Supprimé » dans « Demandes récentes » peut laisser croire que l'app a
  supprimé quelque chose ; à faire relire par l'utilisateur.

## 4. Top 5 priorisé (fréquence × gravité ÷ effort)

| Rang | Amélioration | Parcours | Gain pour la personne devant la TV | Effort | Upstream / fork |
|---|---|---|---|---|---|
| 1 | Touche Menu (≡) dans le lecteur = « Audio et sous-titres » | P2 | sous-titres changés en 2 appuis au lieu de ~8, sans chercher l'icône | S | petit diff upstream + action dans `lib/fork/` |
| 2 | Sous-titres remontés quand le bandeau du lecteur est affiché | P3 | plus de texte superposé à la pause | M | upstream (à proposer à Plezy) |
| 3 | Cloche pour « Demander » sur la fiche Explorer aussi | P9 | plus de confusion Demander / Télécharger | S | 1 ligne upstream `// FORK:` |
| 4 | Nom du bouton affiché au focus (T1) | P2, P9, P10, P12, P13, P15 | chaque icône devient compréhensible sans essayer | M | diff upstream localisé, modèle déjà dans `lib/fork/update/` |
| 5 | Traduire les 27 phrases restées en anglais (T4) + focus des menus plus contrasté (T2) | P12, P13 | app entièrement en français, ligne active lisible dans les menus | S | i18n (fork ou upstream), thème upstream |

Suivants : résultats de recherche en grille (P8a, S), boucle Haut/Bas du menu latéral (P8c/P17, S), focus du menu
latéral sur la bibliothèque ouverte (P7, S), recherches récentes (P8b, M).

Vérification `regles-fork` : aucune proposition ne touche au nom, au logo, aux services Plezy, aux permissions ni aux
mises à jour ; toutes restent compatibles Google Play. Les diffs upstream proposés sont petits et localisés ; P2 et
P8b/P8d peuvent vivre dans `lib/fork/`. P3 et T4 sont de bons candidats à une contribution upstream.

## QUESTIONS POUR L'UTILISATEUR

1. **Sous-titres pendant la lecture** : quel raccourci préfères-tu ?
   - (recommandé) La touche Menu (≡) de la télécommande ouvre directement « Audio et sous-titres ».
   - Déplacer le bouton sous-titres juste à droite de Pause.
   - Les deux.
2. **Résultats de la Recherche** :
   - (recommandé) Grille d'affiches compacte comme dans les bibliothèques (~10 titres visibles).
   - Garder la liste détaillée avec résumé (2-3 titres visibles).
3. **Titres Overseerr jamais demandés dans la Recherche** :
   - Garder « aucun badge » (choix de la spec `recherche-seerr`).
   - (recommandé) Ajouter un badge neutre « À demander » pour les distinguer d'un coup d'œil.
4. **Suite de l'audit** :
   - (recommandé) Passer le top 5 au PO maintenant, et faire plus tard un 2e audit ciblé (première installation,
     profils, réglages, tri et filtres des bibliothèques).
   - Faire d'abord ce 2e audit, puis tout prioriser ensemble.
