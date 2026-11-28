# Proposition app — demande-saisons-manquantes

## Compréhension de la spec

Sur la fiche serveur (Plex ou Jellyfin) d'une **série**, on ajoute en dernière position de la rangée de boutons un
bouton « Demander ». Il apparaît seulement quand Overseerr/Jellyseerr indique au moins une saison demandable. Il ouvre
**telle quelle** la fenêtre de demande d'Explorer (`showSeerrRequestSheet`). Après la demande, « Demandes récentes »
montre la série en tête.

CA de mon périmètre : CA1, CA1b, CA2, CA3 (ni décalage ni vol de focus), CA4 et CA5 (même fenêtre, rien à
réécrire), CA6 et CA11 (retour du focus), CA7, CA8 (rafraîchir la rangée), CA9 et CA10 (échec silencieux, aucun
délai), CA12 (Plex, Jellyfin, Overseerr, Jellyseerr) et CA13 (textes déjà traduits).

## Existant

- **Fenêtre de demande** : `lib/widgets/seerr_request_sheet.dart`, avec `showSeerrRequestSheet(context, source:, kind:,
  tmdbId:, title:)`. Elle charge elle-même `getPublicSettings`, `getTv(tmdbId)` et les Sonarr (options avancées), écarte
  la saison 0 et les saisons sans épisode, bloque les saisons disponibles, partielles, demandées, en cours ou bloquées
  (`_seasonBlockedLabel`, `_blockedLabel`), envoie la demande, se ferme avec `closeAdaptive(context)` et affiche
  `t.seerr.requestSubmitted`. Elle **ne renvoie rien à l'appelant** : en cas de succès comme d'annulation, elle se
  ferme avec `null`. Le seul résultat est `permissionRevoked`.
- **Appel dans Explorer** : `lib/screens/catalog_item_detail_screen.dart`, autour de la ligne 1527 (`FocusableAction`
  `debugLabel: 'catalog_request'`, icône `Symbols.download_rounded`, info-bulle `t.seerr.request`). La source vient de
  `context.read<CatalogSourcesProvider>().seerrSource`, sous condition de `seerr.canRequest(kind)`.
- **Source et client** : `SeerrCatalogSource` (`canRequest`, `resolveItemIds`, qui exige `external.tmdb`) et
  `SeerrClient.getTv(tmdbId)` (`SeerrDetails` : `seasons`, `mediaInfo.seasons`, `mediaInfo.requests`). Le décodage des
  codes Overseerr ↔ Jellyseerr est fait par `SeerrMediaStatus.resolve(code, product)`.
- **Identifiants côté serveur** : `MediaServerClient.fetchExternalIds(itemId)` donne `ExternalIds` (`tmdb`, `tvdb`,
  `imdb`). Plex : `/library/metadata/<id>?includeGuids=1`. Jellyfin : `ProviderIds`. La fiche s'en sert déjà pour la
  liste de suivi (`_resolveWatchlistIds`, `CatalogSourcesProvider.watchlistCandidatesFor`), mais seulement pour les
  sources qui ont une liste de suivi (`supportsWatchlist`), ce qui exclut Seerr.
- **Rangée de boutons de la fiche** : `lib/screens/media_detail/action_buttons.dart` (fichier `part of`
  `media_detail_screen.dart`), `_buildAvailableActionButtons`. La liste `allActions` (play, version, bande-annonce,
  aléatoire, téléchargement, vu, suivi, ⋮) a un `debugLabel` sur chaque action. Sur TV, toutes les actions sont
  affichées ; ailleurs, `compactActionsFor(maxWidth)` réduit la rangée. Une `FocusableActionBar` (simple `Row`)
  reconnaît chaque action à son `debugLabel` dans `_rebindNodes`. L'upstream ajoute déjà `?watchlistAction` en
  asynchrone au milieu de la rangée sans perdre le focus. Le style des boutons vient de la fonction locale
  `iconActionButton(state, icon:, onPressed:, tooltip:)`. La fiche est sous un `OverlaySheetHost` (lignes 3522 et 3867
  de `media_detail_screen.dart`).
