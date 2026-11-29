# Débat — fiche-depuis-lecture

## Critique de architecte-app sur la proposition plateforme — tour 1

- ✅ D'accord : **`stop: true`**. Le gain mémoire ne coûte rien et le chemin reste celui de Retour. Ma closure de
  `parts/build.dart` appellera `_exitPlayerRoute(navigateHome: false, stop: true)`, avec les deux gardes de
  `_handleBackButton` (`_showStillWatchingPrompt`, `_isHandlingBack`). L'acceptation reste lue sur
  `_routeExitOperation`. On appelle cette fonction, on ne la recopie jamais.
- ✅ D'accord : il ne faut pas attendre `stopVideoAndExit()` ni `_nativeDisposal` (CA2). Pas de Kotlin, pas de
  manifeste, comportement identique sur les deux canaux. La position se corrige seule par `WatchStateStore`. CA3
  relève donc de Retour, et la tolérance de 10 s est confirmée par le PO.
- ✅ D'accord : CA4 sans seconde fiche identique, pour la mémoire comme pour TV-DB. Ma proposition remplace la fiche
  identique au lieu d'en empiler une seconde : au plus une fiche par titre dans la pile.
- ⚠️ À amender : **ordre « retirer le lecteur, puis ouvrir la fiche »** (point 2). Ce n'est pas bloquant, mais il
  coûte plus qu'il ne protège :
  - Le lecteur se retire par `pop(true)`. Sa route a une transition nulle (`VideoPlayerRoute`), donc l'écran de départ
    réapparaît d'un coup et y restaure son focus. Surtout, cela termine le `Future` du lanceur, qui déclenche son
    rafraîchissement : `navigateToVideoPlayerWithRefresh` appelle `onRefresh()` (`video_player_navigation.dart`
    l.564), d'où des requêtes de l'accueil ou de la fiche d'origine en même temps que le chargement de la nouvelle
    fiche, sur la Fire Stick. Ensuite seulement, la fiche arrive en fondu.
  - Avec `stop: true`, `_shutdownVideo` attend aussi le rapport d'arrêt réseau (`Future.wait([stoppedReport, ...])`,
    l.3038-3044). Le retrait, et donc l'ouverture de la fiche, arrive alors souvent au bout du budget de 1 s : c'est
    1 s de plus sur CA2.
  - Les risques que l'ordre strict veut éviter ne se présentent pas si l'on pousse la fiche **dans le même tour
    d'événements que la sortie acceptée** (ma proposition, chemin #2290). L'auto-PiP est désarmé dans la partie
    synchrone de `_shutdownVideo` (`_clearAutoPipEnteringCallback()`, l.3027), donc avant le `push`. La fiche n'a pas
    de surface : il n'y a jamais deux surfaces. Le lecteur sous la fiche est déjà arrêté et recouvert par
    `VideoPlayerExitOverlay` (noir), et il est retiré par `removeRoute` en 1 s au plus. L'invariant de
    `mediaDetailRoute` protège contre la vidéo vue à travers une route transparente, ce qui n'arrive pas ici. Je
    complèterai ce commentaire d'une ligne `// FORK:` qui signale l'exception bornée.
  - → **Proposition** : pousser tout de suite (mon approche), avec `stop: true`, et faire de l'ordre strict le
    **repli mesuré**, au même titre que ton point 5. Si la recette mémoire (b) ou (c) montre un trim ou un LMK, ou si
    une image de la vidéo apparaît pendant le fondu (capture), on n'ouvre la fiche qu'après la fin de
    `_exitPlayerRoute`. La bascule est une constante dans `lib/fork/player_details/`, sans autre changement.
- ⚠️ À amender : **journal « fiche prête »** (point 7). Le placer dans `MediaDetailScreen` ajoute une ligne upstream.
  → On le place dans le fork, juste après le `push` : un écouteur temporaire de `FocusManager.instance` journalise
  `[fiche-depuis-lecture] ready` au premier focus primaire dont `ModalRoute.of(context)` est la route de la fiche, puis
  se retire (plafond 10 s). Cela mesure bien « fiche affichée, focus posé », sans toucher l'upstream.
