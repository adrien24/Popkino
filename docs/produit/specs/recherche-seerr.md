# Recherche : ce qui est sur le serveur et ce qu'on peut demander

Statut : validée (2026-11-29)            Priorité : Should
Dernière mise à jour : 2026-11-29 (livré)

## Problème

L'écran « Recherche » du menu ne cherche que dans les bibliothèques du serveur (Plex ou Jellyfin). Si le film ou la
série n'y est pas, l'écran affiche « Aucun résultat » et rien n'indique qu'on pourrait le demander, ni qu'on l'a déjà
demandé. Il faut alors aller dans « Explorer », choisir Overseerr comme source, retaper le titre au clavier de la
télécommande et chercher à nouveau.

Mots de l'utilisateur : « dans la partie recherche on affiche les vidéos déjà installées sur le serveur avec leurs
tags + les fiches des autres films que l'on pourra ajouter avec seerr ».

Exemple vécu : « Top Boy ». L'utilisateur l'a demandé ; il le voit dans « Demandes récentes » de sa bibliothèque Séries
(badge « Demandé ») mais pas dans la recherche, puisqu'il n'est pas encore sur le serveur. Ce n'est pas un défaut de la
recherche actuelle. Son souhait : « Il faudrait donc dans la recherche l'afficher en Demandé ».

Ce qui existe aujourd'hui :
- **Recherche** (menu) : une liste de lignes (affiche, titre, année, résumé, nom de la bibliothèque), des pastilles
  de filtre en haut (Tous, Films, Séries, Épisodes, Personnes…), uniquement des titres du serveur, sans badge.
- **Explorer > recherche Overseerr** : une liste à part, propre à Explorer, des titres connus d'Overseerr avec leurs
  badges. OK ouvre la fiche Explorer, qui a le bouton « Demander ».
- Badges courts déjà validés pour « Demandes récentes » (spec `demandes-recentes-overseerr`) : Disponible, Partiel,
  Demandé, En attente, En cours, Refusé, Échec.

Upstream : [#2816](https://github.com/edde746/plezy/issues/2816) « Show Seerr results in the main search screen »
(ouvert, sans réponse) : même besoin, proposé sous forme de section séparée. Popkino fait le choix d'une liste
mélangée. Si Plezy livre sa version, il faudra choisir entre les deux lors d'une fusion.

## Objectif

Dans l'écran « Recherche », une seule saisie suffit : une seule liste, triée par ressemblance avec ce qui a été tapé,
mélange les titres du serveur et les films et séries connus d'Overseerr. Chaque ligne porte un badge qui dit si le
titre est disponible, partiel, déjà demandé, ou rien (pas encore demandé). OK ouvre la fiche du serveur ou la fiche
Explorer.

## Parcours utilisateur

1. Dans le menu, l'utilisateur ouvre « Recherche ». Focus sur le champ de saisie, comme aujourd'hui.
2. Il tape « top boy » et valide. Un indicateur de chargement s'affiche, comme aujourd'hui, puis la liste apparaît
   d'un seul coup, déjà complète : « Top Boy » (série, badge « Demandé ») en tête, suivi des autres titres
   ressemblants, du serveur (badge « Disponible » ou « Partiel ») ou d'Overseerr (sans badge s'ils n'ont jamais été
   demandés).