- **Demandes récentes** : `lib/fork/recent_requests/recent_requests_repository.dart`. Pour chaque `SeerrClient`, la
  liste `GET /request?sort=added` est gardée 30 s en cache (`_list`, `_listAt`, `_listLoad` : `FutureCoalescer`, qui a
  un `reset()`). `parseRecentRequests` place le titre le plus récent en tête. Au retour sur la bibliothèque, la rangée
  redevient visible (`TickerMode`) et `ForkRecentRequestsShelf._onVisibilityChanged` appelle `_load()`.
- **Modèle de bouton du fork** : `lib/fork/update/fork_update_action.dart` (une fonction renvoie une `FocusableAction`
  et lit un `ChangeNotifier` par `context.watch<T?>()`) et le provider déclaré dans `lib/main.dart` (D13).
- **Textes** : `t.seerr.request` (« Demander » / « Request ») et `t.seerr.requestSubmitted` existent déjà dans toutes
  les langues. **Aucune nouvelle clé** n'est nécessaire (CA13).

## Approche proposée

Une fonctionnalité du fork dans `lib/fork/season_requests/` (D13), plus **5 lignes upstream** réparties dans 3 fichiers.

### 1. Retrouver la série dans Overseerr (CA10, CA12)

`client.fetchExternalIds(metadata.id)`, appelé sur le client serveur de la fiche (`_getMediaClientForMetadata`), suit
le même chemin pour Plex et Jellyfin. Si `tmdb` est absent, pas de bouton : Overseerr identifie les séries par TMDB, et
la fenêtre et `createRequest` attendent un `tmdbId`. Les identifiants sont gardés en mémoire pour la session, par
`serverId/itemId` (ils ne changent pas). On ne fait pas de conversion TVDB → TMDB (cf. questions).

### 2. Charger l'état des saisons sans ralentir la fiche (CA3, CA9)

`ForkSeasonRequestController` (un `ChangeNotifier` singleton) est exposé par **une ligne** du `MultiProvider` de
`main.dart`, comme `ForkUpdateController`. La fiche le lit avec `context.watch<ForkSeasonRequestController?>()`. S'il
est absent (tests upstream), le bouton n'existe pas.

- **État par visite** : un `Expando<_Visit>` attaché à l'objet `State` de la fiche, passé par l'appel upstream. Il vit
  et disparaît avec l'écran. Deux fiches de la même série empilées restent indépendantes. Une nouvelle ouverture de la
  fiche réévalue l'état.
- **Chargement** : il démarre au premier `build` éligible (comme `ensureChecked()`), seulement si tout est vrai : en
  ligne (`!widget.isOffline`), `metadata.isShow`, Seerr connecté et `source.canRequest(MediaKind.show)`. Sinon, aucun
  appel réseau. Dans l'ordre : `fetchExternalIds` (délai 2,5 s), puis `getTv(tmdbId)` (délai 8 s), comme les délais de
  `recent_requests_repository.dart`. Rien n'est attendu par la fiche. Une erreur ou un délai dépassé donne « pas de
  bouton », écrit en `appLogger.d`, sans message (CA9). `notifyListeners()` n'est appelé qu'après un `await`, jamais
  pendant un `build`.
