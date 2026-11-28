# Plan technique — demande-saisons-manquantes

Spec : docs/produit/specs/demande-saisons-manquantes.md
Statut : approuvé       Pilote : architecte-app

Sources : `proposition-app.md`, `proposition-plateforme.md`, `debat.md` (tour 1) et les décisions du PO dans la spec
(CA1b précisé, CA1c, 4K hors périmètre, pas d'entrée de secours dans ⋮, séries sans TMDB au backlog). Configuration
réelle : **Overseerr + Plex**. Jellyfin et Jellyseerr sont couverts par les tests automatiques (CA12). Recette
**uniquement sur la Fire TV Stick** (192.168.1.173, `armeabi-v7a`).

## Décisions

1. **Code du fork dans `lib/fork/season_requests/`** (D13), en 3 fichiers : la règle pure, le contrôleur, l'action.
   **6 lignes upstream** dans 3 fichiers, toutes marquées `// FORK: demande-saisons-manquantes` :
   - `media_detail_screen.dart` : 1 import ;
   - `media_detail/action_buttons.dart` : 2 lignes (1 qui construit l'action, 1 expression enveloppée) ;
   - `main.dart` : 1 import et 1 provider sur 2 lignes. Le provider est **hors** du bloc
     `if (kForkSideloadUpdates)`, car il doit exister dans toutes les distributions (D7).

   Aucune modification de `seerr_request_sheet.dart`, `seerr_client.dart`, `seerr_catalog_source.dart`,
   `catalog_sources_provider.dart` ni des traductions. Raison : fusions upstream, et l'issue #2266 couvre le même
   besoin.
2. **Identifiants par `MediaServerClient.fetchExternalIds(item.id)`.** C'est le même chemin pour Plex et Jellyfin, et
   `MediaItem` ne porte pas les GUID : la fiche Plex est chargée sans `includeGuids`
   (`plex_client.dart`, l. 1276-1283). Seul `tmdb` sert. Sans lui, pas de bouton (CA10, backlog `series-sans-tmdb`).
   - Délai de 2,5 s.
   - Cache en mémoire par `serverId/itemId`, **200 entrées au plus**, les plus anciennes retirées en premier.
   - Un échec n'est pas mis en cache.
3. **Un seul `SeerrClient.getTv(tmdbId)` par visite de fiche.**
   - Il part **après la fin de l'animation d'ouverture de la route**, car le JSON est décodé sur l'isolat principal.
   - Délai de 8 s côté fork.
   - On n'en garde qu'un booléen. Pas de cache positif.
   - **Pas d'appel Overseerr pendant 60 s** après une erreur réseau ou un délai dépassé, pour le même `SeerrClient`.
     Ce cache négatif n'est pas armé après une réponse 4xx de contenu.
   - Raison : Fire Stick (mémoire juste, sockets à 30 s), CA9.
4. **Règle « saison demandable » copiée, exception explicite à D15.**
   - Elle vit dans des méthodes d'instance d'un `State` privé (`_SeerrRequestSheetState._seasonBlockedLabel`,
     `_activeRequests`, `_failedRequests`, `_variantStatus`). L'exposer obligerait à déplacer environ 40 lignes
     upstream.
   - La copie est en qualité normale seulement : 4K hors périmètre (décision du PO).
   - Un **test de parité** ouvre la vraie fenêtre. Si l'upstream change sa règle, il échoue.
5. **État par visite** : un `Expando` est attaché à l'objet `State` de la fiche, passé en `visit: this`.
   - La décision est prise une fois à l'ouverture.
   - Une fois affiché, le bouton **reste jusqu'à la prochaine ouverture de la fiche**, même après la demande de la
     dernière saison (CA1b précisé, CA3, CA6).
   - Deux fiches de la même série empilées restent indépendantes.
6. **Reconstruction par un `ChangeNotifier` singleton** (`ForkSeasonRequestController.instance`), exposé dans le
   `MultiProvider` de `main.dart` et lu par `context.watch<ForkSeasonRequestController?>()`.
   - **Il ne fait rien à sa création** : ni abonnement, ni lecture, ni appel.
   - Absent dans les tests upstream, donc pas de bouton et les tests upstream ne changent pas.
   - `notifyListeners()` n'est appelé qu'après un `await`.
7. **Bouton ajouté en fin de rangée, sans emplacement réservé, seulement s'il rentre.**
   - Toutes les actions de `allActions` ont un `debugLabel`, et `FocusableActionBar._rebindNodes` les reconnaît à
     cette étiquette : le focus ne bouge pas quand le bouton arrive (l'upstream fait de même avec `?watchlistAction`).
   - L'action est ajoutée seulement si la rangée affiche `allActions` (pas de mode compact) **et** si
     `estimatedRowWidth` avec l'action reste ≤ `maxWidth`, TV comprise.
   - Sinon : une ligne `appLogger.d('SeasonRequest: hidden (row full)')`, une fois par visite.
   - CA1c (bouton présent sur la Fire Stick avec tous les autres boutons) est vérifié par un test widget à la taille
     de la Fire Stick et en recette. **Pas d'entrée dans ⋮** (décision du PO).
8. **Fenêtre d'Explorer appelée telle quelle** : `showSeerrRequestSheet(context, source:, kind: MediaKind.show,
   tmdbId:, title:)`.
   - La source est relue **au moment de l'appui** (même source vivante et `canRequest`, comme `_requestSource`
     d'Explorer).
   - Le focus est rendu explicitement au nœud noté au moment de OK, car `OverlaySheetHost._close` ne restaure rien.
   - Icône `Symbols.download_rounded`, info-bulle `t.seerr.request` : **aucune nouvelle clé de traduction** (CA13).
9. **« Demandes récentes » à jour** : à chaque fermeture de la fenêtre, après une demande comme après une
   annulation, on appelle `ForkRecentRequestsRepository.of(client).invalidateList()`.
   - La fenêtre ne dit pas si la demande a réussi ; changer sa signature modifierait l'upstream.
   - Au retour, `ForkRecentRequestsShelf._onVisibilityChanged` appelle `_load()`, qui refait
     `GET /request?sort=added` : la série passe en tête (CA8).
10. **Journaux** : `appLogger.d('SeasonRequest: <raison>')` pour chaque saut et chaque appel. Ils sont visibles en
    release seulement si les journaux de débogage sont activés dans les réglages.

## Tâches

### T1 — Règle « au moins une saison demandable » et test de parité
- Complexité : M
- Dépend de : —
- Fichiers :
  - créer `lib/fork/season_requests/season_request_availability.dart`
  - créer `test/fork/season_requests/availability_test.dart`
  - créer `test/fork/season_requests/parity_test.dart`
- À faire :
  - En-tête `// FORK: demande-saisons-manquantes — requestable-season rule, copied from SeerrRequestSheet (non-4K); kept in sync by parity_test.dart`.
  - Fonction pure `bool forkHasRequestableSeason(SeerrDetails tv, SeerrProduct product)`.
  - Elle reproduit à l'identique, en `is4k = false`, `_SeerrRequestSheetState._load` (filtre `seasonNumber > 0 &&
    (episodeCount ?? 0) > 0` sur `tv.seasons`), puis `_seasonBlockedLabel`, `_blockedLabel`, `_activeRequests`
    (`pending` / `approved`, `is4k ?? false` à false), `_failedRequests` et `_coversSeason`.
  - Elle renvoie `true` dès qu'une saison retenue n'est pas bloquée.
  - Statut d'une saison : `SeerrMediaStatus.resolve(season?.statusCode, product)`, saison cherchée dans
    `tv.mediaInfo?.seasons`.
  - `mediaInfo == null` : aucune saison n'est bloquée, donc `true` s'il existe une saison retenue (même résultat que la
    fenêtre).
  - En commentaire anglais, en tête de la fonction : la source copiée (fichier et méthodes).
- Tests :
  - `availability_test.dart` couvre :
    - toutes les saisons disponibles → `false` ;
    - une saison absente → `true` ;
    - seules restent des saisons partielles, en cours, `pending` ou bloquées → `false` ;
    - une demande `pending` ou `approved` qui couvre la saison → `false` ;
    - une demande `failed` seule sur une saison `processing` → `true` ;
    - une demande `declined` ou `completed` → ne bloque pas ;
    - une saison 0 manquante seule → `false` ;
    - une saison sans épisode → ignorée ;
    - une demande 4K seule → ne bloque pas la qualité normale ;
    - codes 6 et 7 avec `SeerrProduct.overseerr`, `jellyseerr` et `unknown`.
  - `parity_test.dart` :
    - reprend le montage de `test/widgets/seerr_request_sheet_test.dart` (vrai `SeerrClient` sur `MockClient`,
      `_pumpSheet` recopié localement) ;
    - pour chaque cas d'une matrice partagée avec `availability_test.dart` (au moins 10 cas, dont Overseerr et
      Jellyseerr), ouvre le vrai `SeerrRequestSheet` en `MediaKind.show` ;
    - compte les `FocusableCheckboxListTile` dont `focusNode.debugLabel` commence par `seerr_season_` et dont
      `onChanged != null` ;
    - vérifie que `compte > 0` égale `forkHasRequestableSeason(...)` sur le même JSON.
- Critères d'acceptation couverts : CA1, CA1b, CA5, CA12 (Overseerr et Jellyseerr).

### T2 — `invalidateList()` dans le dépôt « Demandes récentes »
- Complexité : M
- Dépend de : —
- Fichiers :
  - modifier `lib/fork/recent_requests/recent_requests_repository.dart` (fichier du fork)
  - modifier `test/fork/recent_requests/recent_requests_repository_test.dart`
- À faire :
  - Ajouter `int _listGeneration = 0;` et la méthode publique `void invalidateList()`. Elle :
    - incrémente `_listGeneration` ;
    - met `_listAt`, `_list` et `_failureAt` à `null` ;
    - appelle `_listLoad.reset()`.
  - Dans `_fetchList`, capturer la génération avant l'appel. Dans le `.then`, n'écrire `_list` / `_listAt` /
    `_failureAt` que si la génération n'a pas changé. Faire de même pour `_failureAt` dans le `catch`. Une ancienne
    réponse renvoie quand même sa liste à son appelant.
  - **Complément (cas limite signalé à l'implémentation)** : dans `_currentList`, capturer `_listGeneration` avant
    `await _listLoad.run(_fetchList)`. Au retour, si la génération a changé (une invalidation est survenue pendant
    l'attente), relancer **une seule fois** `await _listLoad.run(_fetchList)`, puis lire `_listAt` comme aujourd'hui.
    - Pourquoi : sans ce complément, l'appelant d'une ancienne réponse obtient « non concluant ». De plus,
      `ForkRecentRequestsShelf._load` ignore un nouvel appel tant que l'ancien attend (`_loadingGeneration ==
      generation`, `recent_requests_shelf.dart`, l. 252).
    - Le retour dans la bibliothèque ne relancerait donc rien : la rangée resterait l'ancienne, ou les affiches
      grises s'effaceraient au bout de 10 s et la visite se fermerait, sans rangée.
    - Cela arrive quand la liste était en cours de chargement au moment de la fermeture de la fenêtre (Overseerr lent,
      fiche ouverte et fenêtre fermée en moins de 8 s).
    - Une seule relance suffit : une seconde invalidation pendant la relance donne « non concluant », comme un échec
      ordinaire.
  - `_lastRowByLibrary` n'est **pas** vidé : la rangée affichée reste jusqu'à l'arrivée de la nouvelle
    (`demandes-recentes-sans-saut`).
  - Commentaire `// FORK: demande-saisons-manquantes — …` sur la méthode.
- Tests (avec `fakeAsync` / `clock`, comme le fichier existant) :
  - après `invalidateList()`, le `rowFor` suivant refait `GET /request` même avant 30 s ;
  - une réponse lancée avant `invalidateList()` et arrivée après n'est pas mise en cache comme fraîche ;
  - **le `rowFor` en attente de cette ancienne réponse relance un seul `GET /request` et renvoie la nouvelle rangée,
    concluante, avec le titre demandé en tête**. Deux appels `GET /request` au total, pas trois ;
  - un `invalidateList()` pendant le cache négatif lève ce dernier ;
  - la nouvelle liste met en tête le titre le plus récemment demandé.
- Critères d'acceptation couverts : CA8.

### T3 — Contrôleur `ForkSeasonRequestController`
- Complexité : L
- Dépend de : T1
- Fichiers :
  - créer `lib/fork/season_requests/season_request_controller.dart`
  - créer `test/fork/season_requests/controller_test.dart`
- À faire :
  - `class ForkSeasonRequestController extends ChangeNotifier` :
    - `static final ForkSeasonRequestController instance = ForkSeasonRequestController();`
    - constructeur public sans effet (pour les tests) ;
    - aucun champ initialisé par un appel, aucun abonnement.
  - États exposés : `enum ForkSeasonRequestStatus { hidden, loading, visible }`.
  - Lecture : `ForkSeasonRequestVisitState stateFor(Object visit, {required MediaItem item, required bool offline,
    required MediaServerClient? serverClient, required SeerrCatalogSource? source, required Animation<double>?
    routeAnimation})`, appelée pendant le `build`. Elle renvoie `(status, tmdbId)` et :
    - **sans aucun appel réseau**, renvoie `hidden` et journalise la raison une fois par visite :
      `offline`, `!item.isShow`, `item.serverId == null`, `serverClient == null`, `source == null`,
      `!source.canRequest(MediaKind.show)` ;
    - sinon crée la visite dans `Expando<_Visit>` (clé `visit`), si elle n'existe pas déjà ou si
      `serverId/itemId` ou `identical(source.client)` a changé. Elle démarre alors le chargement par
      `scheduleMicrotask`, jamais pendant le build, et renvoie `loading`.
  - Chargement d'une visite :
    1. Identifiants : lus dans le cache LRU (`LinkedHashMap<String, ExternalIds>`, clé `serverId/itemId`, 200 au plus,
       réinsertion à la lecture). Sinon, `serverClient.fetchExternalIds(item.id).timeout(2,5 s)`. On ne cache qu'un
       succès, y compris un succès sans TMDB.
       - Pas de TMDB → `hidden` (`no tmdb`).
       - Exception → `hidden` (`ids failed`), sans armer le cache négatif Overseerr.
    2. Cache négatif : `Expando<DateTime>` par `SeerrClient`. Moins de 60 s après un échec → `hidden` (`backoff`),
       sans appel.
    3. Attente de la route : si `routeAnimation` n'est pas `null` et pas `AnimationStatus.completed`, attendre le
       statut `completed` par un `addStatusListener`. Ce même écouteur **abandonne l'attente** si l'utilisateur quitte
       la fiche pendant l'animation d'ouverture : statut `reverse` ou `dismissed`, ou `isAlive()` faux (un
       `bool Function()` passé avec la visite ; il vaut faux quand le `State` n'est plus utilisable). Dans tous les
       cas, l'écouteur est retiré (`removeStatusListener`) au premier statut final. Abandon → aucune requête
       Overseerr, aucune notification, visite oubliée.
    4. `source.client.getTv(tmdbId).timeout(8 s)`, puis `forkHasRequestableSeason(details, source.client.session.product)`.
       Le `SeerrDetails` n'est pas gardé.
       - `true` → `visible`, avec `tmdbId`.
       - `false` → `hidden` (`nothing requestable`).
       - `TimeoutException`, `SeerrProxyException`, une erreur de transport ou toute exception autre que
         `SeerrApiException` (statut 400-499) et `SeerrPermissionException` → arme le cache négatif, puis `hidden`
         (`tv failed`).
       - Un 4xx de contenu donne `hidden` sans cache négatif.
    5. À chaque changement d'état d'une visite encore vivante : `notifyListeners()`, toujours après un `await`.
  - Une fois `visible`, l'état ne redescend jamais pendant la visite.
  - Une méthode `void noteRowFull(Object visit)` écrit `SeasonRequest: hidden (row full)` une seule fois par visite.
  - Une méthode `void forgetSource(...)` n'est **pas** nécessaire : les `Expando` suivent la vie des clients et des
    `State`.
  - `@visibleForTesting void debugReset()` vide le cache LRU.
  - Journaux : uniquement `appLogger.d('SeasonRequest: …')`, sans titre ni identifiant de compte (TMDB et `itemId`
    acceptés).
- Tests (`fakeAsync`, faux `MediaServerClient` comme dans `test/fork/recent_requests/recent_requests_repository_test.dart`,
  `SeerrClient` sur `MockClient`) :
  - la construction du contrôleur ne fait aucun appel ;
  - zéro appel serveur et zéro appel Overseerr hors ligne, pour un film, une saison, un épisode, sans Seerr, sans
    `canRequest`, sans client serveur ;
  - pas de TMDB → `hidden` et aucun `GET /tv` ;
  - `getTv` ne part pas avant la fin de l'animation de route ;
  - délai de 2,5 s, puis de 8 s → `hidden`, sans exception remontée ;
  - 5 visites en moins de 60 s pendant une panne → 1 seul `GET /tv`, et un nouvel appel après 60 s ;
  - un 404 Overseerr n'arme pas le cache négatif ;
  - au-delà de 200 séries, la plus ancienne est retirée du cache des identifiants ;
  - deux visites sur la même série restent indépendantes ;
  - une visite démontée avant la réponse ne notifie pas ;
  - **fiche quittée pendant l'animation d'ouverture** (le `AnimationController` de test passe de `forward` à
    `reverse` puis `dismissed`) → aucun `GET /tv` envoyé, même après la fin du délai, et l'écouteur est retiré ;
  - `visible` reste `visible` ;
  - Plex et Jellyfin (faux clients des deux `MediaBackend`).
- Critères d'acceptation couverts : CA1, CA1b, CA2, CA3, CA9, CA10, CA12.

### T4 — Action « Demander » : construction, ouverture de la fenêtre, focus, invalidation
- Complexité : M
- Dépend de : T2, T3
- Fichiers :
  - créer `lib/fork/season_requests/season_request_action.dart`
  - créer `test/fork/season_requests/season_request_action_test.dart`
- À faire :
  - `typedef ForkIconActionButton = Widget Function(FocusableActionBuildState state, {required Widget icon, required
    VoidCallback? onPressed, String? tooltip, Color? foregroundColor});`. Cette signature correspond exactement à la
    fonction locale `iconActionButton` de `action_buttons.dart`.
  - `FocusableAction? forkSeasonRequestAction(BuildContext context, MediaItem metadata, {required Object visit, required
    bool Function() isAlive, required bool offline, required MediaServerClient? serverClient, required
    ForkIconActionButton button})` :
    - `context.watch<ForkSeasonRequestController?>()`. Si le contrôleur est absent → `null` ;
    - lit `context.read<CatalogSourcesProvider?>()?.seerrSource` et `ModalRoute.of(context)?.animation`, puis appelle
      `stateFor` ;
    - renvoie `null` si l'état n'est pas `visible`. Sinon, renvoie
      `FocusableAction(debugLabel: 'fork_season_request', onPressed: open, builder: (context, state) =>
      button(state, icon: const AppIcon(Symbols.download_rounded, fill: 1), onPressed: open, tooltip:
      t.seerr.request))`.
  - `open()` :
    1. Note `final node = FocusManager.instance.primaryFocus;`.
    2. Relit la source vivante. Si elle est `null`, si `!identical(source.client, client de la visite)` ou si
       `!canRequest(MediaKind.show)` : ne rien ouvrir et `return`.
    3. `await showSeerrRequestSheet(context, source: source, kind: MediaKind.show, tmdbId: tmdbId, title:
       metadata.title)`.
    4. Puis `ForkRecentRequestsRepository.of(source.client).invalidateList()`, sans condition.
    5. Puis, si `context.mounted && InputModeTracker.isKeyboardMode(context, listen: false)`, dans un post-frame :
       `if (node != null && node.context != null && node.canRequestFocus) node.requestFocus();`.
    - Une protection contre le double appui (un `bool` d'ouverture par visite) ignore un second OK pendant que la
      fenêtre est ouverte.
  - `List<FocusableAction> forkWithSeasonRequest(BuildContext context, List<FocusableAction> actions, {required
    List<FocusableAction> allActions, required FocusableAction? fork, required bool Function(List<FocusableAction>)
    fits, required Object visit})`. Elle renvoie :
    - `actions` si `fork == null` ;
    - `[...actions, fork]` si `identical(actions, allActions) && fits([...actions, fork])` ;
    - sinon `actions`, après `context.read<ForkSeasonRequestController?>()?.noteRowFull(visit)`. Le singleton
      n'est jamais référencé directement hors de `main.dart` et des tests.
- Tests (harnais minimal : `OverlaySheetHost` + `FocusableActionBar` + providers factices, `SeerrClient` sur
  `MockClient`) :
  - action `null` sans contrôleur, puis `null` tant que l'état n'est pas `visible` ;
  - à l'arrivée de `visible`, le focus reste sur la première action et l'ordre des actions existantes est inchangé ;
  - OK → la fenêtre s'ouvre (titre et saisons du `GET /tv` factice) ;
  - Retour → la fenêtre se ferme, aucun `POST /request`, le focus revient sur `fork_season_request`, puis
    `invalidateList` est appelé ;
  - demande validée → `POST /request` avec la saison cochée, message `t.seerr.requestSubmitted`, focus sur le bouton,
    le bouton reste ;
  - échec du `POST` → message d'erreur de la fenêtre et D-pad libre ;
  - source déconnectée avant l'appui → rien ne s'ouvre ;
  - `forkWithSeasonRequest` : rangée compacte → pas d'ajout, et `noteRowFull` est appelé ; manque de largeur →
    pas d'ajout.
- Critères d'acceptation couverts : CA3, CA4, CA6, CA7, CA11.

### T5 — Crochets upstream et tests d'intégration sur la fiche
- Complexité : M
- Dépend de : T4
- Fichiers :
  - modifier `lib/screens/media_detail_screen.dart`
  - modifier `lib/screens/media_detail/action_buttons.dart`
  - modifier `lib/main.dart`
  - créer `test/fork/season_requests/hooks_test.dart`
  - créer `test/fork/season_requests/detail_hook_test.dart`
- À faire :
  - `media_detail_screen.dart` : à la suite des imports, ajouter
    `import '../fork/season_requests/season_request_action.dart'; // FORK: demande-saisons-manquantes`.
  - `action_buttons.dart`, juste après `final allActions = <FocusableAction>[ … ];`, ajouter une ligne :
    `final forkRequest = forkSeasonRequestAction(context, metadata, visit: this, isAlive: () => _canUseDetail, offline:
    widget.isOffline, serverClient: widget.isOffline ? null : _getMediaClientForMetadata(context), button:
    iconActionButton); // FORK: demande-saisons-manquantes`.
    Le formatage peut couper la ligne : chaque ligne produite porte alors le marqueur.
  - Dans le `LayoutBuilder`, remplacer l'expression de `final actions = …` par
    `forkWithSeasonRequest(context, <expression upstream inchangée>, allActions: allActions, fork: forkRequest, fits: (a) =>
    !maxWidth.isFinite || estimatedRowWidth(a) <= maxWidth, visit: this)`, avec le marqueur `// FORK:` sur chaque
    ligne touchée.
  - `main.dart` :
    - ajouter `import 'package:plezy/fork/season_requests/season_request_controller.dart'; // FORK:
      demande-saisons-manquantes` ;
    - **ligne à part, sans aucune condition**, placée juste après la ligne
      `), // FORK: bouton-mise-a-jour — update availability, app-global`, qui ferme le bloc
      `if (kForkSideloadUpdates) ChangeNotifierProvider<ForkUpdateController>.value(…)` (l. 1754-1757). Elle ne doit
      **jamais** entrer dans ce `if` : ce bloc n'existe que dans la version GitHub, et le bouton manquerait dans la
      version Play (D7 : un seul code, aucune différence entre les canaux). Contenu :
      `ChangeNotifierProvider<ForkSeasonRequestController>.value(value: ForkSeasonRequestController.instance), //
      FORK: demande-saisons-manquantes`. Si `dart format` la coupe en plusieurs lignes, chaque ligne porte le
      marqueur.
  - `dart format` uniquement sur les fichiers modifiés.
- Tests :
  - `hooks_test.dart`, sur le modèle de `test/fork/recent_requests/hooks_test.dart` : présence de
    `forkSeasonRequestAction(`, `forkWithSeasonRequest(`, de l'import et de `ForkSeasonRequestController.instance`
    dans les 3 fichiers, chaque ligne marquée `FORK:`.
    - Dans `lib/main.dart`, le test repère la première ligne qui contient
      `ChangeNotifierProvider<ForkSeasonRequestController>`. Il vérifie que cette ligne, débarrassée des espaces, ne
      commence pas par `if (`. Il vérifie aussi que la ligne non vide qui la précède, débarrassée des espaces, ne
      commence pas par `if (` et contient `FORK: bouton-mise-a-jour`.
    - Résultat : le provider n'est soumis à aucune condition de distribution, et il est placé après le bloc de mise à
      jour.
  - `detail_hook_test.dart` (montage repris de `test/screens/media_detail_screen_test.dart`, mode TV, contrôleur et
    `CatalogSourcesProvider` factices fournis) :
    - série partielle → `fork_season_request` est la **dernière** action, après `detail_more` ;
    - le focus reste sur `detail_play` quand le bouton arrive ;
    - Droite depuis `detail_more` atteint le bouton ;
    - film, saison et épisode → pas de bouton ;
    - fiche hors ligne → pas de bouton ;
    - Jellyfin → même résultat que Plex ;
    - **CA1c** : une série partielle avec tous les boutons possibles (bande-annonce, aléatoire, téléchargement, vu,
      suivi, ⋮, libellé de reprise long « S10 E12 »), à la taille logique de la Fire Stick. Lire
      `adb shell wm size` et `wm density`, et l'écrire en commentaire dans le test. → le bouton est présent.
      **Si ce test échoue, ne pas contourner : s'arrêter et remonter à l'orchestrateur** (le PO a exclu l'entrée dans
      ⋮).
  - Suite complète : aucun test upstream ne doit changer. `forkChangedSkipAllowlist` ne change pas.
- Critères d'acceptation couverts : CA1, CA1c, CA2, CA3, CA11, CA12.

## Vérification globale

```bash
export PATH="$HOME/development/flutter-3.47.1/bin:$PATH" JAVA_HOME=/opt/homebrew/opt/openjdk@21
dart format <fichiers modifiés>
scripts/codegen.sh --check
dart run scripts/checks/check_analyzer.dart
bash scripts/ci_guard_checks.sh
scripts/run_tests.sh test/fork/season_requests/
scripts/run_tests.sh test/fork/recent_requests/
scripts/run_tests.sh test/widgets/seerr_request_sheet_test.dart test/screens/media_detail_screen_test.dart
scripts/run_tests.sh            # suite complète : tout vert, même nombre de tests ignorés qu'avant
grep -rn "FORK: demande-saisons-manquantes" lib    # 6 lignes upstream attendues, plus les en-têtes de lib/fork/
```

Aucune traduction modifiée : `clean_translations.py` n'est pas nécessaire.

### Recette sur la Fire TV Stick (192.168.1.173 uniquement, jamais la Freebox)

Préparation :
- construire l'APK habituel (cf. `conventions-code`, `armeabi-v7a`), le signer avec la clé de debug et l'installer ;
- **activer d'abord les journaux de débogage** dans les réglages de l'app ;
- lancer `adb logcat | grep "SeasonRequest:"`.

1. **CA2, CA10** : ouvrir un film, une saison, un épisode, puis une série en mode hors ligne. Pas de bouton ; le
   journal donne la raison, sans `GET /tv`.
2. **CA1b** : ouvrir une série complète. Pas de bouton (`nothing requestable`).
3. **CA1, CA1c, CA3** :
   - ouvrir « The Handmaid's Tale » (série « Partiel »), focus sur Lire, sans toucher la télécommande, avec
     `adb shell screenrecord` ;
   - le bouton apparaît **en dernier**, rien ne bouge à sa gauche, le focus reste sur Lire ;
   - refaire l'essai avec la série du serveur qui affiche le plus de boutons. **Si `hidden (row full)` apparaît, la
     recette est KO (CA1c).**
4. **CA4, CA5, CA11** :
   - Droite jusqu'à « Demander », puis OK ;
   - les saisons présentes sont « Disponible » et grisées, pas de saison 0, focus sur la première saison demandable ;
   - Retour → la fenêtre se ferme, le focus revient sur « Demander » ;
   - un second Retour ferme la fiche ;
   - aucune demande nouvelle dans Overseerr.
5. **Vraie demande (CA6, CA7, CA8, CA1b précisé)**, avec le compte de l'utilisateur, **uniquement la dernière saison
   de The Handmaid's Tale** :
   - si cette saison est déjà « Disponible », « Demandé » ou « En cours » : le noter, ne rien demander d'autre et
     marquer CA6, CA7 et CA8 « non testés » ;
   - sinon : la cocher et valider → message « Demande envoyée », la fenêtre se ferme, le focus est sur « Demander »
     et le bouton reste. Rouvrir → la saison est « Demandé » ou « En attente », rien à cocher ;
   - Retour à la bibliothèque Séries, dans les 30 s → la série est en tête de « Demandes récentes », badge « Partiel » ;
   - rouvrir la fiche → plus de bouton (CA1b).
6. **CA9, Overseerr lent ou injoignable** : **non préparé**. Il faut l'accord de l'utilisateur pour suspendre ou
   arrêter Overseerr. Couvert par `controller_test.dart` d'ici là.
7. **Fluidité et mémoire** :
   - D-pad fluide au moment où le bouton arrive, sur une série longue ;
   - `adb shell dumpsys meminfo io.github.adrien24.popkino` après 10 fiches de séries : écart du PSS de moins de
     2 Mo avec l'APK de `main`.
8. Jellyfin et Jellyseerr : tests automatiques seulement (CA12).

## Risques restants

- **CA1c** : la `Row` de la fiche TV ne défile pas. Si la rangée la plus chargée ne laisse pas la place, le bouton
  n'apparaît pas et la recette est KO. Le test à la taille de la Fire Stick (T5) le détecte avant la recette. Il
  faudra alors un arbitrage du PO (pas de contournement).
- **Règle copiée** : le test de parité dépend des `debugLabel` `seerr_season_N` et de `FocusableCheckboxListTile`. Si
  l'upstream les renomme, c'est le test qu'il faut adapter, puis revérifier la règle.
- **Fusions** : `action_buttons.dart` est très remanié upstream ; le conflit se limite à 2 lignes marquées et
  `hooks_test.dart` signale un crochet perdu. Si #2266 est livrée upstream, il faut retirer `lib/fork/season_requests/`
  et les 6 lignes.
- **Réordonnancement de « Demandes récentes »** au retour, si la fiche avait été ouverte depuis cette rangée : la
  série passe en tête et l'élément sous le focus change. C'est le comportement existant de tout rafraîchissement de
  la rangée.
- **Socket Overseerr** : elle reste ouverte jusqu'à 30 s après le délai de 8 s du fork. Le cache négatif de 60 s
  limite ce coût à 1 socket par panne.
- **Synchronisation Overseerr ↔ serveur** : une saison tout juste ajoutée peut encore paraître demandable ; la
  fenêtre l'affiche alors comme Overseerr la voit.

## Décision durable à écrire à l'approbation

Dans `docs/technique/decisions.md` : **D15 (exception) — Règle copiée d'un `State` privé upstream**. Quand la
capacité visée est faite de méthodes d'instance d'un `State` privé, et non d'une classe de service, le fork peut la
recopier en fonction pure dans `lib/fork/`, à condition qu'un test de parité exerce le vrai widget upstream sur une
matrice de cas.
