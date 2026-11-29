# Plan technique — cloche-demander-explorer

Spec : docs/produit/specs/cloche-demander-explorer.md (suite de `bouton-demande-cloche`, plan
docs/technique/bouton-demande-cloche/plan.md)
Statut : approuvé (voie courte, architecte unique)       Pilote : architecte-app

## Décisions

- **Périmètre (décision utilisateur, prime sur le brouillon de la spec)** : seul le bouton « Demander » de la fiche
  Explorer passe à la cloche. Le bouton de validation de la fenêtre de demande (`lib/widgets/seerr_request_sheet.dart`,
  `Symbols.download_rounded` ligne ~645) **garde sa flèche** : CA2 et la partie « fenêtre de demande » de CA3 sont hors
  périmètre. Q1 de la spec est donc tranchée par « non ».
- **Icône** : `Symbols.notifications_rounded`, déjà importé dans `lib/screens/catalog_item_detail_screen.dart`
  (`material_symbols_icons`). Le remplissage est identique sans rien écrire : `FocusableAction.iconFill` vaut `1.0`
  par défaut et `FocusableActionBar` rend `AppIcon(action.icon, fill: action.iconFill, …)`, soit exactement
  `AppIcon(Symbols.notifications_rounded, fill: 1)` comme `forkSeasonRequestAction`
  (`lib/fork/season_requests/season_request_action.dart`). Taille par défaut (24) identique aussi.
- **Crochet upstream : 1 ligne modifiée, pas de constante fork.** Une constante partagée (`forkRequestIcon` dans
  `lib/fork/…`) imposerait un import de plus dans le fichier upstream (2 lignes marquées au lieu d'1) pour un gain
  nul : la parité des deux cloches est garantie par le test de garde (T1), qui référence le symbole par son nom.
- **Focus, ordre, conditions d'affichage (CA4)** : inchangés. Le `debugLabel: 'catalog_request'` (identité stable de
  la rangée) et le `tooltip: t.seerr.request` (nom affiché au focus) ne bougent pas ; seule la valeur `icon` change,
  ce qui ne modifie ni la longueur de `actions` ni les nœuds de focus.
- **Pas de journal** : le test widget vérifie l'icône rendue.

## Tâches

