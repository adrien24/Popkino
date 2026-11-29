# Proposition plateforme — fiche-depuis-lecture

## Compréhension de la spec

Un bouton du lecteur arrête la vidéo, enregistre la position, puis ouvre la fiche de la série ou du film. Il existe pour
toutes les vidéos, sauf la télévision en direct, « Regarder ensemble » et les clips sans fiche.
Côté plateforme, la sortie doit libérer le lecteur natif et sa mémoire sur la Fire Stick, ne rien changer à Android ni
au Play Store, et tenir le budget de temps.

CA de mon périmètre : **CA2/CA2b** (< 3 s sur la Fire Stick), **CA3** (position à moins de 10 s, réseau lent compris),
**CA4** (Retour prévisible, sans boucle : critère TV-DB de Google), **CA5d** (hors connexion), contrainte « aucune
différence GitHub / store ».

## Existant (lu dans le code)

- **Lecteur Android** : mpv par défaut (`SettingsService.useExoPlayer`, `lib/services/settings_service.dart:858-866`),
  ExoPlayer en option, avec un repli d'ExoPlayer vers mpv (`lib/mpv/player/platform/player_android.dart`). Le lecteur
  est une route Flutter de `PlezyActivity` (une seule activité, `singleTop`, `supportsPictureInPicture`), avec une
  `SurfaceView` native. Il n'y a ni activité ni intent propres au lecteur.
- **Sortie Retour** : `_handleBackButton` → `_exitPlayerRoute(navigateHome: false)`
  (`lib/screens/video_player_screen.dart:2362-2420`). Par défaut, elle **met en pause et masque** la vidéo
  (`pauseForRouteExit: !stop`). La route est retirée quand le nettoyage est fini, ou au plus tard après
  `_routeExitNavigationBudget = 1 s` (l.611). Le cœur natif n'est détruit qu'ensuite, dans `dispose()`
  (`_nativeDisposal`, l.2655), en arrière-plan : `MpvPlayerCore.dispose`, `mpv/MpvPlayerCore.kt:3321`.
- **Sortie avec arrêt** : `_exitPlayerRoute(stop: true)` appelle `player.stop()` (`player_native.dart:576`, commande
  mpv `stop`, qui vide la playlist et le cache du démultiplexeur). L'arrêt a donc lieu **avant** le retrait de la
  route. `_stopVideoAndExit` (l.734), exposé par `PlaybackCoordinator.instance.stopVideoAndExit()`
  (`lib/services/playback_coordinator.dart:36`), attend en plus la retraite complète : rapport d'arrêt, `dispose`,
  destruction native. C'est ce qu'utilise le changement de profil (`lib/main.dart:1329`).
- **Rapport de position** : `_shutdownVideo` relève la position **de façon synchrone** (`positionOverride`, l.3038),
  puis `PlaybackProgressTracker.sendStoppedProgressOnce` (`lib/services/playback_progress_tracker.dart:325`). Ce
  rapport survit à la destruction de l'écran. Les points de progression partent toutes les 10 s (l.231). Hors
  connexion, la position est mise en file locale (`_sendOfflineProgress`, l.861). En ligne, un échec n'est mis en file
  que pour une source locale (`queueOnOnlineFailure`). Délais HTTP : 10 s de connexion et 30 s de réponse
  (`lib/utils/media_server_timeouts.dart`).
- **Fiche** : `mediaDetailRoute` (`lib/screens/media_detail_screen.dart:310`) est une route opaque sur TV. Son
  commentaire pose un invariant upstream : « the video player route … never sits below a detail route ». La fiche lit
  la progression locale via `WatchStateStore` (`_fresh`, l.612).
- **Rangée système « Continuer à regarder »** : `SystemShelfService` (canal `com.plezy/watch_next`, Kotlin
  `watchnext/`). Elle est mise à jour par `DiscoverProvider._onWatchStateChanged` (`lib/providers/discover_provider.dart:995`)
  sur l'événement de progression émis quand le serveur a accepté le rapport d'arrêt. Cela ne dépend pas de l'écran
  affiché.
- **Mémoire** : `DemuxerBudget.kt` règle le cache mpv selon la classe mémoire et `onTrimMemory`. Le cache d'images
  Flutter est réduit sur les appareils faibles (`lib/services/device_performance.dart:165-181`).
- **PiP** : `_shutdownVideo` désarme l'auto-PiP (`_clearAutoPipEnteringCallback`), puis `dispose`
  appelle `setAutoPipReady(false)`.

