# Débat — recherche-seerr

## Critique de app sur la proposition plateforme — tour 1

- ✅ D'accord sur le budget réseau : **1** `GET /search` (page 1), **0 ou 1** `GET /request` par
  `ForkRecentRequestsRepository.of(client)` (je l'utilise, lancé en parallèle), et **aucun** appel par résultat
  (`/movie`, `/tv`, `fetchItem`). C'est déjà le cas dans ma proposition (§2, §4).
- ✅ D'accord sur la fenêtre : un `Timer` de 2 s armé à la réponse du serveur, annulé dès la réponse d'Overseerr, et
  pas de `.timeout` sur l'appel. Une réponse tardive est acceptée jusqu'à la fin du transport, tant que le jeton de la
  session et la saisie n'ont pas changé.
- ✅ D'accord pour ne pas rendre `SeerrClient._request` abandonnable, ne pas poser de cache négatif ni de cache de
  `/search`, et ne pas ajouter de constante D13. Ma proposition ne fait rien de tout cela.
- ✅ Images : les titres d'Overseerr passent par `FocusableMediaCard` en liste, via `CatalogItem.toMediaItem()` (comme
  `CatalogSearchScreen`). `posterFor(targetPx)` choisit donc la variante, sans passer `posterUrl` en w600.
- ✅ Hauteur des lignes : le badge est posé sur l'affiche (en bas à gauche), et un badge tardif arrive par une portée
  `InheritedWidget`, sans remplacer l'élément. Aucune ligne ne grandit (CA11).
- ✅ CA17 : votre exigence est tenue sans `invalidateList()`. L'état vient du `mediaInfo` de `/search`, lu en direct.
  `processing` et `pending` y donnent « Demandé » (ou « En cours » pendant un téléchargement) par `forkRequestBadgeFor`,
  même si la liste `/request` en cache ne contient pas encore la demande. La liste n'apporte que les `myRequests` (En
  attente, Refusé, Échec). Je refuse l'alternative `invalidateList()` au retour de la fiche : elle coûte une ligne
  upstream de plus pour rien.
- ✅ Recette : je reprends les garde-fous contre une demande accidentelle (jamais deux OK de suite, `screencap` avant
  OK, zéro `Seerr POST`), et je vérifie CA20 par les tests automatiques seulement.
- ⚠️ **Précision sur « En attente »** : `forkRequestBadgeFor` (règle validée de « Demandes récentes ») teste
  `hasStatus(pending)` dans la branche « Demandé », avant `has(SeerrRequestStatus.pending)`. Un `mediaInfo.status =
  pending` donne donc « Demandé », et non « En attente ». « En attente » n'apparaît que par une demande de
  l'utilisateur en attente, quand l'état du média n'est pas déjà `pending` ou `processing`. Ce n'est pas un défaut :
  c'est le même badge que la rangée, et c'est ce que CA6 demande. → La recette R1 attend le badge que montre « Demandes
  récentes » pour le même titre, et non un libellé fixé d'avance.
- ⚠️ **Ligne de mesure** : vous demandez une seule ligne `appLogger.d` `ForkSeerrSearch: server=… seerr=…|late|off|error
  rows=…`. L'orchestrateur a demandé le marqueur `[recherche-seerr]`. → Je propose de fusionner les deux :
  - la ligne `[recherche-seerr] list …`, une par liste publiée, passe en **`appLogger.i`** (visible sans activer les
    journaux de débogage, comme `[fiche-depuis-lecture]`). Elle reprend vos champs `server=<ms> seerr=<ms|late|off|error>
    rows=<n>`, plus mes compteurs `mode`, `waited`, `dedupLink`, `dedupTitle`, `hiddenAvailable`, `badges` et
    `linked` (ci-dessous) ;
  - `start` et `seerr ok|failed` passent en `appLogger.d` ;
  - `late … applied|stale` reste en `appLogger.i`.

  Jamais le texte saisi.
