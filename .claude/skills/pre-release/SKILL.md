---
name: pre-release
description: Publier une pré-version de Popkino sur GitHub de bout en bout — choix du numéro de version (règle de l'utilisateur), montée de version sur main, workflow Build (toutes plateformes), vérification du brouillon, notes de version, publication en pré-version. À utiliser quand l'utilisateur demande une pré-release, une pré-version, une version de test ou tape /pre-release.
model: sonnet
---

# Pré-version Popkino

Procédure de référence : `docs/technique/release.md` (règles D10 sur les tags et numéros de build). Ce skill
l'automatise. Toujours passer `--repo adrien24/Popkino` à `gh` (sinon il vise l'upstream Plezy).

L'utilisateur a donné son accord permanent : demander une pré-release vaut autorisation de choisir le numéro, de
pousser sur `main` et de publier, **sans aucune validation intermédiaire**. On ne s'arrête qu'en cas de problème
(build en échec, fichier manquant, mauvaise signature, état du dépôt douteux).

## 1. Vérifier l'état

```bash
git fetch origin --tags -q
git status --short                 # rien de modifié hors fichiers non suivis sans rapport (.mcp.json)
git log --oneline -1 origin/main
gh release list --repo adrien24/Popkino -L 10
gh run list --repo adrien24/Popkino --workflow build.yml -L 3   # pas de build déjà en cours
```

Travailler sur l'état de `origin/main` (rebaser la branche courante dessus si besoin). S'arrêter et prévenir
l'utilisateur si une branche `feat/*` en cours n'est pas fusionnée et semble faire partie de la version, ou si le
dernier build a échoué sans explication.

## 2. Choisir le numéro de version

Dernière version publiée = plus grand tag `X.Y.Z` ou `vX.Y.Z` (y compris pré-versions). Lister ce qui a changé
depuis :

```bash
git log --oneline <dernier-tag>..origin/main --no-merges
```

et croiser avec `docs/produit/backlog.md` (lignes passées en « livré » depuis).

Règle de l'utilisateur :

| Contenu depuis la dernière version | Nouveau numéro |
|---|---|
| **Grosse mise à jour** : plusieurs nouvelles fonctionnalités, ou une fonctionnalité qui change visiblement l'usage | 2e chiffre + 1, 3e chiffre à 0 (0.3.5 → 0.4.0) |
| **Petites modifications** : corrections, réglages, ajustements, docs, fusion upstream sans nouveauté visible | 3e chiffre + 1 (0.3.5 → 0.3.6) |

**Interdit : passer à 1.0.0 ou changer le 1er chiffre.** Le 1er chiffre reste à 0, quoi qu'il arrive. Si
l'utilisateur demande lui-même une 1.0.0, ce n'est pas une pré-version : s'arrêter et lui en parler.

Numéro de build `N` (après le `+`) : plus grand `N` déjà utilisé + 1. Le chercher dans l'historique de
`pubspec.yaml` (`git log -p -- pubspec.yaml | grep '^[-+]version:'`), pas seulement dans la valeur actuelle. Il doit
rester sous 1000. Si des builds de test locaux ont un `N` plus grand (cf. mémoire sur les appareils), passer au-dessus.

## 3. Annoncer (sans attendre de réponse)

Dire à l'utilisateur en deux lignes le numéro choisi et pourquoi (grosse / petite mise à jour), puis enchaîner
directement sur l'étape 4.

## 4. Monter la version et lancer le build

```bash
sed -i '' 's/^version: [^ ]* /version: X.Y.Z+N /' pubspec.yaml   # garde le commentaire « # FORK: … »
grep '^version' pubspec.yaml
git add pubspec.yaml
git commit -m "chore(release): version X.Y.Z+N" -m "Co-Authored-By: …"   # attribution demandée par le système
git push origin HEAD:main
gh workflow run build.yml --repo adrien24/Popkino --ref main -f release_tag=X.Y.Z
```

Tag `X.Y.Z` **sans `v`**. Le workflow Build signe avec les clés définitives stockées dans GitHub (pas besoin de
`android/key.properties` ni de `popkino_secrets.json` en local).

