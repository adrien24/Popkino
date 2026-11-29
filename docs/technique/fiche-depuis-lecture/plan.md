# Plan technique — fiche-depuis-lecture

Spec : docs/produit/specs/fiche-depuis-lecture.md
Statut : approuvé       Pilote : architecte-app

Sources : `proposition-app.md`, `proposition-plateforme.md`, `debat.md` (tour 1, aucun bloquant) et les décisions du
PO dans la spec. Celles-ci fixent :
- le libellé, visible au focus seulement ;
- la bande-annonce lancée depuis une fiche Explorer : le bouton ramène à cette fiche ;
- le bonus lancé ailleurs que depuis sa fiche : pas de bouton ;
- le focus sur la carte de l'épisode dans sa saison (CA2), sur « Reprendre » pour un film (CA2b) ;
- le délai de 3 s, compté sans l'écran noir HDMI ;
- environ 10 s de position perdue acceptée si le réseau coupe.

Plex et Jellyfin sont couverts par les mêmes champs neutres (`MediaItem`). Jellyfin n'est vérifié que par les tests
(CA7). Recette **uniquement sur la Fire TV Stick** (192.168.1.173, `armeabi-v7a`).

## Décisions

1. **Code du fork dans `lib/fork/player_details/`** (D13), tests dans `test/fork/player_details/`. Upstream :
   8 fichiers, environ 35 lignes, toutes marquées `// FORK: fiche-depuis-lecture` :
   - `parts/build.dart` : liaison et closure de sortie ;
   - `video_player_screen.dart` : 1 import, pour son `part` `build.dart` ;
   - `track_chapter_controls.dart` : le bouton ;
   - `desktop_video_controls.dart` : 8 → 9 nœuds de focus ;
   - `video_player_navigation.dart` : attente du lecteur couvert ;
   - `profile_session_screen.dart` : observateur de pile ;
   - `media_detail_screen.dart` et `catalog_item_detail_screen.dart` : marquage de la route.

   Aucun Kotlin, aucun manifeste, aucun `--dart-define`. Le code est le même pour tous les canaux (D7).
2. **Le lecteur publie ses données par un `Expando` indexé par l'objet `Player`**, rempli juste avant `return Video(`.
   Cela évite de réindenter les 60 lignes de `PlexVideoControls(...)` et d'ajouter un paramètre à `PlexVideoControls`
   ou à `TrackControlsState`. Sans liaison, il n'y a pas de bouton : les tests et écrans upstream sont inchangés
   (D11).
3. **Sortie = celle de Retour, avec arrêt complet** : `_exitPlayerRoute(navigateHome: false, stop: true)`, appelée et
   non recopiée. Elle est précédée des gardes de `_handleBackButton` (`_routeExitOperation`, `_isHandlingBack`,
   `_showStillWatchingPrompt`). `stop: true` libère le cache et les décodeurs mpv avant le retrait de la route. Le
   rapport d'arrêt part comme avec Retour (CA3). On n'attend ni sa livraison ni la destruction native.
4. **Ouvrir la fiche dans le même tour d'événements que la sortie acceptée.** Le lecteur couvert est retiré par le
   chemin upstream #2290 (`_removePlayerRoute` → `removeRoute`) en 1 s au plus. On ne repasse donc ni par l'écran de
   départ ni par son rafraîchissement (`onRefresh`). Le repli « retirer puis ouvrir » est une constante
   (`kForkDetailsOpenAfterExit = false`), activée seulement si la recette mémoire le demande.
5. **Désarmer l'auto-PiP natif dès la sortie acceptée** (`PipService.setAutoPipReady(ready: false)` dans la closure).
   Sinon, le drapeau natif reste armé jusqu'au `dispose`, au plus 1 s, et Accueil pendant ce temps mettrait la
   **fiche** en PiP. L'appel est idempotent : `dispose` le refait. Il ne sert que sur **téléphone** : sur TV, le
   PiP est exclu par `PlezyActivity.kt:152`. Il reste dans la closure, car c'est le même code pour toutes les
   plateformes.
6. **Pile connue par un `NavigatorObserver` du fork** (`ForkRouteHistory`, décision durable D17), branché sur le
   `Navigator` de profil.
   Les routes de fiche sont marquées par un `Expando<ForkDetailTag>` (fiche serveur et fiche Explorer). Flutter ne
   donne aucun accès public à la pile.
