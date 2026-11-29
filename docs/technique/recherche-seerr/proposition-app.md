# Proposition app — recherche-seerr

Spec : `docs/produit/specs/recherche-seerr.md` (validée le 2026-11-29). Décisions relues : D2, D3, D11, D13, D15, D16, D17.

## Compréhension de la spec

L'écran « Recherche » (`SearchScreen`, upstream) lance aussi la recherche Overseerr/Jellyseerr en parallèle de celle
des serveurs. Il affiche une seule liste triée par ressemblance : les titres du serveur et les films et séries
d'Overseerr absents du serveur. Chaque ligne film ou série porte au plus un badge, celui de « Demandes récentes ». OK
ouvre la fiche du serveur ou la fiche Explorer. L'app attend Overseerr au plus 2 s après le serveur ; si Overseerr
répond plus tard, ses titres sont ajoutés en fin de liste, sans rien déplacer.

Tous les CA touchent mon périmètre (CA1 à CA25). Les plus structurants sont :
- CA2 et CA3 (dédoublonnage et titres disponibles masqués) ;
- CA6 à CA8 (règle de badge) ;
- CA10 à CA12 (attente bornée, ajout tardif, saisie changée) ;
- CA18 (pastilles) ;
- CA20 à CA22 (sans Overseerr, Overseerr injoignable, serveur injoignable).

Aucun texte nouveau n'est nécessaire : CA25 est couvert par les badges existants (`fork.recentRequests.badge.*`).

## Existant

**Écran de recherche (upstream)**
- `lib/screens/search_screen.dart`, `_SearchScreenState` :
  - `performSearchQuery` appelle `DataAggregationService.searchAcrossServers`, puis lève
    `_SearchUnavailableException` si aucun serveur n'a répondu (CA22). Le résultat est gardé dans
    `_pendingSearchOutcome`.
  - `onSearchCompleted` calcule les pastilles à partir des réservoirs avant classement (`_searchCandidates`,
    `_searchPeople`, `_candidateKinds`) et la vue filtrée `_filteredResults`.
  - `_buildResultsList` rend des `FocusableMediaCard` en `ViewMode.list` (clé `Key(item.globalKey)`, nom de
    bibliothèque par `LibrariesProvider.libraryLabelFor`).
- `lib/mixins/debounced_media_search.dart`, `DebouncedMediaSearch` : debounce de 500 ms, compteur de génération
  contre les réponses dans le désordre, `searchResults` public, `onSearchInvalidated`, `onSearchCleared`, attente
  affichée par `isSearching`.
- `lib/media/search_hit.dart` : `SearchHit` est une classe **`sealed`**, donc impossible d'y ajouter un sous-type
  depuis `lib/fork/`.
- `lib/utils/search_relevance.dart` : `rankSearchHits` et `rankMediaSearchResults` sont stables (à score égal,
  l'ordre d'entrée est gardé, ce qui donne la règle « serveur d'abord » de CA1 si les titres du serveur sont placés
  avant). `normalizeSearchText` est public.

**Titres de catalogue rendus comme des `MediaItem`**
- `CatalogItem.toMediaItem()` (`lib/models/catalog/catalog_item.dart`) crée un `MediaItem` de rendu, sans
  `serverId`, avec l'id `catalog:seerr:<kind>/tmdb:<id>`.
- `lib/media/catalog_item_ref.dart` (`isCatalogItem`) et `navigateToMediaItem` / `navigateToMediaItemDetails`
  (`lib/utils/media_navigation_helper.dart`) envoient déjà ces éléments vers `navigateToCatalogItem`, donc vers
  `CatalogItemDetailScreen`, la fiche Explorer (CA15).
- Pour ces éléments, `MediaCard` n'a pas de menu contextuel serveur, et `libraryLabelFor` rend `null` (pas de
  `serverId`), d'où l'absence de nom de bibliothèque (CA9).
