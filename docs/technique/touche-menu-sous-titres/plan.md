# Plan technique — touche-menu-sous-titres

Spec : docs/produit/specs/touche-menu-sous-titres.md
Statut : approuvé       Pilote : architecte-app (voie courte, seul architecte)

## Constat dans le code (ce qui impose le plan)

- La touche Menu de la Fire TV arrive déjà dans Flutter sous la forme `LogicalKeyboardKey.contextMenu` : hors du
  lecteur, elle ouvre le menu d'actions. Le bouton X d'une manette (`gameButtonX`) est traité pareil
  (`isContextMenuKey`, `lib/focus/dpad_navigator.dart:49`). **Aucun code Kotlin n'est nécessaire.**
- Dans le lecteur, la touche est **avalée par le widget qui a le focus**. Les boutons du bandeau sont des
  `VideoControlButton`, construits sur `FocusableWrapper` (`lib/focus/focusable_wrapper.dart:480`) : celui-ci appelle
  `onLongPress` puis renvoie `handled`. Les lignes du panneau sont des `FocusableListTile`, qui font la même chose
  (`lib/widgets/focusable_list_tile.dart:104`). La surface du lecteur, elle, la consomme comme une touche réservée
  (`_handleControlsKeyEvent`, `parts/key_events.dart`). Comme la touche remonte du widget focalisé vers ses parents,
  aucun parent ne la voit passer.
- **Piège** : dans le panneau ouvert, Menu sur une ligne de sous-titres appelle `onLongPress`, c'est-à-dire « définir
  comme sous-titre secondaire » (`track_sheet.dart`, `_SubtitleColumn`). Pour CA6, la touche doit donc être prise
  **avant** l'arbre de focus.
- Un gestionnaire `HardwareKeyboard.addHandler` ne suffit pas : Flutter envoie l'événement à l'arbre de focus même
  quand un gestionnaire a renvoyé `true` (SDK 3.47.1, `hardware_keyboard.dart` l. 1200-1210 : `_dispatchKeyMessage`
  est appelé dans tous les cas). Le commentaire upstream de `_handleGlobalKeyEvent` le dit aussi.
- Les touches simulées (télécommande compagnon `RemoteCommandType.contextMenu`, bouton X d'une manette relayé par
  `GamepadService`) ne passent **ni** par `HardwareKeyboard` **ni** par `keyMessageHandler`. Elles sont distribuées
  par `KeyEventSimulatorController._dispatchKeyEvent` (`lib/utils/key_event_simulator.dart:226`), qui remonte
  l'arbre à partir du focus.
- Le panneau est ouvert par l'icône dans `TrackChapterControls` (`widgets/track_chapter_controls.dart` l. 224-233) :
  `OverlaySheetController.of(context).show(builder: (_) => TrackSheet(player:, trackControlsState:))`, encadré par
  `onCancelAutoHide` et `whenComplete(onStartAutoHide)`. Le `TrackControlsState` est construit par
  `_buildTrackControlsState` (privé, `parts/track_controls.dart:141`). L'icône existe toujours sur TV, y compris en
  TV en direct (aucune condition `_isLive` autour, `desktop_video_controls.dart:933`). CA11 revient donc à « Menu
  ouvre toujours le panneau ».
- À l'ouverture, l'hôte donne le focus au **premier** élément du panneau (`OverlaySheetHost._autoFocus`, deux
  post-frames, en mode clavier) : c'est la première ligne de la colonne Audio, pas la piste en cours. Toutes les
  lignes de piste passent par `TrackSelectionHelper._buildSelectableTile` → `FocusableListTile(selected: isSelected)`.
  Le champ public `selected` donne donc la piste en cours. La colonne Sous-titres est l'enfant `end` de
  `SheetSplitColumns` quand il y a deux colonnes.
