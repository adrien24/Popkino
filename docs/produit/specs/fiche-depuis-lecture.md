# Aller à la fiche de la série ou du film depuis le lecteur

Statut : validée            Priorité : Should
Dernière mise à jour : 2026-11-28

## Problème

Pendant un épisode (ou un film), l'utilisateur veut voir les autres saisons ou épisodes de la série. Aujourd'hui, le lecteur n'a
aucun bouton pour cela : Retour ramène à l'écran d'où la vidéo a été lancée (souvent l'accueil ou « Continuer à
regarder »), pas à la série. Il faut alors retrouver la série dans la bibliothèque ou la recherche.

Mots de l'utilisateur : « lorsque je suis dans une vidéo je puisse avoir un bouton qui me permet d'aller directement
sur la fiche de la série, pour voir les différentes saisons disponibles par exemple ».

Écran concerné : le lecteur vidéo sur la TV, avec ses commandes affichées. En bas à droite, un groupe d'icônes :
Réglages (roue dentée), Pistes (audio et sous-titres) et Format d'image, dont l'icône ressemble à « plein écran ».

Ce qui existe déjà dans le lecteur : sur la TV, les boutons « Chapitres » et « File d'attente » n'apparaissent pas dans
ce groupe quand la vidéo a des chapitres ou une file d'attente : ils sont remplacés par une bande qu'on affiche avec
Bas depuis les commandes. C'est pourquoi l'utilisateur ne les voit pas. La file d'attente montre les épisodes qui
suivent, pas les autres saisons.

Upstream : aucune demande équivalente trouvée. Voisines : [#2516](https://github.com/edde746/plezy/issues/2516)
(résumé de l'épisode dans le lecteur, ouvert) et [#2747](https://github.com/edde746/plezy/issues/2747) (naviguer dans
la bibliothèque pendant « Regarder ensemble », fait).

## Objectif

Pendant **n'importe quelle vidéo** (« ça doit fonctionner avec absolument toutes les vidéos même les animés »),
l'utilisateur ouvre en une pression la fiche correspondante : pendant un épisode, la fiche de la série (saisons,
épisodes, bouton de lecture) ; pendant un film, la fiche du film. Il peut ensuite reprendre sa vidéo à l'endroit où il
l'a quittée.

## Parcours utilisateur

1. Pendant un épisode de « The Handmaid's Tale », l'utilisateur appuie sur OK : les commandes du lecteur s'affichent.
2. Il va au D-pad sur le bouton « Fiche » placé en bas à droite, juste à gauche des icônes Format d'image, Pistes et
   Réglages, et appuie sur OK.
3. La vidéo s'arrête (l'endroit est enregistré) et la fiche de la série s'ouvre, focus sur la saison de l'épisode en
   cours.
4. Il parcourt les saisons. Pour revenir à sa vidéo, il appuie sur « Reprendre » sur la fiche (ou lance un autre
   épisode). Retour depuis la fiche le ramène à l'écran d'où il avait lancé la vidéo (par exemple l'accueil).

Pendant un film : même bouton, la fiche du film s'ouvre (résumé, acteurs, bouton « Reprendre »).

## Critères d'acceptation

- CA1 : Étant donné un épisode ou un film en lecture, quand l'utilisateur affiche les commandes du lecteur, alors un
  bouton est présent en bas à droite, **juste à gauche** du groupe d'icônes existant (Format d'image, Pistes,
  Réglages, et sur téléphone ou ordinateur les autres icônes de ce groupe, dont plein écran). Il a une icône et un
  libellé visible au focus, comme les autres boutons : « Fiche de la série » pour un épisode, « Fiche du film » pour un
  film.
- CA1b : Les autres boutons du lecteur gardent leur place, leur ordre et leur fonction ; la bande Chapitres / File
  d'attente (Bas depuis les commandes) est inchangée.
