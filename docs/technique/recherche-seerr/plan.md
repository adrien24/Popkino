# Plan technique — recherche-seerr

Spec : docs/produit/specs/recherche-seerr.md
Statut : approuvé       Pilote : architecte-app

Sources :
- `proposition-app.md` et `proposition-plateforme.md` ;
- `debat.md` (tour 1) ;
- les amendements de la plateforme, transmis par l'orchestrateur ;
- les réponses du PO et de l'utilisateur du 2026-11-29 : CA6, CA6b, CA8, CA9, CA11 et CA21, mis à jour dans la
  spec.

Configuration réelle : **Overseerr + Plex**. Jellyfin et Jellyseerr sont couverts par les tests automatiques (CA23).
La recette se fait **uniquement sur la Fire TV Stick** (192.168.1.173, `armeabi-v7a`).

## Décisions

1. **Un titre d'Overseerr est un titre de catalogue : `MediaSearchHit(catalogItem.toMediaItem())`.**
   `SearchHit` est `sealed`, on n'y touche pas. Le classement, les pastilles (CA18), les clés de focus, l'ouverture de
   la fiche Explorer (CA15) et l'absence de nom de bibliothèque (CA9) sont ceux de l'upstream, déjà utilisés par
   `CatalogSearchScreen`.
2. **Une session par écran**, `ForkSeerrSearch`, champ de `_SearchScreenState`. Ce n'est ni un provider ni une
   ligne dans `main.dart`. Il n'y a pas de constante éliminable, puisque le comportement est le même dans toutes les
   distributions. La partie « provider singleton » de D13 ne s'applique pas : l'état est local à l'écran.
3. **Réseau : 1 `GET /search` (page 1) et au plus 1 `GET /request` par recherche, lancés avec la recherche serveur.**
   - Aucun appel par résultat (`/movie`, `/tv`, `fetchItem`).
   - La liste `/request` vient de `ForkRecentRequestsRepository` : cache de 30 s partagé avec la rangée, mise en
     attente de 60 s après un échec.
   - `SeerrClient._request` n'est pas rendu abandonnable : une requête périmée est jetée par le jeton.
4. **Une seule échéance, fixée par `/search`** (amendement plateforme). La fenêtre est un `Timer` de 2 s armé à la
   réponse du serveur et annulé dès la réponse de `/search`.
   - La liste des demandes **n'est jamais attendue** : elle sert si elle est déjà arrivée quand `/search` répond.
     Sinon, les badges viennent du seul `mediaInfo`.
   - Une réponse de `/search` arrivée après la fenêtre est un ajout tardif (CA11), accepté jusqu'à la fin du
     transport tant que le jeton, `lastSearchedQuery` et le champ de saisie n'ont pas changé (CA12).
5. **Règle de badge (CA6, CA6b, CA7, CA8)**, en une seule fonction, `ForkSearchBadgeState.badgeFor(item)` :
   - **Overseerr non relié au début de la recherche** : aucun badge (CA20) ;
   - **film ou série du serveur** : « Partiel » si la série est reliée à une entrée Overseerr pour laquelle
     `forkRequestBadgeFor` vaut `partial`, sinon « Disponible ». C'est vrai même si Overseerr ne connaît pas le
     titre, ne l'a pas renvoyé, ou ne répond pas (CA8, CA21) ;
   - **titre d'Overseerr absent du serveur** : `forkRequestBadgeFor(entrée)`, la règle validée de « Demandes
     récentes », avec « Supprimé » et « Bloqué ». Aucun badge s'il n'a jamais été demandé ;
   - **épisode, saison, personne, collection, liste de lecture, musique** : jamais de badge (CA7).
