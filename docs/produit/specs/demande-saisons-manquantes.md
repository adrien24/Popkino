# Demander les saisons manquantes depuis la fiche d'une série

Statut : validée            Priorité : Should
Dernière mise à jour : 2026-11-28

## Problème

Quand une série n'est que partiellement sur le serveur (il manque des saisons), l'utilisateur le voit sur la fiche de
la série dans sa bibliothèque, mais rien sur cette fiche ne permet de demander ce qui manque. Il doit aller dans
Explorer, rechercher la série, ouvrir sa fiche Explorer et faire la demande, ou passer par le site d'Overseerr.

Mots de l'utilisateur : « pour les série qui sont partiellement disponible je voudrais ajouter un bouton sur la page de
la série qui permet de sélectionner et de faire la demande des autres saisons/épisodes via overseerr. »

Écran concerné : la fiche d'une série du serveur (Plex ou Jellyfin), celle qui affiche les saisons et le bouton Lire,
ouverte depuis une bibliothèque, la recherche ou la rangée « Demandes récentes ».

Ce qui existe déjà : sur la fiche Explorer d'une série, un bouton « Demander » ouvre une fenêtre qui liste les saisons
avec leur état (Disponible, Partiellement disponible, Demandé…), permet d'en cocher une ou plusieurs (ou « Toutes les
saisons »), propose la 4K et les options avancées (qualité, dossier) quand Overseerr les autorise pour ce compte, puis
confirme la demande par un message.

Ce qu'Overseerr permet : on ne demande que des **saisons entières**, jamais des épisodes isolés. Une saison déjà
partiellement présente ne peut pas être redemandée : ses épisodes manquants sont recherchés automatiquement par le
gestionnaire de téléchargement du serveur (Sonarr), sans demande.

Upstream : [#2266](https://github.com/edde746/plezy/issues/2266) (ouvert, priorité p2) demande la même chose, plus
largement : entrée « Demander » dans le menu des affiches, dans les saisons vides et pour les films sans fichier. Si
Plezy la livre un jour, il faudra fusionner ou retirer notre version.

## Objectif

Depuis la fiche d'une série du serveur à laquelle il manque des saisons, l'utilisateur ouvre en une pression la même
fenêtre de demande qu'Explorer, coche les saisons manquantes et les demande à Overseerr, sans quitter la fiche.

## Parcours utilisateur

1. L'utilisateur ouvre la fiche de la série « Invincible » sur son serveur (3 saisons sur 4). Les boutons habituels
   s'affichent (Lire, bande-annonce, etc.) ; un bouton « Demander » apparaît dans la même rangée, en dernière position.
2. Il va sur « Demander » au D-pad et appuie sur OK : la fenêtre de demande s'ouvre, focus sur la première saison
   qu'on peut demander. Les saisons 1 à 3 sont affichées comme « Disponible » et ne se cochent pas ; la saison 4 se
   coche.
3. Il coche la saison 4 puis valide : la fenêtre se ferme, un message confirme la demande, le focus revient sur le
   bouton « Demander ».
4. De retour dans la bibliothèque Séries, la demande apparaît en tête de la rangée « Demandes récentes ».

## Critères d'acceptation

- CA1 : Étant donné l'app reliée à Overseerr et une série du serveur à laquelle Overseerr indique au moins une saison
  qu'on peut encore demander, quand l'utilisateur ouvre sa fiche, alors un bouton « Demander » est présent, en dernière position
  de la rangée de boutons de la fiche (après Lire, bande-annonce, etc.).
- CA1b : Étant donné une série complète sur le serveur, ou dont toutes les saisons manquantes sont déjà demandées,
  en cours ou bloquées, alors le bouton n'apparaît pas à l'ouverture de la fiche. Si l'utilisateur vient de demander
  la dernière saison manquante, le bouton reste en place jusqu'à la prochaine ouverture de la fiche (pour ne pas faire
  disparaître le focus, CA3 et CA6) ; la fenêtre affiche alors « Tout est déjà disponible ou demandé. » et rien à cocher, comme
  la fenêtre d'Explorer (CA4).
