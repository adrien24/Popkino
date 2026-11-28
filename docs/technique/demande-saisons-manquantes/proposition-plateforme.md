# Proposition plateforme — demande-saisons-manquantes

## Compréhension de la spec
Sur la fiche d'une série du serveur (Plex ou Jellyfin), un bouton « Demander » apparaît en dernier dans la rangée de
boutons. Il n'apparaît que si Overseerr indique au moins une saison encore demandable. Il ouvre telle quelle la fenêtre
`SeerrRequestSheet` d'Explorer.
Critères de mon périmètre :
- CA3 : arrivée tardive sans déplacer les boutons ni le focus ;
- CA6 : retour du focus et échec non bloquant ;
- CA9 : Overseerr injoignable, aucun délai en plus ;
- CA10 : pas de TMDB, pas de bouton ;
- CA11 : D-pad et Retour ;
- CA8 : la rangée « Demandes récentes » à jour ;
- contraintes Google Play et « aucune différence GitHub / store ».

## Existant
- `lib/widgets/seerr_request_sheet.dart` : `showSeerrRequestSheet(context, source:, kind:, tmdbId:, title:)`.
  - `_load()` refait à chaque ouverture `getPublicSettings()` (en cache dans le client), `getTv(tmdbId)` et, avec
    REQUEST_ADVANCED, `getSonarrServices()`.
  - La règle « saison demandable » (`_activeRequests`, `_failedRequests`, `_blockedLabel`, saison 0 et saisons vides
    écartées) est **privée**.
- `lib/services/seerr/seerr_client.dart` :
  - `getTv` = `GET /api/v1/tv/{id}`, réponse TMDB complète (casting, vidéos, saisons, `mediaInfo` et ses demandes) ;
  - `_request` : sur un 403 du middleware, sonde `/auth/me` et peut lancer une ré-authentification (20 s au plus,
    `authTimeout`) ;
  - délai réseau par défaut 30 s (`SeerrConstants.requestTimeout`) ;
  - JSON décodé sur l'isolat principal (`TrackerHttpClient.decodeJson`).
- `lib/services/catalog/seerr_catalog_source.dart` : `canRequest(MediaKind)` (droits du compte, sans réseau).
  `CatalogSourcesProvider.seerrSource` vaut `null` sans Overseerr.
- `lib/screens/media_detail_screen.dart` : la fiche est déjà enveloppée dans un `OverlaySheetHost` (l. 3522 et 3867,
  les deux mises en page). Ce dernier gère Retour au D-pad dans la fenêtre et le retour système (`canPop`).
  `OverlaySheetHost._close` ne rend **pas** le focus de façon explicite.
- `lib/screens/media_detail/action_buttons.dart` : liste `allActions`, compactée selon la largeur estimée
  (`estimatedRowWidth`).
- Précédent du fork : `lib/fork/recent_requests/recent_requests_repository.dart`.
  - Il appelle déjà `getTv` de façon passive, avec un délai de 8 s (`_detailTimeout`) et un cache négatif de 60 s.
  - Sa liste reste fraîche 30 s (`_listFreshness`).
- D13, D15 (méthode `…ForFork` plutôt que dupliquer), D3, D11.

## Approche proposée

### 1. Budget réseau à l'ouverture de la fiche (Fire Stick, environ 35 Mo libres)
- **Zéro appel** dans ces cas, tous testés avant tout réseau :
  - un film, une saison ou un épisode ;
  - une bibliothèque de musique ou de photos ;
  - la fiche hors ligne (`widget.isOffline`) ;
  - `seerrSource == null` ;
  - `!canRequest(MediaKind.tv)` ;
  - TMDB absent des métadonnées **déjà chargées** par la fiche. On ne fait aucun appel Plex ou Jellyfin en plus
    pour obtenir les GUID ; s'ils manquent, il n'y a pas de bouton (CA10).
- **Un seul `GET /tv/{tmdbId}` par fiche ouverte**, lancé après l'affichage des métadonnées et la fin de l'animation
  de la route. Le décodage d'une grosse réponse se fait sur l'isolat principal : il ne doit pas tomber pendant la
  transition.
- **Délai de 8 s du côté du fork** (`.timeout`, même valeur que `_detailTimeout`). Au-delà, pas de bouton, une ligne
  `appLogger.d`, aucun message (CA9). Le `SeerrHttpClient` en dessous garde ses 30 s : on ne touche pas au client
  upstream.
- **Cache négatif de 60 s en mémoire**, pour tout le processus, après une erreur réseau ou un délai dépassé. Si
  l'utilisateur ouvre dix fiches pendant une panne, on n'empile pas dix sockets en attente.