6. **Dédoublonnage (CA2, CA3)** : d'abord par le lien d'Overseerr (`parseServerLink` : `plexUrl`, `mediaUrl`,
   `ratingKey`, `jellyfinMediaId`), sinon par titre normalisé, type et année à 1 an près.
   - Le code d'Overseerr (`Search.ts`, `Media.ts`) confirme que le `mediaInfo` de `/search` est l'entité `Media`
     telle quelle, avec `ratingKey` et `plexUrl` calculés au chargement. Ce n'est pas vérifié sur une vraie réponse
     (aucun accès à l'instance réelle) : la recette TV le contrôle par `linked=` (voir la vérification).
   - Un titre disponible ou partiel chez Overseerr et non trouvé sur le serveur est écarté (CA3).
7. **Badges dessinés par une portée locale à l'écran (`ForkSearchBadgeScope`, un `InheritedWidget`)**, lue par un
   crochet « null = upstream » (D11) dans `_MediaCardList`.
   - Les `MediaItem` du serveur ne sont jamais marqués (pas de clé `raw`). Un badge tardif apparaît donc sans
     remplacer l'élément ni déplacer le focus, et `updateItem` ne l'efface pas.
   - Le badge est **posé sur l'affiche, en bas à gauche** : la coche « vu » occupe le haut à droite. La hauteur d'une
     ligne ne change donc jamais.
   - **Taille minimale** (amendement plateforme) : texte à 11 px, réduction par `FittedBox(scaleDown)` limitée à
     **10 px effectifs**, à la densité par défaut comme à la densité minimale. Le badge en liste a un rembourrage
     horizontal de 4 px, au lieu de 6 px sur les affiches. Ce plancher est à valider en recette (R3, à 3 m). S'il
     n'est pas lisible, on revient à **11 px sans réduction** (pas de `FittedBox` en liste) : une tâche de correction
     de taille S, à faire avant de livrer.
8. **Ajout tardif sans décalage (CA11)** : les lignes sont prolongées en fin de liste et rien n'est reclassé.
   - Les pastilles ne sont recalculées que si la bande était déjà visible, ou si la liste était vide.
   - « Partiel » remplace alors « Disponible » sur les séries concernées.
9. **Fichiers upstream** : 4 fichiers, environ 35 lignes, toutes marquées `// FORK: recherche-seerr`.
   - `search_screen.dart` : environ 25 lignes ;
   - `media_card.dart` : 2 lignes ;
   - `seerr_client.dart` : 1 méthode ;
   - `seerr_catalog_source.dart` : 1 méthode.

   Rien d'autre : ni `search_hit.dart`, ni `search_relevance.dart`, ni `data_aggregation_service.dart`, ni
   `main.dart`, ni les modèles générés, ni les traductions (aucun texte nouveau, CA25).
10. **Journal `[recherche-seerr]`, sans jamais le texte saisi** (niveaux fixés avec la plateforme) :

    | Niveau | Ligne | Quand |
    |---|---|---|
    | `i` | `[recherche-seerr] list mode=<mixed\|server-only\|off> server=<ms> seerr=<ms\|late\|off\|error> waited=<ms> rows=<n> serverRows=<a> seerrRows=<b> dedupLink=<x> dedupTitle=<y> hiddenAvailable=<z> partial=<p> linked=<k>/<m> requests=<ok\|pending\|failed\|none>` | une fois par liste publiée |
    | `i` | `[recherche-seerr] late seerr=<ms> +<b> rows partial=<p> linked=<k>/<m> <applied\|stale>` | réponse arrivée après la fenêtre |
    | `d` | `[recherche-seerr] start seerr=<on\|off>` | début de chaque recherche |
    | `d` | `[recherche-seerr] seerr ok <ms> ms titles=<n>` ou `seerr failed <ms> ms <type>` | réponse de `/search` |
    | `d` | `[recherche-seerr] requests <ok\|failed> <ms> ms` | réponse de la liste des demandes |

    Les durées sont mesurées depuis `start`. `m` est le nombre de titres que `/search` dit disponibles ou partiels,
    et `k` le nombre de ceux qui portent un lien exploitable (`parseServerLink` non nul).

## Tâches

### T1 — Accès à Overseerr (D15)
- Complexité : S
- Dépend de : —
- Fichiers :
  - modifier `lib/services/seerr/seerr_client.dart` et `lib/services/catalog/seerr_catalog_source.dart` ;
  - modifier `lib/fork/recent_requests/recent_requests_repository.dart` ;
  - créer `test/fork/search_seerr/seerr_hooks_test.dart`.
- À faire :
  - `SeerrClient`, juste après `getRequestsJson`, une ligne de commentaire
    `// FORK: recherche-seerr — raw /search page (mediaInfo fields the shared models omit) through the authenticated path.`,
    puis :
    ```dart
    Future<(SeerrPage<SeerrMedia>, Map<String, dynamic>)> searchWithJsonForFork(String query) async {
      final data = await _request('GET', '/search', query: {'query': query, 'page': 1, 'language': _language});
      return (_parseMediaPage(data, null), data as Map<String, dynamic>);
    }
    ```
    Mêmes paramètres que `search` (page 1 seulement).
  - `SeerrCatalogSource`, juste après `catalogItemFromDetailsForFork`, une ligne `// FORK: recherche-seerr — …`, puis :
    ```dart
    Future<List<CatalogItem>> catalogItemsForFork(SeerrPage<SeerrMedia> page) async =>
        _toPage(page, await _tmdbImageOrigin()).items;
    ```
  - `ForkRecentRequestsRepository`, une méthode publique
    `Future<List<ForkRecentRequest>?> requestsForFork() async => (await _currentList())?.list;`, avec un commentaire
    d'une ligne. Aucun changement aux délais ni aux caches.
- Tests (`seerr_hooks_test.dart`, sur le modèle de `test/fork/recent_requests/seerr_hooks_test.dart`, avec
  `MockClient`) :
  - `searchWithJsonForFork` envoie un seul `GET /search` avec `query`, `page=1` et `language` ;
  - il renvoie le JSON brut intact et une page sans personnes ;
  - une session expirée passe par la ré-authentification ;
  - `catalogItemsForFork` utilise le proxy d'images quand il est actif ;
  - `requestsForFork` réutilise le cache (un seul `GET /request` pour deux appels à moins de 30 s) ;
  - garde de présence des deux méthodes upstream et de leur marqueur `FORK: recherche-seerr`.
- Critères d'acceptation couverts : CA4 (page 1), CA23 (Overseerr et Jellyseerr par le même chemin).

### T2 — Lecture d'un résultat `/search`
- Complexité : M
- Dépend de : T1
- Fichiers :
  - modifier `lib/fork/recent_requests/recent_request.dart` ;
  - créer `lib/fork/search_seerr/seerr_search_entry.dart` ;
  - créer `test/fork/search_seerr/seerr_search_entry_test.dart` ;
  - créer `test/fork/search_seerr/fixtures/overseerr_search.json` et `jellyseerr_search.json`.
- À faire :
  - Dans `recent_request.dart`, extraire de `_build` une fonction publique
    ```dart
    ForkRecentRequest forkRecentRequestFromMedia(Map media, {required MediaKind kind, required int tmdbId,
        List<SeerrRequest> myRequests = const [], int latestRequestId = 0, DateTime? createdAt})
    ```
    Elle lit `tvdbId`, `status`, `status4k`, `downloadStatus`, `downloadStatus4k`, `seasons`, `link` et `link4k`
    (`parseServerLink`), exactement comme aujourd'hui. `_build` l'appelle en lui passant la demande lue. Aucun
    changement de comportement : `recent_request_test.dart` doit rester vert sans modification.
  - Dans `seerr_search_entry.dart` :
    ```dart
    class ForkSeerrSearchEntry {
      final CatalogItem catalogItem;
      final ForkRecentRequest request; // media state from /search + the user's own requests
      MediaKind get kind; int get tmdbId;
    }
    List<ForkSeerrSearchEntry> parseSeerrSearchEntries(Map<String, dynamic> json, List<CatalogItem> items,
        {List<ForkRecentRequest>? myRequests});
    ```
    - Pour chaque élément de `json['results']` dont `mediaType` vaut `movie` ou `tv` et dont l'`id` est entier, on
      cherche le `CatalogItem` de même `kind` et de même `ids.tmdb`. Sans `CatalogItem` (titre vide écarté par
      `_toPage`), on ignore l'élément.
    - Un seul élément par (`kind`, `tmdbId`), le premier gardé. L'ordre d'Overseerr est conservé. Au plus 20
      éléments (CA4).
    - `request` vaut `forkRecentRequestFromMedia(mediaInfo ?? const {}, …)`. Si `myRequests` contient le même
      (`kind`, `tmdbId`), on passe son `myRequests` et son `latestRequestId`. **L'état vient toujours de `/search`**
      (CA17).
    - Un élément mal formé est ignoré, jamais levé.
  - Fixtures : JSON écrits à la main, **anonymisés** (aucun vrai `machineIdentifier`, aucune vraie URL), dans la
    forme exacte de l'entité `Media` d'Overseerr (`develop`) :
    - `ratingKey`, `ratingKey4k` et `plexUrl` au format
      `https://app.plex.tv/desktop#!/server/<machineId>/details?key=%2Flibrary%2Fmetadata%2F<ratingKey>` ;
    - `downloadStatus`, `seasons`, et **pas** de `requests`.

    Pour Jellyseerr : `jellyfinMediaId` et `mediaUrl`, et les codes 6 et 7. On y met au moins une personne, un film
    disponible relié, une série partielle, une série demandée sans demande de l'utilisateur, un film « deleted » et
    un titre sans `mediaInfo`. Un en-tête `_comment` précise qu'ils sont construits d'après le code source et non
    capturés.
- Tests :
  - les deux fixtures donnent les bons `kind`, `tmdbId`, codes d'état, téléchargement et liens (`parseServerLink`
    non nul sur les titres reliés) ;
  - les personnes et les doublons sont écartés ; la limite de 20 est respectée ;
  - les `myRequests` sont associés au bon titre, sans prendre l'état de la liste ;
  - un JSON incomplet ne lève pas.
