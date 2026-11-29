# Débat — touche-menu-sous-titres

## Validation croisée de plateforme sur plan.md — tour 1

Verdict : **APPROUVÉ**, sans objection bloquante. Trois amendements non bloquants à intégrer au plan avant de passer
au codeur (ils ne changent pas l'architecture).

### Vérifié dans le code et la config

- ✅ **Fire TV, touche Menu** : la télécommande Fire TV envoie `KEYCODE_MENU` (82), que l'embedding Android de
  Flutter traduit en `LogicalKeyboardKey.contextMenu`. Rien côté Kotlin ne l'intercepte : `PlezyActivity.kt` (wrapper
  `dispatchKeyEventPreIme` l. 534-556) ne détourne que les flèches et `DPAD_CENTER`, et `dispatchKeyEvent` (l. 604)
  ne retire que les touches de navigation échappées à l'IME. Hors lecteur, Menu ouvre déjà le menu d'actions : le
  chemin natif fonctionne. Si Flutter renvoie `handled=true`, l'événement n'est pas redistribué à l'activité, donc
  pas d'effet de bord (pas d'`onCreateOptionsMenu`). **Aucun Kotlin nécessaire : d'accord.**
- ✅ **Manette, bouton X sur Android** : `universal_gamepad` 1.5.8 (Android) enveloppe `Window.Callback`
  (`GamepadPlugin.attachInputListeners`) et **consomme** les `KEYCODE_BUTTON_*` des sources manette
  (`GamepadInputManager.onKeyEvent` renvoie `true`). Le X n'arrive donc jamais à Flutter par le chemin natif : il
  revient uniquement par `GamepadService` → `KeyEventSimulatorController`, c'est-à-dire le crochet de
  `_dispatchKeyEvent` prévu en T3. Pas de double déclenchement natif + simulé (le `GamepadDuplicateInputGuard` n'est
  actif que sous Windows/Linux, et c'est sans objet ici).
- ✅ **Bouton Menu (≡) d'une manette Fire TV / Android** : `KEYCODE_MENU` n'est pas dans `ButtonMapping` du plugin
  (`buttonIndexForKeyCode` → `null` → `false`), il passe donc par le **chemin natif**, comme la télécommande. Couvert
  par l'enveloppe de `keyMessageHandler`.
- ✅ **Télécommande compagnon** : `companion_remote_receiver.dart:80-81` → `simulateKeyPress(contextMenu)` → crochet
  du simulateur. Couvert.
- ✅ **Performance sur Fire TV Stick (armeabi-v7a)** : l'enveloppe ajoute, par message clavier, un `events.any` sur
  une liste d'une inscription, dont le premier test est `isContextMenuKey` (lookup dans un `Set` de 2 éléments).
  Coût négligeable, y compris en défilement au D-pad avec répétitions. Le travail réel (recherche d'ancêtre
  `TrackSheet`, parcours de `traversalDescendants`, au plus 15 post-frames) n'a lieu que sur un appui Menu dans le
  lecteur. L'ouverture construit le même `TrackSheet` que l'icône : pas de surcoût par rapport à l'upstream. Aucune
  allocation sur le chemin chaud, aucun canal de plateforme ajouté.
- ✅ **Google Play / Android TV** : rien ne change au manifest, aux permissions ni à la distribution. La touche
  Retour garde son comportement (recette 2), le focus reste visible : conforme aux exigences de qualité TV.
- ✅ **D20** : cohérente avec D2/D13 (code dans `lib/fork/`, pas de constante de distribution). Le principe « un
  seul intercepteur, les fonctionnalités s'y inscrivent » évite l'empilement d'enveloppes : d'accord.

### ⚠️ À amender (non bloquant)

1. **Recette : les lignes `appLogger.d` sont invisibles par défaut en release.** `ProductionFilter`
   (`lib/utils/app_logger.dart` l. 83-127) passe en `Level.info` quand la journalisation de débogage n'est pas activée
   dans les réglages. Telle quelle, la recette n'affichera aucune ligne `[touche-menu-sous-titres]`, et l'étape 8
   (« aucune ligne ») serait un faux positif.
   → Ajouter en tête de la recette : « Activer la journalisation de débogage dans les réglages avant de commencer »,
   et dans l'étape 8, vérifier d'abord qu'une ligne apparaît dans le lecteur pour valider que le journal est actif.
2. **Touche retenue orpheline sur le chemin simulé.** `_dispatchKeyUp` (`key_event_simulator.dart` l. ~194-203)
   abandonne le relâchement **avant** `_dispatchKeyEvent` quand le nœud de l'appui est détaché. Cas concret : manette,
   X sur une ligne du panneau → `close` → la ligne est démontée → le KeyUp n'atteint jamais le crochet, `_heldKey`
   reste posé.
   → Dans T2, préciser : « un `KeyDownEvent` de touche Menu **réinitialise toujours** `_heldKey` avant de calculer
   l'action » (le comportement est alors correct au prochain appui), et ajouter le cas au test simulé de T3
   (X qui ferme le panneau, puis X qui le rouvre).
3. **Recette 9 : préciser la source attendue**, pour que la ligne de journal serve de preuve :
   télécommande Fire TV et bouton ≡ d'une manette → `source=native` ; bouton X d'une manette et télécommande
   compagnon → `source=simulated`. Si aucune manette n'est disponible, l'étape X est couverte par les tests
   `simulateKeyPress(gameButtonX)` de T3 et peut être marquée « non testé sur TV ».

### Remarque de portée (pas une objection)

- Les télécommandes Google TV / Chromecast et la plupart des télécommandes Android TV récentes **n'ont pas de touche
  Menu**. Sur ces appareils, la fonctionnalité n'est accessible qu'à la manette ou par la télécommande compagnon. Ce
  n'est pas un risque Play (l'icône du bandeau reste le chemin principal), mais c'est à savoir côté produit (cf.
  question ci-dessous). L'étape 10 (Freebox) le dira pour cet appareil.

### QUESTIONS PRODUIT

- Sur les TV dont la télécommande n'a pas de touche Menu (Google TV, Chromecast, beaucoup d'Android TV), faut-il
  prévoir un autre raccourci plus tard (par ex. appui long sur OK dans le lecteur), ou l'icône du bandeau suffit-elle ?
  Hors périmètre de cette spec, à mettre éventuellement au backlog.
