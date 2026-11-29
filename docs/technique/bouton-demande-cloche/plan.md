# Plan technique — bouton-demande-cloche

Spec : docs/produit/specs/bouton-demande-cloche.md (ajustement de `demande-saisons-manquantes`, plan d'origine
docs/technique/demande-saisons-manquantes/plan.md)
Statut : approuvé (voie courte, architecte unique)       Pilote : architecte-app

## Décisions

- **Icône** : `Symbols.notifications_rounded` avec `fill: 1`, via `AppIcon`, comme toutes les icônes de la rangée
  (`material_symbols_icons`, variante `_rounded` remplie). Pas de nouvel asset, pas de dépendance. Le bouton
  « Télécharger » (`Symbols.download_rounded` dans `action_buttons.dart`) n'est pas touché (CA1).
- **Place : décidée dans le helper du fork, sans toucher à l'upstream.** `forkWithSeasonRequest`
  (`lib/fork/season_requests/season_request_action.dart`) insère l'action juste avant l'action dont le `debugLabel`
  vaut `'detail_more'` (le « ⋮ » upstream, `action_buttons.dart`), et l'ajoute en fin de liste si « ⋮ » est absent.
  Le hook `// FORK: demande-saisons-manquantes` d'`action_buttons.dart` reste **identique** : zéro ligne upstream
  modifiée par cette fonctionnalité. Raison : repérer « ⋮ » par son `debugLabel` évite d'ajouter un paramètre
  `more:` au hook (une ligne upstream de plus) ; le risque de renommage upstream est couvert par un garde de test (T2).
- **Largeur** : `fits([...actions, fork])` est conservé tel quel ; la largeur estimée ne dépend pas de la position
  (même `actionSize` et même `gap`), seul l'ordre de la liste renvoyée change. La règle « rangée complète seulement »
  (`identical(actions, allActions)`) et `noteRowFull` sont inchangées (CA5).
- **Focus (CA3, CA4)** : rien à changer dans `FocusableActionBar`. Toutes les actions de la rangée ont un `debugLabel`
  (`detail_play`, …, `detail_watchlist`, `detail_more`, `fork_season_request`) ; l'arrivée du bouton change la
  longueur de `actions`, donc `_rebindNodes` réassocie chaque nœud par identité (`_actionIdentity` = `debugLabel`)
  et les lignes sont clées par binding (`ObjectKey(_focusBindings[index])`) : le nœud de « ⋮ » glisse d'une place en
  gardant son focus, celui de Lire ne bouge pas. Le menu « ⋮ » utilise un `GlobalKey` (`_contextMenuKey`), donc son
  état suit le déplacement. La convention « emplacement fixe » (conventions-code, TV) ne s'applique pas ici :
  elle vise les actions sans identité stable ; la spec accepte explicitement le glissement de « ⋮ » (CA4).

## Tâches