- Critères d'acceptation couverts : CA4, CA6, CA6b, CA17, CA23.

### T3 — Badge sur les lignes de la liste
- Complexité : M
- Dépend de : T2
- Fichiers :
  - modifier `lib/fork/recent_requests/recent_request_badge.dart` ;
  - créer `lib/fork/search_seerr/seerr_search_badges.dart` ;
  - modifier `lib/widgets/media_card.dart` ;
  - créer `test/fork/search_seerr/seerr_search_badges_test.dart`.
- À faire :
  - `recent_request_badge.dart` : extraire de `forkPosterBadge` la fonction
    `Widget forkRequestBadgeOverlay(ForkRequestBadge badge, {bool listRow = false})`.
    - `listRow: false` reproduit exactement l'existant (`Positioned` top 6, left 6, right 6, rembourrage 6/3,
      `Key('fork-request-badge')`).
    - `listRow: true` donne `Positioned(left: 3, right: 3, bottom: 6)`, un rembourrage de 4/3 et
      `Key('fork-search-badge')`, avec le même texte (11 px, `w700`, `maxLines: 1`, `softWrap: false`), les mêmes
      couleurs et le même `FittedBox(scaleDown)`.

    `forkPosterBadge` l'appelle : le crochet de la grille ne change pas.
  - `seerr_search_badges.dart` :
    ```dart
    @immutable
    class ForkSearchBadgeState {
      static const ForkSearchBadgeState off = ForkSearchBadgeState._(query: '', enabled: false);
      final String query;            // the query these badges belong to
      final bool enabled;            // Overseerr was linked when this search started
      final Set<String> partialServerKeys;              // globalKey of server shows Overseerr reports partial
      final Map<String, ForkRequestBadge> seerrRowBadges; // globalKey of Overseerr rows → badge
      ForkRequestBadge? badgeFor(MediaItem item);       // rule of decision 5
      ForkSearchBadgeState withLate({Set<String> partialServerKeys, Map<String, ForkRequestBadge> seerrRowBadges});
    }
    class ForkSearchBadgeScope extends InheritedWidget { final ForkSearchBadgeState state; … }
    // updateShouldNotify: !identical(old.state, state)
    Widget? forkSearchRowBadge(BuildContext context, Object item);
    ```
    `badgeFor` applique la décision 5 :
    - `!enabled` → `null` ;
    - `item.isCatalogItem` → `seerrRowBadges[item.globalKey]` ;
    - `serverId == null`, ou `kind` autre que `movie` / `show` → `null` ;
    - `show` dont la clé est dans `partialServerKeys` → `partial` ;
    - sinon → `available`.

    `forkSearchRowBadge` rend `null` si `item` n'est pas un `MediaItem` ou s'il n'y a pas de portée au-dessus
    (`context.dependOnInheritedWidgetOfExactType`) ; sinon `forkRequestBadgeOverlay(badge, listRow: true)`.
  - `media_card.dart` :
    - un import marqué `// FORK: recherche-seerr` ;
    - dans le `Stack` de l'affiche de `_MediaCardList`, juste après la ligne de `WatchedIndicator` :
      `if (forkSearchRowBadge(context, item) case final Widget forkSearchBadge) forkSearchBadge, // FORK: recherche-seerr`.

    Aucune autre ligne.