7. **Cible** :
   - **Épisode / film** : `mediaDetailNavigationTargetFor` (le même chemin qu'« Aller à la série »), poussée par
     `mediaDetailRoute(...)`, avec `isOffline` du lecteur (CA5d). Si la fiche juste sous le lecteur est la même
     (`globalKey` et `isOffline`), elle est retirée : au plus une fiche par titre (CA4), et la saison de l'épisode
     **en cours** est au focus même après un enchaînement (CA2).
   - **Clip** : bouton seulement si la route juste sous le lecteur est une fiche marquée. L'action est alors la
     **sortie seule** : elle ramène à cette fiche, avec son focus (CA5c). Le `parentId` d'un clip n'est jamais lu.
8. **« Reprendre » appuyé pendant que le lecteur couvert se retire : on attend, on ne rejoue pas.** Dans
   `navigateToVideoPlayer`, avant la garde « même lecteur déjà actif », un crochet attend, seulement si le fork a
   laissé un lecteur sous une fiche sur ce navigateur, que cette garde se libère. L'attente est vérifiée toutes les
   50 ms, avec un plafond de 1,5 s. Le lecteur s'ouvre donc, au pire 1,5 s plus tard, au lieu d'un appui perdu. La
   garde `_inFlightLaunches` déjà tenue pendant l'attente écarte les appuis répétés. Un rejeu aurait demandé
   d'intercepter l'abandon et de relancer avec les mêmes paramètres, ce qui est plus fragile.
9. **Bouton** : il est inséré en tête du groupe (avant Réglages). Il porte l'icône `Symbols.info_rounded`. Le
   libellé n'apparaît qu'au focus (pilule `VideoControlButton(label:)` dans `ConstrainedBox(maxWidth: 240)`). Sur
   téléphone, c'est l'icône avec un `tooltip`. Le bouton est **absent**, et non réservé, dans ces cas :
   - le direct ;
   - une séance Regarder ensemble (`WatchTogetherProvider?.isInSession`) ;
   - un lecteur premier écran (`!Navigator.canPop()`) ;
   - aucune cible.

   Les nœuds de `TrackChapterControls` sont fixés par index : un emplacement vide laisserait un nœud détaché, et
   Gauche depuis Réglages bloquerait. Je corrige donc ce que j'avais écrit au débat. Ces conditions ne changent pas
   pendant un même élément, sauf si une séance commence en cours de lecture.
10. **Mesure de CA2** : `Stopwatch` démarré au OK. Le journal `[fiche-depuis-lecture] ready <ms>` est écrit au
    premier focus primaire posé dans la route de la fiche (plafond 10 s). Le focus peut précéder les saisons : la
    capture prise à OK + 3 s fait foi.

## Tâches

### T1 — Pile de navigation et cible (fork, logique pure)
- Complexité : M
- Dépend de : —
- Fichiers :
  - créer `lib/fork/player_details/route_history.dart` ;
  - créer `lib/fork/player_details/player_details_target.dart` ;
  - créer `test/fork/player_details/route_history_test.dart` ;
  - créer `test/fork/player_details/target_test.dart`.
- À faire :
  - **`route_history.dart`** :
    - `class ForkRouteHistory extends NavigatorObserver` tient une `List<Route<dynamic>>` à jour :
      - `didPush` ajoute en fin ;
      - `didPop` et `didRemove` retirent la route ;
      - `didReplace(newRoute, oldRoute)` remplace à la même position ;
      - `didPush` enregistre aussi `this` dans un `static final Expando<ForkRouteHistory> _byNavigator`, sous la clé
        `navigator`.
    - Les routes retirées déclenchent un `ValueNotifier<int>`, ou des rappels `onRouteGone(Route)`, utilisés par T4.
    - API : `static ForkRouteHistory? of(NavigatorState navigator)`, `Route<dynamic>? routeBelow(Route<dynamic> route)`
      (`null` si la route est inconnue ou première), `bool contains(Route<dynamic>)`, et
      `void addRouteGoneListener(void Function(Route<dynamic>) cb)` / `remove…`.
    - `@immutable class ForkDetailTag { final String key; final MediaKind kind; final bool isOffline; final bool
      isCatalog; }`. `key` vaut `metadata.globalKey` pour une fiche serveur ; pour une fiche Explorer, c'est la
      chaîne `'catalog:'` suivie de `item.ids` sérialisé (seule l'identité compte).
    - `static final Expando<ForkDetailTag> _tags`, avec
      `void forkTagDetailRoute(Route<dynamic>? route, ForkDetailTag tag)` (sans effet si `route == null`) et
      `ForkDetailTag? forkDetailTagOf(Route<dynamic>? route)`.
    - Commentaires en anglais.
  - **`player_details_target.dart`** :
    - `enum ForkDetailsLabel { show, movie }`.
    - `sealed class ForkDetailsTarget`, avec deux cas :
      - `ForkOpenDetail(MediaDetailNavigationTarget target, ForkDetailsLabel label)` ;
      - `ForkReturnToDetail(ForkDetailsLabel label)`.
    - Fonction pure `ForkDetailsTarget? forkPlayerDetailsTarget(MediaItem item, {required bool isLive,
      ForkDetailTag? detailBelow})`, qui renvoie :
      - `null` si `isLive`, si `item.serverId == null` ou si `item.isCatalogItem` ;
      - pour un épisode avec `grandparentId` : `ForkOpenDetail(mediaDetailNavigationTargetFor(item), show)` ;
      - pour un épisode avec seulement `parentId` : la même chose (fiche de saison), label `show` ;
      - pour un épisode sans les deux : `null` ;
      - pour un film : `ForkOpenDetail(mediaDetailNavigationTargetFor(item), movie)` ;
      - pour un clip : `detailBelow == null ? null : ForkReturnToDetail(label)`, avec `label = show` si
        `detailBelow.kind` vaut `show` ou `season`, sinon `movie` ;
      - pour tout autre type : `null`.
    - `bool forkIsSameDetail(ForkDetailTag? tag, MediaDetailNavigationTarget target, {required bool isOffline})` :
      `!tag.isCatalog`, `tag.key == target.metadata.globalKey` et `tag.isOffline == isOffline`.
- Tests :
  - `target_test.dart` :
    - épisode Plex (`MediaItem.plex`) et Jellyfin (`MediaItem.jellyfin`), avec `grandparentId` et `parentId` :
      cible série, `initialSeasonId` et `initialEpisodeId` ;
    - épisode avec saison seule ; épisode orphelin → `null` ;
    - film Plex et Jellyfin ;
    - clip avec fiche serveur `show` dessous, avec fiche Explorer `movie` dessous, et sans fiche → `null` ;
    - `isLive` ; `serverId == null` ; élément catalogue ;
    - `forkIsSameDetail` : même clé, clé différente, `isOffline` différent, fiche catalogue.
  - `route_history_test.dart` : un `Navigator` réel en test de widget avec l'observateur. On y vérifie push, pop,
    `removeRoute`, `pushReplacement`, `routeBelow`, `of(navigator)`, l'écouteur de route retirée, et les marques
    (`forkTagDetailRoute` / `forkDetailTagOf`).
- Critères d'acceptation couverts : CA2, CA2b, CA4, CA5, CA5b, CA5c, CA5d, CA5e (direct), CA7.

### T2 — Crochets de pile et de marquage (upstream)
- Complexité : S
- Dépend de : T1
- Fichiers à modifier :
  - `lib/navigation/profile_session_screen.dart` ;
  - `lib/screens/media_detail_screen.dart` ;
  - `lib/screens/catalog_item_detail_screen.dart`.
- À faire (chaque ligne finit par `// FORK: fiche-depuis-lecture`) :
  - `profile_session_screen.dart` :
    - 1 import ;
    - dans `_ProfileSessionNavigatorState`, après `final _settingsRouteTracker = …`, le champ
      `final _forkRouteHistory = ForkRouteHistory();` ;
    - dans la liste `observers:` du `Navigator`, l'entrée `_forkRouteHistory,` après `_settingsRouteTracker,`.
  - `media_detail_screen.dart` :
    - 1 import ;
    - dans `didChangeDependencies`, juste après `final route = ModalRoute.of(context);`, la ligne
      `forkTagDetailRoute(route, ForkDetailTag(key: widget.metadata.globalKey, kind: widget.metadata.kind,
      isOffline: widget.isOffline, isCatalog: false));`, sur une ligne logique, que `dart format` peut couper.
  - `catalog_item_detail_screen.dart` :
    - 1 import ;
    - dans le `addPostFrameCallback` de `initState`, après `if (mounted) …requestFocusOnFirst();`, la ligne
      `if (mounted) forkTagDetailRoute(ModalRoute.of(context), ForkDetailTag.catalog(widget.item));`. Ajouter ce
      constructeur nommé à `ForkDetailTag` dans T1, s'il n'y est pas.
  - Commentaire de `mediaDetailRoute` (« the video player route … never sits below a detail route ») : ajouter
    dessous une ligne `// FORK: fiche-depuis-lecture — except ≤ 1.5 s while a stopped player retires under it`.
- Tests : `test/navigation/profile_session_screen_test.dart`, `test/screens/media_detail_screen_test.dart` et les
  tests de `catalog_item_detail_screen` existants restent verts (`scripts/run_tests.sh` sur ces fichiers).
- Critères d'acceptation couverts : CA4, CA5c (fiche Explorer).

### T3 — Traductions
- Complexité : S
- Dépend de : —
- Fichiers :
  - modifier `lib/fork/i18n/fr.json` et `lib/fork/i18n/en.json` ;
  - régénérer `lib/i18n/*.i18n.json` et `lib/i18n/strings*.g.dart`.
- À faire :
  - Sous `fork`, ajouter `playerDetails`, dans le même ordre de clés en fr et en :
    - fr : `{"show": "Fiche de la série", "movie": "Fiche du film"}` ;
    - en : `{"show": "Series details", "movie": "Movie details"}`.
  - Puis, dans l'ordre (D6) : `python3 scripts/fork/rebrand_i18n.py` → `scripts/codegen.sh` →
    `python3 scripts/checks/clean_translations.py --check --strict`.
- Tests : `scripts/codegen.sh --check` ; `test/fork/i18n_branding_test.dart` reste vert.
- Critères d'acceptation couverts : CA1 (libellés), CA8.

### T4 — Liaison lecteur, ouverture de la fiche, attente du lecteur couvert
- Complexité : L (sortie du lecteur, concurrence avec un nouveau lancement, PiP)
- Dépend de : T1
- Fichiers :
  - créer `lib/fork/player_details/player_details_binding.dart` ;
  - créer `lib/fork/player_details/player_details_navigation.dart` ;
  - modifier `lib/screens/video_player/parts/build.dart` ;
  - modifier `lib/screens/video_player_screen.dart` (1 import seulement) ;
  - modifier `lib/utils/video_player_navigation.dart` ;
  - créer `test/fork/player_details/navigation_test.dart` ;
  - créer `test/fork/player_details/covered_player_test.dart`.
- À faire :
  - **`player_details_binding.dart`** :
    - `@immutable class ForkPlayerDetails { final MediaItem metadata; final bool isLive; final bool isOffline; final
      Future<void>? Function() beginExit; }` : `beginExit` renvoie `null` si la sortie est refusée ;
    - `static final Expando<ForkPlayerDetails> _byPlayer`, avec `static void bind(Player player, ForkPlayerDetails
      d)` et `static ForkPlayerDetails? of(Player player)`.
  - **`player_details_navigation.dart`** :
    - `const bool kForkDetailsOpenAfterExit = false;` : le repli de la décision 4, avec un commentaire qui renvoie à
      la recette mémoire.
    - `Future<void> openForkPlayerDetails(BuildContext context, ForkPlayerDetails details, ForkDetailsTarget
      target)`, en séquence :
      1. `final sw = Stopwatch()..start();` puis `appLogger.i('[fiche-depuis-lecture] ok')`.
      2. Récupérer `navigator = Navigator.of(context)`, `playerRoute = ModalRoute.of(context)`,
         `history = ForkRouteHistory.of(navigator)`, `below = history?.routeBelow(playerRoute)` et
         `belowTag = forkDetailTagOf(below)`.
      3. `final exit = details.beginExit(); if (exit == null) return;`
      4. Si la cible est `ForkReturnToDetail` : `return`. La sortie suffit, elle ramène à la fiche du dessous.
      5. Si `kForkDetailsOpenAfterExit` : `await exit; if (!navigator.mounted) return;`.
      6. Sinon, `_markCoveredPlayer(navigator, playerRoute, history)` enregistre que le fork laisse un lecteur sous
         une fiche sur ce navigateur. Il est effacé quand `history` signale le retrait de `playerRoute`, ou après
         1,5 s.
      7. `final route = mediaDetailRoute(metadata: t.metadata, isOffline: details.isOffline, initialSeasonIndex: …,
         initialSeasonId: …, initialEpisodeId: …); unawaited(navigator.push(route));`.
      8. `if (below != null && below.isActive && forkIsSameDetail(belowTag, t, isOffline: details.isOffline))
         navigator.removeRoute(below);`.
      9. `_logWhenReady(route, sw)` : un écouteur `FocusManager.instance.addListener` écrit
         `appLogger.i('[fiche-depuis-lecture] ready ${sw.elapsedMilliseconds} ms')` au premier `primaryFocus` dont
         `ModalRoute.of(primaryFocus.context!) == route`. Il se retire alors, ou après 10 s.
    - `Future<void>? forkCoveredPlayerRetirement(NavigatorState navigator, bool Function() stillActive)` : renvoie
      `null` si rien n'est marqué pour ce navigateur, ou si `!stillActive()`. Sinon, il renvoie un `Future` qui
      vérifie `stillActive()` toutes les 50 ms et se termine dès qu'il est faux, ou après 1,5 s au total. Il écrit
      `appLogger.i('[fiche-depuis-lecture] waited <ms> for covered player')`.
  - **`parts/build.dart`**, juste avant `return Video(` (bloc marqué `// FORK: fiche-depuis-lecture`).
    `build.dart` est un `part` : l'import de `player_details_binding.dart` va dans `video_player_screen.dart`, à la
    suite des imports `../fork/` existants :
    ```dart
    ForkPlayerDetails.bind( // FORK: fiche-depuis-lecture — lets the controls open the title's detail page
      player!,
      ForkPlayerDetails(
        metadata: _playbackSession?.metadata ?? _currentMetadata,
        isLive: widget.isLive,
        isOffline: widget.isOffline,
        beginExit: () {
          // Same exit as Back, with a full stop; null when Back would not leave.
          if (_routeExitOperation != null || _isHandlingBack || _showStillWatchingPrompt) return null;
          unawaited(_exitPlayerRoute(navigateHome: false, stop: true));
          final exit = _routeExitOperation;
          // Native auto-PiP stays armed until dispose: Home meanwhile would PiP the detail page.
          if (exit != null && _pipInitialized) unawaited(PipService.setAutoPipReady(ready: false));
          return exit;
        },
      ),
    );
    ```
    Mettre un `// FORK:` sur la première et la dernière ligne du bloc, pour que la garde de T6 trouve les bornes.
  - **`video_player_navigation.dart`** (1 import) : juste avant `// Prevent stacking an identical video player when
    already active.` (l.470), ajouter
    ```dart
    // FORK: fiche-depuis-lecture — wait (≤ 1.5 s) for a player the fork left under a detail page to retire
    final forkRetiring = forkCoveredPlayerRetirement(navigator, () => VideoPlayerScreenState.isNavigationActive(launchIdentity)); // FORK: fiche-depuis-lecture
    if (forkRetiring != null) await forkRetiring; // FORK: fiche-depuis-lecture
    ```
    Les contrôles upstream qui suivent (`sourceRoute.isActive`, `launchCurrent()`) s'appliquent après l'attente.
- Tests :
  - `navigation_test.dart` (test de widget, `Navigator` avec `ForkRouteHistory`, pile simulée
    `Départ → Fiche S marquée → FakePlayerRoute`, `beginExit` factice qui imite `_removePlayerRoute` : après un
    `Future.delayed(1 s)`, `removeRoute` si la route n'est pas au sommet, sinon `pop`) :
    - (a) depuis le départ : pile finale `Départ, Fiche'`, puis Retour → `Départ` ;
    - (b) S identique dessous : pile finale `Départ, Fiche'` (S retirée), puis un seul Retour → `Départ` ;
    - (c) S d'un autre titre dessous : `Départ, S, Fiche'` ;
    - (d) `beginExit` renvoie `null` : aucun push, pile inchangée ;
    - (e) `ForkReturnToDetail` : aucun push, le lecteur part, `S` au sommet ;
    - (f) Retour sur `Fiche'` pendant la fenêtre : on finit sur `Départ` ;
    - (g) `kForkDetailsOpenAfterExit` : à tester via un paramètre interne `@visibleForTesting` de
      `openForkPlayerDetails`, qui pousse seulement après `exit` ;
    - (h) `isOffline` passé à la route de la fiche ;
    - (i) le journal `ready` est écrit une fois.
  - `covered_player_test.dart` (`fakeAsync`) :
    - `null` sans marque ;
    - `null` si `stillActive` est déjà faux ;
    - le `Future` se termine quand `stillActive` passe à faux à 600 ms ;
    - le plafond de 1,5 s si `stillActive` reste vrai ;
    - la marque est effacée au retrait de la route et après 1,5 s.
  - Garde des crochets : T6.
- Critères d'acceptation couverts : CA2, CA2b, CA3 (même chemin que Retour), CA4, CA5, CA5b, CA5c, CA5d.

### T5 — Bouton « Fiche » dans le groupe d'icônes
- Complexité : M
- Dépend de : T1, T3, T4
- Fichiers :
  - créer `lib/fork/player_details/player_details_button.dart` ;
  - modifier `lib/widgets/video_controls/widgets/track_chapter_controls.dart` ;
  - modifier `lib/widgets/video_controls/desktop_video_controls.dart` ;
  - créer `test/fork/player_details/button_test.dart`.
- À faire :
  - **`player_details_button.dart`** :
    - `ForkPlayerDetailsEntry? forkPlayerDetailsEntryFor(BuildContext context, Player player)`. Il lit
      `ForkPlayerDetails.of(player)`, puis renvoie `null` si :
      - il n'y a pas de liaison ;
      - `isLive` est vrai ;
      - `context.watch<WatchTogetherProvider?>()?.isInSession == true` ;
      - `!Navigator.of(context).canPop()` ;
      - la cible est `null`.

      La cible est calculée avec `detailBelow = forkDetailTagOf(ForkRouteHistory.of(navigator)?.routeBelow(
      ModalRoute.of(context)))`. L'entrée porte `label` (texte slang `t.fork.playerDetails.show` ou `.movie`) et
      `onPressed` (`openForkPlayerDetails(context, details, target)`).
    - `class ForkPlayerDetailsButton extends StatefulWidget` (`entry`, `focusNode?`, `onKeyEvent?`,
      `onFocusChange?`) écoute `focusNode` et construit `VideoControlButton(icon: Symbols.info_rounded, tooltip:
      entry.label, semanticLabel: entry.label, label: hasFocus ? entry.label : null, focusNode: …, onKeyEvent: …,
      onFocusChange: …, onPressed: entry.onPressed)`, enveloppé dans `ConstrainedBox(constraints:
      BoxConstraints(maxWidth: 240))`. L'écouteur est retiré dans `dispose` et dans `didUpdateWidget` si le nœud
      change.
  - **`track_chapter_controls.dart`** (1 import), dans `build`, juste après `int buttonIndex = 0;` :
    ```dart
    // FORK: fiche-depuis-lecture — detail-page button, leftmost of the group
    final forkDetails = forkPlayerDetailsEntryFor(context, player); // FORK: fiche-depuis-lecture
    if (forkDetails != null) { // FORK: fiche-depuis-lecture
      final forkIndex = buttonIndex; // FORK: fiche-depuis-lecture
      buttons.add(ForkPlayerDetailsButton( // FORK: fiche-depuis-lecture
        entry: forkDetails,
        focusNode: focusNodes != null && focusNodes!.length > forkIndex ? focusNodes![forkIndex] : null,
        onKeyEvent: focusNodes != null ? (node, event) => _handleButtonKeyEvent(node, event, forkIndex, buttons.length) : null,
        onFocusChange: onFocusChange,
      )); // FORK: fiche-depuis-lecture
      buttonIndex++; // FORK: fiche-depuis-lecture
    } // FORK: fiche-depuis-lecture
    final forkSettingsIndex = buttonIndex; // FORK: fiche-depuis-lecture
    ```
    Dans le bouton Réglages, `buttonIndex: 0,` devient `buttonIndex: forkSettingsIndex, // FORK: fiche-depuis-lecture`.
    Ne rien changer d'autre.
  - **`desktop_video_controls.dart`** : `List.generate(8, …)` devient `List.generate(9, …)`, avec un commentaire de
    fin de ligne `// FORK: fiche-depuis-lecture — one more track-row button`. Adapter le commentaire « up to 8
    buttons ».
- Tests (`button_test.dart`, sur `TrackChapterControls` réel, avec un `Player` factice comme dans
  `test/widgets/video_controls_sync_offset_display_test.dart`, un `Navigator` à deux routes et `ForkPlayerDetails.bind`) :
  - le bouton est le premier enfant de la `Row` et Réglages le deuxième ;
  - sans liaison, la `Row` est identique à l'upstream (même nombre de boutons) ;
  - avec les nœuds `TrackControl0..8` : Gauche depuis Réglages donne le focus au bouton, Gauche depuis le bouton
    appelle `onNavigateLeft`, Droite revient à Réglages, Haut et Bas appellent `onNavigateUp` / `onNavigateDown` ;
  - texte absent au repos, présent au focus (« Fiche de la série » pour un épisode, « Fiche du film » pour un film),
    sans débordement sur 1280 de large ;
  - absent en direct, avec `WatchTogetherProvider` en séance (provider factice ou `isInSession` simulé), avec un
    lecteur premier écran, et pour un clip sans fiche dessous ;
  - présent pour un clip au-dessus d'une route marquée ;
  - OK appelle `openForkPlayerDetails` (vérifié par l'appel de `beginExit` factice).
- Critères d'acceptation couverts : CA1, CA1b, CA5c, CA5e, CA6, CA8.

### T6 — Garde des crochets upstream
- Complexité : S
- Dépend de : T2, T4, T5
- Fichiers : créer `test/fork/player_details/hooks_test.dart`.
- À faire : sur le modèle de `test/fork/recent_requests/hooks_test.dart`, lire chacun des 8 fichiers upstream et
  vérifier deux choses :
  - la présence de chaque crochet : `ForkPlayerDetails.bind(`, `stop: true`, `PipService.setAutoPipReady(ready:
    false)`, `forkPlayerDetailsEntryFor(`, `forkSettingsIndex`, `List.generate(9`, `forkCoveredPlayerRetirement(`,
    `ForkRouteHistory()`, `_forkRouteHistory,`, `forkTagDetailRoute(` (×2) ;
  - le marqueur `FORK: fiche-depuis-lecture` sur chaque ligne qui contient l'un de ces jetons et sur chaque import
    `fork/player_details/`.
- Tests : le fichier lui-même.
- Critères d'acceptation couverts : protège tous les CA lors des fusions upstream.

## Vérification globale

```bash
export PATH="$HOME/development/flutter-3.47.1/bin:$PATH" JAVA_HOME=/opt/homebrew/opt/openjdk@21
cd /Users/adrien/Documents/Plezy
dart format <fichiers modifiés>          # jamais `dart format .`
python3 scripts/fork/rebrand_i18n.py && scripts/codegen.sh && scripts/codegen.sh --check
python3 scripts/checks/clean_translations.py --check --strict
dart run scripts/checks/check_analyzer.dart
bash scripts/ci_guard_checks.sh
scripts/run_tests.sh test/fork/player_details/
scripts/run_tests.sh test/navigation/profile_session_screen_test.dart test/screens/media_detail_screen_test.dart test/widgets/video_controls_sync_offset_display_test.dart test/widgets/track_sheet_test.dart
scripts/run_tests.sh                     # toute la suite : aucun test upstream ne doit changer (pas de forkChangedSkip)
grep -rn "FORK: fiche-depuis-lecture" lib | wc -l   # inventaire, environ 35 lignes
```

### Recette sur la Fire TV Stick

**Prérequis** :
1. **L'utilisateur confirme que la TV est allumée** (et sur l'entrée de la Fire Stick) **avant toute commande
   adb**. Uniquement la Fire Stick 192.168.1.173, jamais la Freebox.
2. `ADB=~/Library/Android/sdk/platform-tools/adb; PKG=io.github.adrien24.popkino; $ADB connect 192.168.1.173:5555`.
3. `[ -e android/key.properties ] || ln -s ~/popkino-secrets/key.properties android/key.properties`, puis
   `flutter build apk --release --split-per-abi --no-tree-shake-icons --dart-define=ENABLE_UPDATE_CHECK=true`.
   Il n'y a pas de `popkino_secrets.json` sur ce Mac : on construit **sans** `--dart-define-from-file`. Les
   fonctions Trakt, Simkl et MDBList sont alors masquées (D5), ce qui est sans effet sur cette fonctionnalité.
4. `apksigner verify --print-certs build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` doit donner
   l'empreinte `9f6f2145…`. Puis `$ADB install -r …armeabi-v7a-release.apk`. En cas de
   `INSTALL_FAILED_VERSION_DOWNGRADE`, prévenir l'utilisateur, ne pas désinstaller.
5. Journaux détaillés activés dans les réglages de l'app ; dans un autre terminal,
   `$ADB logcat -c && $ADB logcat -v time | grep -E "fiche-depuis-lecture|enterPictureInPicture|MpvPlayerCore|onTrimMemory|lowmemorykiller"`.

**Cas** : l'utilisateur place le focus au D-pad ; les envois `input keyevent 23` sont faits seulement quand il l'a
demandé.

| # | Cas | Attendu | CA |
|---|---|---|---|
| R1 | Épisode Plex lancé depuis l'accueil (Continuer à regarder), commandes affichées | Bouton à gauche de Réglages, libellé au focus seulement, Gauche/Droite/Haut/Bas corrects, autres boutons inchangés, bande Chapitres/File par Bas | CA1, CA1b, CA6 |
| R2 | R1, OK sur Fiche | Fiche de la série, saison de l'épisode, focus sur sa carte ; `ready` < 3000 ms ; `$ADB shell input keyevent 23; sleep 3; $ADB exec-out screencap -p > r2.png` montre les saisons et le focus | CA2 |
| R3 | Depuis R2, OK sur l'épisode (ou Reprendre) | Reprise à moins de 10 s de la position quittée | CA3 |
| R4 | Depuis R2, Retour | Accueil, focus visible ; un second Retour se comporte comme d'habitude | CA4 |
| R5 | Épisode lancé depuis sa propre fiche, puis Fiche, puis Retour | Un seul Retour ramène à l'écran d'avant la fiche | CA4 |
| R6 | Film, Fiche | Fiche du film, focus sur Reprendre, `ready` < 3000 ms | CA2b |
| R7 | Épisode de la bibliothèque Animés, et un film d'animation | Fiche de l'animé et fiche du film | CA5 |
| R8 | Depuis une playlist, puis une collection | Fiche du titre ; Retour → playlist ou collection | CA5b |
| R9 | Bonus lancé depuis une fiche serveur, puis bande-annonce depuis une fiche Explorer | Bouton présent ; OK ramène à cette fiche avec son focus | CA5c |
| R10 | Bonus lancé ailleurs, si un tel chemin existe dans l'interface, et clip isolé | Pas de bouton | CA5c |
| R11 | Mode avion après un téléchargement, épisode lancé depuis Téléchargements | Fiche hors connexion ; Reprendre fonctionne | CA5d |
| R12 | Télévision en direct ; séance Regarder ensemble (hôte, puis invité si possible) | Pas de bouton | CA5e |
| R13 | Film, focus sur Fiche : `$ADB shell input keyevent 23; sleep 0.5; $ADB shell input keyevent 23` | Le lecteur se rouvre une seule fois (au pire environ 1,5 s plus tard), à la bonne position ; journal `waited … for covered player` éventuel. À refaire avec le Wi-Fi le plus dégradé possible | décision 8 |
| R14 | **Sans objet sur TV** : le PiP est exclu des TV (`PlezyActivity.kt:152`). Contrôle seulement en lisant `button_test` et `navigation_test` : `setAutoPipReady(false)` est appelé après une sortie acceptée, et jamais après un refus. Le cas « Accueil juste après Fiche » ne concerne que le téléphone, hors recette | décision 5 |
| R15 | Mémoire : `dumpsys meminfo $PKG \| grep -E "TOTAL PSS\|Native Heap\|Graphics"` (a) pendant la lecture, (b) pendant la première seconde : `MemAvailable` de `/proc/meminfo` lu toutes les 200 ms, dans le **même shell adb** que l'OK : `$ADB shell 'input keyevent 23; for i in 1 2 3 4 5 6 7 8 9 10; do grep MemAvailable /proc/meminfo; sleep 0.2; done'`, (c) 5 s après, (d) après 5 cycles Fiche → Reprendre | (c) nettement sous (a) ; pas de croissance d'un cycle à l'autre ; aucun `onTrimMemory`, `am_kill` ni `lowmemorykiller` (`$ADB logcat -b events \| grep -E "am_kill\|am_low_mem"`) | décision 4 |
| R16 | R2 avec la correspondance de fréquence d'image activée | Noté à part : le temps de l'écran noir HDMI n'est pas compté | CA2 |

Si R15 montre une pression mémoire pendant la première seconde, passer `kForkDetailsOpenAfterExit` à `true`, puis
refaire R2, R6 et R15.

## Risques restants

- **Fusion** : `track_chapter_controls.dart`, `parts/build.dart` et `video_player_navigation.dart` changent souvent
  upstream. T6 signale un crochet perdu. Si l'upstream ajoute un bouton fixe à l'index 0, il faudra replacer le bloc.
  Si l'upstream renomme `_exitPlayerRoute`, `_routeExitOperation`, `_isHandlingBack` ou `_showStillWatchingPrompt`,
  la compilation échoue, ce qui est voulu.
- **Fenêtre de 1 s** : le lecteur arrêté est sous la fiche (exception bornée à l'invariant de `mediaDetailRoute`).
  Retour et Reprendre pendant cette fenêtre sont traités (test f, R13). Accueil ne concerne que le téléphone (R14). Un autre lancement que
  Reprendre (autre épisode) n'attend pas : `VideoPlayerRoute.push` retire déjà le lecteur couvert.
- **Séance Regarder ensemble commencée en cours de lecture** : le bouton disparaît et les index décalent le focus
  d'un cran si l'utilisateur était sur le groupe. C'est accepté, car c'est rare.
- **Lecteur poussé hors du `Navigator` de profil** (chemin non observé) : pas de dédoublonnage. Pour un clip, il
  n'y a pas de bouton. La fiche s'ouvre quand même pour un épisode ou un film.
- **CA2 < 3 s** : il dépend du chargement normal de la fiche (aucune requête ajoutée avant l'ouverture). En cas
  d'échec, la mesure `ready` et la capture permettent de séparer l'ouverture du chargement.
- **Jellyfin** : il n'est vérifié que par les tests (T1, CA7).