- Les pages d'un panneau sont des sous-arbres frères (`_buildPageStack`) : quand la recherche de sous-titres est
  ouverte, le focus n'est plus sous `TrackSheet` mais sous `SubtitleSearchSheet` (`sheets/subtitle_search_sheet.dart`),
  dont le choix de langue (`_LanguagePickerView`) est une vue interne, pas une page poussée. Le champ de titre est un
  `FocusableTextField` (`lib/focus/focusable_text_field.dart`), construit sur un `EditableText`.
- Les invites : « Êtes-vous toujours là ? » = `widget.playbackPromptOpen` ; « Épisode suivant » =
  `widget.playNextFocusNode != null` (`parts/build.dart:349-350`). La bande Chapitres / File d'attente =
  `widget.chromeController.contentStripVisible`.

## Décisions

1. **Interception avant l'arbre de focus, en un seul point par source d'événements.** Pour les touches natives, on
   enveloppe une fois `ServicesBinding.instance.keyEventManager.keyMessageHandler`, ce que la doc Flutter prévoit
   (l. 1013). Pour les touches simulées, on ajoute un crochet d'une ligne dans `_dispatchKeyEvent`. Ces deux points
   appellent la même fonction du fork, et quand elle prend la touche, l'arbre de focus ne la voit pas. C'est le seul
   moyen de couvrir CA2 (focus sur n'importe quel bouton), CA6 (Menu dans le panneau) et CA14 sans toucher
   `FocusableWrapper` ni `FocusableListTile`, utilisés partout.
2. **Hors lecteur, rien ne change** : sans lecteur attaché, ou quand ce n'est pas une TV (`PlatformDetector.isTV()` ;
   le clavier d'ordinateur est hors périmètre, décision du PO), ou quand la route du
   lecteur n'est pas au premier plan, l'enveloppe passe la main au gestionnaire d'origine sans rien changer (CA12).
   Le lecteur de musique n'attache rien.
3. **Dans le lecteur sur TV, le fork prend toujours la touche Menu** et décide : `open`, `close` ou `swallow` (ne rien
   faire, CA7 et CA8). Jamais `onLongPress` d'un widget du lecteur. La règle est une fonction pure.
4. **Le panneau ouvert est le vrai `TrackSheet` upstream**, avec le même `TrackControlsState` que l'icône, obtenu par
   une fermeture passée au crochet. Rien n'est copié, et le contenu est identique (CA1, CA4, CA9, CA10).
5. **« Le panneau Audio et sous-titres est ouvert » = le focus est sous un widget `TrackSheet` ou
   `SubtitleSearchSheet`** (`findAncestorWidgetOfExactType`). Ce test marche que le panneau ait été ouvert par l'icône
   ou par Menu (CA6), et il couvre la sous-page de recherche (CA6b). La fermeture passe par
   `OverlaySheetController.close()`, qui ferme toute la pile d'un coup (à la racine, c'est le même effet que Retour).
   **Saisie en cours** : si le focus primaire est un `EditableText` (ou se trouve dessous), la touche passe (`pass`),
   et Menu n'interrompt pas la saisie (CA6b). Sur Fire TV, le clavier à l'écran est une fenêtre native qui reçoit
   déjà les touches avant Flutter : ce cas ne concerne donc que le focus posé sur le champ.
6. **Focus sur la piste en cours, placé par le fork après l'autofocus de l'hôte**, sans toucher `track_sheet.dart`.
   On cherche parmi les nœuds du panneau un `FocusableListTile` dont `selected == true`, de préférence sous
   `SheetSplitColumns.end`. Seule l'ouverture par Menu est concernée : l'icône garde son comportement (CA13).
7. **Retour à l'état d'avant (CA5)** : on garde le nœud focalisé et l'état du bandeau au moment de l'appui. À la
   fermeture, si la restauration native de Flutter n'a pas rendu le focus à ce nœud, le fork le redemande ;
   bandeau caché → `claimSurfaceFocus` (le `_claimPlayerSurfaceFocus` upstream).
8. Code dans `lib/fork/menu_tracks/` (D2, D13 : plus de 2 fichiers) ; aucune constante de distribution (D13), car la
   fonction est la même dans tous les canaux. Pas de traduction ni de codegen.