- Tests :
  - matrice de `badgeFor` : désactivé ; film du serveur ; série partielle ; série non partielle ; épisode, saison,
    collection et artiste du serveur ; titre d'Overseerr avec et sans badge ; titre de catalogue d'une autre source
    hors de la carte ;
  - `MediaCard` en liste sans portée : aucun `fork-search-badge` (Explorer et bibliothèques inchangés) ;
  - avec portée : le badge est présent, en bas à gauche, et la hauteur de la ligne est identique avec et sans badge ;
  - changer l'état de la portée met le badge à jour sans recréer l'élément (même `State`) ;
  - le grille garde exactement `fork-request-badge` (les tests existants de `recent_request_badge_test.dart`
    restent verts) ;
  - garde des lignes `FORK: recherche-seerr` dans `media_card.dart`.
- Critères d'acceptation couverts : CA6, CA7, CA8, CA11 (pas de changement de hauteur), CA20, CA24.

### T4 — Fusion des résultats (fonctions pures)
- Complexité : M
- Dépend de : T2, T3
- Fichiers :
  - créer `lib/fork/search_seerr/seerr_search_merge.dart` ;
  - créer `test/fork/search_seerr/seerr_search_merge_test.dart`.
- À faire :
  ```dart
  enum ForkSeerrMergeMode { mixed, late }
  class ForkSeerrMerge {
    final SearchAggregationResult result;      // mixed: merged result; late: server result unchanged
    final List<SearchHit> lateHits;            // late only: Overseerr rows ranked among themselves
    final List<MediaItem> lateItems;           // late only: same rows as MediaItem (candidates pool)
    final Set<String> partialServerKeys;
    final Map<String, ForkRequestBadge> seerrRowBadges;
    final ({int dedupLink, int dedupTitle, int hiddenAvailable, int linked, int available, int seerrRows}) stats;
  }
  ForkSeerrMerge mergeSeerrSearch(SearchAggregationResult server, List<ForkSeerrSearchEntry> entries,
      {required String query, required SeerrProduct product, required ForkSeerrMergeMode mode});
  ```
  1. Index des titres du serveur, construit à partir de `server.candidates`, en ne gardant que `kind` `movie` et
     `show` :
     - par (`serverId`, `id` normalisé) : minuscules, tirets retirés ;
     - par (`kind`, `normalizeSearchText(title)` et `normalizeSearchText(originalTitle)`).
  2. Pour chaque entrée, dans l'ordre :
     - **lien** : `link`, puis `link4k`. Correspondance si le `kind` est égal, si l'`id` normalisé est égal, et si
       `link.serverId == item.serverId` quand le lien porte un serveur. Sans serveur dans le lien, il faut en plus un
       titre normalisé égal ;
     - **sinon titre** : même `kind`, un titre normalisé commun (`catalogItem.title` ou `catalogItem.originalTitle`
       contre `title` ou `originalTitle`), et les deux années connues à 1 an près. Sans année, pas de
       correspondance ;
     - **correspondance trouvée** : l'entrée est consommée (CA2). Si `kind == show` et
       `forkRequestBadgeFor(entry.request, product) == partial`, la clé globale du titre du serveur va dans
       `partialServerKeys` ;
     - **pas de correspondance** : si l'état HD ou 4K (`SeerrMediaStatus.resolve`) vaut `available` ou
       `partiallyAvailable`, l'entrée est écartée (`hiddenAvailable`, CA3). Sinon, l'élément est
       `entry.catalogItem.toMediaItem().copyWith(originalTitle: entry.catalogItem.originalTitle)`, et son badge
       `forkRequestBadgeFor(entry.request, product)` va dans `seerrRowBadges` s'il n'est pas nul.
  3. **Mode `mixed`** :
     - `hits = rankSearchHits([...server.hits, ...seerrHits], query)`, sans limite. Le serveur passe d'abord, donc il
       gagne les égalités (CA1) ;
     - `candidates = [...server.candidates, ...seerrItems]` ;
     - les autres champs du résultat sont repris tels quels.

     Toutes les listes sont **modifiables**, parce que `updateItem` écrit dedans.

     **Mode `late`** : `result = server` ; `lateHits` vaut les titres d'Overseerr classés entre eux
     (`rankSearchHits(seerrHits, query)`), et `lateItems` les éléments dans le même ordre.
  4. `stats` est rempli pour le journal : `linked` compte les entrées `available` ou `partial` qui ont un lien non
     nul.
- Tests (matrice, avec les fixtures de T2 et des `MediaItem` de `test/test_helpers/media_items.dart`) :
  - lien Plex avec serveur ; `ratingKey` seul avec titre égal, puis avec titre différent ; lien Jellyfin avec
    tirets et majuscules ; correspondance `link4k` ;
  - correspondance par titre : égalité, année à 1 an près, année manquante, autre `kind`, titre original ;
  - titre disponible absent du serveur écarté ; série partielle, d'où `partialServerKeys` ;
  - « Partiel » jamais sur un film ;
  - titre demandé absent du serveur avec badge ; titre jamais demandé sans badge ; « Supprimé » et « Bloqué »
    (Overseerr et Jellyseerr, codes 6 et 7) ;
  - égalité de score, le serveur passe d'abord (CA1) ; pas de troncature ; 20 titres d'Overseerr au plus ;
  - mode `late` : l'ordre du serveur est intact ;
  - épisodes et personnes jamais comparés.
- Critères d'acceptation couverts : CA1, CA2, CA3, CA4, CA6, CA6b, CA7, CA8, CA13, CA18 (réservoir), CA23.

