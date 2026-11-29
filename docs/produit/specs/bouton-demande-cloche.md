# Bouton « Demander » de la fiche série : cloche, à gauche du menu « ⋮ »

Statut : validée            Priorité : Should
Dernière mise à jour : 2026-11-29

Ajustement visuel de la fonctionnalité livrée `demande-saisons-manquantes` (spec
`docs/produit/specs/demande-saisons-manquantes.md`). Tout ce que cette spec décrit reste valable, sauf l'icône et la
place du bouton, remplacées par ce qui suit.

## Problème

Mots de l'utilisateur : « Pour la demande de nouvelle saison directement sur la fiche on a mis un bouton avec une icone
download, j'aimerais qu'on mette à la place une cloche et je voudrais aussi que le bouton se trouve à gauche du menu
avec 3 point vertical ».

Aujourd'hui, sur la fiche d'une série partiellement disponible, le bouton « Demander » montre une flèche de
téléchargement, la même idée que le bouton « Télécharger » de la même rangée : les deux se confondent. Il est aussi
placé en tout dernier, après le menu « ⋮ », alors que « ⋮ » termine d'habitude la rangée.

## Objectif

Le bouton « Demander » se reconnaît au premier coup d'œil (une cloche, pas une flèche de téléchargement) et se trouve
juste avant le menu « ⋮ », qui redevient le dernier bouton de la rangée.

## Parcours utilisateur

1. L'utilisateur ouvre la fiche d'une série partielle. La rangée montre, de gauche à droite : Lire, bande-annonce, …,
   favori, **cloche « Demander »**, « ⋮ ». Le focus arrive sur Lire, comme avant.
2. Il va à droite jusqu'à la cloche : le nom « Demander » s'affiche au focus, comme avant. OK ouvre la même fenêtre de
   demande qu'aujourd'hui.
3. Après la demande ou après Retour, le focus revient sur la cloche.

## Critères d'acceptation

- CA1 : Étant donné une série partielle avec Overseerr connecté, quand l'utilisateur ouvre sa fiche, alors le bouton
  « Demander » montre une icône de cloche, et plus la flèche de téléchargement. Aucun autre bouton de l'app ne change
  d'icône (le bouton « Télécharger » garde la sienne).
- CA2 : Dans la même situation, le bouton « Demander » est placé immédiatement à gauche du bouton « ⋮ », et « ⋮ » est
  le dernier bouton de la rangée.
- CA3 : Au D-pad, depuis « Demander », Droite va sur « ⋮ » et Gauche va sur le bouton qui le précède (favori, vu…) ;
  depuis « ⋮ », Gauche va sur « Demander ».
- CA4 : Le bouton « Demander » arrive un peu après les autres (le temps qu'Overseerr répond, environ 0,4 s). À son
  arrivée, « ⋮ » glisse d'une place vers la droite, sur les séries partielles seulement (accepté par l'utilisateur) ;
  aucun autre bouton ne bouge et le focus reste sur le bouton où il était (Lire à l'ouverture de la fiche, ou « ⋮ »
  si l'utilisateur y est déjà allé : le focus suit alors « ⋮ »). Sur une série complète ou sans Overseerr, rien ne
  bouge. Ce critère remplace CA3 de `demande-saisons-manquantes` sur ce point.
- CA5 : Inchangé par rapport à `demande-saisons-manquantes`, à revérifier : nom « Demander » affiché au focus ;
  conditions d'affichage (série du serveur, Plex ou Jellyfin, partielle, Overseerr connecté, jamais sur film, saison,
  épisode ni hors ligne) ; même fenêtre de demande ; focus rendu au bouton après validation ou Retour ; bouton toujours
  présent dans la rangée sur la Fire TV Stick quand tous les autres boutons sont là (Lire, bande-annonce, lecture
  aléatoire, téléchargement, vu, favori, « ⋮ »).

## Hors périmètre

- Changer le nom « Demander », la fenêtre de demande ou les conditions d'affichage.
- Changer l'icône « Demander » de la fiche Explorer (elle n'est pas concernée par la demande).
- Mettre la demande dans le menu « ⋮ ».

## Contraintes

- TV : focus toujours visible, jamais perdu quand le bouton arrive.
- Pas de nouvelle icône à dessiner : une cloche de la bibliothèque d'icônes déjà utilisée par l'app (pas de question de
  marque).
- Identique dans la version GitHub et une future version store.

## Questions ouvertes

Aucune. Réponse de l'utilisateur (2026-11-29) : le glissement de « ⋮ » à l'arrivée du bouton est accepté (CA4).
Spec validée par l'utilisateur le 2026-11-29.

## Livraison

- Livré le 2026-11-29 : commit 52f0bf532, fusionné sur main (6f508743f) et poussé.
- Recette sur la Fire TV Stick (2026-11-29), série Foundation (partielle), branche `feat/bouton-demande-cloche` :
  CA1, CA2, CA3 et CA5 OK sur la TV et par les tests ; CA4 OK par les tests (Plex et Jellyfin), glissement et
  focus initial sur Lire non observés sur la TV (fiche déjà ouverte). Aucune demande envoyée.
- Tests manuels proposés à l'utilisateur, pas encore faits :
  1. ouvrir Foundation depuis Séries sans toucher la télécommande : focus sur Lire, la cloche apparaît, « ⋮ » glisse ;
  2. depuis « ⋮ », Gauche : focus sur la cloche ;
  3. ouvrir une série complète puis un film : ni cloche ni glissement.
