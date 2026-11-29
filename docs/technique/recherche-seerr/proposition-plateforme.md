# Proposition plateforme — recherche-seerr

Auteur : architecte-plateforme. Périmètre : réseau et délais, performances et mémoire sur la Fire TV Stick
(`armeabi-v7a`, Android 11), build, permissions et règles Play, et une recette sur TV **sans vraie demande Overseerr**.
L'architecture Dart (fusion des listes, tri, dédoublonnage, badges, focus) revient à `architecte-app`. Ce document
fixe des **budgets et des garde-fous** que sa proposition doit respecter.

## Compréhension de la spec

L'écran « Recherche » mélange les titres du serveur et jusqu'à 20 films et séries d'Overseerr, en une seule liste
triée, avec un badge d'état. Il attend Overseerr au plus 2 s après le serveur. Au-delà, il ajoute les titres en fin
de liste sans déplacer le focus. Sans Overseerr, rien ne change.

Critères qui touchent mon périmètre :
- **CA4** : 20 titres au plus → **1 seul appel `/search`** (page 1).
- **CA10, CA11, CA14, CA21** : la fenêtre de 2 s, l'arrivée tardive, Overseerr injoignable.
- **CA12** : une réponse tardive d'une ancienne saisie n'est jamais affichée.
- **CA20** : sans Overseerr, aucun appel et aucune attente.
- **CA22** : serveur injoignable, donc message actuel.
- **CA6 et CA9** : lisibilité à 3 m sur la Fire Stick.
- **CA17** : badge à jour à la recherche suivante (fraîcheur des caches).
- La contrainte « aucune différence entre versions GitHub et store ».
- La consigne de recette « aucune vraie demande envoyée ».

## Existant

Lu dans le code :

- `lib/mixins/debounced_media_search.dart` : la saisie relance la recherche **après 500 ms sans frappe**. Au D-pad,
  avec le clavier à l'écran, les lettres sont espacées de plus de 500 ms : chaque lettre déclenche donc une
  recherche. Les ordres de réponse sont protégés par `_searchGeneration`, et `onSearchInvalidated` annule la
  recherche serveur en vol (`AbortController`).
- `lib/screens/search_screen.dart` : `performSearchQuery` lit d'abord `hasConnectedServers` (sinon
  `_SearchUnavailableException`, CA22). Il appelle ensuite `searchAcrossServers` avec abandon possible. Le budget par
  serveur est de 20 s (`MediaServerTimeouts.searchServerDeadline`).
- `lib/services/seerr/seerr_client.dart` : `search(query, page)` fait `GET /search` (TMDB, résultats mélangés, dont
  des personnes) et renvoie `SeerrPage<SeerrMedia>`, sans le JSON brut. `_request` **n'accepte ni délai ni
  abandon**. Chaque appel vit donc jusqu'à `SeerrConstants.requestTimeout` = **30 s**, et la ré-authentification
  silencieuse ajoute jusqu'à 20 s (`authTimeout`). Le fichier est très actif upstream (10 commits depuis août).
- `lib/services/seerr/seerr_http_client.dart` : `send` journalise `Seerr <METHODE> <chemin> -> <code> (<ms>ms)` en
  `appLogger.d`. Ces lignes sont visibles en release quand les journaux de débogage sont activés. C'est la base de la
  mesure et du garde-fou de recette.
- `lib/services/catalog/seerr_catalog_source.dart` : `search` fait 1 appel. Les affiches existent en plusieurs
  largeurs (`_tmdbPosterVariants` : w92 à w780), et `media_card.dart:1157` choisit la largeur par `posterFor(targetPx)`.
  La recherche d'Explorer (`catalog_search_screen.dart`) affiche déjà ces `CatalogItem` en `FocusableMediaCard`
  liste : le décodage est dimensionné, sans coût mémoire nouveau.
- `lib/fork/recent_requests/recent_requests_repository.dart` : la liste des demandes de l'utilisateur
  (`GET /request?take=100&requestedBy=`) est attachée au `SeerrClient` par `Expando`. Elle a une fraîcheur de 30 s,
  un délai de 8 s et un cache négatif de 60 s. `invalidateList()` n'est appelé que par
  `season_request_action.dart`, **pas** après une demande faite depuis la fenêtre de demande d'Explorer.