3. Il appuie sur Bas : le focus arrive sur le premier résultat (ou sur les pastilles de filtre, comme aujourd'hui).
4. OK sur « Top Boy » : la fiche Explorer de la série s'ouvre (résumé, état de la demande, bouton « Demander »).
5. Retour le ramène sur la recherche, saisie et liste conservées, focus sur « Top Boy ».
6. OK sur un titre du serveur : sa fiche du serveur s'ouvre, comme aujourd'hui.

## Critères d'acceptation

Liste mélangée
- CA1 : Étant donné l'app reliée à Overseerr (ou Jellyseerr), quand l'utilisateur lance une recherche, alors une seule
  liste s'affiche, sans titre de section, qui mélange les titres du serveur et les films et séries trouvés par
  Overseerr, triés par ressemblance avec la saisie (le titre le plus proche en premier). À ressemblance égale, le
  titre du serveur passe avant celui d'Overseerr.
- CA2 : Un titre présent sur le serveur n'apparaît qu'une fois : sa ligne du serveur (OK ouvre la fiche du serveur).
- CA3 : Un film ou une série qu'Overseerr dit disponible ou partiel mais que la recherche ne trouve pas sur le serveur
  (par exemple parce qu'il est dans une bibliothèque masquée) n'apparaît pas.
- CA4 : Overseerr apporte au plus 20 titres par recherche, uniquement des films et des séries (pas de personnes).
- CA5 : Exemple à vérifier sur la TV : « Top Boy » (demandé, pas encore sur le serveur) apparaît dans la recherche
  avec le badge « Demandé ».

Badges
- CA6 : Chaque film ou série de la liste porte au plus un badge, lisible à 3 mètres sur la Fire TV Stick, texte entier
  sans « … », avec les textes et couleurs déjà validés pour « Demandes récentes » :
  - titre du serveur : « Disponible », ou « Partiel » pour une série à laquelle il manque des saisons d'après
    Overseerr (« Partiel » reste prioritaire sur « Demandé », comme dans « Demandes récentes ») ;
  - titre absent du serveur : « Demandé », « En attente », « En cours », « Refusé », « Échec », « Supprimé » ou
    « Bloqué » selon l'état de la demande, avec la même règle que « Demandes récentes », et **aucun badge** s'il n'a
    jamais été demandé.
- CA6b : Un titre demandé par un autre membre du foyer apparaît « Demandé » ou « En cours » (Overseerr ne donne que
  l'état général du titre dans la recherche). « En attente », « Refusé » et « Échec » n'apparaissent que pour les
  demandes de l'utilisateur lui-même, comme dans « Demandes récentes ».
- CA7 : Les épisodes, saisons, personnes, collections, listes de lecture et la musique n'ont jamais de badge.
- CA8 : Étant donné l'app reliée à Overseerr, alors **tous** les films et séries du serveur de la liste portent
  « Disponible », même ceux qu'Overseerr ne connaît pas ou n'a pas renvoyés (il ne renvoie que 20 titres par
  recherche), et même si Overseerr ne répond pas ; « Partiel » le remplace seulement quand Overseerr indique qu'il
  manque des saisons. Sans Overseerr connecté, aucun badge (CA20).
- CA9 : Il est possible de distinguer un titre du serveur d'un titre absent du serveur sans ouvrir la ligne : le
  premier montre le nom de sa bibliothèque (comme aujourd'hui) et l'autre ne le montre pas. La recette vérifie que
  la différence se voit sur la Fire TV Stick à 3 mètres. Exception acceptée : avec une seule bibliothèque, le nom
  n'est pas affiché (comportement de Plezy) et seuls les badges distinguent les titres ; rien n'est ajouté pour ce cas.

Affichage en deux temps et focus
- CA10 : Quand le serveur et Overseerr ont répondu, la liste s'affiche une seule fois, complète. L'app attend
  Overseerr au plus 2 secondes de plus que le serveur. Sur le réseau de l'utilisateur, la recette vérifie qu'en temps
  normal la liste arrive complète d'un coup (aucune ligne ajoutée après coup sur 5 recherches).
- CA11 : Si Overseerr n'a pas répondu 2 secondes après le serveur, la liste s'affiche avec les seuls titres du serveur
  (avec « Disponible », CA8). Quand Overseerr répond plus tard, ses titres sont ajoutés **à la fin de la liste**, sous les titres du
  serveur (pas de mélange cette fois), et « Partiel » remplace « Disponible » sur les séries concernées. Aucune ligne déjà
  affichée ne change de place et le focus reste sur la ligne où il était. Si les pastilles de filtre n'étaient pas
  affichées, elles n'apparaissent pas à ce moment-là (elles décaleraient toute la liste) : les titres ajoutés sont dans
  la liste « Tous », et les pastilles reviennent normalement à la recherche suivante.
- CA12 : Si la saisie change pendant qu'Overseerr répond encore, la réponse tardive de l'ancienne saisie n'est jamais
  ajoutée à la nouvelle liste.

Rien trouvé
- CA13 : Étant donné une recherche qui ne trouve rien sur le serveur mais des titres côté Overseerr, alors la liste
  montre ces titres et n'affiche pas « Aucun résultat ». Bas depuis le champ de saisie amène le focus sur le premier.
- CA14 : Étant donné une recherche qui ne trouve rien ni sur le serveur ni côté Overseerr, alors l'écran affiche
  « Aucun résultat » comme aujourd'hui, au plus 2 secondes après la réponse du serveur.

Ouverture
- CA15 : OK sur un titre absent du serveur ouvre sa fiche Explorer, la même que depuis Explorer (résumé, état, bouton
  « Demander »). Aucune demande n'est jamais envoyée par la seule pression sur OK.
- CA16 : Retour depuis une fiche (Explorer ou serveur) ramène sur la recherche, saisie et liste conservées, focus sur
  la ligne ouverte.
- CA17 : Après une demande faite depuis la fiche Explorer, la ligne du titre porte le nouveau badge (« Demandé » ou
  « En attente ») au plus tard à la recherche suivante.

Filtres et navigation
- CA18 : Les pastilles s'appliquent à toute la liste : « Films » montre les films du serveur et d'Overseerr mélangés,
  « Séries » de même ; « Épisodes » et « Personnes » ne montrent que des résultats du serveur. Une pastille « Films »
  ou « Séries » apparaît même si seuls des titres d'Overseerr en contiennent.
- CA19 : Navigation au D-pad : Haut / Bas parcourent toute la liste sans trou ni blocage, le focus est toujours
  visible, Gauche ouvre le menu et Retour vide la saisie puis rend la main au menu, comme aujourd'hui.

Erreurs et cas sans Overseerr
- CA20 : Étant donné l'app sans Overseerr connecté, alors l'écran « Recherche » est identique à aujourd'hui (aucun
  badge, aucun titre d'Overseerr, aucune attente ajoutée).
- CA21 : Étant donné Overseerr injoignable, alors les titres du serveur s'affichent avec « Disponible » (CA8), au plus 2 secondes
  après la réponse du serveur, sans message d'erreur. Rien d'ancien n'est affiché comme actuel.
- CA22 : Étant donné aucun serveur Plex/Jellyfin joignable, alors le message actuel « recherche indisponible »
  s'affiche, même si Overseerr répond.

Généralités
- CA23 : Comportement identique avec Plex et Jellyfin, Overseerr et Jellyseerr (Jellyfin vérifié par les tests
  automatiques seulement, faute de serveur Jellyfin).
- CA24 : La recherche d'Explorer reste inchangée (même liste, aucun badge ajouté), à une exception près : une saisie
  avec apostrophe ou ! ( ) * (ex. « the handmaid's tale ») y trouve désormais des résultats, comme dans « Recherche ».
- CA25 : Les textes ajoutés existent au moins en français et en anglais.

Recette : uniquement sur la Fire TV Stick (192.168.1.173). **Aucune vraie demande Overseerr n'est envoyée pendant les
tests** : la recette ouvre la fiche Explorer, puis la ferme avec Retour ; elle n'ouvre jamais la fenêtre de demande
(inchangée par cette fonctionnalité, et son focus arrive directement sur le bouton d'envoi). CA17 est vérifié par les
tests automatiques ; CA5 et les badges « Demandé » sur des titres déjà demandés par l'utilisateur (Top Boy,
Invincible, L'Institut…). CA11 et CA21 (Overseerr lent ou injoignable) sont vérifiés par les tests automatiques.
CA20 (sans Overseerr) est vérifié par les tests automatiques ; sur la TV, seulement si un profil sans Overseerr existe
déjà. On ne délie jamais l'Overseerr de l'utilisateur sur sa TV pour la recette.

## Hors périmètre

- Demander directement depuis la ligne de résultat, sans passer par la fiche Explorer.
- Réglage pour masquer les titres d'Overseerr : ils apparaissent dès qu'Overseerr est connecté.
- Chercher des personnes côté Overseerr (acteurs, réalisateurs).
- Ranger les résultats par Films / Séries / Animés comme les « Demandes récentes » (la pastille Séries contient les
  séries animées).
- Afficher les genres ou les étiquettes Plex sur les lignes.
- Corriger la recherche du serveur elle-même (pertinence, titres introuvables).
- Changer la recherche d'Explorer.

## Contraintes

- TV : tout au D-pad, focus visible, jamais déplacé par une arrivée tardive de résultats (CA11).
- Fusions avec Plezy : l'écran « Recherche » vient de Plezy et un besoin proche est ouvert upstream (#2816) ; garder
  la modification de cet écran la plus petite possible.
- Google Play : aucune donnée nouvelle collectée ; la saisie est envoyée au serveur Overseerr de l'utilisateur, comme
  la recherche d'Explorer. Aucun service tiers ajouté.
- Aucune différence entre la version GitHub et les futures versions store.

## Questions ouvertes

Aucune. Réponses de l'utilisateur (2026-11-29) : « tags » = badge d'état (Disponible, Partiel, Demandé…) ; une seule
liste mélangée, triée par ressemblance avec la saisie, chaque ligne avec son badge ; OK sur un titre absent du serveur
ouvre la fiche Explorer ; les titres demandés mais absents du serveur apparaissent avec « Demandé » (exemple Top Boy,
pas de défaut de la recherche actuelle).

Décisions du PO, à confirmer lors de la validation : attente d'Overseerr limitée à 2 secondes après le serveur, puis
ajout en fin de liste sans déplacer le focus (CA10, CA11) ; titres d'Overseerr reconnaissables à l'absence de nom de
bibliothèque (CA9) ; titres disponibles chez Overseerr mais absents des résultats du serveur non montrés (CA3) ; pas
de réglage pour masquer ; serveur injoignable = message actuel (CA22).
Décisions du PO (questions de l'architecte plateforme, 2026-11-29) : la recette n'ouvre jamais la fenêtre de demande ;
CA20 vérifié par les tests automatiques, sur la TV seulement avec un profil sans Overseerr déjà existant, sans jamais
délier l'Overseerr de l'utilisateur.
Décision du PO (recette TV, 2026-11-29) : Overseerr refusait les saisies avec apostrophe ; le correctif répare aussi
la recherche d'Explorer, qui avait le même défaut. C'est une correction de bug acceptée, rien d'autre ne change dans
Explorer (CA24 précisé).
Décisions du PO (questions de l'architecte app, 2026-11-29), par cohérence avec l'existant : badges « Supprimé » et
« Bloqué » gardés (CA6, même règle que « Demandes récentes ») ; demandes des autres membres du foyer (CA6b) ; pas de
pastilles ajoutées après un ajout tardif (CA11) ; serveur à une seule bibliothèque inchangé (CA9).

Réponse de l'utilisateur (2026-11-29) : « Disponible » sur tous les films et séries du serveur, « Partiel » à la
place quand Overseerr indique qu'il manque des saisons, aucun badge sans Overseerr connecté (CA8).

## Livraison

- Recette sur la Fire TV Stick (2026-11-29), deux passes, APK release avec le correctif de l'apostrophe (T8). Aucune
  demande envoyée à Overseerr (0 ligne `Seerr POST` sur les deux passes). Suite complète verte (9285 tests), dont
  les tests ajoutés pour CA17 et CA6b. Livré le 2026-11-29 : commit 916146cb4, fusionné sur main (3d6e52ca4) et poussé.
- Vérifié sur la TV :
  - « top boy » : Top Boy en tête, « Demandé », sans nom de bibliothèque ; liste mélangée d'un coup, 8 titres
    d'Overseerr (CA1, CA4, CA5) ;
  - « green lantern » : une seule ligne, avec sa bibliothèque et « Disponible », reliée au serveur (CA2, CA8) ;
    « zzqxwv » : « Aucun résultat » (CA14) ;
  - « the handmaid's tale » : « Partiel » après le correctif de l'apostrophe ; « l'institut » : 15 titres
    d'Overseerr ; la recherche d'Explorer trouve aussi les saisies avec apostrophe et n'a pas de badge (CA24) ;
  - 22 recherches : toutes complètes d'un coup, aucune ligne ajoutée après coup, Overseerr répond en 103 à 224 ms,
    attente ajoutée au plus 81 ms (CA10) ;
  - D-pad : Bas jusqu'au bout, Haut jusqu'au champ, Gauche depuis une ligne ouvre le menu ; OK sur Top Boy ouvre la
    fiche Explorer, Retour revient sur la ligne, saisie conservée (CA15, CA16, CA19) ;
  - badge « Demandé » de 17 px en 1080p, sans « … » (CA6 en partie) ;
  - mémoire : 196 Mo au lancement, 216 Mo avant les 10 recherches, 235 Mo juste après, 229 Mo 30 s plus tard
    (se stabilise).
- Couvert par les tests automatiques seulement : CA3, CA6b, CA7, CA11, CA12, CA13, CA17, CA18 (pastilles), CA20 à
  CA23 (dont Jellyfin et Jellyseerr).
- Remarque : depuis le champ de saisie, Gauche déplace d'abord le curseur et ne rejoint le menu que si le curseur est
  au début du texte. C'est le comportement de Plezy, que cette fonctionnalité ne change pas (CA19 dit « comme
  aujourd'hui ») : pas de défaut.
- Tests manuels proposés à l'utilisateur, pas encore faits :
  1. à 3 m, lire les badges « Disponible », « Partiel » et « Demandé » et distinguer une ligne de son serveur d'une
     ligne d'Overseerr (CA6, CA9) ;
  2. sur « star » : pastille Films, puis pastille Séries ; chacune mélange des titres du serveur (avec bibliothèque)
     et d'Overseerr (CA18) ;
  3. après sa prochaine vraie demande faite depuis une fiche Explorer, relancer la même recherche : le titre porte
     « Demandé » ou « En attente » (CA17).
