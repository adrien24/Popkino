---
name: nouvelle-fonctionnalite
description: Déroulé complet pour livrer une fonctionnalité ou une correction du fork Plezy avec les agents du projet (po → architectes → codeur → vérification → recette), avec le modèle et l'effort à utiliser à chaque étape. À utiliser par l'orchestrateur dès que l'utilisateur demande une fonctionnalité, une amélioration ou une correction, ou tape /nouvelle-fonctionnalite.
---

# Livrer une fonctionnalité

Tu es l'orchestrateur. Chaque étape a une **porte** : ne passe pas à la suivante sans la condition indiquée. Tiens
l'utilisateur au courant en une ou deux lignes à chaque changement d'étape.

Choisis d'abord la voie :

- **Voie complète** : nouvelle fonctionnalité, changement visible, nouvelle dépendance, ou tout ce qui touche au build,
  à la distribution, aux mises à jour ou aux données stockées.
- **Voie courte** : bug localisé, ajustement de texte ou de style, sans choix d'architecture. Étape 1 réduite à une
  confirmation du comportement attendu par le `po`, étape 2 confiée au **seul architecte concerné** avec
  `effort: "medium"`, qui écrit directement `plan.md`. Dans le doute, prends la voie complète.

Choisis un `slug` court en kebab-case (par ex. `bouton-mise-a-jour`) et utilise-le partout.

## Étape 1 — Spec (agent `po`)

1. Lance `po` avec la demande brute de l'utilisateur (ses mots exacts) et le slug.
2. Boucle de questions : tant que la réponse contient des `QUESTIONS POUR L'UTILISATEUR`, relaie-les mot pour mot
   (AskUserQuestion pour les choix), puis renvoie les réponses au **même** agent avec SendMessage.
3. Quand `docs/produit/specs/<slug>.md` est prêt, présente à l'utilisateur un résumé (objectif, critères
   d'acceptation, hors périmètre) et demande sa validation.

**Porte** : l'utilisateur a validé et la spec est en statut `validée`.

## Étape 2 — Débat d'architecture (`architecte-app` + `architecte-plateforme`)

Suis le protocole du skill `debat-architecture`. En résumé :

1. **Propositions en parallèle** : lance les deux architectes dans le même message (en arrière-plan), chacun avec le
   chemin de la spec. Chacun écrit `docs/technique/<slug>/proposition-<app|plateforme>.md`.
2. **Critique croisée** : envoie à chacun (SendMessage) le chemin de la proposition de l'autre. Chacun ajoute sa
   critique dans `docs/technique/<slug>/debat.md`.
3. **Synthèse** : l'architecte **pilote** écrit `plan.md`. Le pilote est `architecte-app` si l'essentiel du travail est
   dans `lib/`, sinon `architecte-plateforme`.
4. **Validation croisée** : l'autre architecte relit `plan.md` et répond `APPROUVÉ` ou liste ses objections bloquantes.
   Au maximum **2 tours** d'objections ; au-delà, présente les options restantes à l'utilisateur avec ta
   recommandation.
5. Les `QUESTIONS PRODUIT` des architectes passent par le `po` (puis éventuellement l'utilisateur), jamais tranchées
   par toi.

**Porte** : `plan.md` est approuvé par les deux architectes. Montre à l'utilisateur un résumé du plan (approche, tâches,
risques). Attends son accord **seulement** si le plan ajoute une dépendance, change l'identité de l'app, migre des
données stockées, touche à la signature ou à la publication, ou s'il reste un désaccord. Sinon, continue en le
prévenant.

## Étape 3 — Code (agent `codeur`)

Pour chaque tâche de `plan.md`, dans l'ordre des dépendances, lance `codeur` avec : le chemin du plan, l'identifiant
de la tâche, et le rappel « implémente uniquement cette tâche ».