- `lib/fork/recent_requests/server_link.dart` : `parseServerLink(mediaJson)` lit `plexUrl` / `mediaUrl` /
  `ratingKey` / `jellyfinMediaId` d'un média Overseerr. Cela suffit pour relier un titre Overseerr à un élément du
  serveur **sans appel**.
- `lib/widgets/seerr_request_sheet.dart:209` : à l'ouverture, la fenêtre de demande met le focus **directement sur
  le bouton d'envoi** quand l'envoi est possible (`_focusRequestButton`). La fiche Explorer met le focus sur sa
  première action (`catalog_item_detail_screen.dart:161`), c'est-à-dire « Demander ». **Trois OK de suite depuis la
  liste envoient donc une vraie demande.**

API Overseerr/Jellyseerr (`server/entity/Media.ts`, seerr-team/seerr `develop`) : `/search` joint à chaque résultat
le `mediaInfo` issu de `Media.getRelatedMedia`. Ce `mediaInfo` contient `status`, `status4k`, les saisons (relation
chargée d'office), les champs calculés (`downloadStatus`, `plexUrl` / `mediaUrl`) et les colonnes `ratingKey` /
`jellyfinMediaId`. Il ne contient **pas les demandes** (`requests` n'est pas chargée d'office). Seule `getMedia`,
c'est-à-dire la fiche `/movie/{id}` ou `/tv/{id}`, les charge. Les sources confirment l'absence des demandes et la
présence des saisons. La présence de `ratingKey` / `plexUrl` dans la réponse `/search` d'Overseerr (et pas seulement
de Jellyseerr) est déduite des colonnes de l'entité. `architecte-app` doit la confirmer par un test sur une réponse
réelle avant d'en faire la base du dédoublonnage.

## Approche proposée

### 1. Budget réseau d'une recherche

| Appel | Condition | Nombre | Remarque |
|---|---|---|---|
| serveur(s) Plex/Jellyfin | comme aujourd'hui | inchangé | — |
| `GET /search?query&page=1&language` | `catalogClient != null`, au moins un serveur connecté, app en ligne | **1** | lancé **en même temps** que la recherche serveur, pas après |
| `GET /request?…requestedBy` (états Refusé, Échec, etc.) | seulement si `architecte-app` en a besoin pour les badges | **0 ou 1** | réutiliser `ForkRecentRequestsRepository.of(client)` (cache 30 s partagé avec les rangées), lancé lui aussi en parallèle |
| `/movie/{id}`, `/tv/{id}`, `fetchItem` par résultat | — | **0** | **interdit** (voir plus bas) |

- **Aucun appel par résultat.** Une fiche par titre, c'est 20 appels de plus par lettre tapée (environ 7 lettres
  pour « top boy », donc environ 140 appels). Cela rendrait aussi la fenêtre de 2 s intenable sur la Fire Stick.
  Trois besoins se couvrent sans appel :
  - le dédoublonnage (CA2) et l'exclusion des titres disponibles absents des résultats (CA3) : `parseServerLink` sur
    le `mediaInfo` de `/search`, comparé à l'id et au serveur de la ligne ;
  - le badge Disponible / Partiel / Demandé / En attente / En cours : `status`, les saisons et `downloadStatus` du
    `mediaInfo` ;
  - le badge Refusé / Échec des demandes de l'utilisateur : la liste `/request` déjà en cache.

  Si le modèle `SeerrMedia` perd ces champs, il faut une méthode `searchJson(...)` sur `SeerrClient`, sur le modèle de
  `getRequestsJson` (D15). On n'étend pas le `*.g.dart`.
- **Page 1 seulement** : TMDB renvoie 20 résultats par page, personnes comprises. Après filtrage, il en reste 20 au
  plus, ce que CA4 permet. On ne va jamais chercher la page 2.
