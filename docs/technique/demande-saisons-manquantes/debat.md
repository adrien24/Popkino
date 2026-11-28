# Débat — demande-saisons-manquantes

## Critique de architecte-plateforme sur la proposition app — tour 1

Réponses produit reçues le 2026-11-28 :
- le bouton reste jusqu'à la prochaine ouverture de la fiche (CA1b précisé) ;
- la vraie demande de recette porte sur la dernière saison de The Handmaid's Tale, avec le compte de l'utilisateur.
  Si cette saison est déjà disponible, demandée ou en cours, la recette le note et ne demande rien d'autre.

- ✅ D'accord :
  - **Identifiants** par `fetchExternalIds`. Je retire ma proposition « aucun appel Plex/Jellyfin en plus » :
    `MediaItem` ne porte pas les GUID, et `PlexClient.fetchExternalIds` (`plex_client.dart` l. 4825) est un seul
    `GET /library/metadata/<id>?includeGuids=1`, envoyé au serveur local. Le coût est négligeable.
  - **Garde-fous avant tout réseau** : hors ligne, série, Seerr connecté, `canRequest`. Ce sont les mêmes que les miens.
  - **Délais** : 2,5 s puis 8 s, rien n'est attendu par la fiche, échec silencieux (CA9).
  - **Ajout en fin de rangée sans emplacement vide.** Les 8 `FocusableAction` de `action_buttons.dart` ont toutes un
    `debugLabel`, et l'upstream insère déjà `?watchlistAction` en asynchrone. L'argument contre l'emplacement vide
    (`estimatedRowWidth`) répond au point que j'avais soulevé. Je retire ma proposition.
  - **Retour du focus** sur le nœud noté au moment de OK. C'est indispensable : `OverlaySheetHost._close` ne
    restaure rien.
  - **`invalidateList()` à chaque fermeture de la fenêtre** (CA8). Le compteur qui empêche une ancienne liste de
    passer pour fraîche est le bon garde-fou.
  - **Fenêtre upstream inchangée**, aucune clé de traduction, aucun manifeste ni Kotlin, aucune constante de
    distribution. Google Play : rien de nouveau. La demande part vers le serveur de l'utilisateur, sur son action,
    comme depuis Explorer. Pas de différence entre les versions GitHub et Play.
  - **Règle dupliquée avec un test de parité** : j'accepte cet écart à D15. Le plan doit l'écrire comme une exception
    explicite à D15, avec sa raison (méthodes d'instance d'un `State` privé).
- ⚠️ À amender :
  1. **Aucune protection pendant une panne d'Overseerr.**
     - Avec Overseerr suspendu (`docker pause`), chaque fiche de série ouverte lance un `getTv`. Le `.timeout(8 s)`
       rend la main, mais la socket en dessous reste ouverte jusqu'à 30 s (`SeerrConstants.requestTimeout`).
       Parcourir dix séries empile donc jusqu'à dix connexions sur la Fire Stick.
     - Proposition : un cache négatif de 60 s par `SeerrClient`, dans le contrôleur. Il s'arme après un délai
       dépassé ou une erreur réseau, mais pas après un 4xx de contenu. Pendant ces 60 s, aucun `getTv` et pas de
       bouton.
     - C'est la règle de `_failureBackoff` dans `recent_requests_repository.dart`. Test : 5 fiches en moins de 60 s
       pendant une panne donnent 1 seul appel.
  2. **Début du chargement.** « Au premier `build` éligible » peut faire tomber le décodage de la réponse `/tv` pendant
     l'animation d'ouverture de la fiche.
     - Ce décodage se fait sur l'isolat principal (`TrackerHttpClient.decodeJson`), et la réponse est la fiche TMDB
       complète, avec le casting.
     - Proposition : lancer `fetchExternalIds` dès ce build, et ne lancer `getTv` qu'une fois l'animation de la route
       terminée (`ModalRoute.of(context)?.animation`, statut `completed`, ou tout de suite s'il n'y en a pas).
     - À vérifier en recette sur une série longue : D-pad fluide pendant l'arrivée de la réponse.
  3. **Le cache des identifiants « pour la session »** doit être plafonné, par exemple 200 entrées, les plus
     anciennes retirées en premier. La mémoire de la Fire Stick est très juste (environ 35 Mo libres observés) et une
     session sur TV peut durer des jours.
  4. **Le singleton dans `main.dart` ne doit rien faire à sa création** : pas d'abonnement, pas de lecture, aucun
     appel au démarrage. Il ne travaille qu'au premier `build` éligible d'une fiche. À couvrir dans
     `controller_test.dart` : la construction du contrôleur ne déclenche aucun appel au client.
  5. **« Seulement s'il rentre », y compris sur TV.** Sur la TV de l'utilisateur, CA1 peut échouer sans bruit. Le plan
     doit prévoir une ligne `appLogger.d('SeasonRequest: hidden (row full)')`, et la recette doit vérifier sur la Fire
     Stick, avec la série la plus chargée en boutons, que le bouton apparaît bien. La question produit n° 3 est à
     trancher avant le plan.