- **Règle d'affichage** (CA1, CA1b, CA5) : la fonction pure `forkHasRequestableSeason(SeerrDetails tv, SeerrProduct
  product)` dans `season_request_availability.dart` reprend exactement la règle de la fenêtre en version non 4K. Elle
  garde les saisons `seasonNumber > 0` avec `episodeCount > 0`, puis elles ne doivent être ni disponibles, ni partielles,
  ni en cours, ni bloquées, ni couvertes par une demande `pending`/`approved`. Une demande `failed` ne bloque pas.
  **Écart assumé avec D15** (ne pas dupliquer) : la règle vit dans des méthodes privées d'un `State` upstream. L'exposer
  obligerait à déplacer environ 40 lignes de `seerr_request_sheet.dart`, un fichier très actif upstream. On la duplique
  donc, mais un **test de parité** `test/fork/season_requests/parity_test.dart` empêche qu'elle diverge en silence. Il
  ouvre le vrai `SeerrRequestSheet`, avec le même `MockClient` que `test/widgets/seerr_request_sheet_test.dart`, sur une
  série de cas (Overseerr et Jellyseerr, codes 6 et 7, demande échouée, saison partielle, saison 0). Il vérifie que
  « au moins une case cochable » égale `forkHasRequestableSeason`. Si l'upstream change sa règle, ce test échoue.
- **Le bouton reste affiché pendant la visite** une fois apparu, même après une demande qui ne laisse plus rien à
  demander. CA6 (le focus revient sur « Demander ») et CA7 (on rouvre la fenêtre et on voit « Demandé ») l'exigent. La
  fenêtre gère d'elle-même le cas « rien à demander » (`_nothingToRequest` désactive Valider). À la prochaine ouverture
  de la fiche, CA1b s'applique (cf. questions).

### 3. Insertion du bouton en dernier, sans décalage ni perte de focus (CA1, CA3, CA11)

`forkSeasonRequestAction(context, metadata, visit: this, client: …, offline: widget.isOffline, button:
iconActionButton)` (dans `season_request_action.dart`) renvoie `null`, ou une `FocusableAction(debugLabel:
'fork_season_request', …)` construite avec le **même** `iconActionButton` (même style et même focus que les voisins),
l'icône `Symbols.download_rounded` et l'info-bulle `t.seerr.request`, comme dans Explorer.

- On l'ajoute **après `?moreActionsAction`**, c'est-à-dire en dernier. La `Row` est alignée à gauche : rien ne bouge à
  sa gauche. Toutes les actions ont un `debugLabel`, donc `_rebindNodes` garde le focus en place quand l'action arrive
  (l'upstream fait déjà la même chose avec `?watchlistAction`). Je **ne mets pas** d'emplacement vide en attendant :
  hors TV, `estimatedRowWidth` compterait sa largeur et ferait passer la rangée en mode compact plus tôt.
- **Seulement s'il rentre** : le bouton est ajouté dans le `LayoutBuilder` de la rangée si
  `estimatedRowWidth([...actions, fork]) <= maxWidth`, y compris sur TV. La `Row` ne défile pas : sur la colonne de 60 %
  de la TV, un 8e bouton avec un long libellé « Reprendre S10 E12 » pourrait déborder. Ainsi, son arrivée ne fait
  jamais basculer la rangée en mode compact et ne cache jamais un bouton déjà affiché (CA3).
- **Retour du focus** (CA6, CA11) : `onPressed` note `FocusManager.instance.primaryFocus` (le nœud du bouton, puisque
  OK vient d'y être pressé), attend `showSeerrRequestSheet(context, source:, kind: MediaKind.show, tmdbId:, title:
  metadata.title)`, puis, en mode clavier/D-pad et si le nœud est toujours attaché, lui redonne le focus dans le frame
  suivant. Sans cela, on dépendrait de l'historique du `FocusScope` de `OverlaySheetHost`, qui ne restaure rien
  explicitement.

### 4. Réutiliser la fenêtre d'Explorer sans la dupliquer (CA4, CA5, CA7)

On appelle `showSeerrRequestSheet` avec le `context` de la rangée (sous l'`OverlaySheetHost` de la fiche) et la source
lue **au moment de l'appui** (`seerrSource` vivant et `canRequest`, comme le getter `_requestSource` d'Explorer). Si la
source a changé ou disparu, rien ne s'ouvre et le bouton est retiré. Il n'y a **aucune modification** de
`seerr_request_sheet.dart` : la 4K, les options avancées, les droits et le message de confirmation sont exactement ceux
d'Explorer.

### 5. « Demandes récentes » à jour, série en tête (CA8)

La fenêtre ne signale pas le succès. Plutôt que de changer sa signature upstream, on appelle, **à chaque fermeture**,
une nouvelle méthode du fork `ForkRecentRequestsRepository.of(client).invalidateList()` (dans le fichier du fork
`recent_requests_repository.dart`). Elle remet `_listAt` à `null`, appelle `_listLoad.reset()` et incrémente un
compteur. Si une liste chargée avant la demande arrive en retard, ce compteur l'empêche de passer pour fraîche. Au
retour sur la bibliothèque, `_onVisibilityChanged` → `_load()` → `GET /request?sort=added` place la série en tête. Le
badge vient du `media` de la liste (« Partiel » prioritaire, règles existantes). Après une annulation, la seule
conséquence est une requête de liste en plus au retour. `_lastRowByLibrary` est conservé : l'ancienne rangée reste
affichée jusqu'à l'arrivée de la nouvelle, sans trou (règle de `demandes-recentes-sans-saut`).

## Alternatives écartées

- **Faire renvoyer `bool` à `showSeerrRequestSheet`** pour connaître le succès : il faudrait changer la signature et
  `_submit` d'un fichier upstream très actif. On n'y gagne qu'une requête de liste évitée après une annulation.
- **Exposer la règle de la fenêtre par une méthode `ForFork`** (D15 à la lettre) : la règle est faite de méthodes
  d'instance d'un `State` privé (`_mediaInfo`, `_is4k`, `_product`). Il faudrait un refactoring d'environ 40 lignes dans
  l'upstream, au lieu d'une copie surveillée par un test de parité.
- **Ajouter Seerr à `watchlistCandidatesFor`** pour partager le cache des identifiants : il faudrait modifier
  `CatalogSourcesProvider` (upstream) et détourner une API pensée pour la liste de suivi. Un `fetchExternalIds` de plus,
  seulement pour les séries quand Seerr est connecté, coûte peu.
- **Emplacement fixe vide** (convention `FocusableActionBar` de `conventions-code`) : inutile ici puisque toutes les
  actions voisines ont un `debugLabel`, et nuisible hors TV (largeur estimée, cf. §3).
- **Reconstruire par `(context as Element).markNeedsBuild()`** au lieu d'un provider : on éviterait la ligne dans
  `main.dart`, mais c'est fragile et inhabituel dans le dépôt. D13 prévoit le provider.
- **Bouton toujours visible avec l'état chargé à l'ouverture de la fenêtre** : contraire à CA1b.

## Impact

- **Fichiers upstream modifiés** (lignes marquées `// FORK: demande-saisons-manquantes`) :
  - `lib/screens/media_detail_screen.dart` : 1 import (les `part` n'ont pas d'import propre) ;
  - `lib/screens/media_detail/action_buttons.dart` : 1 ligne qui construit `forkRequest` avant le `LayoutBuilder`, et
    l'expression `final actions = …` passée dans `forkWithSeasonRequest(…, forkRequest, fits: …)` (2 lignes) ;
  - `lib/main.dart` : 1 import et 1 `ChangeNotifierProvider.value` (3 lignes, juste après celle de
    `bouton-mise-a-jour`).