- **Sans Overseerr (CA20)** : aucun objet créé, aucun minuteur, aucun `await` ajouté. La garde `catalogClient == null`
  est testée avant toute autre chose.
- **Serveur injoignable (CA22)** : la garde actuelle `hasConnectedServers` passe avant le lancement d'Overseerr.
  Aucun appel Overseerr n'est donc lancé pour rien.

### 2. Délais (CA10, CA11, CA14, CA21)

- La fenêtre est un `Timer` de **2 s armé à la réponse du serveur**, et non un `.timeout(2 s)` posé sur l'appel
  Overseerr. Si Overseerr répond avant le serveur, aucune attente ne s'ajoute.
- La réponse est acceptée en retard jusqu'à la fin du transport (30 s, `requestTimeout`), à condition que la
  génération de recherche n'ait pas changé (CA12) et que l'écran soit monté. On n'ajoute pas de délai propre : la
  socket reste ouverte jusqu'à 30 s de toute façon, puisque `_request` ne sait pas abandonner.
- **On ne rend pas `_request` abandonnable.** Il faudrait changer la signature de `_request` et de ses appelants dans
  `seerr_client.dart`, un fichier très remanié upstream. Le gain se limite à quelques sockets inactives. Pire cas
  mesuré sur le papier : Overseerr fige pendant que l'utilisateur tape 15 lettres. On a alors 15 requêtes en
  attente pendant au plus 30 s, chacune ne coûtant que quelques Ko (l'`IOClient` de `dart:io` n'a pas de plafond par
  hôte). C'est acceptable. Les réponses périmées sont jetées par la génération.
- **Pas de cache négatif** pour `/search` dans la v1. Overseerr arrêté, c'est une connexion refusée : l'échec est
  immédiat et il n'y a pas d'attente. Machine éteinte : chaque recherche attend au plus 2 s, ce que CA21 autorise. On
  n'en ajoute un (60 s, sur le modèle de `_failureBackoff`) que si la recette montre une gêne.
- **Session expirée** : le chemin existant (ré-authentification puis `onSessionInvalidated`) s'applique comme dans
  Explorer. La recherche n'affiche aucune erreur (CA21) et ne journalise rien au-dessus de `w`.
- **Ce qui est affiché** : rien n'est mis en cache d'une recherche à l'autre pour `/search`, la réponse vient toujours
  d'Overseerr. Pas de souvenir sur disque (D16 ne s'applique pas).

### 3. Fraîcheur (CA17) : point à régler par `architecte-app`

La liste `/request` garde sa réponse 30 s, et rien ne l'invalide après une demande faite depuis la fiche Explorer.
Si le badge « Demandé » d'un titre tout juste demandé ne venait que d'elle, il pourrait manquer pendant 30 s. Le
`mediaInfo.status` de `/search` est lu en direct dans la base Overseerr : il passe à `pending` ou `processing` dès la
demande. **Exigence** : ces deux statuts produisent le badge, même si la liste en cache ne contient pas encore la
demande. Autre solution : appeler `invalidateList()` au retour de la fiche, ce qui coûte une ligne dans un fichier
upstream de plus.

### 4. Performances et mémoire sur la Fire TV Stick

- **Images** : réutiliser `FocusableMediaCard` en mode liste, comme Explorer, pour que `posterFor(targetPx)` choisisse
  w92, w154 ou w185 et que le décodage soit dimensionné. **Interdit** : passer `posterUrl` (w600) ou l'affiche de
  fond à une ligne de liste. Seules les lignes visibles chargent leur affiche (`SliverList` paresseuse, environ 6
  lignes à l'écran).
- **Mémoire** : rien n'est gardé au-delà de l'état de l'écran. Une réponse `/search` pèse quelques dizaines de Ko
  (JSON décodé sur le fil principal par `TrackerHttpClient.decodeJson`, comme Explorer, quelques ms sur ARMv7). Elle
  est convertie aussitôt en lignes, et le JSON brut est abandonné.
- **Arrivée tardive** : un seul `setState` pour l'ajout en fin de liste et les badges. **Le badge ne doit pas changer
  la hauteur d'une ligne** (place réservée ou badge posé sur l'affiche, comme dans « Demandes récentes »). Sinon les
  lignes du dessous se décalent, ce qui contredit CA11 (« aucune ligne ne change de place »).