### T5 — Session : appels en parallèle, fenêtre de 2 s, ajout tardif, journal
- Complexité : L (concurrence et temps)
- Dépend de : T4
- Fichiers :
  - créer `lib/fork/search_seerr/seerr_search_session.dart` ;
  - créer `test/fork/search_seerr/seerr_search_session_test.dart`.
- À faire :
  ```dart
  const Duration kForkSeerrExtraWait = Duration(seconds: 2);
  class ForkSeerrLate { final List<SearchHit> hits; final List<MediaItem> items; }
  typedef ForkSeerrLateSink = bool Function(String query, ForkSeerrLate late);
  class ForkSeerrSearch {
    @visibleForTesting static ForkSeerrSearchBackend? debugBackend; // replaces source/repository calls
    void start(BuildContext context, String query);
    Future<SearchAggregationResult> merge(String query, SearchAggregationResult server,
        {required AbortController abort, required ForkSeerrLateSink onLate});
    void cancel();
    ForkSearchBadgeState badgesFor(String shownQuery);
  }
  ```
  - **`start`**, synchrone, sans `await` :
    1. Il incrémente `_token` et remet le chronomètre à zéro.
    2. Il lit `context.read<CatalogSourcesProvider?>()?.seerrSource`.
    3. Sans source : la session de ce jeton est « désactivée », et on journalise `start seerr=off` en `d`.
    4. Avec source, il lance sans les attendre :
       - (a) `source.client.searchWithJsonForFork(query)` puis `source.catalogItemsForFork(page)` puis
         `parseSeerrSearchEntries` (le tout est la jambe `/search`) ;
       - (b) `ForkRecentRequestsRepository.of(source.client).requestsForFork()`. Son résultat est rangé dans un champ
         du jeton à l'arrivée (`ok` ou `failed`). Il n'est **jamais attendu**.

       Chaque jambe attrape toutes les erreurs, journalise en `d`, et ne lève jamais. Il garde aussi
       `source.client.session.product`.
  - **`merge`** :
    1. On note `server=<ms>`.
    2. Session désactivée : on enregistre `ForkSearchBadgeState(query, enabled: false)`, on journalise
       `list mode=off`, et on renvoie `server` **sans aucun `await`** (CA20).
    3. Sinon :
       - si la jambe `/search` est déjà finie, on fusionne tout de suite ;
       - sinon on attend la première des deux : la jambe ou un `Timer(kForkSeerrExtraWait)`, avec un `Completer`. Le
         `Timer` est annulé dans tous les cas, pour ne laisser aucun minuteur en attente dans les tests.
    4. On appelle `abort.throwIfAborted()`.
    5. Jambe réussie à temps : `mergeSeerrSearch(mode: mixed)` avec la liste des demandes **telle qu'elle est à cet
       instant** (`null` si elle est en cours ou en échec, journalisée `requests=pending|failed`). On enregistre
       l'état de badges du `query` (`enabled: true`, plus les ensembles), on journalise `list mode=mixed`, et on
       renvoie `merge.result`.
    6. Jambe échouée : on enregistre `enabled: true` avec des ensembles vides, ce qui donne « Disponible » partout
       (CA21). On journalise `list mode=server-only seerr=error` et on renvoie `server`.
    7. Fenêtre écoulée : même enregistrement. On journalise `list mode=server-only seerr=late` et on renvoie `server`.
       On branche ensuite `then` sur la jambe : à l'arrivée, si `_token` est inchangé et que la jambe a réussi, on
       appelle `mergeSeerrSearch(mode: late)` contre **le même** `server`, puis `onLate(query, ForkSeerrLate(…))`.
       - `true` : l'état de badges du `query` est remplacé par `withLate(...)`, et on journalise
         `late … applied` ;
       - `false`, ou jeton changé : on journalise `late … stale`.
  - **`cancel`** incrémente `_token`. La jambe en cours est ignorée (pas d'ajout tardif) et les états de badges ne sont
    **pas** effacés, parce que la liste affichée peut encore être celle d'avant.
  - **`badgesFor(shownQuery)`** renvoie, parmi les **deux derniers** états enregistrés, celui dont `query` est
    `shownQuery`, sinon `ForkSearchBadgeState.off`. Ainsi, si la saisie revient à la requête affichée pendant qu'une
    nouvelle recherche était en vol, la liste ancienne garde ses badges.
  - Journal : les lignes et niveaux de la décision 10, toujours via `appLogger`, jamais le texte saisi.
- Tests (`fake_async` ou `tester` avec horloge simulée, et `debugBackend` pour contrôler les deux jambes) :
  - `/search` répond avant le serveur : `mixed`, aucune attente ;
  - il répond 1,9 s après le serveur : `mixed` ;
  - il répond 2,1 s après : `server-only` puis `onLate` appelé une fois, et « Partiel » ajouté après un retour `true` ;
  - `/search` en erreur : `server-only`, aucun `onLate`, `enabled: true` ;
  - sans source : aucun minuteur, aucun appel, résultat identique (`identical`) ;
  - liste des demandes plus lente que `/search` : elle n'est pas attendue (`requests=pending`) ;
  - `cancel` puis arrivée : `onLate` jamais appelé (CA12) ;
  - `onLate` qui renvoie `false` : badges inchangés ;
  - `abort` pendant la fenêtre : levée d'annulation ;
  - `badgesFor` sur deux requêtes ;
  - aucun minuteur en attente en fin de test ;
  - les lignes `[recherche-seerr]` sont émises avec le bon niveau (capture du journal), sans le texte saisi.
- Critères d'acceptation couverts : CA10, CA11, CA12, CA14, CA17, CA20, CA21, CA22 (aucun appel Overseerr avant le
  contrôle des serveurs, voir T6).

