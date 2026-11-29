# Ouvrir « Audio et sous-titres » avec la touche Menu pendant la lecture

Statut : validée             Priorité : Must
Dernière mise à jour : 2026-11-29

## Problème

Pendant un épisode ou un film, l'utilisateur change souvent les sous-titres ou la langue audio (sous-titres forcés,
mauvaise piste choisie au lancement), même depuis `langues-preferees`. Aujourd'hui il faut environ **8 appuis** : Bas
(le bandeau du lecteur apparaît, focus sur Pause), puis 6 fois Droite en passant +10 s, chapitre suivant, épisode
suivant, la fiche et les réglages, puis OK sur l'icône « Audio et sous-titres », et enfin le choix de la piste. Les
boutons de droite sont des icônes seules : à 3 mètres, rien n'indique lequel est le bon.

Source : audit d'ergonomie du 2026-11-29 (`docs/produit/audit-ux/2026-11-29-audit-general.md`, parcours P2, jugé « à
revoir »). Choix de l'utilisateur : « La touche Menu (≡) de la télécommande ouvre directement « Audio et
sous-titres » ».

Ce que fait la touche Menu aujourd'hui :
- **Hors du lecteur** (accueil, bibliothèques, fiches, recherche, playlists, guide TV) : elle ouvre le menu d'actions
  du titre qui a le focus (marquer comme vu, retirer de « Continuer à regarder »…). Ce comportement ne change pas.
- **Dans le lecteur vidéo** : elle **ne fait rien**. L'app l'avale pour qu'elle ne déclenche rien d'autre, mais aucune
  action n'y est attachée.
- Le bouton X d'une manette de jeu et le bouton « Menu » de la télécommande compagnon (app sur téléphone) se comportent
  comme la touche Menu.

Télécommandes concernées :
- **Fire TV** (télécommande Alexa) : a une touche ≡ et **pas** de touche sous-titres. C'est la cible principale (TV de
  test de l'utilisateur).
- **Android TV / Google TV** : beaucoup de télécommandes n'ont **pas** de touche Menu (par exemple celle du Chromecast
  avec Google TV). Pour elles rien ne change : l'icône « Audio et sous-titres » du bandeau reste le chemin. La
  télécommande de la Freebox Player POP est à vérifier.

Upstream : aucune demande équivalente. Voisine : [#2713](https://github.com/edde746/plezy/issues/2713) (ouverte) où un
utilisateur de la télécommande compagnon s'attendait à ce que « Menu » pendant la lecture affiche les commandes du
lecteur ; ce n'est pas notre choix, mais on note que l'attente existe.

## Objectif

Pendant la lecture d'une vidéo, un appui sur la touche Menu (≡) ouvre directement le panneau « Audio et sous-titres ».
Changer de sous-titres prend **2 appuis plus le choix** (Menu, déplacement éventuel, OK) au lieu d'environ 8.

## Parcours utilisateur

1. Un épisode est en lecture, le bandeau du lecteur est caché (ou affiché, peu importe).
2. L'utilisateur appuie sur Menu (≡). Le panneau « Audio et sous-titres » s'ouvre, exactement le même que celui de
   l'icône du bandeau. Le focus arrive dans la colonne Sous-titres, sur la piste actuellement choisie (ou sur « Désactivés » s'il n'y en a pas).
3. Il se déplace avec Haut/Bas (et Gauche/Droite pour passer de la colonne Audio à la colonne Sous-titres) et valide
   avec OK : la piste change aussitôt, comme aujourd'hui.
4. Retour ferme le panneau. Il revient à sa vidéo dans l'état d'avant : bandeau caché s'il était caché, bandeau
   affiché et focus sur le même bouton s'il était affiché.

## Critères d'acceptation

- CA1 : Étant donné un épisode ou un film en lecture, bandeau du lecteur caché, quand l'utilisateur appuie sur Menu
  (≡), alors le panneau « Audio et sous-titres » s'ouvre en moins de 1 seconde sur la Fire TV Stick, avec le même
  contenu que lorsqu'on l'ouvre par l'icône du bandeau (titre, colonnes Audio et Sous-titres, recherche de
  sous-titres le cas échéant).