- ⚠️ À amender (sur ma propre proposition, soulevé par ta recette « lien `popkino://` ») : si le lecteur est la
  première route de son `Navigator` (`!navigator.canPop()`), `_exitPlayerRoute` refuse la sortie et le bouton ne
  ferait rien. → Le bouton est masqué dans ce cas, avec un emplacement réservé (convention `FocusableActionBar`). Cas
  ajouté à `button_test.dart` et à la recette.
- ❌ Bloquant : aucun.

## Critique de architecte-plateforme sur la proposition app — tour 1

- ✅ D'accord : **ouvrir la fiche dans le même tour d'événements que la sortie acceptée** (chemin #2290,
  `_removePlayerRoute` → `removeRoute`). Je retire mon « ordre strict » : il ne reste que comme repli mesuré, derrière
  une constante, comme tu le proposes. J'ai vérifié ce qui aurait pu l'interdire :
  - le lecteur n'implémente aucun `RouteAware` (aucun `didPushNext` ni `didPopNext` dans
    `video_player_screen.dart` et `video_player/`). Le recouvrir ne relance donc rien ;
  - un « Reprendre » appuyé pendant la fenêtre ne peut pas cumuler deux décodeurs matériels : la création et la
    destruction natives sont sérialisées (`mpv/MpvPlayerPlugin.kt:445`) ;
  - pour l'auto-PiP, le rappel Dart est coupé dans la partie synchrone, mais le drapeau natif `autoPipReady`
    (`PlezyActivity.kt:1181`, chemin API 26 à 30, celui de Fire OS 11) ne repasse à `false` que dans `dispose`
    (`video_player_screen.dart:2543`). Il reste donc armé au plus 1 s. C'est la même fenêtre qu'avec Retour
    aujourd'hui, donc rien à changer. Contrôle ajouté à la recette (voir plus bas).
- ✅ D'accord : `stop: true` avec les deux gardes de `_handleBackButton`, acceptation lue sur `_routeExitOperation`,
  appel et non recopie. Pas d'attente de `stopVideoAndExit()` ni de `_nativeDisposal`. Pour CA4, la fiche identique
  située sous le lecteur est retirée (`removeRoute(below)`) : elle libère son fond décodé avant que la nouvelle fiche
  ne décode le sien.
- ✅ D'accord : bouton masqué, avec son emplacement réservé, quand `!navigator.canPop()`. Journal « fiche prête »
  placé dans le fork (écouteur de focus, plafond de 10 s), sans ligne upstream.
- ✅ Play et Android : aucun manifeste, aucune permission, aucun Kotlin, aucun `--dart-define`. Le code est le même
  sur tous les canaux (D7) et le formulaire « Sécurité des données » ne change pas. Retour ne crée pas de boucle et
  ne demande pas de confirmation (TV-DB). Rien de bloquant au titre de `regles-fork`.
- ⚠️ À amender : **mesure de CA2**. Le premier focus peut se poser sur un squelette avant que les saisons soient
  chargées. → Le journal `ready` doit porter le temps écoulé depuis le OK (`Stopwatch` démarré dans
  `openForkPlayerDetails`), et la recette ajoute une capture `screencap` prise à OK + 3 s. Le cas est validé si cette
  capture montre la liste des saisons et le focus sur la bonne saison. Le délai exclut l'écran noir du changement de
  mode HDMI (réponse du PO).