- Résultat ignoré si la fiche est démontée ou a changé d'élément (compteur de génération).
- Aucune nouvelle tentative pendant la vie de la fiche, **aucun appel au démarrage de l'app**.
- **Mémoire** : on ne garde pas le `SeerrDetails`. On n'en tire qu'un booléen « au moins une saison demandable »,
  puis l'objet est libéré.
  - La règle de calcul se partage avec la fenêtre (D15 : une fonction publique dans le fichier upstream, ou son
    extraction). Pas de copie qui divergerait. C'est à l'architecte app de choisir la forme.
  - Pas de cache positif : une fiche ouverte deux fois refait un appel, ce qui garde l'état à jour (CA7).
- La fenêtre refait son propre `getTv` à l'ouverture : 2 appels par demande, c'est voulu. Cela donne un état frais
  et évite de modifier la signature upstream.

### 2. Overseerr lent ou injoignable
- Les deux cas se traitent de la même façon : pas de bouton, pas de message, fiche inchangée.
- Lent (`docker pause`) : la connexion s'ouvre mais rien ne répond, le délai de 8 s s'applique.
- Injoignable (`docker stop`) : la connexion est refusée tout de suite.
- Si un 403 déclenche une sonde ou une ré-authentification passive, c'est déjà le cas pour la rangée « Demandes
  récentes » : il n'y a pas de risque nouveau.

### 3. Focus Android TV et fenêtre
- Il faut un emplacement fixe dans la rangée (convention TV) :
  - `debugLabel: 'detail_request'` ;
  - `onPressed: null` et `SizedBox.shrink()` tant qu'aucune réponse n'est arrivée.

  Ainsi l'arrivée du bouton ne recrée pas les nœuds et ne déplace ni le focus ni les boutons (CA3). Point à régler
  par l'architecte app : un emplacement vide ne doit pas compter dans `estimatedRowWidth`, sinon le compactage change
  pendant le chargement.
- Retour : déjà assuré par `OverlaySheetHost` (portée de focus de la fenêtre). On ne modifie pas la fenêtre.
- Retour du focus (CA6, CA11) : l'hôte ne le fait pas. Après `await showSeerrRequestSheet(...)`, l'appelant demande
  explicitement le focus du nœud du bouton, si l'écran est monté et en mode clavier ou D-pad. C'est valable pour
  une fermeture par Retour comme pour une validation.
- Après la fenêtre, **on ne recalcule pas** la visibilité du bouton. Il reste jusqu'à la prochaine ouverture de la
  fiche. Le retirer pendant qu'il a le focus contredirait CA3 et CA6 (cf. QUESTIONS PRODUIT).
- CA8 : la liste « Demandes récentes » reste en cache 30 s. Un retour rapide dans la bibliothèque pourrait donc
  montrer l'ancienne liste.
  - Proposition : à la fermeture de la fenêtre, invalider la fraîcheur de la liste du dépôt du fork, sans
    condition (au pire un `GET /request` de plus).
  - Point à vérifier par l'architecte app : la bibliothèque, restée montée sous la fiche, se rafraîchit-elle au
    retour ?

### 4. Google Play, marque, distributions
- Aucune permission, aucun changement de manifeste, aucun code Kotlin, aucune dépendance.
- La seule API utilisée est celle d'Overseerr, déjà appelée par Explorer et par la rangée « Demandes récentes ».
- Sécurité des données : rien de nouveau.
  - La demande part vers le serveur configuré par l'utilisateur, sur son action explicite.
  - C'est le même flux qu'Explorer et le développeur ne reçoit rien.
  - Le formulaire, à remplir avant la publication, est inchangé par cette fonctionnalité.
- Aucune constante `k…` de distribution : la fonction est identique dans les versions GitHub et Play.
- Rien de « Plezy » n'est visible. On réutilise le texte upstream `t.seerr.request` (« Demander »), déjà traduit :
  probablement aucune clé nouvelle, à confirmer pour CA13.

## Alternatives écartées
- **Passer à la fenêtre le `SeerrDetails` déjà chargé** pour économiser un appel : il faudrait modifier la signature
  et `_load()` d'un fichier upstream de 939 lignes, et l'état affiché pourrait être périmé. Gain : un seul appel,
  seulement quand l'utilisateur demande.
- **Afficher le bouton sans appel et le désactiver dans la fenêtre** : contraire à CA1b et CA10.
- **Délai passé en paramètre à `SeerrClient.getTv`** pour vraiment couper la socket : modification upstream pour un
  gain marginal, puisque le cache négatif borne déjà le nombre de sockets.
- **Cache positif par TMDB** : risque d'état périmé (CA7) et mémoire en plus, alors que le cas « fiche rouverte
  aussitôt » est rare.

## Impact
- Fichiers upstream modifiés :
  - `action_buttons.dart` : un emplacement, 1 ligne `// FORK:` ;
  - `media_detail_screen.dart` : peut-être le crochet de lancement, à minimiser ;
  - éventuellement `seerr_request_sheet.dart` : une fonction publique de règle de saison, selon D15.