## Approche proposée

Exigences plateforme pour le code que concevra `architecte-app` :

1. **Réutiliser la sortie existante avec arrêt** : `_exitPlayerRoute(navigateHome: false, stop: true)`, sans nouvelle
   séquence de démontage. `stop: true` libère le cache et les décodeurs mpv **avant** le retrait de la route : c'est le
   gain mémoire utile sur la Fire Stick. Le chemin est le même pour mpv et ExoPlayer, car il passe par
   `Player.stop()` puis `dispose()`. Aucun Kotlin nouveau.
2. **Ordre strict : retirer le lecteur, puis ouvrir la fiche** (`push` sur le navigateur capturé avant la sortie).
   Cela respecte l'invariant de `mediaDetailRoute`. L'auto-PiP est désarmé avant que la fiche existe. On n'a jamais
   deux surfaces, ni le lecteur sous la fiche.
3. **Attendre la navigation, pas la livraison** : ouvrir la fiche quand `_exitPlayerRoute` a fini, ce qui prend au plus
   environ 1 s. Il ne faut **pas** attendre `stopVideoAndExit()` : sur un réseau lent, il attend le rapport d'arrêt,
   soit jusqu'à 10 + 30 s, avec l'accueil affiché entre-temps, ce qui casse CA2. La position est déjà relevée de façon
   synchrone et le rapport continue seul. Ce sont exactement les garanties de Retour aujourd'hui.
4. **Position (CA3)** : il n'y a rien à ajouter. Si la fiche se charge avant que le serveur ait pris en compte l'arrêt,
   elle montre au pire le dernier point de progression (moins de 10 s), puis l'événement d'acceptation corrige
   `WatchStateStore`. Hors connexion, l'écriture est locale et rapide. Seul risque : un échec réseau pendant une lecture
   en ligne, identique à Retour aujourd'hui (voir Risques).
5. **Mémoire** : pas d'attente de `_nativeDisposal` par défaut. La destruction du cœur continue en arrière-plan pendant
   le chargement réseau de la fiche. **Repli** si la recette mesure une pression mémoire (trim, LMK) : attendre la
   retraite native, avec un plafond de 1 s, avant d'ouvrir la fiche. Pour CA4, dans le cas « lancée depuis cette même
   fiche », ne pas ouvrir une seconde fiche. C'est aussi une question de mémoire : chaque fiche garde son fond décodé
   (environ 8 Mo en 1080p).
6. **Aucune incidence Android ou Play** : pas de changement du manifeste, pas de permission, pas de Kotlin, pas de
   `--dart-define`. Le comportement est identique sur les deux canaux (D7) et le formulaire « Sécurité des données »
   ne change pas. Pour la qualité TV, des Retour successifs mènent toujours à l'accueil (TV-DB), sans confirmation ni
   boucle. Le cas « même fiche » de CA4 l'assure.
7. **Instrumentation de recette** : deux lignes `appLogger.i` dans le code du fork (`lib/fork/`), avec l'étiquette
   `[fiche-depuis-lecture]`. La première au OK sur le bouton, la seconde quand la fiche affiche ses saisons ou son
   bouton Reprendre avec le focus. Elles sont visibles en release au niveau info et servent à mesurer CA2.

### Recette sur la Fire Stick (192.168.1.173, jamais la Freebox)

Prérequis : APK `armeabi-v7a` signé avec la clé définitive (`apksigner verify --print-certs`). Activer les journaux
détaillés dans les réglages de l'app.
`ADB=~/Library/Android/sdk/platform-tools/adb; PKG=io.github.adrien24.popkino`

- **Temps (CA2)** : `$ADB logcat -c && $ADB logcat -v time | grep -E "fiche-depuis-lecture|MpvPlayerCore|Player dispose"`.
  Mesurer l'écart entre les deux lignes, sur 5 essais par cas : épisode Plex, film Plex, animé, téléchargement hors
  connexion. Une fois avec mpv et une fois avec ExoPlayer. Refaire avec la correspondance de fréquence d'image
  activée : la TV peut s'éteindre 1 à 2 s le temps de resynchroniser le HDMI.
