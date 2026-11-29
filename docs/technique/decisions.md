# Décisions d'architecture durables

Chaque décision s'applique à tout le fork tant qu'une décision ultérieure ne la remplace pas explicitement. Une
proposition qui s'en écarte doit le dire et justifier pourquoi.

## D1 — Identité de l'app (2026-11-26)
Contexte : le nom et le logo Plezy ne sont pas couverts par la GPL (`TRADEMARKS.md`) ; l'identifiant d'une app ne peut
plus changer après sa première publication. Décision de l'utilisateur (spec `nouvelle-identite`, P7).
Décision : nom affiché `Popkino` ; identifiant `io.github.adrien24.popkino` sur toutes les plateformes (Android
`applicationId`, bundle iOS/macOS/tvOS, `APPLICATION_ID` Linux, id Flatpak) ; extension tvOS
`io.github.adrien24.popkino.TopShelfExtension`, App Group `group.io.github.adrien24.popkino` ; schéma d'URL
`popkino://` ; dépôt `adrien24/popkino` ; flux de mise à jour
`https://cdn.jsdelivr.net/gh/adrien24/popkino@appcast/appcast.xml` ; éditeur affiché `adrien24`.
Conséquences : ces valeurs ne changent plus après la release 1.0.0. Côté Dart, elles vivent dans
`lib/fork/fork_identity.dart` ; côté natif, dans les fichiers de chaque plateforme, contrôlés par
`scripts/fork/check_identity.py`.

## D2 — Emplacement du code propre au fork (2026-11-26)
Contexte : fusionner régulièrement `edde746/plezy` sans conflit inutile.
Décision : code Dart du fork dans `lib/fork/`, tests dans `test/fork/`, outillage dans `scripts/fork/`, sources de
marque (logo, couleurs) dans `branding/`, documentation dans `docs/`. Un nouveau fichier est toujours préféré à la
modification d'un fichier upstream.
Conséquences : `grep -rn "FORK:"` et ces dossiers donnent l'inventaire complet des écarts avec l'upstream.

## D3 — Modifications de fichiers upstream : en place, petites, marquées (2026-11-26)
Contexte : renommer au moment du build ferait livrer un code différent de celui testé ; supprimer du code upstream
crée des conflits modify/delete.
Décision : on modifie la ligne concernée et on la marque `FORK: <raison>` dans la syntaxe de commentaire du fichier
(`//`, `#`, `<!-- -->`). Les fichiers sans commentaire possible (pbxproj, JSON, binaires) sont couverts par la garde
(D8). Les **identifiants internes de Plezy sont conservés** (package Dart `plezy`, package Kotlin `com.edde746.plezy`,
`PlezyActivity`, canaux `com.plezy/*`, préfixe `plezy_` des identifiants de contenu de la rangée Android TV, binaire
Linux `plezy`, noms de fichiers `assets/plezy.*`, `plezy.icon`, `tv_banner.png`) : on remplace les **valeurs visibles et
les contenus**, pas les noms internes.
Conséquences : les conflits de fusion se limitent aux lignes marquées ; les images remplacées se résolvent en gardant
la version du fork puis en relançant `scripts/fork/generate_brand_assets.py`.