### T1 — Cloche sur le bouton « Demander » de la fiche Explorer, avec garde et test widget
- Complexité : S
- Dépend de : —
- Fichiers :
  - modifier `lib/screens/catalog_item_detail_screen.dart` (1 ligne)
  - créer `test/fork/cloche_demander_explorer/hooks_test.dart`
  - modifier `test/fork/search_seerr/search_screen_seerr_test.dart` (fichier du fork, ajout d'un test)
- À faire :
  - Dans `catalog_item_detail_screen.dart`, dans le `FocusableAction(debugLabel: 'catalog_request', …)` (bloc
    `if (_requestSource case final SeerrCatalogSource seerr when tmdbId != null)`, vers la ligne 1533), remplacer
    `icon: Symbols.download_rounded,` par
    `icon: Symbols.notifications_rounded, // FORK: cloche-demander-explorer`.
    Ne rien changer d'autre (pas de `iconFill`, pas d'import). Lancer `dart format` sur le fichier et vérifier que le
    marqueur reste sur la même ligne que `icon:`.
  - Ne pas toucher `lib/widgets/seerr_request_sheet.dart` ni `lib/fork/season_requests/season_request_action.dart`.
  - Garde `test/fork/cloche_demander_explorer/hooks_test.dart` (en-tête
    `// FORK: cloche-demander-explorer — guard on the upstream hook line of the Explore detail screen`), qui lit
    `lib/screens/catalog_item_detail_screen.dart` avec `File(...).readAsLinesSync()` :
    1. exactement une ligne contient `debugLabel: 'catalog_request'` ;
    2. dans les 3 lignes qui suivent, une ligne contient `icon: Symbols.notifications_rounded` **et**
       `FORK: cloche-demander-explorer` ;
    3. le fichier ne contient plus `Symbols.download_rounded` (CA3 pour la fiche Explorer) ;
    4. parité avec la fiche série : `lib/fork/season_requests/season_request_action.dart` contient
       `AppIcon(Symbols.notifications_rounded, fill: 1)` (si quelqu'un change la cloche d'un côté, le garde casse).
    Ce garde casse si une fusion upstream écrase la ligne.
  - Test widget dans `search_screen_seerr_test.dart`, nouveau `testWidgets('cloche-demander-explorer CA1: the Explore
    detail Request button shows the bell, not the download arrow', …)`, construit comme le test « CA15 and CA16 »
    (`_pump(tester, items: [_srv('900', 'Film Zeta')], seerrBody: _page([_movie(405, 'Film Inconnu')]))`,
    `_search`, `_focusTitle(tester, 'Film Inconnu')`, OK, `pumpAndSettle`) puis :
    - `expect(find.byType(CatalogItemDetailScreen), findsOneWidget)` ;
    - `final request = find.byTooltip(t.seerr.request); expect(request, findsOneWidget);` (la session du test a
      `SeerrPermission.admin`, `_movie` porte un tmdb id) ;
    - `final icon = tester.widget<AppIcon>(find.descendant(of: request, matching: find.byType(AppIcon)));`
      `expect(icon.icon, Symbols.notifications_rounded); expect(icon.fill, 1);` ;
    - `expect(find.descendant(of: find.byType(CatalogItemDetailScreen), matching: find.byIcon(Symbols.download_rounded)), findsNothing)` ;
    - `expect(env.seerr.posts, 0)`.
    Si `find.byTooltip` ne trouve pas le bouton parce que l'action bar n'est pas encore construite, ajouter un
    `await tester.pump(const Duration(seconds: 1)); await tester.pumpAndSettle();` avant les assertions ; ne pas
    changer le code de production pour faire passer le test.
- Tests : `scripts/run_tests.sh test/fork/cloche_demander_explorer/ test/fork/search_seerr/search_screen_seerr_test.dart test/screens/catalog_item_detail_screen_test.dart test/fork/season_requests/`
  (le test upstream `catalog_item_detail_screen_test.dart`, groupe « Seerr request action », ne vérifie que le
  tooltip : il doit rester vert sans modification).
- Critères d'acceptation couverts : CA1, CA3 (fiche Explorer), CA4

## Vérification globale

```bash
export PATH="$HOME/development/flutter-3.47.1/bin:$PATH" JAVA_HOME=/opt/homebrew/opt/openjdk@21
dart format lib/screens/catalog_item_detail_screen.dart test/fork/cloche_demander_explorer/hooks_test.dart test/fork/search_seerr/search_screen_seerr_test.dart
dart run scripts/checks/check_analyzer.dart
bash scripts/ci_guard_checks.sh
scripts/run_tests.sh test/fork/ test/screens/catalog_item_detail_screen_test.dart
```

TV (Fire Stick .173, APK `armeabi-v7a` signé avec la clé définitive) : Recherche → un film absent du serveur → fiche
Explorer : le bouton montre une cloche pleine identique à celle d'une série partielle du serveur, « Demander » au
focus, même bouton focalisé à l'ouverture ; OK ouvre la fenêtre (validation toujours avec la flèche, voulu) ; Retour
rend le focus à la cloche. Idem avec une série absente.

## Risques restants

- Incohérence assumée, voulue par l'utilisateur : la validation de la fenêtre de demande garde la flèche de
  téléchargement (CA3 de la spec non atteint pour cette fenêtre). À refléter dans la spec (le PO la met à jour).
- Fusion upstream : si Plezy change l'icône ou restructure ce `FocusableAction`, le garde T1 casse et signale la ligne
  à reporter.