Ajoutée à `docs/technique/decisions.md` (D20) :

> ## D20 — Intercepter une touche avant l'arbre de focus (2026-11-29)
> Contexte : `touche-menu-sous-titres` doit prendre la touche Menu dans le lecteur alors que tout widget focalisé
> (`FocusableWrapper`, `FocusableListTile`) la consomme. Un gestionnaire `HardwareKeyboard` ne bloque pas l'arbre de
> focus, et les touches simulées (télécommande compagnon, manette) ne passent pas par lui.
> Décision : le fork a **un seul** intercepteur, `ForkKeyInterceptor` (`lib/fork/menu_tracks/key_interceptor.dart`).
> Il enveloppe une fois `keyEventManager.keyMessageHandler` (touches natives), et `_dispatchKeyEvent` du simulateur
> l'appelle par une ligne `// FORK:` (touches simulées). Il ne prend une touche que si une fonctionnalité attachée la
> réclame ; sinon il rend la main sans rien changer. Une nouvelle fonctionnalité qui doit prendre une touche
> s'enregistre auprès de lui, elle n'ajoute pas une seconde enveloppe. Il sera déplacé vers `lib/fork/input/` quand
> une deuxième fonctionnalité s'en servira.
> Conséquences : les gestionnaires `HardwareKeyboard` (mode clavier, manette) voient toujours la touche ; l'arbre de
> focus ne la voit plus quand le fork la prend, **appui, répétitions et relâchement compris**.

## Tâches

### T1 — Règle pure et intercepteur de touches
- Complexité : M
- Dépend de : —
- Fichiers : créer `lib/fork/menu_tracks/menu_key_rule.dart`, `lib/fork/menu_tracks/key_interceptor.dart`,
  `test/fork/menu_tracks/menu_key_rule_test.dart`, `test/fork/menu_tracks/key_interceptor_test.dart`