### T6 — Crochets dans l'écran de recherche
- Complexité : M
- Dépend de : T3, T5
- Fichiers :
  - modifier `lib/screens/search_screen.dart` ;
  - créer `test/fork/search_seerr/hooks_test.dart`.
- À faire (chaque ligne ajoutée ou modifiée porte `// FORK: recherche-seerr`) :
  1. Imports de `seerr_search_session.dart` et `seerr_search_badges.dart`, et le champ
     `final _forkSeerr = ForkSeerrSearch();`.
  2. `performSearchQuery` :
     - juste après le bloc `if (!multiServerProvider.hasConnectedServers) { throw … }`, ajouter
       `_forkSeerr.start(context, query);` ;
     - `final result = await …searchAcrossServers(` devient `var result = await …searchAcrossServers(` ;
     - juste après le second `throw MediaServerHttpException(…)`, avant `_pendingSearchOutcome = …`, ajouter
       `result = await _forkSeerr.merge(query, result, abort: abort, onLate: _forkAppendLateSeerr);`.
  3. Ajouter `_forkSeerr.cancel();` en première ligne de `onSearchInvalidated`, `onSearchCleared` et
     `onSearchError`.
  4. Dans `build`, `_buildResultsList(context),` devient
     `ForkSearchBadgeScope(state: _forkSeerr.badgesFor(lastSearchedQuery), child: _buildResultsList(context)),`.
  5. Méthode privée, placée juste avant `_navigateToSidebar`, encadrée d'un commentaire de début et de fin
     `// FORK: recherche-seerr` :
     ```dart
     bool _forkAppendLateSeerr(String query, ForkSeerrLate late) {
       if (!mounted || isSearching || lastSearchFailed) return false;
       if (query != lastSearchedQuery || searchController.text.trim() != query) return false;
       final wasEmpty = searchResults.isEmpty;
       final chipsShown = _showFilterChips;
       setState(() {
         searchResults = [...searchResults, ...late.hits];
         _searchCandidates = [..._searchCandidates, ...late.items];
         if (wasEmpty || chipsShown) _candidateKinds = _kindsIn(_searchCandidates);
         final filtered = _filteredResults;
         final filter = _selectedFilter;
         if (filtered != null && filter is _KindResults) {
           _filteredResults = [
             ...filtered,
             for (final hit in late.hits)
               if (hit is MediaSearchHit && hit.item.kind == filter.kind) hit,
           ];
         }
       });
       return true;
     }
     ```
     On ne demande jamais le focus : le focus reste où il est (CA11). Si la liste était vide, il reste sur le champ
     de saisie.
  6. Aucune autre modification : `dispose` du mixin appelle déjà `onSearchInvalidated`.
- Tests (`hooks_test.dart`, sur le modèle de `test/fork/recent_requests/hooks_test.dart`) :
  - présence de chaque crochet, et marqueur `FORK: recherche-seerr` sur chaque ligne qui contient `_forkSeerr`,
    `ForkSearchBadgeScope`, `_forkAppendLateSeerr`, `forkSearchRowBadge` ou les imports ;
  - `start` placé après `hasConnectedServers` et avant le premier `await` ;
  - `merge` placé après les deux `throw`.

  Lancer `scripts/run_tests.sh test/screens/search_screen_test.dart` : la suite upstream doit rester verte sans
  `skip` (elle ne fournit pas `CatalogSourcesProvider`, donc la session est désactivée).
- Critères d'acceptation couverts : CA11, CA12, CA13, CA19, CA20, CA22.

### T7 — Tests de bout en bout de l'écran
- Complexité : M
- Dépend de : T6
- Fichiers : créer `test/fork/search_seerr/search_screen_seerr_test.dart`.
- À faire :
  - Monter `SearchScreen` comme `test/screens/search_screen_test.dart` (fixtures de `test/test_helpers/` :
    `multi_server_fixtures.dart`, `media_items.dart`, `prefs.dart`, `StorageService`), plus
    `Provider<CatalogSourcesProvider?>.value` avec un faux qui n'expose que `seerrSource` (modèle `_FakeSources`
    de `recent_requests_shelf_test.dart`).
  - Le `SeerrCatalogSource` repose sur un vrai `SeerrClient` avec `MockClient`, qui sert les fixtures de T2 avec un
    délai réglable. Le mode TV est forcé comme dans le test upstream.