- **Nouveaux fichiers** : `lib/fork/season_requests/season_request_availability.dart` (règle pure),
  `season_request_controller.dart` (état par visite, chargements, délais), `season_request_action.dart` (action, ouverture
  de la fenêtre, focus, invalidation), dans `lib/fork/season_requests/`. Tests dans `test/fork/season_requests/` :
  `availability_test.dart`, `parity_test.dart` (vraie fenêtre), `controller_test.dart` (délais, échecs silencieux, hors
  ligne, film, Seerr absent), `detail_hook_test.dart` (sur la base de `test/screens/media_detail_screen_test.dart` :
  bouton en dernier, focus non déplacé quand il arrive, retour du focus après Retour et après une demande, Plex et
  Jellyfin) et `hooks_test.dart` (lignes `FORK:` présentes, comme `test/fork/recent_requests/hooks_test.dart`).
  Fichier du fork modifié : `recent_requests_repository.dart` (+ `invalidateList()`, testée dans
  `recent_requests_repository_test.dart`).
- **Dépendances** : aucune. **Traductions** : aucune nouvelle clé.
- **Risques** :
  - Google Play : aucune donnée nouvelle, on appelle le serveur Overseerr de l'utilisateur comme Explorer. Marque :
    rien.
  - Performances TV : 2 requêtes après l'affichage de la fiche, jamais attendues. Elles ne partent que pour une série,
    quand Seerr est connecté et en ligne. Le seul coût est une reconstruction de la rangée à l'arrivée du résultat.
  - Rangée trop pleine sur TV : le bouton peut ne pas apparaître (règle « seulement s'il rentre »). À mesurer sur la
    Fire Stick avec une série qui a bande-annonce, liste de suivi et long libellé de reprise.
  - Fusion : `action_buttons.dart` évolue souvent upstream (#1881, compactage). Le conflit se limite à 3 lignes marquées
    et `hooks_test.dart` signale tout crochet perdu. L'issue upstream #2266 couvre le même besoin : si elle est livrée,
    on retire `lib/fork/season_requests/` et les 5 lignes.
  - Règle dupliquée : couverte par le test de parité. Si l'upstream renomme les éléments testés de la fenêtre (cases à
    cocher), c'est le test qu'il faut adapter, pas le code.
  - Réordonnancement de « Demandes récentes » au retour, alors que le focus est peut-être dans cette rangée (si la fiche
    a été ouverte depuis là) : la série passe en tête et l'élément sous le focus change. C'est le comportement
    existant de tout rafraîchissement de la rangée, à vérifier sur TV.

## Ajouts proposés au skill `conventions-code`

- `showSeerrRequestSheet` ne signale pas le succès (`null` en cas de succès comme d'annulation) : l'appelant qui doit
  réagir à une demande rafraîchit à chaque fermeture.
- Préciser la convention `FocusableActionBar` : l'emplacement fixe vide n'est nécessaire que si une action de la
  rangée n'a pas de `debugLabel` ni de `focusNode`. Sur la fiche média, où toutes en ont, une action ajoutée **en fin**
  de liste ne déplace pas le focus.

## QUESTIONS PRODUIT

1. **Après une demande qui ne laisse plus rien à demander**, CA1b voudrait que le bouton disparaisse, alors que CA6 (le
   focus revient sur « Demander ») et CA7 (on rouvre la fenêtre) supposent qu'il reste. Je propose qu'il reste jusqu'à
   la fermeture de la fiche et soit réévalué à la prochaine ouverture. D'accord ?
2. **4K** : je n'affiche le bouton que s'il reste une saison demandable **en qualité normale**. Une série complète en
   HD mais pas en 4K (compte autorisé à la 4K) n'aurait donc pas de bouton. Est-ce voulu ?
3. **Rangée pleine** : si le bouton ne tient pas dans la rangée (TV avec beaucoup de boutons, ou écran étroit hors TV),
   il n'apparaît pas, pour ne jamais décaler ni masquer les autres boutons (CA3). Acceptable, ou faut-il une entrée
   « Demander » dans le menu ⋮ en secours ?
4. **Séries sans identifiant TMDB** (bibliothèques Plex anciennes sur l'agent TheTVDB) : pas de bouton (CA10). Faut-il
   noter au backlog une conversion TVDB → TMDB ?