## D4 — Services du projet Plezy neutralisés par des constantes Dart, pas supprimés (2026-11-26)
Contexte : `build.yml` (upstream) passe `ENABLE_DONATIONS=true` et `SUPPORTER_MODE`, `deploy.py` force
`ENABLE_SENTRY=true` ; `flutter test` tourne sans `--dart-define`. Supprimer MAL/AniList toucherait ~97 fichiers.
Décision : chaque service Plezy (Sentry, envoi de journaux, Discord, dons, achat supporter, icônes alternatives,
MAL/AniList, correspondances d'anime, migrations héritées) est coupé au point d'entrée par une constante `const` de
`lib/fork/fork_features.dart`. La base réseau `plezyServerBaseUrl` pointe vers un domaine `.invalid`. Les drapeaux de
CI upstream (`ENABLE_DONATIONS`, `ENABLE_SENTRY`, `SUPPORTER_MODE`) restent dans `build.yml` mais sont sans effet. Les
tests upstream d'une fonction retirée sont marqués `skip:` (constante `forkRemovedSkip`), pas supprimés.
Conséquences : réactiver un service (backlog `services-suivi`) = passer une constante à `true` et fournir notre
propre serveur.

## D5 — Secrets de build (2026-11-26)
Décision : les seuls `--dart-define` propres au fork sont préfixés `POPKINO_` et lus uniquement dans `lib/fork/`
(`POPKINO_TRAKT_CLIENT_ID`, `POPKINO_TRAKT_CLIENT_SECRET`, `POPKINO_SIMKL_CLIENT_ID`, `POPKINO_MDBLIST_CLIENT_ID`).
Une valeur vide masque la fonction. En CI, ils viennent des secrets GitHub du même nom sans préfixe ; en local, de
`popkino_secrets.json` (ignoré par git) via `--dart-define-from-file`.

## D6 — Traductions dérivées par script (2026-11-26)
Décision : dans le fork, `lib/i18n/*.i18n.json` ne s'éditent jamais à la main. Ils sont produits par
`scripts/fork/rebrand_i18n.py` à partir de la version upstream, de `lib/fork/i18n/` (surcouche, clés `fork.*`) et de
`lib/fork/i18n/rebrand_rules.json`. Le script finit par la normalisation de `scripts/checks/clean_translations.py`.
Ordre obligatoire : script → `scripts/codegen.sh` → commit des JSON et des `strings_*.g.dart`. En conflit de fusion :
version upstream, puis relancer le script.
Conséquences : un script de génération n'est justifié que par le volume ou la grammaire (traductions, images) ;
partout ailleurs, édition en place + garde.

## D7 — Deux canaux de distribution, un seul code (2026-11-26)
Décision : les versions GitHub sont construites avec `--dart-define=ENABLE_UPDATE_CHECK=true` ; toute version store
(AAB Play, Amazon, App Store, Microsoft Store) est construite **sans** ce define (pas de mise à jour hors store,
`regles-fork` §3). Pas de flavor Gradle tant que le manifeste n'a pas à différer entre les canaux. La permission
`com.android.vending.BILLING` est retirée du manifeste (l'app est gratuite).

## D8 — Gardes d'identité (2026-11-26)
Décision : deux gardes complémentaires, sans recouvrement. `test/fork/*_test.dart` couvre `lib/` et `lib/i18n/`
(URL Plezy, identifiants des trackers, valeurs « Plezy », valeurs à l'exécution). `scripts/fork/check_identity.py`
couvre tout le reste (manifestes, plist, pbxproj, rc, CMake, packaging, workflows, clés publiques) et vérifie que les
valeurs natives égalent celles de `lib/fork/fork_identity.dart`. Branchement sans nouveau workflow : `scripts/run_tests.sh`
pour les tests Dart, et le glob `scripts/*/test_*.py` de `scripts/ci_guard_checks.sh` pour les scripts du fork.
Conséquences : un `scripts/fork/test_*.py` ne doit dépendre que de Python 3 standard (il tourne sur le runner
`ubuntu-latest` de `ci.yml` sans outil d'image).

## D9 — Clés de signature et secrets (2026-11-26)
Décision : clé Android RSA 4096 au format PKCS12, alias `popkino`, mêmes mots de passe pour le magasin et la clé ;
clé Ed25519 unique pour Sparkle (macOS) et WinSparkle (Windows). Toutes appartiennent à l'utilisateur, sont rangées
dans les secrets GitHub aux noms utilisés par l'upstream (`ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`,
`ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`, `SPARKLE_PRIVATE_KEY`) et sauvegardées hors de GitHub. Elles ne sont
jamais commitées. Les secrets Apple, `BUGS_ADMIN_TOKEN` et `WINGET_TOKEN` ne sont pas créés.
Conséquences : perdre une clé empêche toute mise à jour des installations existantes.

## D10 — Version propre au fork (2026-11-26)
Décision : numérotation indépendante de Plezy, en `X.Y.Z+N` dans `pubspec.yaml`, à partir de `1.0.0+1` ; le tag de
release est `X.Y.Z` (numérique, sans préfixe ni suffixe, exigé par `UpdateService` et `build.yml`).
Conséquences : la ligne `version:` de `pubspec.yaml` est en conflit à chaque montée de version upstream ; on garde
toujours la nôtre.

## D11 — Changer un comportement upstream par un crochet « null = upstream » (2026-11-26)
Contexte : `langues-preferees` modifie l'ordre de sélection des pistes (`TrackSelectionService`), un fichier upstream
très remanié dont le mainteneur considère l'ordre comme voulu (#1615) ; l'écart est donc permanent.
Décision : la logique du fork vit dans `lib/fork/` en fonctions pures ; le fichier upstream ne contient qu'un appel
marqué `// FORK: <slug> — <raison>` dont le résultat `null` laisse l'upstream décider. On n'ajoute aucune valeur aux
enums upstream (les `switch` exhaustifs restent intacts) ; une décision du fork réutilise une valeur existante.
Conséquences : un conflit de fusion se limite à replacer l'appel ; les tests `test/fork/` signalent un crochet perdu.

## D4 (extension) — Tests upstream dont le comportement est changé par le fork (2026-11-26)
Décision : un test upstream dont le résultat change volontairement à cause du fork n'est ni supprimé ni réécrit ; il
reçoit `skip: forkChangedSkip` (`test/fork/fork_test_utils.dart`) et figure nominativement, avec le CA qui le justifie,
dans `forkChangedSkipAllowlist` et dans le `plan.md` de la fonctionnalité. Une garde (`test/fork/fork_changed_skip_guard_test.dart`)
échoue si le nombre de `forkChangedSkip` hors de `test/fork/` diffère de cette liste. Le comportement du fork est testé
dans `test/fork/`.
Conséquences : un `skip` ajouté lors d'une fusion ne peut pas masquer une régression upstream sans mise à jour visible
de la liste.

## D6 (extension) — Surcharge d'une clé de traduction upstream (2026-11-26)
Décision : la surcouche `lib/fork/i18n/<locale>.json` peut, en plus des clés `fork.*`, **surcharger une clé upstream
existante** quand seul le texte change (premier cas : `accountPreferences.autoSelectAudioDescription`). La surcharge est
signalée dans le `_comment` de `lib/fork/i18n/rebrand_rules.json`. Les langues non surchargées gardent le texte upstream.
Conséquences : aucun changement Dart pour un correctif de libellé ; à la fusion, relire les clés surchargées si
l'upstream change leur sens.

## D12 — Règles de choix de pistes du fork (2026-11-26)
Contexte : `langues-preferees`, `meilleure-piste-audio` et `sous-titres-mal-etiquetes` empilent des règles sur le même
choix automatique ; une mesure sur la Fire Stick (TV LG seule annonçant 8 canaux, Dolby, DTS) montre que la sortie
audio réelle n'est pas détectable.
Décision : toutes les règles de choix automatique de pistes du fork vivent dans `lib/fork/preferred_languages.dart`
(et ses fichiers d'aide dans `lib/fork/`), derrière les crochets de D11, sans nouvelle ligne upstream. Elles s'appuient
sur des réglages existants (« Canaux audio », préférences du compte) plutôt que sur une détection matérielle ou un
nouveau réglage, se taisent (`null`) quand une information manque, et ne lisent que les métadonnées de l'auteur du
fichier (`title` de la ligne serveur ou du conteneur), jamais les libellés calculés par le serveur (`displayTitle`,
`extendedDisplayTitle`).
Conséquences : un nouveau besoin de choix de piste s'ajoute à ce fichier ; une détection de l'installation audio
(par exemple PCM 5.1 via `AudioTrack.isDirectPlaybackSupported`) serait une fonctionnalité à part, testée sur matériel.

## D7 (amendement) — Le manifeste diffère entre canaux, toujours sans flavor (2026-11-28)
Contexte : `bouton-mise-a-jour` ajoute `REQUEST_INSTALL_PACKAGES` et un installeur Kotlin, interdits sur Google Play.
Un flavor serait une seconde bascule, désynchronisable avec `ENABLE_UPDATE_CHECK`.
Décision : `ENABLE_UPDATE_CHECK=true` reste l'unique bascule. Gradle la lit dans `-Pdart-defines` (ou
`-PpopkinoSideload=true` pour `./gradlew` direct en CI) et ajoute alors `android/app/src/sideload/` (manifeste avec la
permission, Kotlin). Sinon, il ajoute `src/nosideload/` (no-op). Une tâche `bundle*` ou un build `AMAZON` avec ce
define échoue. Le choix est sûr par défaut : sans le define, ni permission, ni code d'installation.
Conséquences : `scripts/fork/test_sideload_isolation.py` vérifie que rien de l'installeur ne sort de `src/sideload*/`.
La CI teste la variante sideload (`testDebugUnitTest -PpopkinoSideload=true`) et compile l'autre (`lintDebug`).

## D10 (amendement) — Numéro de build (2026-11-28)
Contexte : avec `--split-per-abi`, versionCode = ABI × 1000 + N ; des APK 0.2.0+5 sont déjà installés.
Décision : `N` ne redescend jamais sous le plus grand N déjà publié (5 au 2026-11-28 ; la 1.0.0 sera au moins `+6`)
et reste inférieur à 1000. Le tag reste `X.Y.Z` sans préfixe ; les anciens tags `v0.x` restent et sont acceptés par
la vérification. Les APK de release s'appellent `popkino-android-<abi>-<X.Y.Z>.apk` (APK nus, plus de `.tar.gz`).

## D13 — Fonctionnalités du fork : dossier, état, constante éliminable (2026-11-28)
Contexte : `bouton-mise-a-jour` est la première fonctionnalité du fork à plusieurs fichiers, avec un état et un
code interdit dans les versions store.
Décision :
- une fonctionnalité du fork de plus de 2 fichiers vit dans `lib/fork/<sujet>/` (tests dans `test/fork/<sujet>/`) ;
- son état global est un `ChangeNotifier` singleton, exposé derrière la même constante (collection-if
  `if (k…) ChangeNotifierProvider.value(...)`) dans le `MultiProvider` de `lib/main.dart` (une ligne `// FORK:`).
  Le singleton n'est jamais référencé hors d'un test de cette constante, sinon l'AOT le garde dans les autres builds. Il est lu dans les fichiers upstream par
  `context.watch<T?>()` ou `read<T?>()` (nullable), pour que les tests upstream sans ce provider restent verts ;
- un code réservé à une distribution est gardé par une constante
  `const bool k… = bool.fromEnvironment(...)`, testée en tête de chaque point d'entrée, avec un forçage de test
  limité à `kDebugMode`. L'AOT l'élimine alors des autres builds, ce qui se vérifie par `strings libapp.so`.
Conséquences : un crochet upstream reste une ligne (D11) ; une garde `test/fork/` vérifie les crochets et le test de
constante.

## D14 — Code natif Android du fork (2026-11-28)
Décision : le Kotlin propre au fork vit dans le package `com.edde746.plezy.fork`. Il est enregistré par l'unique
appel `ForkPlugins.register(flutterEngine)` de `PlezyActivity.configureFlutterEngine`. Le code propre à un canal de
distribution vit dans `android/app/src/<canal>/`, ajouté par le bloc `FORK` en fin de `build.gradle.kts` (D7
amendé). Les canaux de méthodes nouveaux du fork sont nommés `popkino/<sujet>` ; les canaux upstream `com.plezy/*`
restent inchangés (D3).

## D15 — Accès à une capacité privée d'une classe upstream (2026-11-28)
Contexte : `demandes-recentes-overseerr` a besoin d'un appel et d'une conversion privés de classes upstream
(`SeerrClient._request`, `SeerrCatalogSource._toDetailCatalogItem`). Les contourner perdrait la session et la
ré-authentification ; les dupliquer ferait diverger en silence des règles fines (états de demande, codes Overseerr ou
Jellyseerr).
Décision : on ajoute à la classe upstream **une** méthode publique courte, nommée d'après l'API (`getRequestsJson`) ou
suffixée `ForFork` (`catalogItemFromDetailsForFork`), marquée `// FORK: <slug> — <raison>`, qui délègue à
l'implémentation privée. On ne duplique pas la logique et on ne contourne pas la classe. Les modèles générés upstream
(`*.g.dart`) ne sont pas étendus : le fork lit les champs manquants dans le JSON brut avec ses propres modèles.
Conséquences : une garde `test/fork/` vérifie la présence de chaque méthode ; à la fusion, on la replace à la fin de sa
section.

## D16 — Cache disque d'une fonctionnalité du fork (2026-11-28)
Contexte : `demandes-recentes-sans-saut` doit garder un petit souvenir d'une session à l'autre, alors que la spec
interdit toute lecture au démarrage. `SharedPreferencesWithCache` charge toutes ses clés au démarrage et entre dans la
sauvegarde Android ; une table `drift` imposerait une migration dans un fichier upstream.
Décision : un souvenir propre au fork, dont la perte est sans gravité, est un fichier JSON versionné (`"v"`) dans
`<getApplicationCacheDirectory()>/popkino_<sujet>/`. Il est lu paresseusement une fois par processus, à la première
utilisation de la fonctionnalité, jamais au démarrage. Il est écrit tout de suite et seulement s'il change, de façon
atomique (`.tmp` puis `rename`), une écriture à la fois (`SerialFutureQueue`), et plafonné. S'il dépend d'un compte,
il porte un propriétaire haché (SHA-256 tronqué) et devient vide quand ce propriétaire change. Un fichier illisible ou
d'une autre version est supprimé et ignoré. Jamais de `JsonPref` pour ces données.
Conséquences : aucun coût au démarrage, aucune donnée sauvegardée hors de l'appareil (formulaire Sécurité des données
inchangé), et un cache vidé par le système ramène simplement au comportement sans souvenir.

## D15 (exception) — Règle copiée d'un `State` privé upstream (2026-11-28)
Contexte : `demande-saisons-manquantes` a besoin de la règle « saison demandable » de la fenêtre de demande Seerr.
Elle est faite de méthodes d'instance du `State` privé `_SeerrRequestSheetState` (`_seasonBlockedLabel`,
`_activeRequests`, `_failedRequests`, `_variantStatus`), qui lisent son état (`_mediaInfo`, `_is4k`, `_product`).
L'exposer par une méthode `ForFork` obligerait à déplacer environ 40 lignes de `seerr_request_sheet.dart`, un
fichier très remanié upstream.
Décision : quand la capacité visée est faite de méthodes d'instance d'un `State` privé, et non d'une classe de
service, le fork peut la recopier en **fonction pure** dans `lib/fork/`. Un commentaire nomme la source copiée
(fichier et méthodes). C'est permis à une condition : un **test de parité** de `test/fork/` exerce le vrai widget
upstream sur une matrice de cas et compare son résultat à celui de la copie. Le premier cas est
`lib/fork/season_requests/season_request_availability.dart` et `test/fork/season_requests/parity_test.dart`.
Conséquences : une divergence de l'upstream fait échouer le test au lieu de passer inaperçue ; à la fusion, on
adapte la copie (ou le test, si seuls les éléments testés du widget ont été renommés). D15 reste la règle par défaut
pour les classes de service.

## D17 — Connaître la pile de navigation (2026-11-29)
Contexte : `fiche-depuis-lecture` doit savoir quel écran se trouve sous le lecteur : la même fiche (CA4) ou la fiche
d'un bonus. Flutter ne donne aucun accès public à la pile d'un `Navigator`.
Décision : le fork connaît la pile par **un seul** `NavigatorObserver`, `ForkRouteHistory`
(`lib/fork/player_details/route_history.dart`). Il est branché par un champ et une entrée de la liste `observers:`
du `Navigator` de profil (`profile_session_screen.dart`, lignes `// FORK:`). On le retrouve par
`ForkRouteHistory.of(navigator)`. Les routes qu'il faut reconnaître sont marquées par un `Expando`
(`forkTagDetailRoute`), une ligne `// FORK:` dans l'écran concerné. Trois conditions :
1. **Lecture seule** : l'observateur et ses marques ne déclenchent aucune navigation. Le fork ne navigue pas plus
   que l'upstream, à une exception près : le retrait de la fiche identique sous le lecteur
   (`fiche-depuis-lecture`, CA4).
2. Une route sort de la liste à `didPop`, `didRemove` et `didReplace` (remplacée à la même position).
3. **Un seul observateur du fork par `Navigator`**, réutilisé par les fonctionnalités suivantes. On ne crée pas de
   second observateur ; on étend celui-ci, ou on ajoute une marque.
Conséquences : un chemin qui pousse sur un autre `Navigator` (racine) n'est pas observé. La fonctionnalité doit alors
garder un comportement par défaut sûr (ici, pas de dédoublonnage, pas de bouton pour un clip). Le déplacer vers
`lib/fork/navigation/` sera à faire quand une deuxième fonctionnalité s'en servira.

## D18 — Une seule règle et un seul dessin de badge Overseerr (2026-11-29)
Contexte : `recherche-seerr` affiche, après `demandes-recentes-overseerr`, l'état Overseerr d'un titre sur une
deuxième surface. Deux règles divergeraient en silence (codes Overseerr et Jellyseerr, demandes périmées).
Décision : toute surface du fork qui montre l'état Overseerr d'un titre passe par `forkRequestBadgeFor` (la règle) et
`forkRequestBadgeOverlay` (le dessin), dans `lib/fork/recent_requests/recent_request_badge.dart`. Une surface peut
seulement **restreindre** les badges retenus, comme la ligne du serveur dans la recherche, qui ne garde que
« Partiel ». Elle n'en invente aucun.
Conséquences : un changement de règle ou de couleur s'applique partout. Ce fichier sera déplacé vers
`lib/fork/seerr/` quand une troisième surface s'en servira.

## D19 — Décorer des cartes upstream sur un seul écran (2026-11-29)
Contexte : `recherche-seerr` doit poser un badge, parfois en retard, sur des lignes `MediaCard` du serveur, sans
toucher aux autres écrans.
Décision : l'écran concerné pose un `InheritedWidget` du fork autour de ses cartes. La carte le lit par un crochet
« null = upstream » (D11) d'une ligne. On ne marque pas les `MediaItem` du serveur (pas de clé `raw`, pas
d'`Expando`), pour que rien ne suive l'élément vers les fiches, que `updateItem` n'efface rien, et qu'une mise à jour
tardive ne remplace aucun élément (focus conservé). La clé `raw` reste réservée aux éléments que le fork fabrique
lui-même, comme ceux de la rangée « Demandes récentes ».
Conséquences : hors de l'écran qui pose la portée, le crochet ne fait rien et les tests upstream restent inchangés.

## D20 — Intercepter une touche avant l'arbre de focus (2026-11-29)
Contexte : `touche-menu-sous-titres` doit prendre la touche Menu dans le lecteur alors que tout widget focalisé
(`FocusableWrapper`, `FocusableListTile`) la consomme. Un gestionnaire `HardwareKeyboard` ne bloque pas l'arbre de
focus, et les touches simulées (télécommande compagnon, manette) ne passent pas par lui.
Décision : le fork a **un seul** intercepteur, `ForkKeyInterceptor` (`lib/fork/menu_tracks/key_interceptor.dart`).
Il enveloppe une fois `keyEventManager.keyMessageHandler` (touches natives), et `_dispatchKeyEvent` du simulateur
l'appelle par une ligne `// FORK:` (touches simulées). Il ne prend une touche que si une fonctionnalité attachée la
réclame ; sinon il rend la main sans rien changer. Une nouvelle fonctionnalité qui doit prendre une touche
s'enregistre auprès de lui, elle n'ajoute pas une seconde enveloppe. Il sera déplacé vers `lib/fork/input/` quand
une deuxième fonctionnalité s'en servira.
Conséquences : les gestionnaires `HardwareKeyboard` (mode clavier, manette) voient toujours la touche ; l'arbre de
focus ne la voit plus quand le fork la prend, **appui, répétitions et relâchement compris**.