- À faire :
  - `menu_key_rule.dart` : `enum ForkMenuKeyAction { pass, open, close, swallow }` et une fonction pure
    `ForkMenuKeyAction forkMenuKeyAction({required bool isTv, required bool playerRouteCurrent, required bool sheetOpen,
    required bool focusInTrackSheet, required bool textInputFocused, required bool sheetClosing,
    required bool contentStripVisible, required bool promptOpen})`. Ordre : `!isTv || !playerRouteCurrent` → `pass` ;
    `sheetOpen` → (`textInputFocused` ? `pass` : `focusInTrackSheet && !sheetClosing` ? `close` : `swallow`) ; `contentStripVisible || promptOpen` → `swallow` ;
    sinon `open`.
  - `key_interceptor.dart` : `abstract final class ForkKeyInterceptor` avec
    - `typedef ForkKeyClaim = bool Function(KeyEvent event, {required bool simulated})` ;
    - `static VoidCallback register(ForkKeyClaim claim)` : installe l'enveloppe à la première inscription (idempotent :
      mémorise `_original = keyEventManager.keyMessageHandler`, puis remplace par
      `(m) => m.events.any((e) => _claimAll(e, simulated: false)) ? true : _original!(m)`) ; ajoute `claim` à la
      liste et renvoie la fonction qui le retire (l'enveloppe reste en place et ne fait plus rien) ;
    - `static bool handleSimulated(KeyEvent event)` : appelé par le crochet du simulateur ;
    - `@visibleForTesting static void debugReset()` : remet `_original` et vide la liste.
    - Si `KeyMessage.events` est vide (message brut seul), passer la main.
    - Ne jamais lever d'exception : un `claim` qui lève est journalisé (`appLogger.w`) et compte comme `false`.
- Tests : table de vérité complète de la règle ; intercepteur : sans inscription, `tester.sendKeyEvent` atteint
  un `Focus` témoin ; avec une inscription qui réclame `contextMenu`, le témoin ne reçoit ni l'appui ni le
  relâchement, mais une autre touche passe ; le retrait rétablit le passage ; `debugReset` en `tearDown`.
- Critères d'acceptation couverts : CA7, CA8 (règle), CA12 (pass)

### T2 — Ouverture, focus, fermeture et journal
- Complexité : L
- Dépend de : T1
- Fichiers : créer `lib/fork/menu_tracks/menu_track_sheet.dart`, `test/fork/menu_tracks/menu_track_sheet_test.dart`
- À faire :
  - `class ForkMenuTrackSheetHost` (paramètres nommés, tous des fermetures lues au moment de l'appui) :
    `BuildContext Function() context`, `bool Function() isActive` (monté et route courante),
    `Player Function() player`, `TrackControlsState Function() trackControlsState`,
    `bool Function() controlsVisible`, `bool Function() contentStripVisible`, `bool Function() promptOpen`,
    `VoidCallback onSheetOpened`, `VoidCallback onSheetClosed`, `VoidCallback claimSurfaceFocus`.
  - `abstract final class ForkMenuTrackSheet { static VoidCallback attach(ForkMenuTrackSheetHost host) }` : inscrit
    un `ForkKeyClaim` auprès de `ForkKeyInterceptor.register` et renvoie le retrait. Un seul hôte actif : une nouvelle
    inscription remplace la précédente.
  - Le claim : ignore les touches qui ne sont pas `isContextMenuKey` (`false`). Sur `KeyDownEvent`, il calcule
    l'action avec `forkMenuKeyAction` (`isTv: PlatformDetector.isTV()`, `sheetOpen` / `sheetClosing` via
    `OverlaySheetController.maybeOf(context)` — `isOpen` — et un drapeau interne `_closing` posé par `close`,
    `focusInTrackSheet` : le contexte du focus primaire a un ancêtre `TrackSheet` **ou** `SubtitleSearchSheet` ;
    `textInputFocused` : le widget du focus primaire est un `EditableText` ou a un ancêtre `EditableText`).
    Un `KeyDownEvent` de touche Menu **remet toujours `_heldKey` à zéro** avant de calculer l'action : sur le chemin
    simulé, `_dispatchKeyUp` abandonne le relâchement quand le nœud de l'appui est démonté (ex. X sur une ligne qui
    ferme le panneau), et `_heldKey` resterait posé sans cette remise à zéro.
    `pass` → `false` ; sinon il exécute l'action, **retient** la touche (`_heldKey`) et renvoie `true`.
    `KeyRepeatEvent` / `KeyUpEvent` de la touche retenue → `true` sans rien faire (le relâchement libère `_heldKey`).
    Un repeat ou un relâchement sans appui retenu → `false`.
  - `open` : retenir `restoreNode = primaryFocus` et `wasVisible = controlsVisible()` ; appeler `onSheetOpened()` ;
    `controller.show(builder: (_) => TrackSheet(player: host.player(), trackControlsState: host.trackControlsState()))`
    exactement comme l'icône, `.whenComplete(...)` → `onSheetClosed()` puis la restauration ci-dessous.
  - Placement du focus : à chaque post-frame (au plus 15 frames), si le focus primaire est sous `TrackSheet`, chercher
    dans `primaryFocus.enclosingScope!.traversalDescendants` le premier nœud dont le contexte a un ancêtre
    `FocusableListTile` avec `selected == true` **et** un ancêtre `FocusTraversalGroup` identique (`identical`) à
    `SheetSplitColumns.end` de l'ancêtre `SheetSplitColumns` ; à défaut de `SheetSplitColumns` (une seule colonne),
    le premier `selected == true`. S'il est trouvé, `requestFocus()` et arrêter. On abandonne si le focus a changé
    depuis la première détection (l'utilisateur a bougé) ou si le panneau s'est fermé. Une ligne sélectionnée hors
    de l'écran n'est construite qu'après le défilement initial de `SheetSelectionColumn` : c'est pour ça qu'on
    réessaie à chaque frame.
  - `close` : `_closing = true` ; `controller.close()` (ferme toute la pile, sous-page de recherche comprise ; à la
    racine, c'est le même effet que Retour) ; `_closing` revient à
    `false` dans `whenComplete` (fermeture par Menu) ou au prochain `show`.
  - Restauration (dans `whenComplete`, puis un post-frame) : si `wasVisible` et `restoreNode` toujours attaché
    (`context != null`) et pas focalisé → `restoreNode.requestFocus()` ; si `!wasVisible` et
    `!controlsVisible()` → `claimSurfaceFocus()`. Ne rien faire si `!isActive()`. Ce code ne s'applique qu'aux
    panneaux ouverts par Menu.
  - Journal (`appLogger.d`, préfixe exact `[touche-menu-sous-titres]`) :
    - `key action=<open|close|swallow> source=<native|simulated> chrome=<visible|hidden> reason=<sheet-other|strip|prompt|->`
    - `opened in <ms> ms` (de l'appui au premier post-frame où `isOpen` est vrai)
    - `focus column=<subtitles|audio|single> selected=<true|false> after <n> frames in <ms> ms` (ou
      `focus fallback=first reason=<timeout|moved|closed>`)
    - `closed by=<menu|other> chrome=<visible|hidden> restore=<native|repaired|surface|skipped>`
- Tests (widget, `TvDetectionService.setForceTVSync(true)`, réinitialisé en `tearDown`, harnais de
  `test/widgets/track_sheet_test.dart` : `OverlaySheetHost` + vrai `TrackSheet` + lecteur factice) :
  - Menu avec la surface focalisée → `TrackSheet` affiché, focus sur la ligne sous-titres `selected` ; variante sans
    sous-titre actif → « Désactivés » ; variante audio seul → piste audio en cours ; piste sélectionnée en bas d'une
    longue liste (30 pistes) → focus dessus quand même.
  - Menu, panneau ouvert, focus sur une ligne de sous-titres → panneau fermé, **pas** de sous-titre secondaire
    (`selectSecondarySubtitleTrack` jamais appelé), un seul panneau ; nouveau Menu → rouvert.
  - Panneau ouvert par `controller.show(TrackSheet)` directement (chemin de l'icône) → Menu le ferme.
  - Autre panneau ouvert (un `ChapterSheet` ou un widget focalisable quelconque), `contentStripVisible`, `promptOpen`
    → rien ne change, le focus reste sur le même nœud, la touche n'atteint pas le widget focalisé.
  - Sous-page « Rechercher des sous-titres » poussée depuis le `TrackSheet` (vrai `SubtitleSearchSheet`, focus sur le
    sélecteur de langue puis sur un résultat) → Menu ferme tout le panneau d'un coup (`isOpen == false` après
    l'animation, pas de retour à la page des pistes) ; focus sur le champ de titre (`EditableText`) → la touche passe,
    le panneau reste ouvert et le focus ne bouge pas (CA6b).
  - Non-TV → la touche atteint le widget focalisé (comportement upstream).
  - Fermeture : bandeau « visible » avec un bouton focalisé → le focus revient sur ce bouton ; « caché » →
    `claimSurfaceFocus` appelé.
  - Touche simulée (`simulateKeyPress(LogicalKeyboardKey.contextMenu)`, puis `gameButtonX`) → même résultat
    (nécessite T3 pour le crochet du simulateur : mettre ces deux cas dans le test de T3 si T3 n'est pas encore fait).
- Critères d'acceptation couverts : CA1 à CA8, CA6b, CA14 (natif)

### T3 — Crochets upstream et garde
- Complexité : M
- Dépend de : T2
- Fichiers : modifier `lib/widgets/video_controls/video_controls.dart`, `lib/utils/key_event_simulator.dart` ;
  créer `test/fork/menu_tracks/hooks_test.dart`, `test/fork/menu_tracks/player_menu_key_test.dart`
- À faire :
  - `video_controls.dart` : un import marqué (`../../fork/menu_tracks/menu_track_sheet.dart`) et, dans `initState`,
    **juste après** `ownDisposer(() => HardwareKeyboard.instance.removeHandler(globalKeyHandler));`, un bloc :
    ```dart
    // FORK: touche-menu-sous-titres — Menu opens the audio & subtitles sheet
    ownDisposer(
      ForkMenuTrackSheet.attach(
        ForkMenuTrackSheetHost(
          context: () => context,
          isActive: () => mounted && ModalRoute.of(context)?.isCurrent == true,
          player: () => widget.player,
          trackControlsState: () => _buildTrackControlsState(
            playbackState: context.read<PlaybackStateProvider>(),
            onToggleAlwaysOnTop: null,
          ),
          controlsVisible: () => _showControls,
          contentStripVisible: () => widget.chromeController.contentStripVisible,
          promptOpen: () => widget.playbackPromptOpen || widget.playNextFocusNode != null,
          onSheetOpened: () => widget.chromeController.cancelAutoHide(),
          onSheetClosed: _startHideTimer,
          claimSurfaceFocus: _claimPlayerSurfaceFocus,
        ),
      ),
    ); // FORK: touche-menu-sous-titres
    ```
    Vérifier la signature réelle de `_claimPlayerSurfaceFocus` et de `cancelAutoHide` ; si
    `_claimPlayerSurfaceFocus` a des paramètres, l'envelopper dans `() => _claimPlayerSurfaceFocus()`.
  - `key_event_simulator.dart`, dans `_dispatchKeyEvent`, **après** `observeSimulatedKeyEvent(event);` :
    `if (ForkKeyInterceptor.handleSimulated(event)) return; // FORK: touche-menu-sous-titres` (+ import marqué).
  - `hooks_test.dart` : garde sur le modèle de `test/fork/player_details/hooks_test.dart` (présence du marqueur, de
    l'appel `ForkMenuTrackSheet.attach`, de `ForkKeyInterceptor.handleSimulated` placé après
    `observeSimulatedKeyEvent`, blocs courts).
  - `player_menu_key_test.dart` : sur le harnais de `test/widgets/video_controls_select_key_test.dart` (vrai
    `PlexVideoControls`, TV forcée) : Menu bandeau caché → `TrackSheet` ouvert, Retour → fermé, bandeau toujours
    caché, la vidéo n'est pas quittée ; Menu avec le bandeau affiché et focus sur Pause → panneau ouvert ; fermeture
    par Menu → focus de nouveau sur Pause ; `simulateKeyPress(contextMenu)` et `simulateKeyPress(gameButtonX)` →
    ouvert ; X qui ferme le panneau depuis une ligne (relâchement abandonné par le simulateur), puis X → le panneau
    se rouvre.
- Tests : ci-dessus, puis toute la suite (`scripts/run_tests.sh`), car l'enveloppe touche à tout le clavier.
- Critères d'acceptation couverts : CA1, CA2, CA5, CA9 à CA14

## Vérification globale

```bash
export PATH="$HOME/development/flutter-3.47.1/bin:$PATH" JAVA_HOME=/opt/homebrew/opt/openjdk@21
dart format lib/fork/menu_tracks test/fork/menu_tracks lib/widgets/video_controls/video_controls.dart lib/utils/key_event_simulator.dart
dart run scripts/checks/check_analyzer.dart
bash scripts/ci_guard_checks.sh
scripts/run_tests.sh test/fork/menu_tracks
scripts/run_tests.sh          # suite complète : 8504+ tests, aucun échec attendu
```

Recette sur la Fire TV Stick (APK `armeabi-v7a`, clé définitive), avec
`adb logcat | grep "\[touche-menu-sous-titres\]"`. **Avant de commencer, activer la journalisation de débogage dans
les réglages** : en release, `ProductionFilter` (`lib/utils/app_logger.dart`) ne laisse passer que `info` et plus, or
les marqueurs sont en `appLogger.d`.
1. Épisode Plex, bandeau caché, Menu → `key action=open … chrome=hidden`, `opened in <1000 ms`,
   `focus column=subtitles selected=true`. Le focus est visible sur la piste en cours (CA1, CA3).
2. Retour → panneau fermé, bandeau caché, la lecture continue ; un 2e Retour quitte bien la vidéo (CA5).
3. Bas (bandeau affiché), focus sur Réglages, Menu → panneau ; Menu → `closed by=menu restore=native|repaired`,
   focus sur Réglages (CA2, CA5, CA6).
4. Icône « Audio et sous-titres » → focus sur la 1re ligne comme avant ; Menu → fermeture (CA6, CA13).
4b. Menu → « Rechercher des sous-titres » → Menu sur la langue ou un résultat → tout le panneau se ferme
   (`closed by=menu`) ; rouvrir, aller sur le champ de titre, ouvrir le clavier à l'écran, appuyer sur Menu → la
   saisie continue, aucune ligne `key action=` (CA6b).
5. Réglages ouverts, Menu → `action=swallow reason=sheet-other`, rien ne bouge ; même chose avec la bande Chapitres
   et l'invite « Épisode suivant » (CA7, CA8).
6. Bouton « Passer l'intro » affiché, Menu → panneau ; Retour → le bouton est toujours là (CA8).
7. Choisir un sous-titre, puis « Désactivés », puis une autre langue audio (CA4) ; refaire avec un épisode Jellyfin,
   un film transcodé, une vidéo téléchargée hors connexion (CA9) ; une chaîne en direct Plex (CA11) ; en invité de
   Regarder ensemble (CA10).
8. Vérifier d'abord qu'une ligne `[touche-menu-sous-titres]` apparaît dans le lecteur (le journal est bien actif).
   Puis, hors lecteur : Menu sur une carte de l'accueil et de « Continuer à regarder » → menu d'actions, et aucune ligne
   `[touche-menu-sous-titres]` (CA12). Lecteur de musique : inchangé.
9. Mêmes résultats que la touche Menu (CA14), avec la source attendue : télécommande Fire TV et bouton ≡ d'une
   manette → `source=native` ; bouton X d'une manette et bouton Menu de la télécommande compagnon qui pilote la TV
   → `source=simulated`. Sans manette, le cas X est couvert par les tests `simulateKeyPress(gameButtonX)` de T3 :
   le noter « non testé sur TV ». Sur téléphone ou ordinateur, rien ne change.
10. Si possible, refaire 1 à 3 sur la Freebox (.132) pour savoir si sa télécommande envoie Menu.

## Risques restants

- **Enveloppe globale du clavier** : un bogue dans le claim casserait toutes les touches. C'est limité par le `try`
  (claim qui lève → `false`), par le passage immédiat hors TV et hors lecteur, et par la suite complète des tests.
- **Repères internes de `TrackSheet`** (`FocusableListTile.selected`, `SheetSplitColumns.end`) : si l'upstream les
  change, le focus retombe sur la 1re ligne (comportement de l'icône) sans rien casser. Les tests de T2, qui
  utilisent le vrai `TrackSheet`, le signalent.
- Le focus est placé 2 ou 3 frames après l'ouverture : un saut visible de la 1re ligne vers la piste en cours est
  possible sur la Fire TV. À juger en recette ; on pourrait le cacher en passant un `initialFocusNode`, mais il
  faudrait toucher `track_sheet.dart`.
- `startAutoHide` à la fermeture quand le bandeau était caché : c'est le même appel que pour l'icône, mais ce cas
  n'a jamais servi en upstream. Vérifié par la recette 2.
- Freebox : une télécommande sans touche Menu ne change rien, sans risque.

## Proposition pour `conventions-code`

- « Une touche consommée par le widget focalisé (`FocusableWrapper` et `FocusableListTile` prennent `contextMenu`
  et appellent `onLongPress`) n'est visible d'aucun parent. Un gestionnaire `HardwareKeyboard` ne la bloque pas non
  plus : l'arbre de focus la reçoit quand même. Les touches simulées (compagnon, manette) ne passent ni par
  `HardwareKeyboard` ni par `keyMessageHandler`. Pour prendre une touche avant le focus, passer par
  `ForkKeyInterceptor` (D20). »
- « `FocusNode.debugLabel` est vide en release : ne pas s'en servir pour reconnaître un nœud dans du code de
  production. »