- CA2 : Pendant un épisode, quand il appuie sur OK sur ce bouton, alors la vidéo s'arrête et la fiche de la série
  s'ouvre en moins de 3 secondes sur la Fire TV Stick, avec la liste de ses saisons, la saison de l'épisode qui était en
  lecture affichée, et le focus sur la carte de cet épisode (comme « Aller à la série » ailleurs dans l'app). Les 3 secondes se comptent de l'appui sur OK à l'affichage de la fiche avec ses
  saisons, sans compter l'écran noir de 1 à 2 s que la TV peut afficher en changeant de mode d'image (réglage de
  correspondance de fréquence d'image), qui existe déjà en quittant une vidéo avec Retour.
- CA2b : Pendant un film, OK ouvre de la même façon la fiche du film, focus sur son bouton « Reprendre ».
- CA3 : La position de lecture est enregistrée sur le serveur au moment de quitter la vidéo : depuis la fiche,
  « Reprendre » relance l'épisode (ou le film) à moins de 10 secondes de l'endroit quitté. Si le réseau a coupé
  pendant la lecture, la reprise se fait au dernier endroit que le serveur a reçu (jusqu'à environ 10 s plus tôt),
  exactement comme après Retour aujourd'hui ; aucun message d'erreur ne bloque l'ouverture de la fiche.
- CA4 : Retour depuis la fiche ramène à l'écran d'où la vidéo avait été lancée (accueil, bibliothèque, recherche…),
  comme si l'utilisateur avait quitté la vidéo avec Retour ; il ne relance pas la vidéo. Le focus n'est jamais perdu.
  Si la vidéo avait été lancée depuis cette même fiche, Retour ne la superpose pas deux fois : un seul Retour suffit
  pour quitter la fiche.
- CA5 : Le bouton est présent pour toutes les vidéos qui ont une fiche, quelle que soit la bibliothèque (Films,
  Séries, Animés en séries comme en films, Films d'animation, vidéos personnelles rangées comme des films) et d'où que
  la lecture ait été lancée : accueil, bibliothèque, recherche, « Continuer à regarder », « Demandes récentes »,
  playlist, collection, fiche serveur ouverte depuis Explorer. Exemple à vérifier : un épisode de la bibliothèque
  Animés ouvre la fiche de cet animé.
- CA5b : Lancée depuis une playlist ou une collection, la vidéo ouvre quand même la fiche de la série ou du film (pas
  celle de la playlist) ; Retour depuis la fiche ramène à la playlist ou à la collection (CA4).
- CA5c : Bande-annonce ou bonus (scène coupée, making-of…) lancé depuis la fiche d'un film ou d'une série, y compris
  une fiche Explorer : le bouton ramène à cette fiche. Lancé ailleurs (le serveur ne dit pas de façon fiable à quel
  titre il appartient) : pas de bouton, comme un clip sans fiche. Vidéo seule qui n'a aucune fiche (clip isolé sans titre parent) : pas de
  bouton, puisqu'il n'y a rien à ouvrir.
- CA5d : Vidéo téléchargée lue hors connexion : le bouton ouvre la fiche hors connexion de la série ou du film (celle
  de l'écran Téléchargements, avec seulement ce qui est téléchargé) ; « Reprendre » y fonctionne comme d'habitude.
- CA5e : Pas de bouton pendant la télévision en direct (une chaîne n'a pas de fiche à ouvrir), ni pendant une séance
  « Regarder ensemble », que l'utilisateur l'ait lancée ou rejointe (on ne coupe jamais la séance des autres par
  erreur). Ce sont les deux seules exceptions avec le clip sans fiche (CA5c).
- CA6 : Navigation au D-pad : le bouton se rejoint depuis les autres boutons du lecteur avec Gauche / Droite, le focus
  est toujours visible ; les autres boutons gardent leur place et leur fonction.
- CA7 : Comportement identique avec Plex et Jellyfin (Jellyfin vérifié par les tests automatiques seulement).
- CA8 : Les textes ajoutés existent au moins en français et en anglais.

Recette uniquement sur la Fire TV Stick (192.168.1.173), jamais sur la Freebox.

## Hors périmètre

- Afficher les saisons ou épisodes dans le lecteur lui-même (sans quitter la vidéo).
- Un mini-lecteur qui continue la vidéo pendant qu'on parcourt la fiche (n'existe pas sur TV).
- Garder la vidéo en pause derrière la fiche pour y revenir avec Retour (refusé par l'utilisateur : arrêt et reprise).
- Le résumé de l'épisode dans le lecteur (#2516).
- Une fiche pour les vidéos qui n'en ont pas (clip isolé).
- Le bouton pendant la télévision en direct et pendant « Regarder ensemble » (refusé par l'utilisateur).
- Limite acceptée en recette (2026-11-29) : vidéo ouverte directement par un lien externe (lien `popkino://play`
  d'une étiquette NFC ou de la domotique, rangée de l'écran d'accueil Android TV), quand le lecteur est le premier
  écran de l'app : pas de bouton. Cas très rare sur la Fire TV.

## Contraintes

- TV : D-pad, focus visible, Retour prévisible ; textes lisibles à 3 mètres.
- Fusions avec Plezy : le lecteur est un écran de Plezy très remanié ; le moins de modifications possible.
- Aucune donnée nouvelle ; aucune différence entre la version GitHub et les futures versions store.

## Questions ouvertes

Aucune.

Réponses de l'utilisateur (2026-11-28) : bouton en bas à droite du lecteur, à gauche des icônes « plein
écran / sous-titres / réglages » (sur la TV : Format d'image, Pistes, Réglages) ; la vidéo s'arrête et se reprend
depuis la fiche ; aussi pour les films (fiche du film) ; « ça doit fonctionner avec absolument toutes les vidéos même
les animés ». Décisions du PO dans ce sens : playlists et collections, bandes-annonces et bonus (fiche du titre
parent), vidéos téléchargées hors connexion (fiche hors connexion) inclus ; clip sans fiche : pas de bouton. Télévision en direct et « Regarder ensemble » : pas de bouton (réponses de
l'utilisateur). Spec validée par l'utilisateur le 2026-11-28.
Décisions du PO (questions de l'architecte plateforme, 2026-11-28) : écran noir du changement de mode d'image exclu du
délai de 3 s (CA2) ; coupure réseau : même perte de position qu'avec Retour, jusqu'à ~10 s (CA3).
Décisions du PO (questions de l'architecte app, 2026-11-28) : libellé visible au focus seulement, comme les autres
boutons du groupe (CA1) ; bande-annonce lancée depuis une fiche Explorer : bouton qui y ramène (CA5c, « toutes les
vidéos ») ; bonus lancé ailleurs que depuis sa fiche : pas de bouton, faute de lien fiable vers son titre (CA5c
restreint, même logique que le clip sans fiche) ; focus sur la carte de l'épisode dans sa saison (CA2 précisé).

## Livraison

- Livré le 2026-11-29 : commit 4c9482874, fusionné sur main (0d1ec2d74) et poussé.
- Recette sur la Fire TV Stick (2026-11-29) :
  - R1 : bouton juste avant Réglages, libellé au focus seulement, « Fiche du film » pour un film, D-pad OK (CA1, CA6) ;
  - R2 : Foundation S1E6, fiche prête en 629 ms (373 ms au 2e essai), saisons affichées, focus sur la carte S1E6 ; pas
    d'écran noir HDMI observé (CA2) ;
  - R3 : reprise à ±10 s (quittée à 20:03, reprise à 20:11) (CA3) ;
  - R4, R5 : un seul Retour vers l'écran de départ, focus sur la même carte, sans relancer ; lancée depuis sa fiche,
    pas de fiche en double (CA4) ;
  - R6 : film Green Lantern, fiche en 68 à 134 ms, focus sur Reprendre (CA2b) ;
  - R7 : épisode d'animé (South Park S29E5, bibliothèque Animés) (CA5) ;
  - R13 : double OK, lecteur rouvert une seule fois (au 2e essai ; la 1re tentative n'a pas atteint le bouton,
    sans doute barre de commandes masquée) ;
  - R15 : 5 cycles Fiche → Reprendre sans croissance de mémoire (414 à 435 Mo), aucun arrêt forcé par le système.
- Couvert par les tests automatiques seulement : bandes-annonces, bonus et clip sans fiche (CA5c), hors connexion
  (CA5d), télévision en direct et « Regarder ensemble » (CA5e), Jellyfin (CA7).
- Limite acceptée : pas de bouton quand le lecteur est le premier écran (lien externe), voir « Hors périmètre ».
- Tests manuels restants, pas encore faits :
  1. double OK : afficher les commandes, se placer sur le bouton, deux OK rapides, 3 fois (lecteur rouvert une fois) ;
  2. un film de la bibliothèque Animés : fiche du film (CA5) ;
  3. épisode lancé depuis une playlist ou une collection : fiche de la série, puis Retour vers la playlist (CA5b) ;
  4. bande-annonce lancée depuis une fiche serveur, puis depuis une fiche Explorer : retour à cette fiche (CA5c) ;
  5. épisode téléchargé lu sans connexion : fiche des Téléchargements, « Reprendre » OK (CA5d) ;
  6. Bas depuis les commandes : bande Chapitres / File d'attente inchangée (CA1b) ;
  7. correspondance de fréquence d'image activée : fiche en moins de 3 s hors écran noir de la TV (CA2).