### T1 — Cloche et insertion avant « ⋮ »
- Complexité : S
- Dépend de : —
- Fichiers : modifier `lib/fork/season_requests/season_request_action.dart`
- À faire :
  - Dans `forkSeasonRequestAction`, remplacer `Symbols.download_rounded` par `Symbols.notifications_rounded`
    (garder `const AppIcon(..., fill: 1)`, `tooltip: t.seerr.request`, `debugLabel: 'fork_season_request'`).
  - Ajouter en tête de fichier `const String forkDetailMoreActionLabel = 'detail_more';` (public, pour les tests), avec
    un commentaire anglais : « debugLabel of the upstream ⋮ action in action_buttons.dart ».
  - Dans `forkWithSeasonRequest`, quand l'ajout est accepté, renvoyer une nouvelle liste où `fork` est inséré à
    l'index de la première action dont `debugLabel == forkDetailMoreActionLabel` ; si aucune, l'ajouter en fin.
    Ne jamais modifier la liste reçue (`allActions` est réutilisée par l'upstream). Mettre à jour la doc du helper
    (« Inserts [fork] right before ⋮ … ») et le commentaire d'en-tête du fichier.
  - Ne pas toucher `lib/screens/media_detail/action_buttons.dart`.
- Tests : `test/fork/season_requests/season_request_action_test.dart`, groupe `forkWithSeasonRequest` :
  - renommer « appends when the full row fits » en « inserts before ⋮ when the full row fits » : `all = [a, b, more]`
    avec `more = FocusableAction(debugLabel: forkDetailMoreActionLabel, …)` → `[a, b, fork, more]`, et la liste
    `all` est inchangée (longueur 3) ;
  - nouveau cas « no ⋮: appended at the end » : `[a, b]` → `[a, b, fork]` ;
  - les cas « no fork action », « compact row », « not enough width » restent tels quels.
  - Widget test « no action while loading… » : ajouter `expect(find.byIcon(Symbols.notifications_rounded),
    findsOneWidget)` et `expect(find.byIcon(Symbols.download_rounded), findsNothing)` sur le bouton (CA1).
    Rechercher l'icône via `find.descendant(of: find.byTooltip(t.seerr.request), matching: find.byType(AppIcon))` puis
    vérifier `.icon` si `find.byIcon` ne traverse pas `AppIcon`.
- Critères d'acceptation couverts : CA1, CA2 (unitaire)

### T2 — Tests de la fiche : ordre, D-pad, arrivée du bouton, garde upstream
- Complexité : M
- Dépend de : T1
- Fichiers : modifier `test/fork/season_requests/detail_hook_test.dart` et `test/fork/season_requests/hooks_test.dart`
- À faire :
  - `detail_hook_test.dart`, test « partial series (${backend.name}) … » : renommer en « the button sits right
    before ⋮ … » ; la marche à Droite doit finir par `['fork_season_request', 'detail_more']` (CA2 : ⋮ dernier).
    Puis, depuis `detail_more`, Gauche → `fork_season_request`, Gauche → l'action qui précède dans la marche à Droite
    (`stops[stops.length - 3]`, sans coder `detail_watchlist` en dur), Droite → `fork_season_request`, Droite →
    `detail_more` (CA3).
  - Nouveau test, pour les deux backends : `tvGate = Completer<void>()`, `pumpDetail`, `requestFocusOnFirst()`, puis
    Droite jusqu'à `detail_more` (boucle bornée comme l'existant) **avant** `tvGate!.complete()` ; après l'arrivée du
    bouton : `focusLabel() == 'detail_more'`, et le centre X de « ⋮ » (`find.byTooltip` de ⋮ ou le widget du
    `debugLabel`) a augmenté, celui de Lire est inchangé (CA4 « le focus suit ⋮ »). Le cas « focus sur Lire » est
    déjà couvert par le test existant (`expect(focusLabel(), 'play_button')`).
  - CA1c (Fire Stick 960×540) : ajouter que `requestButton()` est à gauche de ⋮ (comparer les `dx`).
  - `hooks_test.dart` : nouveau test « action_buttons.dart still labels ⋮ as forkDetailMoreActionLabel » :
    la source contient `debugLabel: '$forkDetailMoreActionLabel'` exactement une fois. C'est le garde qui casse si
    l'upstream renomme le label lors d'une fusion. Le test existant sur les lignes marquées reste inchangé (le hook ne
    bouge pas).
- Tests : `scripts/run_tests.sh test/fork/season_requests/`
- Critères d'acceptation couverts : CA2, CA3, CA4, CA5 (non-régression)

## Vérification globale

```bash
export PATH="$HOME/development/flutter-3.47.1/bin:$PATH" JAVA_HOME=/opt/homebrew/opt/openjdk@21
dart format lib/fork/season_requests/season_request_action.dart test/fork/season_requests/
dart run scripts/checks/check_analyzer.dart
bash scripts/ci_guard_checks.sh
scripts/run_tests.sh test/fork/season_requests/
scripts/run_tests.sh            # suite complète (le helper est appelé par la fiche upstream)
```

Recette TV (Fire Stick .173, APK `armeabi-v7a` signé clé définitive) ; sauf mention, résultat **visuel** :

1. Série partielle, Overseerr connecté : la rangée finit par « … favori, cloche, ⋮ » ; cloche, pas de flèche ;
   le bouton Télécharger garde sa flèche (CA1, CA2). Journal : `SeasonRequest: visible` si le niveau debug est
   journalisé, sinon visuel.
2. À l'ouverture, ne rien toucher : la cloche apparaît, ⋮ glisse, le focus reste sur Lire (CA4).
3. Rouvrir la fiche et aller tout de suite sur ⋮ avant l'arrivée de la cloche : le focus reste sur ⋮ après le
   glissement (CA4 ; difficile à déclencher en 0,4 s, acceptable si non reproductible, couvert par T2).
4. D-pad : cloche → Droite = ⋮, Gauche = favori/vu ; ⋮ → Gauche = cloche (CA3).
5. OK sur la cloche : la fenêtre de demande s'ouvre ; Retour → focus sur la cloche (CA5).
6. Série complète, film, Overseerr déconnecté : pas de cloche, ⋮ ne bouge pas (CA4, CA5).

## Risques restants

- **Renommage upstream de `'detail_more'`** : le bouton retomberait en fin de rangée sans erreur ; le garde de T2
  (`hooks_test.dart`) fait échouer la CI à la fusion.
- **Glissement de ⋮** : accepté par la spec ; le focus est préservé par l'identité `debugLabel`, aucun risque de perte
  identifié dans `_rebindNodes`.
- Aucun impact marque, Play, natif ni traduction.