Ajuste modèle et effort selon la **complexité** indiquée dans le plan (ce skill t'autorise explicitement à passer
`model` et `effort` à l'outil Agent) :

| Complexité | Exemples | `model` | `effort` |
|---|---|---|---|
| S | traductions, constantes, renommage, réglage simple | `haiku` | `low` |
| M | écran ou widget, service simple, paramètre, test | défaut (sonnet) | défaut (medium) |
| L | lecture vidéo, synchro, concurrence, code natif Kotlin, migration drift, CI | défaut (sonnet) | `high` |

- Si une tâche échoue deux fois au même niveau, relance-la avec `model: "opus"` et `effort: "high"`.
- Des tâches **indépendantes qui ne touchent pas les mêmes fichiers** peuvent être lancées en parallèle.
- `BLOQUÉ` : renvoie le problème à l'architecte pilote (SendMessage). Il corrige `plan.md` (en notant le changement
  dans `debat.md`), puis relance la tâche. Ne corrige jamais le plan toi-même.

**Porte** : toutes les tâches sont `TERMINÉ`.

## Étape 4 — Vérification (toi)

Lance toi-même les vérifications globales du skill `conventions-code` (formatage, codegen `--check`, analyse, tests).
En cas d'échec, renvoie au `codeur` l'erreur exacte et la tâche concernée, avec le même modèle et le même effort. Si
l'échec révèle un défaut du plan, passe par l'architecte pilote.

**Porte** : tout est vert.

## Étape 5 — Recette (agent `po`, recette TV scriptée, puis utilisateur)

La recette TV est l'étape la plus chère en tokens (captures d'écran, historique qui grossit à chaque appui). Elle se
fait **par scripts et par journal**, pas en pilotant la TV appui par appui en regardant l'écran.

1. **Tri des critères** — renvoie au `po` (SendMessage, même agent qu'à l'étape 1) le diff (`git diff --stat` et le
   chemin des fichiers) et le résultat des tests. Il classe chaque critère d'acceptation :
   - **couvert par les tests automatiques** (il cite le test) : pas de TV ;
   - **TV nécessaire** : seulement ce que les tests ne voient pas (focus réel au D-pad, temps de réponse, mémoire,
     rendu visuel, intégration serveur réelle). Pour chacun, il écrit un scénario court : touches, puis **résultat
     attendu observable dans le journal** (marqueur, valeur, seuil) ; il précise « visuel » seulement si le journal
     ne peut pas le montrer (couleur, placement).
2. **Marqueurs de journal** — si un critère TV n'a pas de marqueur exploitable, le plan doit en prévoir un
   (`appLogger` avec un préfixe du slug, ex. `[fiche-depuis-lecture] ready 373ms`). S'il manque, une petite tâche
   `codeur` l'ajoute avant la recette, plutôt que de le vérifier à l'œil.
3. **Recette TV** — lance un agent **neuf** (Agent `codeur`, `model: "haiku"`, `effort: "low"`) dédié à cette seule
   recette ; ne le réutilise jamais pour une autre fonctionnalité. Consignes à lui donner :
   - construire et installer l'APK (skill `conventions-code`), puis écrire un script par scénario dans le scratchpad :
     suite d'`adb shell input keyevent` (une seule commande `adb shell` par série de touches, avec les pauses), puis
     `adb logcat -d` filtré (`grep` sur le préfixe du slug) et comparaison au résultat attendu ;
   - n'afficher que le verdict : `R<n> OK|ÉCHEC` et les valeurs mesurées, jamais le journal complet ;
   - **capture d'écran seulement** pour un critère marqué « visuel » ou après un `ÉCHEC`, réduite avant lecture
     (`adb exec-out screencap -p > s.png && sips -Z 640 s.png`) ; au plus 2 captures par scénario ;
   - un `ÉCHEC` est rejoué une fois (en réaffichant d'abord les commandes du lecteur si besoin) avant d'être signalé ;
   - rendre un tableau court : scénario, verdict, valeurs, remarque d'une ligne.
   Si un échec demande une analyse (cause inconnue, comportement inattendu), relance l'analyse de ce seul scénario avec
   `model: "sonnet"`, pas toute la recette.
4. **Verdict** — renvoie le tableau au `po` : il conclut critère par critère et liste les tests manuels restants pour
   l'utilisateur (ce que ni les tests ni les scripts n'ont pu couvrir).
5. Donne à l'utilisateur le verdict, la liste de tests manuels du `po` sur la TV et ce qui est installé sur la TV.
6. Sur son accord : commit sur `feat/<slug>`, puis le `po` passe l'élément du backlog à `livré` (et Plane à jour).