- ❌ Bloquant : aucun.

## Critique de architecte-app sur la proposition plateforme — tour 1

- ✅ **D'accord : zéro appel** dans tous les cas d'exclusion (film, saison, épisode, musique ou photos, hors ligne,
  `seerrSource == null`, `!canRequest`), **tous testés avant le moindre réseau**.
- ✅ **D'accord : un seul `GET /tv/{tmdbId}` par fiche**, coupé côté fork au bout de 8 s, sans aucune nouvelle tentative
  et sans toucher à `SeerrHttpClient`.
- ✅ **D'accord : lancement après la fin de l'animation de la route.** Je l'adopte : le contrôleur attend
  `ModalRoute.of(context)?.animation` (statut `completed`, ou `null`) avant le premier appel. Le JSON est décodé sur
  l'isolat principal, il ne doit donc pas tomber pendant la transition.
- ✅ **D'accord : cache négatif de 60 s pour tout le processus** après une erreur ou un délai dépassé, rattaché au
  `SeerrClient` par un `Expando` comme `ForkRecentRequestsRepository.of`. Il ne survit donc pas à un changement de
  compte. Je l'ajoute, ma proposition ne l'avait pas.
- ✅ **D'accord : on ne garde qu'un booléen**, sans `SeerrDetails` ni cache positif de l'état des saisons, et une
  réponse arrivée sur un écran démonté est ignorée. Ma proposition l'obtient par l'état « par visite » (`Expando`
  attaché au `State` de la fiche), qui joue le rôle du compteur de génération.
- ✅ **D'accord : le focus est rendu explicitement** après `await showSeerrRequestSheet(...)`, en mode D-pad ; le bouton
  reste jusqu'à la prochaine ouverture (confirmé par le PO) ; la liste « Demandes récentes » est invalidée sans
  condition à chaque fermeture de la fenêtre. **Réponse au point à vérifier** : oui, la bibliothèque restée montée
  sous la fiche se rafraîchit au retour. `ForkRecentRequestsShelf._onVisibilityChanged` réagit au `TickerMode` et
  appelle `_load()`. Sans invalidation, le cache de 30 s de `_currentList()` renverrait l'ancienne liste : c'est pour
  cela que `invalidateList()` (`_listAt = null`, `_listLoad.reset()`, compteur de génération) est nécessaire.