- Tests (un `testWidgets` par point) :
  - CA1 : une liste mélangée, sans titre de section, dans l'ordre de ressemblance ; à égalité, le serveur d'abord ;
  - CA2 : un titre relié n'apparaît qu'une fois, en ligne du serveur ;
  - CA3 : un titre disponible absent est masqué ;
  - CA5 : « Top Boy » demandé, absent du serveur, est en tête avec « Demandé » ;
  - CA8 : tous les films et séries du serveur ont « Disponible », une série partielle a « Partiel », un épisode n'a
    rien ;
  - CA9 : pas de nom de bibliothèque sur une ligne d'Overseerr ;
  - CA11 : réponse à 3 s ; le focus est sur la 2e ligne avant l'arrivée et y reste après ; la position des lignes
    existantes (`tester.getTopLeft`) ne change pas ; les titres sont en fin de liste ; « Partiel » apparaît ; les
    pastilles n'apparaissent pas si elles étaient absentes ;
  - CA12 : saisie changée avant l'arrivée tardive, aucun ajout ;
  - CA13 : rien sur le serveur, des titres d'Overseerr, pas d'« Aucun résultat », et Bas depuis le champ donne le
    focus à la 1re ligne ;
  - CA14 : rien nulle part, « Aucun résultat » au plus 2 s après le serveur ;
  - CA15 et CA16 : OK sur une ligne d'Overseerr pousse `CatalogItemDetailScreen`, sans aucun `POST` vers le
    `MockClient`. Retour donne le focus sur la même ligne, avec la saisie et la liste conservées ;
  - CA18 : la pastille « Films » mélange les deux sources ; une pastille « Séries » apparaît avec des séries
    d'Overseerr seulement ;
  - CA19 : Haut et Bas parcourent toute la liste, Gauche mène au menu ;
  - CA20 : sans source, aucun badge ni titre d'Overseerr, et aucune requête vers le `MockClient` ;
  - CA21 : Overseerr en erreur, les lignes du serveur ont « Disponible », sans message d'erreur ;
  - CA22 : aucun serveur, le message « recherche indisponible » s'affiche, même si Overseerr répond ;
  - CA23 : un cas Jellyfin (fixture Jellyseerr, lien `mediaUrl`) ;
  - CA24 : `CatalogSearchScreen` sans badge de liste.
  - Budget réseau : pour chaque recherche, le `MockClient` a reçu **exactement** un `GET /search` et au plus un
    `GET /request`, et aucun `/movie/*` ni `/tv/*` avant tout OK.

  Finir par `scripts/run_tests.sh` sur toute la suite (T3 et T6 touchent du code partagé).
- Critères d'acceptation couverts : CA1 à CA3, CA5, CA8, CA9, CA11 à CA16, CA18 à CA24 (CA6, CA10 et CA17 sont
  couverts aussi par T4 et T5, et en recette).

### T8 — Encodage strict de la saisie envoyée à Overseerr (correctif de recette)
- Complexité : S
- Dépend de : T1
- Origine : la recette TV a échoué sur « the handmaid's tale » (`seerr=error`, rejoué 2 fois), alors que « the
  handmaids tale » passe (`partial=1`, `linked=1/1`).
  - Côté app, `encodeQueryParameters` (`lib/utils/url_utils.dart`) passe par `Uri.encodeComponent`, qui laisse
    `! ' ( ) *` en clair (vérifié : `the%20handmaid's%20tale`).
  - Côté Overseerr, la validation OpenAPI (`express-openapi-validator`, expression
    `/[\:\/\?#\[\]@!\$&\'()\*\+,;=]/`) refuse alors la requête : « must be url encoded. Its value may not
    contain reserved characters ».
  - Le frontend d'Overseerr (`encodeURIExtraParams`, `src/hooks/useDiscover.ts`) encode `( ) ! *` en plus de
    `encodeURIComponent`.
  - La recherche d'Explorer (`SeerrClient.search`) suit exactement le même chemin (`_request`, puis
    `SeerrHttpClient._uri`, puis `encodeQueryParameters`) : elle a le même défaut.
- Fichiers :
  - créer `lib/fork/search_seerr/seerr_query_encoding.dart` ;
  - modifier `lib/services/seerr/seerr_http_client.dart` (une ligne dans `_uri`, et un import) ;
  - créer `test/fork/search_seerr/seerr_query_encoding_test.dart`.
- À faire :
  - Dans `seerr_query_encoding.dart`, créer la fonction pure `String forkStrictSeerrQuery(String encoded)`. Elle
    remplace dans une chaîne de requête déjà encodée `!` par `%21`, `'` par `%27`, `(` par `%28`, `)` par `%29` et
    `*` par `%2A`. Elle ne touche à rien d'autre : ni les `%XX` existants, ni `&` ni `=`, qui sont des séparateurs
    déjà encodés dans les valeurs.
  - Dans `SeerrHttpClient._uri`, `final encoded = encodeQueryParameters(query);` devient
    `final encoded = forkStrictSeerrQuery(encodeQueryParameters(query)); // FORK: recherche-seerr — Seerr rejects raw ! ' ( ) * (OpenAPI reserved chars)`.
  - `_request` et `encodeQueryParameters` (partagé avec Plex et Jellyfin) ne changent pas.
  - Le correctif vaut pour toutes les requêtes Seerr, donc aussi la recherche d'Explorer. Il est sans risque : pour un
    serveur conforme, un caractère encodé en `%XX` équivaut au caractère en clair. C'est un bon candidat de PR vers
    l'upstream.
- Tests :
  - la fonction pure : chaque caractère est encodé ; une chaîne sans ces caractères ressort identique ; un `%27`
    existant n'est pas encodé une 2e fois ; les accents déjà encodés et `%20` restent intacts ;
  - avec `MockClient` :
    - `searchWithJsonForFork("the handmaid's tale")` envoie `query=the%20handmaid%27s%20tale` ;
    - `SeerrClient.search` (Explorer) envoie la même chose ;
    - `page` et `language` restent inchangés ;
    - la saisie décodée par `Uri.queryParameters` est identique à l'originale ;
  - garde de la ligne `FORK: recherche-seerr` dans `seerr_http_client.dart` (dans `hooks_test.dart` de T6).
- Recette : refaire « the handmaid's tale » (on attend `list mode=mixed`, « Partiel » sur la série et
  `seerr=<ms>`), « l'institut », et la même saisie dans la recherche d'Explorer.
- Critères d'acceptation couverts : CA1, CA8, CA21 (une erreur d'Overseerr ne doit pas venir de l'app), CA23.
- Point produit à confirmer : ce correctif change aussi la recherche d'Explorer (CA24 : « inchangée »). Elle
  fonctionne désormais avec une apostrophe.

## Vérification globale