- **Tri et fusion** : au plus environ 120 éléments (100 du serveur et 20 d'Overseerr), en pur Dart, négligeable.
  Rien à déporter dans un isolate.

### 5. Build, permissions, distribution, Play

**Rien à changer** : ni manifeste, ni Gradle, ni CI, ni `--dart-define`, ni dépendance. La fonctionnalité existe
dans toutes les distributions, donc la constante éliminable de D13 ne s'applique pas. `INTERNET` et le trafic en
clair vers l'Overseerr du réseau local servent déjà à Explorer avec le même client. Côté Google Play, la saisie part
vers le serveur Overseerr de l'utilisateur, exactement comme dans la recherche d'Explorer. Le formulaire Sécurité
des données n'a donc pas à changer et aucun service tiers ne s'ajoute. Aucune règle Play n'est en jeu, donc je n'ai
pas fait de vérification en ligne.

### 6. Recette sur la Fire TV Stick sans vraie demande

**Build** : APK `armeabi-v7a` signé avec la **clé définitive** (`android/key.properties` en lien symbolique),
`--no-tree-shake-icons`, sans `popkino_secrets.json` sur ce Mac. On vérifie avec `apksigner verify --print-certs`
(empreinte `9f6f2145…`). On ne re-signe **jamais** avec la clé de debug, contrairement à l'ancien plan
`demandes-recentes-overseerr`, devenu obsolète sur ce point.

**Garde-fous contre une demande accidentelle**, par ordre d'importance :
1. **Ne jamais ouvrir la fenêtre de demande.** CA15 ne demande que l'ouverture de la fiche Explorer, et la fenêtre de
   demande est inchangée et déjà recettée. Je propose de retirer « au besoin la fenêtre de demande » de la recette
   (voir la question 1).
2. **Règle d'automatisation adb** : après un `input keyevent 23` (OK) qui ouvre une fiche, la touche suivante est
   **toujours** `4` (Retour), précédée d'un `screencap`. Jamais deux `23` de suite dans un script, et jamais de `23`
   tant qu'une capture n'a pas montré où est le focus. Rappel : OK, puis OK, puis OK suffisent à envoyer une demande
   (voir « Existant »).
3. **Contrôle par le journal** : activer « journaux de débogage » dans l'app, faire `adb logcat -c`, puis garder
   `adb logcat -v time | grep -E "Seerr (GET|POST)"` ouvert pendant toute la recette. Critère de fin : **zéro ligne
   `Seerr POST`**. L'utilisateur note aussi le nombre de demandes sur la page « Demandes » d'Overseerr avant et
   après : il doit être identique.
4. Les badges « Demandé » se vérifient sur des titres **déjà demandés** par l'utilisateur (Top Boy, Invincible,
   L'Institut). Il n'y a rien à créer.

**Mesures** (pas d'instrumentation nouvelle si `architecte-app` accepte une ligne de journal) : je demande **une**
ligne `appLogger.d` par recherche, écrite par le code du fork au moment où la liste est affichée :
`ForkSeerrSearch: server=<ms> seerr=<ms|late|off|error> rows=<n>`, **sans le texte de la saisie**. On vérifie ainsi
CA10 (« complète d'un coup ») sur 5 recherches en lisant `seerr=<ms>` et non `late`, sans enregistrer l'écran.

**Parcours de recette proposé** :

| # | Action | Attendu | CA |
|---|---|---|---|
| R1 | « top boy », valider | 1 `GET /search`, aucun `GET /movie` ni `/tv`, au plus 1 `GET /request`, `seerr=` non `late` ; Top Boy en tête avec « Demandé » | CA1, CA4, CA5, CA10 |
| R2 | « invincible », « l'institut » (apostrophe, titre traduit), un film présent sur Plex, une saisie absurde | les 4 premières complètes d'un coup ; le film présent n'apparaît qu'une fois, avec sa bibliothèque ; la saisie absurde donne « Aucun résultat » en moins de 2 s après le serveur | CA2, CA10, CA14 |
| R3 | à 3 m (utilisateur) | badges entiers, sans « … » ; une ligne sans nom de bibliothèque se distingue | CA6, CA9 |
| R4 | Bas, Haut sur toute la liste, puis OK sur Top Boy, `screencap`, **Retour** | fiche Explorer, puis retour sur la ligne, saisie conservée ; aucune ligne `POST` | CA15, CA16, CA19 |
| R5 | pastilles Films, puis Séries | mélange serveur et Overseerr | CA18 |
| R6 | 10 recherches de suite, puis `dumpsys meminfo <package>` avant et après | la mémoire PSS se stabilise (pas de croissance continue) ; défilement fluide à l'œil | perf |
| R7 | fin de recette | zéro `Seerr POST` dans le journal ; nombre de demandes Overseerr inchangé | consigne |

Saisie au clavier : `adb shell input text` est à essayer au premier test sur le champ de recherche Flutter. S'il ne
prend pas, l'utilisateur tape au clavier de l'écran.

## Alternatives écartées

- **Lire la fiche `/movie` ou `/tv` de chaque résultat pour avoir les demandes** (badges Refusé ou Échec exacts pour
  tous les utilisateurs) : 20 appels par recherche, et une recherche par lettre tapée. La fenêtre de 2 s ne tient
  plus sur la Fire Stick et Overseerr est martelé. La liste `/request` en cache couvre déjà les demandes de
  l'utilisateur, et le `mediaInfo.status` couvre celles des autres.
- **Rendre `SeerrClient._request` abandonnable** : diff dans un fichier upstream très actif, pour un gain mémoire
  négligeable (voir 2).
- **Lancer Overseerr après la réponse du serveur** : cela ajouterait sa latence complète à chaque recherche et ferait
  de la fenêtre de 2 s une attente presque systématique.
- **Plafonner à N recherches Overseerr en vol avec une file** : le code et les tests en plus ne se justifient pas
  pour quelques sockets inactives. À reconsidérer seulement si la recette R6 montre un problème.

## Impact

- **Fichiers upstream modifiés (plateforme)** : aucun. Le seul ajout côté Seerr éventuel est une méthode
  `searchJson` sur `SeerrClient` (D15), à décider par `architecte-app`.
- **Nouveaux fichiers** : aucun dans mon périmètre (pas de Kotlin, pas de Gradle, pas de workflow).
- **Dépendances** : aucune.
- **Risques** :
  - Google Play : aucun (même flux de données qu'Explorer, pas de permission, pas de service tiers).
  - Marque : aucun (pas de texte nouveau côté plateforme).
  - Performances TV : (a) appels par résultat (interdits plus haut) ; (b) affiche pleine taille dans une ligne
    (interdite plus haut) ; (c) badge qui change la hauteur d'une ligne lors de l'arrivée tardive.
  - Fusion upstream : `seerr_client.dart` (si `searchJson`) et `search_screen.dart` (#2816 ouvert upstream sur le
    même besoin). À garder en crochets d'une ligne (D11).
  - Recette : envoi accidentel d'une demande par une série de OK (garde-fous du point 6).

## QUESTIONS PRODUIT

1. La spec autorise la recette à ouvrir « au besoin la fenêtre de demande ». Sur un film, cette fenêtre met le focus
   directement sur le bouton d'envoi : un OK de trop envoie une vraie demande. Peut-on retirer cette étape de la
   recette, puisque CA15 ne demande que l'ouverture de la fiche Explorer et que la fenêtre de demande ne change pas ?
2. CA20 (« sans Overseerr, écran identique ») n'est pas dans la liste des critères vérifiés par les tests
   automatiques. Sur la TV, il faudrait délier Overseerr, puis le relier, avec une nouvelle connexion. Est-ce que
   l'on vérifie CA20 par les tests automatiques seulement (ou sur un autre profil sans Overseerr, s'il en existe un),
   pour ne pas toucher à la liaison de l'utilisateur ?