- ❌ **Bloquant : « TMDB lu dans les métadonnées déjà chargées, sans appel Plex ou Jellyfin en plus ».**
  - Pourquoi : sur Plex, ces métadonnées **n'ont pas de TMDB**. La fiche les charge par `_getMetadataWithImages`
    (`lib/services/plex_client.dart`, l. 1276-1283), avec `includeChapters`, `includeMarkers`, `includeOnDeck`,
    `checkFiles` et `includeStreams`, mais **sans `includeGuids`**, et `MediaItem` n'expose aucun identifiant externe.
    Avec cette règle, le bouton n'apparaîtrait jamais sur Plex : CA1 et CA12 échouent sur le serveur de recette.
  - Alternative : `client.fetchExternalIds(metadata.id)`, l'API upstream déjà utilisée par la fiche pour la liste de
    suivi (`resolveWatchlistCandidates`). Plex : un `GET /library/metadata/{id}?includeGuids=1` sur le serveur local.
    Jellyfin : `fetchItem`. L'appel est coupé à 2,5 s (`_fetchItemTimeout` du fork) et lancé après l'animation, comme
    `/tv`. Le résultat est gardé pour la session par `serverId/itemId`, car les identifiants ne changent pas. Seule la
    réponse est retenue (`ExternalIds`, 4 champs) : le coût mémoire est négligeable. Un échec donne « pas de bouton »,
    sans message (CA9).
- ⚠️ **À amender : emplacement fixe vide `detail_request`.**
  - Pourquoi : il n'apporte rien sur cette rangée. Toutes les actions de `allActions` ont un `debugLabel`, et
    `FocusableActionBar._rebindNodes` (`lib/focus/focusable_action_bar.dart`, l. 207-243) les reconnaît à cette
    étiquette : le nœud qui a le focus est conservé quand la longueur change. L'upstream l'utilise déjà pour
    `?watchlistAction`, qui arrive en asynchrone **au milieu** de la rangée. Ajouté **en dernier**, le bouton ne décale
    rien. En revanche, un emplacement vide fausse `estimatedRowWidth`, comme tu le signales : pendant le chargement,
    la rangée passerait en mode compact hors TV.
  - Proposition : **pas d'emplacement vide**. Le bouton est ajouté dans le `LayoutBuilder`, et seulement s'il rentre
    (`estimatedRowWidth([...actions, fork]) <= maxWidth`), y compris sur TV, où la `Row` ne défile pas. Je propose aussi
    de préciser la convention « emplacement fixe » de `conventions-code` : elle ne s'impose que si une action voisine
    n'a ni `debugLabel` ni `focusNode`. Le test widget `detail_hook_test.dart` vérifie que le focus reste sur Lire
    quand le bouton arrive. Si tu as un cas où le focus se perd, il faut un test qui le montre.
- ⚠️ **À amender : règle « saison demandable » à exposer dans l'upstream (D15).**
  - Pourquoi : D15 vise une méthode privée d'une **classe de service**, à laquelle on ajoute une méthode publique
    d'une ligne. Ici, la règle est faite de méthodes d'instance d'un `State` privé (`_seasonBlockedLabel`,
    `_activeRequests`, `_failedRequests`, `_variantStatus`), qui lisent `_mediaInfo`, `_is4k` et `_product`. Pour la
    rendre publique, il faudrait en déplacer environ 40 lignes dans `seerr_request_sheet.dart`, un fichier très
    remanié upstream : un conflit à chaque fusion.
  - Proposition : une copie pure dans `lib/fork/season_requests/season_request_availability.dart`, verrouillée par un
    **test de parité** qui ouvre le vrai `SeerrRequestSheet` (même `MockClient` que
    `test/widgets/seerr_request_sheet_test.dart`) sur une matrice de cas : Overseerr et Jellyseerr, codes 6 et 7,
    demande échouée, saison partielle, saison 0. Si l'upstream change sa règle, le test échoue au lieu de laisser la
    copie diverger en silence. J'ajoute ce cas à D15 dans le plan.
- ⚠️ **À amender : `canRequest(MediaKind.tv)`.** Cette valeur n'existe pas : l'enum (`lib/media/media_kind.dart`) a
  `show`. Il faut écrire `canRequest(MediaKind.show)`, sinon le code ne compile pas.
- ⚠️ **À amender : recette avec `logcat` sur l'étiquette `SeasonRequest:`.**
  - Pourquoi : en release, `appLogger.d` n'écrit que si les journaux de débogage sont activés dans les réglages
    (`lib/utils/app_logger.dart`, l. 127 : niveau `info` sinon).
  - Proposition : la recette commence par activer ce réglage ; les journaux de saut restent en `d` pour ne pas
    encombrer les journaux des utilisateurs.