```bash
export PATH="$HOME/development/flutter-3.47.1/bin:$PATH" JAVA_HOME=/opt/homebrew/opt/openjdk@21
dart format <fichiers modifiés>
dart run scripts/checks/check_analyzer.dart
bash scripts/ci_guard_checks.sh
scripts/run_tests.sh test/fork/search_seerr/ test/fork/recent_requests/ test/screens/search_screen_test.dart
scripts/run_tests.sh            # suite complète
```

Aucun `forkChangedSkip` n'est attendu : aucun test upstream ne fournit `CatalogSourcesProvider`, et la grille de
`MediaCard` est inchangée. Il n'y a ni codegen ni traduction à relancer.

**Recette sur la Fire TV Stick** (APK `armeabi-v7a`, signé avec la clé définitive, `apksigner` donne `9f6f2145…`).
Il n'y a pas de `popkino_secrets.json` sur ce Mac : on construit sans `--dart-define-from-file`, et les trackers sont
donc masqués, ce qui est sans effet ici.

```bash
[ -e android/key.properties ] || ln -s ~/popkino-secrets/key.properties android/key.properties
flutter build apk --release --split-per-abi --no-tree-shake-icons --dart-define=ENABLE_UPDATE_CHECK=true
apksigner verify --print-certs build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk   # 9f6f2145…
adb -s 192.168.1.173:5555 install -r build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk
```

Garde-fous contre une demande accidentelle :
1. On n'ouvre **jamais** la fenêtre de demande.
2. Après un OK (`keyevent 23`) qui ouvre une fiche, la touche suivante est toujours Retour (`keyevent 4`), précédée
   d'un `screencap`. Jamais deux `23` de suite, et jamais de `23` sans capture montrant le focus.
3. Journaux de débogage activés dans l'app, `adb logcat -c`, puis
   `adb logcat -v time | grep -E "Seerr (GET|POST)|\[recherche-seerr\]"` ouvert pendant toute la recette.
4. Le nombre de demandes de la page « Demandes » d'Overseerr est noté avant et après : il doit rester identique.

| # | Action | Attendu | CA |
|---|---|---|---|
| R1 | « top boy », valider | 1 `GET /search`, au plus 1 `GET /request`, aucun `/movie` ni `/tv` ; `list mode=mixed`, et non `late` ; Top Boy en tête avec le badge que montre « Demandes récentes » (« Demandé ») | CA1, CA4, CA5, CA10 |
| R2 | un film présent sur Plex, puis « invincible », « l'institut », puis une saisie absurde | film présent une seule fois, avec sa bibliothèque et « Disponible » ; **`linked=` vaut `m` (`m` supérieur à 0) et `dedupLink` vaut au moins 1** ; si `linked=0`, on arrête et on signale (voir les risques) ; la saisie absurde donne « Aucun résultat » moins de 2 s après `server=` | CA2, CA8, CA14 |
| R3 | à 3 m (l'utilisateur), à la densité par défaut puis à la densité 1 | badges entiers, sans « … », lisibles ; ligne d'Overseerr sans nom de bibliothèque, reconnaissable ; badge d'au moins 10 px effectifs (`screencap` mesuré) et lisible à 3 m, sinon retour à 11 px sans réduction (décision 7) | CA6, CA9 |
| R4 | Bas et Haut sur toute la liste, OK sur Top Boy, `screencap`, Retour | fiche Explorer, retour sur la ligne, saisie conservée ; aucun `POST` | CA15, CA16, CA19 |
| R5 | pastilles Films, puis Séries | mélange serveur et Overseerr | CA18 |
| R6 | 5 recherches de titres courants | 5 lignes `list mode=mixed` et **0 ligne `late`** | CA10 |
| R7 | 10 recherches de suite, `dumpsys meminfo io.github.adrien24.popkino` avant et après | la mémoire PSS se stabilise, le défilement est fluide | perf |
| R8 | fin de recette | zéro `Seerr POST` ; nombre de demandes Overseerr inchangé | consigne |

CA11, CA12, CA17, CA20, CA21 et CA23 ne sont vérifiés que par les tests automatiques (T5 et T7). On ne délie jamais
l'Overseerr de l'utilisateur pour la recette.

## Risques restants

- **Présence de `ratingKey` / `plexUrl` dans `/search`** : déduite du code d'Overseerr, pas d'une vraie réponse. Si
  la recette R2 donne `linked=0`, le dédoublonnage ne repose plus que sur le titre et l'année. Un doublon reste alors
  possible pour un titre sans année, ou dont le titre diffère entre Plex et TMDB, et le PO doit être prévenu.
- **Correspondance par titre** : deux œuvres de même titre et de même année pourraient être fusionnées (rare, visible
  par `dedupTitle`).
- **« Partiel » limité aux 20 titres renvoyés par Overseerr** : une série partielle que la recherche Overseerr ne
  renvoie pas affiche « Disponible ». C'est accepté par CA8.
- **Réponses tardives** : jusqu'à environ 50 s (30 s de `requestTimeout` et 20 s de ré-authentification). Elles ne
  sont appliquées qu'à la même saisie (CA12). Quelques sockets inactives au pire si Overseerr fige pendant la
  frappe.
- **Fusion upstream** : l'issue #2816 vise `search_screen.dart`. Si Plezy livre sa section Seerr, il faudra choisir
  lors de la fusion. `hooks_test.dart` signale un crochet perdu. `seerr_client.dart` est très actif upstream : la
  méthode `ForFork` est à replacer après `getRequestsJson`.
- **Taille du badge à la densité 1** : la police de test ne mesure pas la typographie réelle, donc le plancher de
  10 px n'est vérifié qu'en recette (R3). En cas d'échec, on passe à 11 px sans réduction (décision 7).