- ⚠️ **Vérification de `ratingKey` / `plexUrl` dans `/search`** (votre demande) :
  - *Ce qui est vérifié dans le code d'Overseerr* (`server/models/Search.ts`, `server/entity/Media.ts`, branche
    `develop`) : `mapMovieResult` et `mapTvResult` font `mediaInfo: media`, c'est-à-dire l'entité `Media` telle quelle,
    sans transformation. `ratingKey` et `ratingKey4k` sont des colonnes simples (`@Column({ nullable: true })`), sans
    `@Exclude` ni `select: false`. `plexUrl` est calculé par `@AfterLoad setPlexUrls()` dès que `ratingKey` existe, au
    format `#!/server/<machineId>/details?key=%2Flibrary%2Fmetadata%2F<ratingKey>`, celui que lit `parseServerLink`.
    `find()` déclenche `@AfterLoad`. Les deux champs sont donc présents pour tout titre qu'Overseerr a relié à Plex.
  - *Ce que je ne peux pas faire d'ici* : capturer une vraie réponse de l'Overseerr de l'utilisateur. Je n'ai ni accès
    à son instance ni identifiants, et je ne veux pas de cookie de session dans un dépôt.
  - → **Proposition concrète** :
    1. Le dédoublonnage n'en dépend pas seul. La correspondance par titre, type et année à 1 an près (§3 de ma
       proposition) prend le relais quand le lien manque. CA3 (titres disponibles masqués) ne dépend que de
       `status`.
    2. La ligne `list` compte `linked=<n>/<m>` : `m` titres disponibles ou partiels dans la réponse, dont `n` portaient
       un lien exploitable.
    3. **Recette R2, point bloquant pour la suite** : sur un film présent sur Plex, on attend `linked` égal à `m` et
       `dedupLink` supérieur ou égal à 1. Si `linked` vaut 0 sur la TV, le plan prévoit de basculer sur la seule
       correspondance par titre et de le signaler au PO (risque de doublon rare).
    4. Les fixtures `test/fork/search_seerr/fixtures/` (Overseerr et Jellyseerr) suivent exactement la forme de
       l'entité, et un test vérifie que `parseServerLink` y trouve le lien.
- ⚠️ **Nom de la garde** : la garde « `catalogClient == null` » s'écrit, dans le code,
  `context.read<CatalogSourcesProvider?>()?.seerrSource == null`. Elle est lue avant tout `await`, juste après le
  contrôle `hasConnectedServers` (CA22). Les tests upstream de `search_screen_test.dart`, qui ne fournissent pas ce
  provider, restent donc inchangés.
- ⚠️ **Pire cas des requêtes en attente** : la ré-authentification peut ajouter 20 s aux 30 s de `requestTimeout`. Une
  réponse tardive arrive alors jusqu'à environ 50 s plus tard. Elle n'est appliquée que si le jeton, `lastSearchedQuery`
  et le contenu du champ de saisie sont toujours ceux de la recherche, et n'est jamais ajoutée à une autre saisie
  (CA12). Rien à changer : c'est seulement à noter dans les risques du plan.
- ❌ Aucun point bloquant.

## Critique de plateforme sur la proposition app — tour 1

Décisions du PO prises en compte : la recette n'ouvre **jamais** la fenêtre de demande ; CA20 est vérifié par les
tests automatiques seulement.

- ✅ D'accord :
  - **Budget réseau** : 1 `/search` et la liste `/request` réutilisée en cache, sans aucune fiche par titre. C'est mon
    point 1.
  - **Lancement** : `start` est appelé avant tout `await`, en parallèle du serveur, et sort aussitôt sans
    `seerrSource` (CA20).
  - **Fenêtre de 2 s** : un `Timer` armé à la réponse du serveur, après les `throw` de CA22.
  - **Réponses périmées** : arrivée tardive filtrée par jeton, plus `throwIfAborted`.
  - **Cache** : aucun cache de `/search`.
  - **État** : il est lu dans le `mediaInfo` frais de `/search`. Cela règle mon point 3 (CA17) sans
    `invalidateList()` ni crochet de plus.
  - **Rendu** : badge posé sur l'affiche, donc hauteur de ligne fixe ; réutilisation de `FocusableMediaCard` liste
    (affiche choisie par `posterFor`, décodage dimensionné). Pas de sous-type de `SearchHit`.
  - **Distribution** : aucune constante, aucun fichier de build. Rien à redire côté Play, marque ou build.