- CA2 : Étant donné le bandeau du lecteur affiché, focus sur n'importe quel bouton (Pause, barre de progression,
  Réglages…), quand il appuie sur Menu, alors le même panneau s'ouvre (CA1).
- CA3 : À l'ouverture par Menu, le focus est visible et posé **dans la colonne Sous-titres**, sur la piste
  actuellement choisie (sur « Désactivés » si aucun sous-titre n'est affiché). Si le panneau ne montre que la colonne
  Audio (vidéo sans sous-titres disponibles), le focus va sur la piste audio en cours. La vidéo continue de jouer (ou reste en pause si elle l'était), comme avec l'icône.
- CA4 : Quand il choisit une piste avec OK, alors elle s'applique comme aujourd'hui depuis l'icône (sous-titres
  affichés ou retirés, langue audio changée) ; le panneau se comporte ensuite comme aujourd'hui.
- CA5 : Quand il appuie sur Retour dans le panneau, alors le panneau se ferme et l'utilisateur retrouve sa vidéo :
  bandeau caché s'il l'était avant Menu ; bandeau affiché et focus sur le bouton qui l'avait s'il était affiché. Un
  seul Retour suffit, il ne quitte jamais la vidéo.
- CA6 : Quand le panneau « Audio et sous-titres » est déjà ouvert (par Menu ou par l'icône) et qu'il appuie sur Menu,
  alors le panneau se ferme exactement comme avec Retour (CA5) ; jamais un second panneau par-dessus le premier. Un
  nouvel appui sur Menu le rouvre (CA1).
- CA6b : Quand la sous-page « Rechercher des sous-titres » (ouverte depuis le panneau) est affichée et qu'il appuie sur
  Menu, alors tout le panneau se ferme d'un coup, comme en CA6 (même interrupteur, sans repasser par la page « Audio et
  sous-titres »). Pendant la saisie au clavier à l'écran, Menu n'interrompt pas la saisie.
- CA7 : Quand un autre panneau du lecteur est ouvert (Réglages, Chapitres, File d'attente, Qualité…), ou quand la bande
  Chapitres / File d'attente est affichée, alors Menu ne fait rien : le panneau ou la bande en cours reste affiché,
  focus inchangé.
- CA8 : Quand une invite a le focus (« Épisode suivant », « Êtes-vous toujours là ? »), alors Menu ne fait rien et
  l'invite garde le focus. Quand seul le bouton « Passer l'intro » / « Passer le générique » est affiché, Menu ouvre
  le panneau (CA1) et le bouton de saut reste disponible à la fermeture s'il n'a pas expiré.
- CA9 : Fonctionne de la même façon avec une vidéo d'un serveur **Plex** et d'un serveur **Jellyfin**, en lecture
  directe comme en transcodage, et pour une vidéo téléchargée lue hors connexion.
- CA10 : Fonctionne aussi pendant « Regarder ensemble », y compris pour un invité qui ne contrôle pas la lecture (le
  choix des pistes reste propre à chaque spectateur, comme aujourd'hui).
- CA11 : TV en direct (Plex) : Menu ouvre le même panneau si l'icône « Audio et sous-titres » existe pour la chaîne
  regardée ; sinon il ne fait rien.
- CA12 : Hors du lecteur, la touche Menu continue d'ouvrir le menu d'actions du titre qui a le focus, sans aucun
  changement (vérifier sur une carte de l'accueil et de « Continuer à regarder »). Dans le lecteur de musique, rien
  ne change non plus.
- CA13 : L'icône « Audio et sous-titres » du bandeau reste à sa place et fonctionne comme avant (télécommandes sans
  touche Menu).
- CA14 : Sur la TV, le bouton X d'une manette et le bouton Menu de la télécommande compagnon (app sur téléphone qui
  pilote la TV) donnent le même résultat que la touche Menu (CA1 à CA8).

## Hors périmètre

- Déplacer l'icône « Audio et sous-titres » plus près de Pause (piste c) de l'audit, non retenue par l'utilisateur).
- Afficher le nom des boutons au focus : backlog n° 29 `nom-bouton-au-focus`.
- Signaler à l'écran que Menu ouvre les sous-titres (aide, rappel) : à traiter avec le n° 37 `rappel-touche-menu`.
- Remonter les sous-titres au-dessus du bandeau : backlog n° 26 `sous-titres-sous-bandeau`.
- Rendre la touche Menu réglable (choisir une autre action) ou ajouter un raccourci pour les télécommandes sans touche
  Menu (appui long sur OK, etc.).
- Modifier le contenu du panneau « Audio et sous-titres » lui-même.
- Activer ce raccourci hors TV (touche Menu d'un clavier d'ordinateur, téléphone) : la fonction est réservée aux TV.
  À reconsidérer seulement si on la propose un jour à l'upstream.

## Contraintes

- TV (regles-fork, section 4) : focus toujours visible à l'ouverture et à la fermeture, jamais bloqué ; Retour ferme le
  panneau sans quitter la vidéo.
- Compatibilité upstream (section 5) : changement petit et localisé dans le lecteur, signalé pour les fusions ; ne pas
  toucher au comportement de la touche Menu hors du lecteur.
- Aucun impact marque ni Google Play. Identique dans la version GitHub et les futures versions store.
- Candidat possible à une contribution upstream (comportement utile à tous les utilisateurs Fire TV), à décider plus
  tard.

## Questions ouvertes

Aucune. Réponses de l'utilisateur (2026-11-29) : focus directement dans la colonne Sous-titres sur la piste en cours ;
un 2e appui sur Menu ferme le panneau (interrupteur). Précisions du PO (2026-11-29, questions de l'architecte, dans
l'esprit de la spec validée) : CA6b (sous-page de recherche) et réservé aux TV (hors périmètre).

## Livraison

- Livrée le 2026-11-29 : commit 0774a4575, sur main en avance rapide et poussé. Codée en T1 à T3, suite complète
  des tests verte (9319 tests).
- Restent à faire à la main par l'utilisateur sur la TV (5 tests, voir la décision ci-dessous) : focus rendu au bouton
  du bandeau (CA5), choix effectif d'une piste (CA4), Jellyfin et hors connexion (CA9), invites (CA8), clavier à
  l'écran (CA6b). Un défaut trouvé lors de ces tests sera ouvert comme anomalie au backlog.
- Recette automatique sur la Fire TV Stick (2026-11-29, film Green Lantern) :
  - R1 : panneau ouvert en 61 ms depuis la vidéo sans bandeau, focus sur le sous-titre en cours après 99 ms,
    télécommande Fire TV (CA1, CA3, CA14 pour la touche Menu de la télécommande) : OK ;
  - R2 : Retour ferme, la lecture continue, bandeau toujours caché (CA5) : OK ;
  - R3 : Menu puis Menu ferme ; ouvert par l'icône puis Menu ferme aussi (CA6) : OK ;
  - R4 : ouverture en 38 ms depuis le bandeau (CA2) : OK ; retour du focus sur le même bouton non visible par l'outil,
    couvert seulement par les tests automatiques (CA5) : à vérifier à l'œil ;
  - R5 : depuis « Rechercher des sous-titres », Menu ferme tout (CA6b, sans le clavier à l'écran) : OK ;
  - R6 : Réglages ouverts, Menu ne fait rien (CA7) : OK ;
  - R7 : l'icône ouvre toujours le panneau (CA13) : OK ;
  - R8 : hors du lecteur, Menu ouvre le menu d'actions du titre (CA12) : OK.
- Non testé sur la TV : CA4 (choix effectif d'une piste), CA6b avec le clavier à l'écran, CA8, CA9 (Jellyfin,
  transcodage, hors connexion), CA10, CA11, CA14 (manette, télécommande sur téléphone). Tests manuels restants listés
  au PO le 2026-11-29.
- Décision de l'utilisateur (2026-11-29) : livraison après ses 5 tests manuels (focus rendu au bouton du bandeau, CA5 ;
  choix effectif d'une piste, CA4 ; Jellyfin et hors connexion, CA9 ; invites, CA8 ; clavier à l'écran, CA6b). Sont
  acceptés sans test sur la TV : TV en direct (CA11), « Regarder ensemble » en invité (CA10), manette et télécommande
  sur téléphone (CA14, couverts par les tests automatiques).