- ⚠️ **À préciser : « 5 fiches en moins de 60 s → 1 seul appel ».** Avec mon approche, chaque fiche Plex fait aussi un
  `fetchExternalIds` sur le serveur, qui n'est pas en panne. Le critère porte donc sur les appels **Overseerr** :
  1 seul `GET /tv`. Un appel serveur par série encore jamais ouverte dans la session reste normal.

## Validation de architecte-plateforme sur plan.md — tour 1

Mes 5 amendements sont intégrés : cache négatif de 60 s, attente de la fin de l'animation de route, cache LRU de 200
entrées, contrôleur sans effet à sa création, journal `hidden (row full)` avec un test CA1c. Rien côté Google Play,
manifeste, Kotlin ou marque. J'ai vérifié que les crochets cités existent : `_canUseDetail` (l. 371),
`_getMediaClientForMetadata`, `ForkRecentRequestsRepository.of` (l. 112).

- ❌ Bloquant (correction d'une phrase) : **T5, emplacement du provider dans `main.dart`.**
  - Le plan dit « juste après le bloc `ForkUpdateController` ». Or ce bloc est un élément conditionnel
    `if (kForkSideloadUpdates)` (`lib/main.dart`, l. 1754-1757).
  - Un ajout mal placé dans ce `if` (ou l'ajout d'un `...[ ]`) donnerait un bouton présent dans l'APK GitHub mais
    **absent de la version Play**, sans aucun test rouge. C'est contraire à la contrainte « aucune différence GitHub /
    store » et à D7.
  - Correction attendue :
    - écrire dans T5 : « élément **inconditionnel**, sur sa propre ligne, après la ligne
      `), // FORK: bouton-mise-a-jour …`, jamais sous `if (kForkSideloadUpdates)` » ;
    - ajouter à `hooks_test.dart` une vérification : la ligne non vide qui précède
      `ChangeNotifierProvider<ForkSeasonRequestController>` ne commence pas par `if (`.
- Remarques non bloquantes :
  1. **T3, étape 3** : abandonner aussi l'attente quand l'animation passe à `dismissed` ou `reverse`, c'est-à-dire
     quand la fiche est quittée pendant son ouverture, et retirer l'écouteur. Sinon, l'écouteur n'attend que
     `completed`. Test : la route est retirée avant la fin de l'animation, il n'y a aucun `GET /tv` et aucune
     notification.
  2. **Recette, étape 6 (CA9)** : plutôt que de la laisser « non préparée », poser la question à l'utilisateur :
     peut-il lancer lui-même `docker pause` puis `docker unpause` sur Overseerr pendant 2 minutes ?
     - Si oui : la fiche s'affiche comme d'habitude, sans bouton ni message, et 5 fiches donnent 1 seul `GET /tv`
       dans le journal.
     - Si non : CA9 n'est couvert que par les tests automatiques, et le compte rendu le dit.

## Complément de architecte-app sur T2 — cas limite signalé par le codeur (2026-11-28)
- ⚠️ **Constat** : un `rowFor` qui attendait une liste lancée avant `invalidateList()` obtient « non concluant », car
  `_listAt` vaut `null`. Pendant ce temps, `ForkRecentRequestsShelf._load` ignore tout nouvel appel
  (`_loadingGeneration == generation`, l. 252). Au retour dans la bibliothèque, rien n'est donc relancé : l'ancienne
  rangée reste, ou les affiches grises s'effacent après 10 s et la visite se ferme sans rangée. C'est rare (liste en
  cours de chargement à la fermeture de la fenêtre), mais cela contredit CA8.
- → **Correction intégrée à T2 dans `plan.md`** : si la génération a changé pendant l'attente, `_currentList` relance
  une seule fois `_listLoad.run(_fetchList)`. Un test le vérifie (2 `GET /request`, rangée concluante, titre en tête).
