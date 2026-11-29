# La cloche « Demander » partout, fiche Explorer comprise

Statut : validée               Priorité : Should
Dernière mise à jour : 2026-11-29

Suite de `bouton-demande-cloche` (spec `docs/produit/specs/bouton-demande-cloche.md`, livrée), qui avait laissé la
fiche Explorer hors périmètre.

## Problème

Constaté sur la TV lors de l'audit d'ergonomie du 2026-11-29 (`docs/produit/audit-ux/2026-11-29-audit-general.md`,
parcours P9) : sur la fiche Explorer d'un film ou d'une série absent du serveur, le bouton « Demander » est une flèche
de téléchargement sans texte. Sur la fiche d'une série du serveur, la même action est une cloche, et la flèche y veut
dire « Télécharger sur l'appareil ». Même icône pour deux sens, deux icônes pour le même sens.

Inventaire de l'app aujourd'hui (endroits où l'on demande un titre à Overseerr) :

| Endroit | Icône aujourd'hui |
|---|---|
| Fiche d'une série partielle du serveur, bouton « Demander » | cloche (déjà conforme) |
| Fiche Explorer (film ou série absent du serveur), bouton « Demander » | flèche de téléchargement |
| Fenêtre de demande, bouton de validation « Demander » (avec texte), ouverte depuis l'une ou l'autre fiche | flèche de téléchargement |

Aucun menu (appui long, « ⋮ ») ni résultat de recherche ne propose « Demander » : depuis la recherche, on passe par la
fiche Explorer. Upstream : aucune issue sur ce sujet.

## Objectif

Sur les deux fiches où l'on demande un titre (fiche Explorer et fiche d'une série partielle), le bouton « Demander »
se reconnaît à la même cloche. Le bouton de validation de la fenêtre de demande, qui porte déjà le texte « Demander »,
garde sa flèche (choix de l'utilisateur).

## Parcours utilisateur

1. Depuis la recherche ou Explorer, l'utilisateur ouvre la fiche d'un titre absent du serveur. Le focus arrive sur le
   même bouton qu'aujourd'hui ; le bouton « Demander » montre une cloche, et son nom « Demander » s'affiche au focus.
2. OK ouvre la même fenêtre de demande qu'aujourd'hui, inchangée.
3. Après la demande ou après Retour, le focus revient sur la cloche de la fiche, comme aujourd'hui.

## Critères d'acceptation

- CA1 : Étant donné Overseerr connecté et un titre absent du serveur (film ou série), quand l'utilisateur ouvre sa
  fiche Explorer, alors le bouton « Demander » montre une cloche identique à celle de la fiche d'une série partielle
  (même dessin, même remplissage), et plus la flèche de téléchargement.
- CA2 : Après la livraison, aucun bouton « Demander » de fiche (Explorer ou série partielle) ne montre la flèche de
  téléchargement ; les boutons et menus « Télécharger » (fiche du serveur, appui long, écran Téléchargements) gardent
  leur flèche, ainsi que le bouton de validation de la fenêtre de demande.
- CA3 : Rien d'autre ne change sur la fiche Explorer : mêmes boutons, même ordre, même bouton qui reçoit le focus à
  l'ouverture, même nom « Demander » affiché au focus, mêmes conditions d'affichage du bouton. La fenêtre de demande ne change pas du
  tout.

## Hors périmètre

- Changer l'icône du bouton de validation de la fenêtre de demande (il garde sa flèche, choix de l'utilisateur du
  2026-11-29).
- Changer le nom « Demander », le contenu de la fenêtre de demande ou les conditions d'affichage du bouton.
- Afficher un état « déjà demandé » sur le bouton.
- Changer l'ordre des boutons de la fiche Explorer.
- Afficher le nom des boutons en permanence sous les icônes (sujet `nom-bouton-au-focus`).

## Contraintes

- Pas de nouvelle icône à dessiner : la cloche déjà utilisée sur la fiche série (pas de question de marque).
- TV : focus toujours visible, rien ne bouge au changement d'icône.
- Identique dans la version GitHub et une future version store, avec Plex comme avec Jellyfin (la fiche Explorer et
  la fenêtre de demande ne dépendent pas du type de serveur).

## Questions ouvertes

Aucune. Réponses de l'utilisateur (2026-11-29) : la fenêtre de demande garde sa flèche (seul le bouton de la fiche
Explorer change). Spec validée par l'utilisateur le 2026-11-29.

## Livraison

- Livré le 2026-11-29 : commit 4449493b3, poussé sur main après validation de l'utilisateur. Les 2 tests manuels
  ci-dessous restent à faire.
- Recette du 2026-11-29, branche `feat/cloche-demander-explorer` : tests automatiques verts (dont le test de CA1 ;
  suite complète verte hors le test instable connu n° 19, qui passe seul).
- Sur la Fire TV Stick : fiche Explorer d'Invincible ouverte depuis la Recherche, la cloche est visible sur le bouton
  « Demander » (capture vérifiée). Aucune demande envoyée.
- CA1 : OK (TV et tests). CA2 : OK pour la fiche Explorer (TV) et la fiche série (inchangée, déjà conforme) ; fenêtre
  de demande à revoir à la main. CA3 : OK par les tests ; focus et ordre à confirmer à la main.
- Tests manuels restants (pas encore faits) :
  1. sur la fiche d'Invincible, Gauche et Droite depuis la cloche : même ordre et même focus d'arrivée qu'avant, nom
     « Demander » affiché au focus ;
  2. OK sur la cloche : la fenêtre de demande s'ouvre, son bouton « Demander » garde sa flèche ; Retour rend le focus
     à la cloche (sans envoyer la demande).