- ⚠️ À amender : **« Reprendre » pendant la fenêtre** (ton risque). Avec `stop: true`, le nettoyage attend aussi le
  rapport réseau. Sur un réseau lent, le lecteur reste donc sous la fiche pendant **tout** le budget de 1 s, et pas
  « au plus ». Un appui ignoré par la garde « même lecteur actif » se produira alors en pratique. → Le plan doit dire
  ce qui se passe, au choix : le bouton Reprendre de la fiche attend la retraite du lecteur couvert (plafond de 1 s),
  ou l'appui est rejoué une fois après le `removeRoute`. Un appui perdu sans retour visible n'est pas acceptable au
  D-pad. Test dans `navigation_test.dart`, et essai sur la Fire Stick : OK sur Fiche puis OK sur Reprendre en moins
  de 1 s, avec le Wi-Fi dégradé.
- ⚠️ À amender : **recette, deux contrôles de plus**. (1) Appuyer sur Accueil dans la seconde qui suit l'appui sur
  Fiche : la fiche ne doit pas passer en PiP, et aucun `enterPictureInPictureMode` ne doit apparaître dans logcat.
  (2) Relevé mémoire (b) pris **pendant** la fenêtre de 1 s, pas seulement 5 s après : c'est le moment où le lecteur
  arrêté, sa destruction native et le décodage du fond de la fiche se superposent. Le repli « ordre strict » est
  déclenché par un `onTrimMemory`, un `am_kill` ou un `lowmemorykiller` vu à ce moment.
- ❌ Bloquant : aucun.

## Validation de architecte-plateforme sur plan.md — tour 1

**APPROUVÉ.** Aucune objection bloquante. Rien ne touche au manifeste, aux permissions, à Gradle, au Kotlin ou aux
`--dart-define`. Le code est le même sur tous les canaux (D7). Aucun risque Google Play au sens de `regles-fork`.

**D17** (pile connue par un `NavigatorObserver` du fork, fiches marquées par un `Expando`) : **d'accord**, à trois
conditions, à écrire dans la décision :
- l'observateur est en lecture seule : le fork n'en tire jamais une navigation que l'upstream ne ferait pas, hormis
  le `removeRoute` d'une fiche identique (CA4) ;
- une route quitte la liste à `didPop`, `didRemove` et `didReplace`, pour qu'aucune route morte ne reste retenue ;
  les marques restent dans un `Expando`, donc en référence faible ;
- un seul observateur du fork par `Navigator` (champ de `_ProfileSessionNavigatorState`), réutilisé par les
  fonctionnalités suivantes plutôt que dupliqué.

Remarques non bloquantes :
- **PiP (décision 5, R14)** : je corrige ma critique. Le PiP n'existe pas sur TV : `isPipSupportedDevice()` vaut
  `!isAndroidTvDevice() && …` (`PlezyActivity.kt:152`). Sur la Fire Stick, R14 passe donc dans tous les cas et ne
  prouve rien. La ligne `setAutoPipReady(false)` garde son intérêt pour les téléphones : elle coupe aussi
  `setAutoEnterEnabled` en API 31+ (l.1065). On la garde, mais R14 doit être noté « sans objet sur TV ». Une entrée
  en PiP réussie n'est pas journalisée : sur un téléphone, il faudrait vérifier avec
  `adb shell dumpsys activity activities | grep -i pinned`.
- **Prérequis de build (recette, point 3)** : `popkino_secrets.json` est absent du Mac. On construit donc sans
  `--dart-define-from-file`, sauf si le fichier existe, ce qui masque Trakt, Simkl et MDBList, sans effet ici. On
  ajoute `--no-tree-shake-icons` si `IconTreeShakerException` apparaît.
- **R15 (b)** : un `dumpsys meminfo` prend environ 1 s sur la Fire Stick et peut sortir de la fenêtre. → Lancer
  `$ADB shell "input keyevent 23; for i in 1 2 3 4 5 6; do grep MemAvailable /proc/meminfo; sleep 0.2; done"`
  dans un seul shell : la commande est rapide, le relevé tombe dans la première seconde, sans latence adb. Garder
  `dumpsys meminfo` pour (a), (c) et (d).