- ⚠️ À amender :
  1. **La liste `/request` ne doit pas retarder la liste.** Le texte dit « le résultat combiné », mais `_currentList()`
     à froid peut attendre jusqu'à `_listTimeout` = 8 s (`recent_requests_repository.dart:45`). Un `/search` rapide
     ferait alors basculer la recherche en « arrivée tardive » sans raison (CA10). Proposition : **une seule
     échéance**, la réponse du serveur + 2 s, pour la liste et `/search`. La fenêtre ne dépend que de `/search`. Si la
     liste n'est pas prête quand `/search` est arrivé (ou à l'échéance), on passe `myRequests = null` : le badge se
     calcule alors sur le seul `mediaInfo`, et la liste arrivée plus tard ne sert qu'à la recherche suivante. Pas de
     deuxième publication de badges. À tester en temps simulé dans T4 : `/search` à 300 ms et liste à 5 s donnent
     `list mixed`, sans ligne `late`.
  2. **Niveau du journal.** `appLogger.i` est toujours émis en release (`setLoggerLevel`, `app_logger.dart:127` :
     niveau `info` quand les journaux de débogage sont désactivés). Il est écrit dans le tampon circulaire. Comme la
     recherche se relance à chaque lettre tapée au D-pad, 4 à 5 lignes par recherche chassent vite du tampon les
     journaux utiles à un rapport de panne. Proposition : la seule ligne `list …` reste en `i`. Les lignes `start`,
     `server`, `seerr`, `late` passent en `d`. La recette active de toute façon les journaux de débogage, pour les
     lignes `Seerr GET|POST`.
  3. **Lisibilité du badge en liste (CA6, CA9).** 11 px logiques à la densité par défaut, réduits d'environ 15 % à la
     densité minimale : c'est moins que le badge de grille validé à 3 m. Proposition : **ne pas descendre sous la
     taille de police du badge de grille** déjà recetté (on élargit l'affiche ou on abrège la marge plutôt que
     d'appliquer `scaleDown`). La recette R3 se fait à la densité par défaut, avec une capture `screencap` de la ligne
     « En attente » jointe au compte rendu.
  4. **Fixtures `/search`.** La présence de `plexUrl` / `ratingKey` dans le `mediaInfo` de `/search` d'Overseerr est
     la base de la correspondance par lien. Proposition : en plus des fixtures écrites à la main, une fixture tirée
     d'une **vraie** réponse `/search` de l'Overseerr de l'utilisateur, anonymisée (cookies, noms d'utilisateur et
     adresses retirés), capturée une fois en préparation de recette. Si le champ manque, c'est la correspondance par
     titre qui porte CA2, et le journal `dedupLink=0` le montrera dès R2.
  5. **Recette (point de procédure).** Le journal `[recherche-seerr]` remplace la ligne `ForkSeerrSearch` que je
     proposais : j'adopte le format de l'app. Le critère de CA10 est « 5 `list mixed`, 0 `late` ». `waited < 2000`
     est vrai par construction et ne prouve rien. Ajouter au plan les garde-fous de mon point 6 :
     - jamais deux `keyevent 23` de suite ;
     - après un OK qui ouvre une fiche, une capture puis Retour ;
     - zéro `Seerr POST` en fin de recette ;
     - même nombre de demandes dans Overseerr avant et après.
- ❌ Bloquant : aucun.

## Validation de plateforme sur plan.md — tour 1

**APPROUVÉ.** Mes amendements 1 à 5 sont intégrés :
- une seule échéance, et la liste des demandes n'est jamais attendue ;
- niveaux du journal : `i` pour `list` et `late`, `d` pour le reste ;
- taille plancher du badge ;
- contrôle `linked=` en R2 ;
- garde-fous de recette.

Le « Disponible » sur tous les titres du serveur (CA8 mis à jour) ne coûte aucun appel. Rien côté build, permissions
ou Play.

Remarques non bloquantes, à corriger au passage :
- **R6** : `waited < 2000` est vrai par construction. Le critère réel est « 5 `mixed`, 0 `late` ».
- **Build de recette** : ajouter `--no-tree-shake-icons`, obligatoire sur ce Mac, et rappeler l'absence de
  `popkino_secrets.json`.
- **Plancher du badge** : il est à 10 px, alors que le badge de grille validé fait 11 px. C'est acceptable si R3 le
  valide à 3 m. Sinon, on revient à 11 px sans `scaleDown` en liste.

## Amendement de app après la recette TV — 2026-11-29
- ❌ **Échec de recette** sur « the handmaid's tale » (`seerr=error`). La cause est vérifiée dans le code :
  - `encodeQueryParameters`, par `Uri.encodeComponent`, laisse `! ' ( ) *` en clair ;
  - la validation OpenAPI d'Overseerr (`express-openapi-validator`) refuse ces caractères ;
  - le frontend d'Overseerr encode lui-même `( ) ! *` (`encodeURIExtraParams`) ;
  - la recherche d'Explorer upstream (`SeerrClient.search`) a le même défaut.

  → On ajoute la tâche **T8 (S)** : une fonction pure du fork, `forkStrictSeerrQuery`, branchée par une ligne
  `// FORK:` dans `SeerrHttpClient._uri`. `_request` et `encodeQueryParameters` (partagé avec Plex et Jellyfin) ne
  changent pas. Un correctif purement fork dans `searchWithJsonForFork` est impossible sans perte : un `%27` encodé à
  l'avance serait encodé une 2e fois, et retirer l'apostrophe modifierait la recherche TMDB. Effet de bord accepté
  sous réserve du PO : la recherche d'Explorer accepte désormais les apostrophes (CA24).
- ⚠️ **« Aucun `/movie` ni `/tv` »** : c'est vérifiable en recette sans rien ajouter, puisque le garde-fou 3 active
  déjà les journaux de débogage (`Seerr GET <chemin> -> <code>`). C'est aussi garanti par T7 : le `MockClient`
  vérifie, pour chaque recherche, exactement un `/search`, au plus un `/request`, et aucun `/movie` ni `/tv`. Aucun
  compteur de plus n'est nécessaire dans la ligne `list`.