- CA1c : Sur la Fire TV Stick, le bouton tient dans la rangée de boutons d'une série partielle, même quand tous les
  autres boutons de la fiche sont présents (bande-annonce, lecture aléatoire, téléchargement, etc.). S'il manquait de
  place, la recette est KO.
- CA2 : Le bouton n'apparaît jamais sans Overseerr connecté, ni sur un film, une saison, un épisode, ni dans une
  bibliothèque de musique ou de photos.
- CA3 : Le bouton peut arriver un peu après les autres (le temps qu'Overseerr réponde), mais il ne déplace jamais les
  boutons déjà affichés ni le focus de l'utilisateur.
- CA4 : OK sur « Demander » ouvre la même fenêtre que le bouton « Demander » de la fiche Explorer de cette série :
  mêmes saisons, mêmes états, mêmes options (4K, options avancées) selon les droits du compte Overseerr.
- CA5 : Dans la fenêtre, seules les saisons entières se demandent. Les saisons disponibles, partiellement disponibles,
  déjà demandées ou en cours sont affichées avec leur état et ne peuvent pas être cochées. Les épisodes spéciaux
  (saison 0) ne sont pas proposés.
- CA6 : Après validation, un message confirme la demande, la fenêtre se ferme et le focus revient sur le bouton
  « Demander » de la fiche. En cas d'échec (Overseerr injoignable, droits insuffisants), un message d'erreur s'affiche
  et rien n'est bloqué.
- CA7 : Après une demande, si on rouvre la fenêtre, les saisons demandées ne peuvent plus être cochées : elles
  apparaissent comme « Demandé » (ou « En attente » si un administrateur doit approuver) quand il reste d'autres
  saisons à demander ; s'il n'en reste aucune, la fenêtre affiche « Tout est déjà disponible ou demandé. », comme dans
  Explorer.
- CA8 : Après une demande, au retour dans la bibliothèque de la série, la rangée « Demandes récentes » montre la série
  en première position. Son badge suit les règles déjà validées : « Partiel » reste prioritaire sur « Demandé », comme
  sur le site d'Overseerr.
- CA9 : Étant donné Overseerr injoignable à l'ouverture de la fiche, alors la fiche s'affiche comme aujourd'hui, sans
  bouton « Demander » et sans message d'erreur, dans le même temps qu'aujourd'hui.
- CA10 : Étant donné une série que l'app ne retrouve pas dans Overseerr (identifiant TMDB absent ou inconnu), alors le
  bouton n'apparaît pas.
- CA11 : Navigation au D-pad : le bouton se rejoint depuis les autres boutons avec Gauche / Droite, le focus est
  toujours visible ; Retour dans la fenêtre la ferme sans rien demander et rend le focus au bouton.
- CA12 : Comportement identique avec Plex et Jellyfin, Overseerr et Jellyseerr (Jellyfin vérifié par les tests
  automatiques seulement).
- CA13 : Les textes ajoutés existent au moins en français et en anglais.

Recette uniquement sur la Fire TV Stick (192.168.1.173), jamais sur la Freebox.

Vraie demande de la recette (choix de l'utilisateur, 2026-11-28 : « la servante la dernière saison ») : demander,
avec le compte Overseerr de l'utilisateur, la dernière saison de « The Handmaid's Tale » (La Servante écarlate),
série « Partiel » sur son serveur. Si cette saison est déjà disponible, demandée ou en cours, la recette le signale et
ne demande **aucune autre** saison ni série à la place.

## Hors périmètre

- Demander des épisodes isolés (Overseerr ne le permet pas).
- Redemander une saison partiellement présente (Overseerr ne le permet pas ; Sonarr s'en charge).
- Le bouton sur les films, sur les pages de saison ou d'épisode, et dans le menu des affiches (proposé par #2266).
- Annuler ou modifier une demande depuis la fiche.
- La 4K comme condition d'affichage : le bouton n'apparaît que s'il reste une saison à demander en qualité normale
  (une série complète en HD mais pas en 4K n'a pas de bouton). La fenêtre propose toujours la 4K quand le bouton est là.
- Les séries sans identifiant TMDB (anciennes bibliothèques Plex sur l'agent TheTVDB) : pas de bouton (CA10) ; une
  conversion est notée au backlog (`series-sans-tmdb`).
- Une nouvelle fenêtre de demande : on réutilise celle d'Explorer telle quelle.

## Contraintes

- TV : navigation complète au D-pad, focus visible, Retour qui ferme la fenêtre puis la fiche.
- Fusions avec Plezy : le moins possible de modifications de la fiche série (écran de Plezy très remanié) ; besoin
  connu upstream (#2266), à surveiller lors des fusions.
- Google Play : aucune donnée nouvelle collectée ; l'app envoie la demande au serveur Overseerr de l'utilisateur,
  comme depuis Explorer.
- Aucune différence entre la version GitHub et les futures versions store.

## Questions ouvertes

Aucune. Réponses de l'utilisateur (2026-11-28) : bouton dans la rangée de boutons, en dernier ; affiché seulement s'il
reste au moins une saison à demander ; saisons entières seulement ; fait maintenant dans Popkino malgré #2266, limité
au bouton sur la fiche de la série. Spec validée par l'utilisateur le 2026-11-28.
Décision du PO (question de l'architecte plateforme, 2026-11-28) : après la demande de la dernière saison manquante,
le bouton reste jusqu'à la prochaine ouverture de la fiche (CA1b précisé).
Décisions du PO (questions de l'architecte app, 2026-11-28) : condition d'affichage en qualité normale seulement
(4K hors périmètre) ; pas d'entrée de secours dans le menu « ⋮ » (choix de l'utilisateur : rangée de boutons
seulement), mais la recette vérifie que le bouton tient dans la rangée sur la Fire TV Stick pour une série
partielle avec le plus de boutons possible (CA1c) ; séries sans TMDB : idée au backlog.

## Livraison

- Livré le 2026-11-28 : commit c35c8ef91, fusionné sur main (a08f6a0c2, puis 2e3c0f63d) et poussé.
- Recette sur la Fire TV Stick (2026-11-28), sur The Handmaid's Tale (série « Partiel ») :
  - bouton « Demander » en dernier, après « ⋮ », arrivé ~360 ms après les autres sans déplacer le focus (CA1, CA3) ;
    il tient dans la rangée avec tous les autres boutons : Lire, bande-annonce, lecture aléatoire, téléchargement,
    vu, favori, « ⋮ » (CA1c) ;
  - fenêtre : saisons 1 à 5 « Disponible » non cochables, pas de saison 0, focus sur la saison 6 ; Retour ferme sans
    rien demander et rend le focus au bouton (CA4, CA5, CA11) ;
  - **vraie demande de la saison 6 seulement**, acceptée par Overseerr, message « Demande envoyée », focus sur
    « Demander » (CA6) ;
  - réouverture de la fenêtre : « Tout est déjà disponible ou demandé. », comme dans Explorer (CA7, formulation
    corrigée pour suivre CA4) ;
  - série en tête de « Demandes récentes » avec le badge « Partiel » (CA8) ; plus de bouton à la réouverture de la
    fiche (CA1b) ; un seul appel à Overseerr par ouverture de fiche.
- Couvert par les tests automatiques seulement : pas de bouton sur un film, une saison, un épisode ni hors ligne (CA2),
  série complète (CA1b), Overseerr injoignable (CA9), série sans TMDB (CA10), saison « Demandé » dans la liste quand
  il reste d'autres saisons (CA7), Jellyfin et Jellyseerr (CA12).
- Mémoire sur 10 fiches : non mesurée (mesure faussée par une lecture vidéo), cible technique non bloquante.
- Tests manuels proposés à l'utilisateur, pas encore faits :
  1. dans Overseerr, vérifier que la demande de la saison 6 est bien à son nom ;
  2. ouvrir un film, puis une saison et un épisode depuis la bibliothèque : aucun bouton « Demander » ;
  3. ouvrir une série complète : pas de bouton ;
  4. Overseerr coupé, ouvrir une série partielle : fiche normale, sans bouton ni message ;
  5. mémoire sur 10 fiches, sans lancer de vidéo.

## Ajustement ultérieur

- 2026-11-29 : icône (cloche) et place du bouton (juste à gauche de « ⋮ ») modifiées par `bouton-demande-cloche`
  (docs/produit/specs/bouton-demande-cloche.md), qui remplace CA1 sur ces deux points.