- Nouveaux fichiers :
  - `lib/fork/season_request/` : contrôleur d'éligibilité avec délai, génération et cache négatif ;
  - les tests dans `test/fork/season_request/`.
- Dépendances : aucune.
- Risques :
  - Google Play : aucun.
  - Marque : aucun.
  - Performances TV : décodage sur l'isolat principal d'une grosse réponse `/tv` (série longue, casting fourni), à
    mesurer en recette.
  - Fusion : #2266 upstream recouvre le besoin, et `action_buttons.dart` est très remanié.
  - Fonctionnel : Overseerr se synchronise avec le serveur avec du retard, donc une saison tout juste ajoutée peut
    encore paraître « demandable ».

## Recette sur la Fire TV Stick (192.168.1.173, `armeabi-v7a`, jamais la Freebox)
Préparation :
- APK habituel (`--dart-define=ENABLE_UPDATE_CHECK=true --dart-define-from-file=popkino_secrets.json`), signé avec la
  clé de debug ;
- `adb logcat` filtré sur une étiquette `SeasonRequest:`, qui écrit la raison de chaque saut et chaque appel.

1. **Cas sans appel (CA2, CA10)** : film, saison, épisode, musique, fiche hors ligne, Overseerr déconnecté. Pas de
   bouton, et le journal montre la raison du saut **sans aucun appel**.
2. **CA1b sans aucune demande** : une série complète, puis une série dont les saisons manquantes sont déjà demandées.
   Pas de bouton.
3. **CA1 et CA3** :
   - lancer `screenrecord` à l'ouverture d'une série partielle, focus sur Lire, sans toucher la télécommande ;
   - le bouton apparaît en dernier et les autres boutons ne bougent pas : comparaison d'images comme pour
     `demandes-recentes-sans-saut` ;
   - Gauche / Droite jusqu'au bouton.
4. **Fenêtre sans rien demander (CA4, CA5, CA11)** : OK, vérifier les états et le focus initial, puis Retour.
   - La fenêtre se ferme, le focus revient sur « Demander ».
   - Un second Retour ferme la fiche.
   - Dans l'interface web d'Overseerr : aucune nouvelle demande.
5. **Vraie demande (CA6, CA7, CA8)**, une seule, faite de l'une des façons choisies par l'utilisateur (cf. QUESTIONS
   PRODUIT) :
   - a) une saison qu'il veut vraiment ;
   - b) un compte Overseerr de test **sans approbation automatique** : la demande reste « En attente », Sonarr ne
     reçoit rien, puis l'administrateur la refuse ou la supprime.

   Avec un compte administrateur, la demande part aussitôt dans Sonarr, et la supprimer dans Overseerr ne retire pas
   la série de Sonarr : il faudrait aussi la nettoyer dans Sonarr. Ensuite :
   - rouvrir la fenêtre : « Demandé » ou « En attente » (CA7) ;
   - revenir à la bibliothèque, y compris en moins de 30 s : la série est en tête des « Demandes récentes » (CA8).
6. **Overseerr lent** (`docker pause`) :
   - la fiche s'affiche dans le même temps qu'avec Overseerr déconnecté (comparer avec `screenrecord`) ;
   - pas de bouton ni de message ;
   - 5 fiches ouvertes en moins de 60 s donnent **1 seul appel** dans le journal ;
   - après `docker unpause` et 60 s, le bouton revient sur une nouvelle fiche.
7. **Overseerr injoignable** (`docker stop`) : même comportement. **Échec de validation** : couper Overseerr pendant
   que la fenêtre est ouverte, puis valider. Un message d'erreur s'affiche et le D-pad reste libre (CA6).
8. **Mémoire et fluidité** :
   - `adb shell dumpsys meminfo io.github.adrien24.popkino` après 10 fiches de séries : PSS à moins de 2 Mo de l'APK
     `main` ;
   - D-pad fluide au moment où la réponse arrive, sur une série longue avec beaucoup de saisons.
9. Jellyfin et Jellyseerr : tests automatiques seulement (CA12).

## QUESTIONS PRODUIT
1. **CA1b et CA6 se contredisent** après la demande de la **dernière** saison manquante :
   - CA1b veut que le bouton disparaisse ;
   - CA6 et CA3 veulent que le focus revienne dessus sans bouger.

   Ma recommandation : le bouton reste jusqu'à la prochaine ouverture de la fiche, et la fenêtre le montre alors
   « Demandé ». Est-ce acceptable ?
2. **Pour la vraie demande de la recette**, laquelle choisir ?
   - a) Une saison que l'utilisateur veut vraiment : laquelle ?
   - b) Un compte de test sans approbation automatique, dont la demande sera refusée ensuite.
   - c) Une demande avec son compte, puis un nettoyage dans Overseerr **et** dans Sonarr.