Attendre la fin en arrière-plan (environ 1 h, plusieurs plateformes) :

```bash
RUN=$(gh run list --repo adrien24/Popkino --workflow build.yml -L 1 --json databaseId -q '.[0].databaseId')
gh run watch $RUN --repo adrien24/Popkino --exit-status --interval 60 > /dev/null; gh run view $RUN --repo adrien24/Popkino | tail -40
```

(commande lancée avec `run_in_background`, timeout 7 200 000 ms). En cas d'échec : lire le journal du job en
erreur (`gh run view $RUN --repo adrien24/Popkino --log-failed | tail -80`), expliquer la cause à l'utilisateur et
ne rien publier. Une erreur de code se corrige avec le skill `nouvelle-fonctionnalite`, pas ici.

## 5. Vérifier le brouillon

```bash
gh release view X.Y.Z --repo adrien24/Popkino --json isDraft,assets -q '.isDraft, (.assets[].name)'
```

Doivent être présents :

- `popkino-android-arm64-v8a-X.Y.Z.apk`, `popkino-android-armeabi-v7a-X.Y.Z.apk`, `popkino-android-x86_64-X.Y.Z.apk`
  (noms exacts : l'app choisit son fichier d'après ce nom) ;
- `popkino-ios.ipa`, `popkino-macos.dmg` ;
- `popkino-windows-installer.exe`, `popkino-windows-x64-portable.7z`, `popkino-windows-arm64-portable.7z` ;
- les fichiers `popkino-linux-x64.*` et `popkino-linux-arm64.*` (.deb, .rpm, .pkg.tar.zst, .flatpak, .AppImage, .tar.gz) ;
- `appcast.xml`.

Vérifier la signature d'un APK : le télécharger dans le scratchpad (`gh release download X.Y.Z --repo
adrien24/Popkino -p 'popkino-android-armeabi-v7a-*' -D <scratchpad>`), puis `apksigner verify --print-certs`
(voir mémoire pour `JAVA_HOME` et le chemin des build-tools). L'empreinte SHA-256 doit être celle du `README.md`.
Si un fichier manque ou si l'empreinte diffère : ne pas publier, prévenir l'utilisateur.

## 6. Notes de version

En français, sur le modèle de la 0.2.0, tutoiement, phrases simples, sans jargon technique :

```markdown
**Pré-version de test.**

Nouveautés depuis la <précédente> :
- **<Nom court>** : <ce que ça change pour la personne devant la TV>.

Corrections :
- <…>   (section omise si vide)

À savoir :
- <points d'installation ou limites connues : désinstallation nécessaire, services absents…>
- `popkino-android-arm64-v8a-X.Y.Z.apk` : TV et Fire TV récentes (64 bits)
- `popkino-android-armeabi-v7a-X.Y.Z.apk` : Fire TV Stick et TV d'entrée de gamme (32 bits)

Basé sur [Plezy](https://github.com/edde746/plezy) (GPL-3.0), sans lien avec le projet Plezy.
```

Les nouveautés se rédigent à partir des specs (`docs/produit/specs/<slug>.md`) des lignes « livré », pas des messages
de commit. Ne jamais présenter l'app comme Plezy ni comme soutenue par Plezy (skill `regles-fork`).

## 7. Publier

```bash
gh release edit X.Y.Z --repo adrien24/Popkino --title "Popkino X.Y.Z (test)" \
  --notes-file <scratchpad>/notes.md --prerelease --draft=false
gh release view X.Y.Z --repo adrien24/Popkino --json isDraft,isPrerelease,url
```

Attendu : `isDraft` false, `isPrerelease` true. Le workflow « Update Packages » ignore les pré-versions, c'est normal.

## 8. Après la publication

- `docs/produit/backlog.md` : noter dans les « Notes » la version où sont sorties les fonctionnalités livrées
  (`publiées dans la pré-version X.Y.Z`). Commit `docs: …` poussé sur `main`.
- Donner à l'utilisateur, en quelques lignes : le lien de la release, le numéro, et comment l'installer sur la
  Fire Stick (bouton « Update available » sur l'accueil, ou `adb install -r` avec l'APK `armeabi-v7a`).
