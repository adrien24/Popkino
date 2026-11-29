# Proposition app — fiche-depuis-lecture

## Compréhension de la spec

Un bouton « Fiche de la série » / « Fiche du film » dans le lecteur, le plus à gauche du groupe d'icônes en bas à
droite. Il fait comme Retour (arrêt, position envoyée au serveur), puis ouvre la fiche du titre : la série (sur la
saison de l'épisode), le film, la fiche d'où vient un bonus, ou la fiche hors connexion. Retour depuis la fiche ramène
à l'écran de départ, sans fiche en double.
CA de mon périmètre : CA1, CA1b, CA2, CA2b, CA3 (même chemin que Retour), CA4, CA5 à CA5e, CA6, CA7, CA8.

## Existant

- **Groupe d'icônes** : `TrackChapterControls` (`lib/widgets/video_controls/widgets/track_chapter_controls.dart`).
  Un seul widget pour toutes les mises en page. Sur TV et ordinateur, il est construit par `DesktopVideoControls`
  (`desktop_video_controls.dart` l.930), avec `_trackControlFocusNodes` (8 nœuds `TrackControl0..7`, l.222) et
  `onNavigateLeft: navigateFromTrackToVolume`. Sur téléphone, il est construit par `_buildTrackChapterControlsWidget`
  (`parts/track_controls.dart`) et placé dans la barre du haut (`MobileVideoControls`, `trailing:`), sans nœud de focus.
  L'ordre actuel des boutons est Réglages (index 0 en dur), Pistes, [Chapitres, File d'attente : masqués sur TV quand
  la bande existe], PiP, Format d'image, [rotation, verrouillage, au premier plan, plein écran]. La navigation
  Gauche/Droite passe par l'index du bouton (`_handleButtonKeyEvent`). Réglages est donc aujourd'hui le bouton le plus à
  gauche du groupe.
- **Bouton avec texte** : `VideoControlButton(label:)` affiche une pilule icône + texte, lisible au focus (précédent
  upstream : « Aller au direct »). Le texte est dans un `Flexible`, il faut donc une largeur bornée.
