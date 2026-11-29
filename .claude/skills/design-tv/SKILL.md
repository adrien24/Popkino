---
name: design-tv
description: Principes de design et d'ergonomie pour une app Android TV / Fire TV pilotée à la télécommande (interface « à 3 mètres »), grille d'évaluation d'un parcours utilisateur et repères du système de design de l'app (lib/theme). À charger pour auditer un écran ou un parcours, proposer une amélioration visuelle ou ergonomique, ou juger une maquette.
---

# Design et ergonomie TV

L'app se pilote **uniquement au D-pad** (haut, bas, gauche, droite, OK, Retour, parfois Lecture/Pause et Menu), à
environ 3 m d'un écran 1080p, souvent sur une Fire TV Stick lente et 32 bits. Chaque principe ci-dessous en découle.

## 1. Principes

### Focus et navigation
- **Le focus est toujours visible** et sans ambiguïté (contour, mise à l'échelle, halo) ; jamais d'écran sans élément
  focalisé.
- **Focus initial utile** : à l'ouverture d'un écran, le focus est sur l'action la plus probable (Lire, Reprendre, le
  premier résultat), pas sur un bouton secondaire ni sur un élément destructeur.
- **Déplacements prévisibles** : Bas va vers ce qui est visuellement en dessous ; on ne « saute » pas d'une colonne
  à une autre ; pas de piège (un élément d'où l'on ne peut plus sortir).
- **Retour** ramène toujours d'un niveau, avec le focus restauré là où l'on était.
- **Nombre d'appuis** : compter les appuis pour la tâche. Une action fréquente doit tenir en ≤ 3 appuis depuis
  l'endroit où l'on est naturellement ; une action rare peut être dans un menu.
- **Listes longues** : retour en tête rapide (Haut répété, ou raccourci), indice de position, chargement progressif
  sans saut du focus.
- **Saisie de texte** : c'est le pire moment à la télécommande. La minimiser : suggestions, historique, résultats dès
  les premières lettres, recherche vocale si disponible.

### Lisibilité à 3 m
- Texte courant ≥ 16 px effectifs en 1080p (titres ≥ 24 px, badges ≥ 11 px) ; pas de texte gris clair sur fond
  clair ; contraste ≥ 4,5:1 (voir `lib/theme/palette_contrast.dart`).
- **Overscan** : garder une marge de sécurité ≈ 5 % sur les bords (48 px horizontal, 27 px vertical en 1080p).
- Une information ne doit pas reposer uniquement sur la couleur (badge = texte + couleur).
- Peu de texte par écran ; hiérarchie claire (titre, méta, actions).

### Retour d'information
- Toute action donne un retour en < 100 ms (focus, animation, état « chargement »).
- Chargements : squelettes ou espaces réservés de taille finale (pas de saut de mise en page quand le contenu arrive).
- Erreurs : un message court qui dit quoi faire, avec une action (Réessayer), pas un code technique.
- Actions destructrices ou coûteuses (supprimer, demander, déconnecter) : confirmation, et le focus par défaut sur
  l'option sûre.

### Cohérence
- Mêmes composants pour les mêmes rôles (badges, boutons d'action, rangées), même place pour les mêmes actions
  (ex. « ⋮ » toujours en fin de rangée d'actions).
- Mêmes mots pour les mêmes choses dans toute l'app (« Demander », « Demandé », « Disponible »…).

### Performance perçue (Fire TV Stick)
- Pas d'animation lourde ni de flou plein écran ; images à la taille d'affichage ; défilement fluide prioritaire
  sur l'effet visuel.

## 2. Grille d'évaluation d'un parcours

Pour chaque parcours (cas utilisateur), noter :

| Champ | Contenu |
|---|---|
| Parcours | « En tant que …, je veux …, pour … » |
| Fréquence | quotidienne / hebdo / rare |
| Point de départ | écran où l'utilisateur est naturellement |
| Étapes | suite d'écrans et d'appuis (D-pad, OK, Retour), avec le nombre total d'appuis |
| Frictions | ce qui ralentit ou trompe : focus mal placé, appuis superflus, information absente ou illisible, attente, incohérence, cul-de-sac |
| Gravité | bloquant / gênant / mineur |
| Amélioration proposée | ce qui changerait pour la personne devant la TV, appuis après amélioration |
| Effort estimé | S / M / L (ordre de grandeur, sans plan technique) |
| Upstream | concerne du code Plezy (diff plus large) ou du code fork (`lib/fork/`) |

Verdict par parcours : **OK** (rien à faire), **améliorable** (gain réel, à proposer au PO), ou **à revoir** (friction
gênante ou bloquante).

Prioriser par **fréquence × gravité ÷ effort**.

## 3. Repères dans le code

- Système de design : `lib/theme/mono_tokens.dart` (couleurs, espacements, rayons), `mono_theme.dart`,
  `mono_motion.dart` (animations), `palette_contrast.dart`.
- Focus TV : `lib/focus/`, mixins `lib/screens/focusable_detail_screen_mixin.dart`.
- Écrans : `lib/screens/` (accueil `main_screen.dart`, fiche `media_detail_screen.dart`, recherche, Explorer,
  bibliothèques, lecteur `video_player/`, réglages).
- Ajouts du fork : `lib/fork/` ; specs livrées dans `docs/produit/specs/`.

## 4. Observer l'app sur la TV à moindre coût

- Fire TV Stick : `~/Library/Android/sdk/platform-tools/adb -s 192.168.1.173:5555`.
- Lire focus et libellés : `adb shell uiautomator dump /sdcard/u.xml && adb shell cat /sdcard/u.xml` puis `grep`
  (bien moins cher qu'une capture).
- Capture seulement pour juger le visuel : `adb exec-out screencap -p > s.png && sips -Z 640 s.png`, au plus 2 par
  écran.
- Enchaîner les touches dans **une seule** commande `adb shell 'input keyevent 20; sleep 0.6; input keyevent 23'`.
- **Interdits** : envoyer une vraie demande Overseerr (jamais OK dans la fenêtre de demande), supprimer quoi que ce
  soit, modifier les réglages de compte ou de serveur, désinstaller l'app.