- C'est exactement ce que fait déjà `CatalogSearchScreen` (recherche Explorer, CA24 : on n'y touche pas).

**Overseerr**
- `SeerrClient.search` (`lib/services/seerr/seerr_client.dart`) fait un `GET /search`, retire les personnes
  (`_parseMediaPage`) et renvoie des `SeerrMedia`. Le modèle généré `SeerrMediaInfo` n'a ni `downloadStatus`, ni
  `plexUrl` / `mediaUrl` / `ratingKey` / `jellyfinMediaId`.
- `SeerrCatalogSource` (`lib/services/catalog/seerr_catalog_source.dart`) : la conversion en `CatalogItem` (`_toPage`,
  `_toCatalogItem`, origine des images `_tmdbImageOrigin`) est privée. `catalogItemFromDetailsForFork` existe déjà
  (D15).
- Vérifié dans le code d'Overseerr (`server/entity/Media.ts`) : dans `/search`, le `mediaInfo` porte `status`,
  `status4k`, `seasons` (chargés d'office), `downloadStatus(4k)` et `ratingKey` / `plexUrl`, mais **pas `requests`**
  (relation non chargée d'office). Le `mediaInfo` seul ne permet donc ni « En attente », ni « Refusé », ni « Échec ».

**Code du fork réutilisable (`lib/fork/recent_requests/`)**
- `recent_request.dart` : `ForkRecentRequest` (codes d'état HD et 4K, téléchargement, saisons, demandes de
  l'utilisateur, liens serveur) et `parseRecentRequests`.
- `recent_request_badge.dart` : `ForkRequestBadge`, `forkRequestBadgeFor(r, product)` (la règle validée, avec
  « Partiel » prioritaire sur « Demandé »), libellés, couleurs, et `forkPosterBadge(item)` (dessin du badge).
- `server_link.dart` : `parseServerLink(media, is4k:)` lit le lien `plexUrl` / `mediaUrl` / `ratingKey` /
  `jellyfinMediaId` vers le titre du serveur.
- `recent_requests_repository.dart` : `ForkRecentRequestsRepository.of(client)`, un `Expando` par `SeerrClient`,
  avec la liste `GET /request?requestedBy=<moi>&take=100`. Cette liste est fraîche 30 s, ses appels simultanés sont
  fusionnés et un échec la met en attente 60 s. Elle est lue par `_currentList()`, une méthode privée.
- Accès à Overseerr : `context.read<CatalogSourcesProvider?>()?.seerrSource`. Il vaut `null` sans Overseerr connecté,
  et dans les tests upstream qui ne fournissent pas ce provider.

**Rendu des lignes**
- `lib/widgets/media_card.dart`, `_MediaCardList` : affiche dans un `Stack` (70 à 120 px de large, 95 px à la densité
  par défaut), plus `WatchedIndicator`, coche **en haut à droite** et barre de progression en bas.
- Le crochet `forkPosterBadge` n'existe qu'en mode grille (`_buildPosterStack`).

## Approche proposée

### 1. Les titres d'Overseerr sont des `MediaSearchHit` de titres de catalogue, et `SearchHit` ne change pas

Un titre d'Overseerr absent du serveur devient `MediaSearchHit(catalogItem.toMediaItem())`. Tout le pipeline upstream
fonctionne alors tel quel :
- classement : `rankSearchHits` et `rankMediaSearchResults` lisent `title` et `originalTitle` (on recopie
  `catalogItem.originalTitle` dans l'élément de rendu par `copyWith`) ;
- pastilles : le titre de catalogue a le `kind` `movie` ou `show`, donc « Films » et « Séries » apparaissent même
  sans titre du serveur, et « Épisodes » et « Personnes » ne contiennent que des résultats du serveur (CA18) ;
- focus et clés : `Key(globalKey)` est unique et stable ;
- ouverture : la branche catalogue de `navigateToMediaItem` ouvre la fiche Explorer (CA15), sans aucune demande
  envoyée ;
- source : pas de nom de bibliothèque (CA9) ;
- `updateItem` sort tout de suite (pas de `serverId`).

### 2. Une session de recherche Overseerr par écran (`lib/fork/search_seerr/`)

L'objet `ForkSeerrSearch` est un champ de `_SearchScreenState`. Il ne dépend d'aucun provider du fork et de rien dans
`main.dart`. L'état est local à l'écran : la partie « provider singleton » de D13 ne s'applique pas, comme pour la
décision 5 de `demandes-recentes-overseerr`. Il n'y a pas de constante `k…` : le comportement est le même dans toutes
les distributions (contrainte de la spec).

- **`start(context, query)`** est appelé tout en haut de `performSearchQuery`, juste après le contrôle
  `hasConnectedServers` et **avant** tout `await`.
  - Il lit `CatalogSourcesProvider?` et sort tout de suite sans `seerrSource` (CA20 : aucune attente, aucun appel).
  - Il incrémente un jeton et vide les badges.
  - Il lance **en parallèle** les deux appels :
    1. `searchWithJsonForFork(query)` (§4) ;
    2. la liste des demandes de l'utilisateur, `ForkRecentRequestsRepository.of(client).requestsForFork()`, souvent
       déjà en cache grâce à « Demandes récentes ». Un échec donne `null` : la ligne n'a alors que le badge tiré du
       `mediaInfo`.

  Le résultat combiné ne lève jamais : un échec ou une session expirée donnent `failed` et sont journalisés.
- **`merge(query, serverResult, abort:, onLate:)`** est appelé dans `performSearchQuery` **après** les contrôles
  « recherche indisponible » (CA22).
  - Si Overseerr a déjà répondu, ou répond dans les **2 s** qui suivent (`Timer` annulé dès la réponse), la fusion
    est mélangée (§3) et le résultat renvoyé (CA10).
  - Sinon, il renvoie le résultat du serveur seul (CA11, CA21) et branche la suite : à l'arrivée, si le jeton est
    toujours le bon, il calcule l'ajout tardif (§3) et appelle `onLate`.
  - `abort.throwIfAborted()` est appelé après l'attente, pour qu'une saisie changée pendant les 2 s ne publie rien
    (le compteur de génération du mixin reste l'arbitre final).
- **`cancel()`** est branché sur `onSearchInvalidated`, `onSearchCleared` et `onSearchError` (CA12). Le `dispose` du
  mixin appelle déjà `onSearchInvalidated`.
- **`badges`** est une `Map<String globalKey, ForkRequestBadge>` immuable, remplacée (jamais modifiée sur place) à
  chaque fusion.

### 3. La fusion, en fonctions pures (`seerr_search_merge.dart`)

En entrée : le `SearchAggregationResult` du serveur, les entrées Overseerr (§4), la saisie, le mode (`mixed` ou
`late`) et le produit (`SeerrProduct`).

1. **Correspondance avec un titre du serveur**, cherchée parmi les **films et séries** de `serverResult.candidates`
   (le réservoir complet, pas seulement les 100 premiers) :
   - **par lien** (`link`, puis `link4k`) : même `kind`, `item.id == link.itemId` (comparaison insensible à la casse
     et aux tirets pour Jellyfin), et `item.serverId == link.serverId` quand le lien porte un serveur. Quand il n'en
     porte pas (`ratingKey` seul), on exige en plus un titre normalisé identique ;
   - **sinon par titre** : même `kind`, `normalizeSearchText` égal entre l'un des titres (`title`, `originalTitle`)
     de chaque côté, et années connues des deux côtés à 1 an près. Sans année, il n'y a pas de correspondance : on
     préfère un doublon rare à un titre masqué à tort.
2. **Titre trouvé sur le serveur** : l'entrée Overseerr disparaît (CA2). La ligne du serveur reçoit
   `forkRequestBadgeFor(entrée)` **seulement s'il vaut `available` ou `partial`**, sinon aucun badge (CA6, CA8).
   Comme `forkRequestBadgeFor` teste `available` puis `partial` en premier, « Partiel » l'emporte bien sur « Demandé ».
   Les épisodes, saisons, personnes, collections et la musique ne sont jamais comparés (CA7).
3. **Titre absent du serveur** :
   - s'il est disponible ou partiel sur l'un des deux niveaux (HD ou 4K), il est écarté (CA3) ;
   - sinon, la ligne est le titre de catalogue, avec `forkRequestBadgeFor(entrée)`, et aucun badge s'il n'a jamais
     été demandé (CA6).

   Au plus **20** titres de ce type (CA4). Overseerr en renvoie de toute façon au plus 20 par page, personnes
   comprises.
4. **Mode `mixed`** :
   - `hits = rankSearchHits([...serverResult.hits, ...titresOverseerr], query)`, sans limite, pour ne rien couper.
     Comme le serveur passe en premier, il gagne les égalités (CA1) ;
   - `candidates = [...serverResult.candidates, ...élémentsOverseerr]` (listes modifiables : `updateItem` écrit
     dedans) ;
   - `people` et les ensembles de serveurs (`succeeded`, `failed`…) restent tels quels, donc l'avertissement
     « résultats partiels » est inchangé.

   **Mode `late`** : les titres d'Overseerr sont classés entre eux seulement et renvoyés à part (`ForkSeerrLate`),
   pour être ajoutés en fin de liste (CA11).

### 4. L'entrée Overseerr (`seerr_search_entry.dart`)

Elle est lue depuis le JSON brut de `/search`, comme `recent_request.dart` le fait pour `/request` (D15 : on n'étend
pas les modèles générés).
- On associe chaque résultat (`id` + `mediaType`) à son `CatalogItem` (`ids.tmdb` + `kind`) et on retire les
  doublons de clé.
- **On factorise dans `recent_request.dart`** la lecture d'un objet `media` (codes d'état, `downloadStatus(4k)`,
  saisons, `parseServerLink`, pour HD et 4K) en une fonction publique
  `forkRecentRequestFromMedia(Map media, {kind, tmdbId, myRequests, latestRequestId})`. `_build` la réutilise. Aucune
  règle n'est copiée, et les tests `recent_request_test.dart` la protègent.
- **Demandes de l'utilisateur** : si la liste contient le même titre (`kind`, `tmdbId`), on prend son `myRequests`.
  En revanche, l'**état** vient du `mediaInfo` de `/search`, plus frais que la liste gardée 30 s en cache. C'est ce
  qui donne « En attente », « Refusé » et « Échec » pour les demandes de l'utilisateur, avec le même badge que la
  rangée (Top Boy, CA5).

  Sans demande de l'utilisateur, l'état seul donne quand même « Demandé » ou « En cours » quand Overseerr connaît le
  titre (demande d'un autre membre du foyer, ou demande récente encore absente de la liste en cache), ce qui couvre
  CA17.

### 5. Le badge sur la ligne (`seerr_search_badges.dart`)

- **`ForkSearchBadgeScope`** est un `InheritedWidget` qui porte `session.badges`. `search_screen.dart` l'enroule
  autour du sliver de résultats (il n'existe donc que sur cet écran). Son `updateShouldNotify` compare les instances.
  Un badge tardif apparaît donc sur une ligne du serveur **sans remplacer l'élément** : même clé, même focus, et
  `updateItem` ne l'efface pas.
- **Crochet `forkSearchRowBadge(context, item)`** dans le `Stack` de l'affiche de `_MediaCardList` : il rend `null`
  hors de cet écran (D11), et les autres listes sont inchangées.
- **Dessin** : on extrait de `forkPosterBadge` un `forkRequestBadgeOverlay(badge, {alignment})`, utilisé par les deux
  crochets, avec le même texte, les mêmes couleurs, la même taille et le même `FittedBox(scaleDown)`, donc jamais de
  « … » (CA6).
  - En liste, le badge est **en bas à gauche** de l'affiche, au-dessus de la barre de progression, parce que la coche
    « vu » occupe le haut à droite et chevaucherait « Disponible » sur 95 px.
  - « En attente », le libellé le plus long, tient à 11 px sans réduction à la densité par défaut. Il est réduit
    d'environ 15 % à la densité minimale.
  - Le badge se superpose à l'affiche : la hauteur de la ligne ne change jamais, même quand un badge arrive en
    retard (CA11).

### 6. Les crochets dans `search_screen.dart` (environ 25 lignes, toutes marquées `// FORK: recherche-seerr`)

1. Un import et le champ `final _forkSeerr = ForkSeerrSearch();`.
2. `performSearchQuery` :
   - une ligne `_forkSeerr.start(context, query);` après le contrôle `hasConnectedServers` ;
   - `final result` devient `var result` ;
   - une ligne `result = await _forkSeerr.merge(query, result, abort: abort, onLate: _forkAppendLateSeerr);`, après
     les deux `throw`.
3. Une ligne `_forkSeerr.cancel();` dans chacun de `onSearchInvalidated`, `onSearchCleared` et `onSearchError`.
4. Dans `build`, `_buildResultsList(context)` devient
   `ForkSearchBadgeScope(badges: _forkSeerr.badges, child: _buildResultsList(context))`.
5. **Un bloc `_forkAppendLateSeerr(String query, ForkSeerrLate late)`** (environ 15 lignes). Il touche des champs
   privés de l'écran et ne peut donc pas vivre dans `lib/fork/`.
   - Il renvoie `false`, sans rien faire, si l'écran est démonté, si une recherche est en cours ou en échec, si
     `query != lastSearchedQuery` ou si le champ de saisie ne contient plus `query` (CA12).
   - Sinon, dans un seul `setState` :
     - `searchResults` et `_searchCandidates` sont **prolongés en fin de liste** ;
     - si une pastille de type est choisie, `_filteredResults` est prolongé des titres de ce type ;
     - `_candidateKinds` n'est recalculé que si la bande de pastilles était déjà visible, ou si la liste était vide.
       Sinon, la bande apparaîtrait au-dessus de la liste et décalerait toutes les lignes.
   - Le focus ne bouge pas : aucune demande de focus, et les éléments existants gardent leur clé. Si la liste était
     vide, « Aucun résultat » laisse place aux titres et le focus reste sur le champ (CA11, CA13).
   - Quand il renvoie `true`, la session publie les nouveaux badges (y compris sur les lignes du serveur) avant le
     prochain rendu.

Aucun autre changement dans l'écran : la navigation au D-pad (CA19), Retour (CA16), le premier focus (CA13 :
`firstResultFocusNode` va sur la première ligne, quelle que soit sa source) et « Aucun résultat » (CA14) restent ceux
de l'upstream.

### 7. Journal de recette `[recherche-seerr]`

Les lignes sont écrites par `appLogger.i`, sans jamais le texte saisi (journaux exportables) :

| Ligne | Quand | Sert à |
|---|---|---|
| `[recherche-seerr] start seerr=on\|off` | début de chaque recherche | CA20 |
| `[recherche-seerr] seerr ok <ms> ms titles=<n> requests=<k\|none>` ou `seerr failed <ms> ms <type d'erreur>` | réponse d'Overseerr, mesurée depuis `start` | CA10, CA21 |
| `[recherche-seerr] server <ms> ms` | réponse du serveur, mesurée depuis `start` | CA10 |
| `[recherche-seerr] list mixed\|server-only waited=<ms> ms rows=<n> server=<a> seerr=<b> dedupLink=<x> dedupTitle=<y> hiddenAvailable=<z> badges=<k>` | à chaque liste publiée | CA1 à CA4, CA10 |
| `[recherche-seerr] late +<b> rows badges=<k> at <ms> ms applied\|stale` | ajout tardif | CA11, CA12 |

Recette de CA10 : sur 5 recherches, il faut 5 lignes `list mixed`, aucune ligne `late`, et `waited` inférieur à
2000.

### 8. Accès à Overseerr (D15)

Trois méthodes publiques courtes, qui délèguent au code privé, sans rien dupliquer :
- dans `SeerrClient` :
  `Future<(SeerrPage<SeerrMedia>, Map<String, dynamic>)> searchWithJsonForFork(String query)`. Un seul appel
  `_request('GET', '/search', …)`, avec les mêmes paramètres que `search`, analysé par `_parseMediaPage` ;
- dans `SeerrCatalogSource` : `Future<List<CatalogItem>> catalogItemsForFork(SeerrPage<SeerrMedia> page)`, qui
  appelle `_toPage(page, await _tmdbImageOrigin()).items` ;
- dans `ForkRecentRequestsRepository`, fichier du fork : `Future<List<ForkRecentRequest>?> requestsForFork()`, qui
  appelle `_currentList()` et réutilise le cache de 30 s et la mise en attente de 60 s après un échec.

## Alternatives écartées

- **Nouveau sous-type de `SearchHit`** (`SeerrSearchHit`) : `SearchHit` est `sealed`. Il faudrait modifier
  `search_hit.dart` et les `switch` exhaustifs de `search_relevance.dart`, `data_aggregation_service.dart` et
  `search_screen.dart`. C'est un diff large, et l'upstream y travaille peut-être (#2816).
- **Fusion dans `DataAggregationService.searchAcrossServers`** : ce service partagé n'a ni contexte ni accès à
  Overseerr. Il faudrait l'injecter, et l'ajout tardif (CA11) resterait un problème d'écran.
- **Copie de `SearchScreen` dans `lib/fork/`** (environ 630 lignes) : divergence silencieuse avec chaque correction
  upstream de la recherche, contraire à D2 et D3.
- **Badge par la clé `raw` (`kForkRequestBadgeRawKey`) sur les lignes du serveur** : il faudrait copier les
  `MediaItem` du serveur. Le badge suivrait l'élément vers la fiche, `updateItem` l'effacerait au retour, et un badge
  tardif obligerait à remplacer des éléments. La portée `InheritedWidget` est locale à l'écran et n'a aucun de ces
  défauts.
- **Badge dans la colonne de texte** (devant le titre ou la ligne de métadonnées) : un badge tardif pourrait ajouter
  une ligne et décaler les lignes suivantes (CA11). Sur l'affiche, la hauteur ne change jamais.
- **États des demandes par la fiche de chaque titre (`/movie/{id}`, `/tv/{id}`)** : jusqu'à 20 appels, qui passent
  par TMDB, dans un budget de 2 s. La liste des demandes de l'utilisateur, souvent déjà en cache, suffit pour ses
  propres demandes.
- **Mise en cache des résultats Overseerr** (D16) : CA21 interdit d'afficher un état ancien comme actuel, et CA17
  veut l'état frais à la recherche suivante.
- **Tout attendre sans limite** : contraire à CA10, CA11 et CA21.

## Impact

**Fichiers upstream modifiés** (5, environ 35 lignes, toutes marquées `// FORK: recherche-seerr`)
- `lib/screens/search_screen.dart` : environ 25 lignes (§6), le seul diff notable.
- `lib/widgets/media_card.dart` : 1 import et 1 ligne dans `_MediaCardList`.
- `lib/services/seerr/seerr_client.dart` : 1 méthode (environ 4 lignes).
- `lib/services/catalog/seerr_catalog_source.dart` : 1 méthode (environ 3 lignes).
- Aucun changement à `search_hit.dart`, `search_relevance.dart`, `data_aggregation_service.dart`, `main.dart`, aux
  modèles générés, ni aux traductions.

**Fichiers du fork modifiés** : `recent_request.dart` (factorisation), `recent_request_badge.dart` (extraction du
dessin), `recent_requests_repository.dart` (`requestsForFork`).

**Nouveaux fichiers**
- `lib/fork/search_seerr/` : `seerr_search_entry.dart`, `seerr_search_merge.dart`, `seerr_search_session.dart`,
  `seerr_search_badges.dart`.
- `test/fork/search_seerr/` : tests unitaires, tests d'écran, garde des crochets, fixtures JSON Overseerr et
  Jellyseerr.

**Dépendances ajoutées** : aucune.

**Risques**
- *Fusion upstream* : l'issue #2816 vise la même zone. Si Plezy livre une section Seerr, `search_screen.dart` sera en
  conflit et il faudra choisir (la spec le prévoit). La garde `test/fork/search_seerr/hooks_test.dart` signale tout
  crochet perdu.
- *Performances TV* : un `/search` Overseerr de plus par recherche lancée (le debounce de 500 ms limite le nombre),
  et une liste `/request` le plus souvent en cache. Le calcul (20 entrées, correspondance par tables) est négligeable
  sur la Fire Stick. L'attente ajoutée au pire est de 2 s, seulement quand Overseerr est lent.
- *Correspondance par titre* : deux œuvres de même titre et de même année (remake la même année) pourraient être
  fusionnées. C'est rare, et ça se voit dans le journal (`dedupTitle`).
- *Badges des lignes du serveur limités aux 20 premiers résultats d'Overseerr* : une ligne du serveur que la
  recherche Overseerr ne renvoie pas n'a pas de badge, même si Overseerr la connaît (voir les questions produit).
- *CA9 sur un serveur à une seule bibliothèque* : l'upstream (`libraryLabelFor`) n'y affiche aucun nom de
  bibliothèque. La distinction repose alors seulement sur les badges. L'utilisateur a plusieurs bibliothèques, donc
  sa recette n'est pas touchée.
- *Google Play et marque* : rien de nouveau. La saisie part vers le serveur Overseerr de l'utilisateur, comme dans
  Explorer.

## Découpage proposé (complexités)

| Tâche | Contenu | Complexité | Dépend de |
|---|---|---|---|
| T1 | Accès Overseerr (D15) : `searchWithJsonForFork`, `catalogItemsForFork`, `requestsForFork`, et tests des crochets Seerr | S | — |
| T2 | Factorisation `forkRecentRequestFromMedia` dans `recent_request.dart`, `seerr_search_entry.dart` (lecture de `/search`, association avec les demandes de l'utilisateur), fixtures Overseerr et Jellyseerr | M | T1 |
| T3 | `seerr_search_merge.dart` : correspondance par lien et par titre, règles de badge, CA3, CA4, modes `mixed` et `late`, avec une matrice de tests unitaires | M | T2 |
| T4 | `seerr_search_session.dart` : appels en parallèle, budget de 2 s, ajout tardif, jeton, annulation, journal `[recherche-seerr]`. Tests en temps simulé (`fake_async`) : avant, pendant et après le budget, erreur, sans Seerr, saisie changée | L (concurrence) | T3 |
| T5 | Badge en liste : `forkRequestBadgeOverlay` extrait, `ForkSearchBadgeScope`, `forkSearchRowBadge`, crochet dans `media_card.dart`, tests de rendu (texte entier, densités 1 et 3, pas de chevauchement avec la coche) | M | T2 |
| T6 | Crochets dans `search_screen.dart` (§6), dont `_forkAppendLateSeerr`, et garde des crochets | M | T4, T5 |
| T7 | Tests de bout en bout de l'écran : CA1, CA2, CA5, CA9, CA11 (focus inchangé), CA12 à CA14, CA16 (aller-retour sur la fiche Explorer, focus), CA18 à CA22, CA23 (Plex et Jellyfin) ; suite complète | M | T6 |

**Ajouts proposés à `docs/technique/decisions.md`** (le pilote les écrira au plan)
- **D18 — Une seule règle de badge Overseerr.** Toute surface du fork qui montre l'état Overseerr d'un titre utilise
  `forkRequestBadgeFor` et `forkRequestBadgeOverlay` (`lib/fork/recent_requests/recent_request_badge.dart`). On ne
  crée ni deuxième règle, ni deuxième dessin.
- **D19 — Décorer des cartes upstream sur un seul écran.** On passe par un `InheritedWidget` du fork posé par l'écran
  concerné, lu par un crochet « null = upstream » dans la carte. On ne marque pas les `MediaItem` du serveur (`raw`),
  pour que rien ne fuie vers les fiches et que les mises à jour tardives ne remplacent aucun élément.

**Ajouts proposés au skill `conventions-code`**
- « `SearchHit` est `sealed` : un titre qui ne vient pas d'un serveur s'affiche dans la recherche comme
  `MediaSearchHit(catalogItem.toMediaItem())`. `isCatalogItem` envoie OK vers la fiche Explorer, sans menu serveur ni
  nom de bibliothèque. »
- « Le `mediaInfo` des listes Overseerr (`/search`, `/discover/*`) n'a pas de `requests`. Les états de demande
  (en attente, refusée, échouée) viennent de `/request` ou de la fiche du titre. »

## QUESTIONS PRODUIT

1. **Badges des titres du serveur au-delà des 20 résultats d'Overseerr.** Overseerr ne renvoie que 20 titres par
   recherche. Si la recherche du serveur trouve par exemple 40 films contenant « star », seuls ceux qu'Overseerr a
   aussi renvoyés peuvent recevoir « Disponible » ou « Partiel ». Les autres n'ont pas de badge (lecture stricte de
   CA8). Options :
   - (a) garder ce fonctionnement, conforme à CA8 ;
   - (b) mettre « Disponible » sur **tous** les films et séries du serveur, et « Partiel » quand Overseerr le dit (cela
     change CA8 : même sans réponse d'Overseerr, les titres du serveur auraient « Disponible ») ;
   - (c) demander une 2e page à Overseerr pour les badges seulement (attente plus longue, sans garantie).

   Avis technique : (a) ou (b) ; (c) n'apporte pas grand-chose.
2. **« Supprimé » et « Bloqué » sur un titre absent du serveur.** La règle validée de « Demandes récentes » les
   produit (titre retiré du serveur, ou titre sur liste noire de Jellyseerr). CA6 ne cite que Demandé, En attente,
   En cours, Refusé et Échec. Faut-il les garder, comme dans « Demandes récentes » (mon avis : oui, même règle
   partout), ou ne mettre aucun badge dans ces deux cas ?
3. **Pastilles après un ajout tardif (CA11).** Si les pastilles n'étaient pas affichées (une seule sorte de résultat)
   et que des titres d'Overseerr arrivent en retard, faire apparaître la bande de pastilles décalerait toute la liste
   vers le bas. Je propose de ne pas l'afficher dans ce cas : les titres ajoutés restent dans « Tous », et les
   pastilles réapparaissent normalement à la recherche suivante. Est-ce acceptable ?
4. **Demandes des autres membres du foyer.** Overseerr ne donne, dans la recherche, que l'état global du titre. Un
   titre demandé par un autre utilisateur apparaîtra donc « Demandé » ou « En cours ». En revanche, « En attente »,
   « Refusé » et « Échec » n'apparaîtront que pour les demandes de l'utilisateur lui-même (comme dans « Demandes
   récentes »). À confirmer.
5. **(Faible) Serveur à une seule bibliothèque.** L'upstream n'y affiche pas le nom de la bibliothèque. CA9 n'y est
   donc tenu que par les badges. Je propose de ne rien changer (ce n'est pas le cas de l'utilisateur). À confirmer.