- **Sortie du lecteur** : `_handleBackButton` → `_exitPlayerRoute(navigateHome: false)` (`video_player_screen.dart`
  l.2362-2420). La sortie est acceptée **de façon synchrone** (`_routeExitOperation` est posé avant le premier
  `await`). `_shutdownVideo` envoie alors le rapport « stopped » (`_sendStoppedProgressOnce(positionOverride:)`), met
  en pause et masque la surface (Android TV). Ensuite, au plus tard après `_routeExitNavigationBudget` (1 s),
  `_removePlayerRoute` retire le lecteur. **Si une route a été poussée par-dessus entre-temps, il fait
  `navigator.removeRoute(route)` au lieu de `pop`** (cas #2290, déjà géré et testé upstream). Si le panneau
  « Toujours là ? » est affiché, Retour se contente de le fermer, sans sortir.
- **Position** : `PlaybackProgressTracker.sendProgress('stopped')` notifie `WatchStateNotifier` une fois que le
  serveur a accepté le rapport. La fiche (`WatchStateAware`) et `readFreshWatchState` au lancement suivant voient donc
  la position quittée (CA3, sans code du fork).
- **Fiche cible** : `mediaDetailNavigationTargetFor(item)` (`lib/utils/media_navigation_helper.dart` l.56) transforme
  déjà un épisode en série avec `initialSeasonId` / `initialSeasonIndex` / `initialEpisodeId` (ou en saison s'il n'a
  pas de `grandparentId`), et laisse un film tel quel. `mediaDetailRoute(...)` (`media_detail_screen.dart` l.310) est
  la route publique de la fiche (fondu opaque sur TV). C'est exactement ce que fait « Aller à la série » du menu
  contextuel (`media_context_menu.dart` l.1068). Les champs sont neutres : Jellyfin remplit `grandparentId` = `SeriesId`
  et `parentId` = `SeasonId` (`jellyfin_mappers.dart` l.239-251), d'où le même comportement qu'avec Plex (CA7).
- **Saison au focus sur TV** : `_tvDetailInitialHubId` / `_tvDetailInitialItemId` placent le rail sur la saison
  `initialSeasonId` et l'épisode `initialEpisodeId`.
- **Hors connexion** : l'écran Téléchargements ouvre `MediaDetailScreen(isOffline: true)` via
  `FocusableMediaCard(isOffline: true)` → `navigateToMediaItemDetails`. Le lecteur sait s'il a été lancé ainsi
  (`widget.isOffline`).
- **Direct / Regarder ensemble** : `widget.isLive` (aussi dans `TrackControlsState.isLive`) ;
  `WatchTogetherProvider.isInSession` (connexion en cours, établie ou en reconnexion ; vrai pour l'hôte comme pour
  l'invité).
- **Bonus** : la fiche charge ses bonus par `fetchExtras(_metadata.id)` (`_loadExtras`) et les lance avec
  `navigateToVideoPlayer(context, metadata: extra)` (l.2759, l.5007). Un bonus est un `MediaKind.clip`, sans lien
  fiable vers son titre : Plex ne garantit pas `parentRatingKey` sur `/extras`, et chez Jellyfin le `ParentId` d'un clip
  de vidéos personnelles est un dossier. Une vidéo personnelle Jellyfin est aussi un `clip`.
- **Pile** : le lecteur et les fiches sont poussés sur le `Navigator` de `ProfileSessionScreen`
  (`profile_session_screen.dart` l.430, liste `observers:`). Flutter ne donne aucun accès public à la pile de routes.

## Approche proposée

Dossier `lib/fork/player_details/` (D13), tests dans `test/fork/player_details/`.

### 1. Le lecteur publie ce dont le bouton a besoin, sans réindenter l'upstream

Dans `parts/build.dart`, juste avant `return Video(`, une instruction marquée `// FORK: fiche-depuis-lecture` :

```dart
ForkPlayerDetails.bind(player!, ForkPlayerDetails(
  metadata: _playbackSession?.metadata ?? _currentMetadata,
  isLive: widget.isLive,
  isOffline: widget.isOffline,
  beginExit: () { // same path as Back; false when Back would not leave (prompt, exit already running)
    if (_routeExitOperation != null) return false;
    unawaited(_handleBackButton());
    return _routeExitOperation != null;
  },
));
```

`ForkPlayerDetails.bind` écrit dans un `Expando<ForkPlayerDetails>` indexé par l'objet `Player`, que
`TrackChapterControls` reçoit déjà (`player`). Cette écriture idempotente pendant `build` garde les données à jour
quand l'épisode change sur place. C'est environ 10 lignes ajoutées, aucune ligne upstream déplacée. Un
`InheritedWidget` autour de `PlexVideoControls(...)` aurait réindenté les 60 lignes de l'appel, d'où des conflits à
chaque fusion.

### 2. Le bouton, en tête du groupe

Dans `TrackChapterControls.build`, avant Réglages, un bloc `// FORK:` d'environ 12 lignes :
`ForkPlayerDetails.of(player)`, puis `forkPlayerDetailsTarget(...)`, et si une cible existe,
`buttons.add(ForkPlayerDetailsButton(focusNode: focusNodes?[currentIndex], onKeyEvent: ... _handleButtonKeyEvent(...,
currentIndex, buttons.length), onFocusChange: onFocusChange, ...))` et `buttonIndex++`. Réglages passe de
`buttonIndex: 0` en dur à `buttonIndex: settingsIndex` (1 ligne modifiée). La navigation existante s'applique
d'elle-même : Gauche depuis Réglages va sur Fiche, Gauche depuis Fiche appelle `onNavigateLeft` (dernier bouton de
transport sur TV), Haut va sur la timeline, Bas ouvre la bande Chapitres / File d'attente (CA1b, CA6). Sur téléphone,
le bouton est le premier élément de `trailing` (CA1).

`ForkPlayerDetailsButton` (widget du fork, avec état) écoute son `FocusNode` et construit un `VideoControlButton` :
icône seule au repos, pilule icône + libellé quand il a le focus. La pilule est dans un
`ConstrainedBox(maxWidth: 240)`, sinon le `Flexible` lève une erreur dans la `Row` non bornée. Le groupe s'élargit
vers la gauche, sur l'heure de fin qui est en `Expanded` : les autres boutons ne bougent pas. Sur téléphone, il n'y a
pas de focus, donc icône + `tooltip`. Le bouton masque sa place (`SizedBox.shrink`) si
`context.watch<WatchTogetherProvider?>()?.isInSession == true` (lecture nullable, convention). L'icône proposée est
`Symbols.info_rounded`. Les libellés viennent de `t.fork.playerDetails.show` (« Fiche de la série ») et
`t.fork.playerDetails.movie` (« Fiche du film »), en fr et en (CA8, D6).

`desktop_video_controls.dart` l.222 : `List.generate(8` devient `List.generate(9` (1 ligne `// FORK:`). Sur
ordinateur, avec chapitres, file, PiP, au premier plan et plein écran, le groupe peut compter 9 boutons, et le
dernier perdrait sa navigation au clavier.

### 3. Retrouver la fiche : fonction pure `forkPlayerDetailsTarget`

`(MediaItem item, {required bool isLive, ForkDetailTag? ficheBelow}) → ForkDetailsTarget?` :
- `isLive`, `serverId == null` ou `isCatalogItem` → `null` (pas de bouton, CA5e) ;
- épisode avec `grandparentId` ou `parentId` → `mediaDetailNavigationTargetFor(item)` : série et saison au focus, ou
  saison à défaut. Libellé « série ». Animés compris : ce sont des épisodes comme les autres (CA2, CA5) ;
- film → `mediaDetailNavigationTargetFor(item)`. Libellé « film » (CA2b ; vidéos personnelles rangées comme des films
  comprises) ;
- clip → la fiche **juste sous le lecteur**, si c'est une `MediaDetailScreen` (cas du bonus lancé depuis sa fiche).
  Le libellé dépend du type de cette fiche. Sinon `null` : pas de bouton pour un clip sans fiche (CA5c). On ne lit
  jamais le `parentId` d'un clip (voir Existant) ;
- autres types → `null`.

### 4. Pile de navigation : savoir ce qui est sous le lecteur

- `ForkRouteHistory extends NavigatorObserver` tient la liste des routes (`didPush`, `didPop`, `didRemove`,
  `didReplace`) et répond à `routeBelow(route)`. Il est ajouté à la liste `observers:` du `Navigator` de profil, par un
  champ et une entrée de liste (2 lignes `// FORK:` dans `profile_session_screen.dart`). Ce doit être un champ : un
  observateur créé dans `build` serait recréé à chaque reconstruction. `ForkRouteHistory.of(navigator)` passe par un
  `Expando` indexé par le `NavigatorState`.
- `forkTagDetailRoute(route, metadata, isOffline)` : 1 ligne `// FORK:` dans
  `_MediaDetailScreenState.didChangeDependencies`, juste après `final route = ModalRoute.of(context);`. Elle marque la
  route d'une fiche (`Expando<ForkDetailTag>` : `globalKey`, type, `isOffline`).

### 5. Appui sur le bouton : `openForkPlayerDetails(context, details, target)`

1. Récupérer `navigator = Navigator.of(context)`, `playerRoute = ModalRoute.of(context)`,
   `below = ForkRouteHistory.of(navigator)?.routeBelow(playerRoute)` et `belowTag`.
2. `if (!details.beginExit()) return;` : la sortie de Retour est acceptée, l'arrêt et l'envoi de la position démarrent
   (CA3). Si elle est refusée (panneau « Toujours là ? », sortie déjà en cours), on ne fait rien.
3. Dans le même tour d'événements, `navigator.push(mediaDetailRoute(...cible..., isOffline: details.isOffline))`.
   Le lecteur n'est plus au sommet : à la fin du nettoyage (au plus 1 s), le code upstream le retire par
   `removeRoute` (#2290). Sur TV, la fiche apparaît en fondu sur le cache noir de sortie (`VideoPlayerExitOverlay`),
   sans passer par l'écran de départ ni restaurer son focus.
4. Si `belowTag` désigne la même fiche (même `globalKey` et même `isOffline`), `navigator.removeRoute(below)`. La pile
   `Départ, Fiche, Lecteur` devient `Départ, Fiche'`, et un seul Retour ramène au départ (CA4). La nouvelle fiche
   reçoit `initialSeasonId` / `initialEpisodeId` de l'épisode **en cours** : la bonne saison est au focus même après
   un enchaînement automatique vers la saison suivante (CA2). Un chemin unique, plutôt que de « revenir » à l'ancienne
   fiche restée sur l'ancienne saison.
5. Cas obtenus : depuis l'accueil, la bibliothèque, la recherche, Continuer à regarder ou les Demandes récentes, on
   obtient `Départ, Fiche'`. Depuis une playlist ou une collection, `Playlist, Fiche'`, puis Retour vers la playlist
   (CA5, CA5b). Depuis les Téléchargements, la fiche hors connexion (CA5d). Le bonus d'une fiche donne `Départ, Fiche'`.

Si l'observateur ne connaît pas le `Navigator` (lecteur poussé sur le navigateur racine par un autre chemin), il n'y
a pas de dédoublonnage, mais la fiche s'ouvre quand même. Un clip ne trouve alors pas de fiche, donc pas de bouton.

## Alternatives écartées

- **Faire passer un rappel par `PlexVideoControls` → `TrackControlsState` → `TrackChapterControls`** : 4 fichiers
  upstream, dont un nouveau paramètre au constructeur de `PlexVideoControls` et au modèle très remanié
  `TrackControlsState`. L'`Expando` sur `Player` donne le même résultat en 1 point d'injection.
- **Appeler `onBack` des contrôles puis pousser la fiche** : on ne peut pas savoir si la sortie a été acceptée. Avec
  « Toujours là ? » affiché, la fiche s'ouvrirait par-dessus un lecteur qui continue de jouer.
- **Quitter le lecteur (`pop`) puis pousser la fiche quand l'écran de départ est revenu** : deux transitions, retour
  visible sur l'accueil, focus restauré puis repris, et il faudrait attendre la fin du nettoyage (jusqu'à 1 s) avant
  de pousser. Pousser pendant la sortie acceptée réutilise le chemin #2290 tel quel.
- **Garder la fiche d'origine (`popUntil`) quand elle est sous le lecteur** : elle peut afficher une autre saison
  (enchaînement automatique) ; pour CA2, il faudrait la piloter de l'extérieur. Remplacer est plus simple.
- **Retrouver le parent d'un bonus par `parentId` ou par un registre rempli dans `_loadExtras`** : `parentId` n'est
  pas fiable (dossiers Jellyfin). Le registre ajoute une ligne upstream et un état global pour un cas que la route du
  dessous couvre déjà.
- **Une méthode `ForFork` sur `VideoPlayerScreenState` (D15)** : la closure de `build.dart` lit les mêmes membres
  privés, en même temps que l'injection, sans nouvelle méthode dans un fichier de 3 200 lignes.

## Impact

- **Fichiers upstream modifiés** (tous marqués `// FORK: fiche-depuis-lecture`) :
  - `lib/screens/video_player/parts/build.dart` : environ 10 lignes ajoutées ;
  - `lib/widgets/video_controls/widgets/track_chapter_controls.dart` : environ 12 lignes ajoutées, 1 modifiée,
    1 import ;
  - `lib/widgets/video_controls/desktop_video_controls.dart` : 1 ligne modifiée ;
  - `lib/navigation/profile_session_screen.dart` : 2 lignes et 1 import ;
  - `lib/screens/media_detail_screen.dart` : 1 ligne et 1 import ;
  - `lib/fork/i18n/{fr,en}.json`, puis `rebrand_i18n.py` et `codegen.sh` (D6).
- **Nouveaux fichiers** : `lib/fork/player_details/player_details_binding.dart` (`ForkPlayerDetails`, bind/of),
  `player_details_target.dart` (fonction pure), `player_details_button.dart`, `player_details_navigation.dart`
  (`openForkPlayerDetails`), `route_history.dart` (`ForkRouteHistory`, `forkTagDetailRoute`). Tests :
  `test/fork/player_details/target_test.dart` (matrice épisode Plex/Jellyfin, saison seule, film, clip avec ou sans
  fiche dessous, direct, sans serveur, catalogue), `button_test.dart` (rendu dans `TrackChapterControls`, index 0,
  Gauche/Droite/Haut/Bas, libellé au focus, masqué en Regarder ensemble ou en direct, rien sans `bind`),
  `navigation_test.dart` (pile simulée : départ, fiche marquée, faux lecteur ; dédoublonnage ; refus de `beginExit`
  sans push ; Retour vers le départ), `route_history_test.dart`, `hooks_test.dart` (présence et marquage des
  crochets, comme `test/fork/recent_requests/hooks_test.dart`).
- **Dépendances ajoutées** : aucune.
- **Risques** :
  - **Fusion** : `track_chapter_controls.dart` et `parts/build.dart` changent souvent upstream ; les blocs sont
    regroupés, en tête de la liste de boutons et avant `return Video(`, et la garde `hooks_test.dart` signale un
    crochet perdu. Si l'upstream ajoute un jour un bouton fixe à l'index 0, il faudra replacer le bloc.
  - **Invariant upstream** : le commentaire de `mediaDetailRoute` affirme qu'un lecteur ne se trouve jamais sous une
    fiche. Avec cette approche, c'est faux pendant au plus 1 s. Pendant ce temps, la surface est masquée, la fiche est
    opaque et le lecteur n'a plus le focus (`canRequestFocus: isCurrentRoute`). Retour pendant cette fenêtre ramène
    quand même au départ (le lecteur, redevenu au sommet, fait `pop(true)`). « Reprendre » pendant cette fenêtre :
    `VideoPlayerRoute.push` retire l'ancien lecteur couvert, mais la garde « même lecteur déjà actif » peut ignorer
    l'appui, et il faudra appuyer à nouveau. À vérifier sur la Fire Stick.
  - **Performance TV** : aucune requête avant l'ouverture. La fiche part d'un élément minimal (série construite
    depuis les champs de l'épisode) et se complète elle-même, comme `navigateToMediaItemDetails`. CA2 (< 3 s) dépend
    du chargement normal de la fiche.
  - **Play Store / marque** : aucun impact. Le code est le même pour toutes les distributions.
  - **Décisions** : conforme à D2, D3, D6, D11 (crochet dont `null` laisse l'upstream intact : sans `bind`, pas de
    bouton) et D13 (dossier, lecture nullable du provider). D15 n'est pas en jeu : pas de nouvelle méthode sur une
    classe upstream.

## Proposition pour le skill `conventions-code`

- « Pour passer une donnée du lecteur à un widget des contrôles sans toucher les constructeurs upstream : un
  `Expando` indexé par l'objet `Player`, renseigné juste avant `return Video(` dans `parts/build.dart`. »
- « Une sortie du lecteur acceptée (`_exitPlayerRoute`) tolère une route poussée par-dessus : le lecteur est alors
  retiré par `removeRoute` (#2290). C'est le moyen d'enchaîner lecteur → autre écran sans passer par l'écran de
  départ. »

## QUESTIONS PRODUIT

1. **Libellé** : sur TV, les boutons de ce groupe n'ont aujourd'hui aucun texte visible, seulement une icône (leur
   info-bulle ne s'affiche pas au D-pad). Je propose : icône seule au repos, puis « Fiche de la série » ou « Fiche du
   film » qui apparaît quand le bouton a le focus (lecture littérale de CA1). L'autre choix est un libellé toujours
   visible, comme le bouton « Aller au direct ». Lequel ?
2. **Bande-annonce lancée depuis une fiche Explorer (catalogue, pas une fiche serveur)** : en l'état, pas de bouton.
   Faut-il un bouton qui ramène à cette fiche catalogue ? Coût : une ligne upstream de plus.
3. **Bonus lancé ailleurs que depuis la fiche de son titre** (rare) : pas de bouton, faute de lien fiable vers le
   titre parent chez Plex comme chez Jellyfin. Acceptable ?
4. **Focus à l'ouverture de la fiche de la série** : l'upstream place le rail sur la saison de l'épisode et sur sa
   carte (comme « Aller à la série »). Le focus peut donc être sur la carte de l'épisode plutôt que sur un onglet de
   saison ou sur « Reprendre » ; OK sur cette carte relance l'épisode. Est-ce conforme à CA2 ? Sinon, quelle cible ?