- **Mémoire** : `$ADB shell dumpsys meminfo $PKG | grep -E "TOTAL PSS|Native Heap|Graphics"` et
  `$ADB shell cat /proc/meminfo | grep MemAvailable`, relevés (a) pendant la lecture, (b) 5 s après l'ouverture de la
  fiche, (c) après 5 cycles « Fiche → Reprendre ». Attendu : (b) nettement sous (a), et pas de croissance d'un cycle à
  l'autre. Surveiller en parallèle `$ADB logcat -b events | grep -E "am_kill|am_low_mem|am_proc_died"` et
  `$ADB logcat | grep -iE "lowmemorykiller|onTrimMemory"` : rien ne doit apparaître.
- **Position (CA3)** : noter la position affichée, appuyer sur Fiche, puis Reprendre. L'écart doit être inférieur à
  10 s. Refaire sur un réseau dégradé (Wi-Fi éloigné, ou serveur ralenti) et une fois en mode avion après un
  téléchargement.
- **Rangée système** : Fire OS n'affiche probablement pas la rangée Watch Next d'Android TV. Vérifier l'écriture avec
  `$ADB shell content query --uri content://android.media.tv/watch_next_program` (si le shell y a accès). Sinon,
  l'absence de `System shelf mutation failed` dans logcat suffit, puisque le chemin est le même que pour Retour.
- **Lancement depuis la rangée système ou un lien** : `am start` d'un lien `popkino://` (règle des 30 s sans touche,
  cf. conventions), puis Fiche, puis Retour : on doit arriver à l'accueil de l'app, et un second Retour doit quitter
  l'app.
- **Captures** : `$ADB exec-out screencap -p > fiche-<cas>.png` pour la fiche avec le focus. Pas de `screenrecord` :
  il fausse les mesures sur la Fire Stick.

## Alternatives écartées

- **`PlaybackCoordinator.stopVideoAndExit()` puis ouvrir la fiche** (sur le modèle du changement de profil) : propre,
  mais il bloque sur la livraison du rapport d'arrêt (jusqu'à 40 s sur un réseau lent) et sur la destruction native.
  CA2 n'est alors pas tenu, et l'accueil reste affiché dans l'intervalle.
- **`pushReplacement` de la fiche sur le lecteur** : pendant le fondu (`animMedium`), le lecteur reste sous la fiche,
  ce qui viole l'invariant de `mediaDetailRoute`. Les deux pics mémoire se cumulent et l'auto-PiP reste armé.
- **Sortie Retour standard (pause et masquage)** : les décodeurs et le cache mpv restent alloués jusqu'au `dispose`.
  Le gain de `stop: true` est gratuit.
- **Code natif (Kotlin) dédié** : inutile, puisque tout passe par l'API `Player` existante.

## Impact

- **Fichiers upstream** : aucun dans mon périmètre (`android/`, manifeste, Gradle, CI). Le crochet dans
  `video_player_screen.dart` ou ses `parts/` revient à `architecte-app` (une ligne `// FORK:`, D3/D11).
- **Nouveaux fichiers** : les deux journaux de recette dans `lib/fork/` (avec le code de l'app).
- **Dépendances** : aucune.
- **Google Play** : aucun risque. Pas de permission, de manifeste, de code téléchargé ni de différence entre canaux.
- **Marque** : sans objet, à condition que le libellé du bouton ne contienne pas « Plezy » (règle des traductions D6).
- **Performances TV** : le pic mémoire se situe pendant la transition (destruction du cœur et décodage du fond de la
  fiche). Il est couvert par `stop: true`, avec un repli mesurable.
- **Fusion upstream** : les zones touchées sont `_exitPlayerRoute` et `_shutdownVideo`, très remaniées (#2290). Le
  crochet doit **appeler** `_exitPlayerRoute`, jamais le recopier.

## Risques restants

- Une coupure réseau pendant une lecture en ligne fait perdre le rapport d'arrêt. On retombe alors sur le dernier
  point de progression (moins de 10 s), comme avec Retour aujourd'hui. Hors périmètre de cette fonctionnalité.
- La resynchronisation HDMI (correspondance de fréquence, HDR) peut ajouter 1 à 2 s d'écran noir, que l'app ne
  contrôle pas.

## QUESTIONS PRODUIT

1. CA2 (< 3 s) : le délai se mesure-t-il côté app, entre le OK et la fiche prête dans logcat, en **excluant**
   l'écran noir éventuel de la TV quand la correspondance de fréquence d'image change le mode HDMI ? Proposition :
   oui, avec un essai noté à part, réglage activé.
2. CA3 : sur un réseau qui coupe pendant la lecture, une perte allant jusqu'à 10 s (le dernier point de progression)
   est-elle acceptable, comme pour Retour aujourd'hui ?
