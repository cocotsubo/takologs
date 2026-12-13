# TakoLogs iOS — 5e passe (13/12/2026) : vitesse, Josefin, bande sombre, onglet Plus, courbes

Sauvegarde : `_backups/avant-passe5-2026-12-13.tgz`. Statut : **À tester**.

## Josefin
- Cause la plus probable : le réglage **Police** (Réglages › carte Liquid Glass) n'était pas sur « TakoLogs ». Dans ce cas tout le texte passait en police système et seuls les titres de barre et le logo restaient en Josefin.
- Correctif : au prochain lancement, la police repasse **une fois** sur « TakoLogs (Josefin) » (`takologs-font-josefin-v3`). Tu peux toujours en choisir une autre ensuite. `Core/Theme.swift`, `Features/Settings.swift`
- Si après ça le texte n'est toujours pas en Josefin, envoie une capture : ce serait un problème de chargement des polices.

## Bande sombre sur le bord gauche
- Le fond « aurore » animé glissait de ±6 % : son bord gauche (puis droit) découvrait la couleur de fond, plus sombre. La zone dessinée déborde maintenant de 20 % de chaque côté et elle est recadrée à l'écran. `Core/GlassKit.swift`

## Vitesse
- Courbes de la liste des Logs **mises en cache** (calculées une fois par version de session, au lieu d'à chaque affichage).
- Fondu au défilement sans flou (le flou coûtait cher à chaque image).
- Particules des thèmes réduites (40 / 24 au lieu de 60 / 34).
- Animation de lancement raccourcie à **≈ 0,9 s** et **sautée** quand l'app s'ouvre depuis une notification, un widget ou une action rapide.

## Onglet « Plus »
- L'icône « … » est remplacée par la **mascotte TakoLogs** (image modèle qui prend la couleur de l'onglet). `Assets.xcassets/TabLogo.imageset`, `TakoLogsApp.swift`

## Courbes à la couleur des substances
- Par défaut, **chaque substance a sa propre courbe, à sa couleur** (couleur personnalisée sinon couleur de la fiche) : liste des Logs, détail de session, carte et bandeau de session en cours, barre du bas, courbes théoriques des fiches.
- Nouveau réglage **« Unifier les courbes avec la couleur du thème »** (réglages avancés, carte « Courbe de session ») : une seule courbe cumulée à la couleur du thème, comme avant.
- Pendant la lecture d'une musique de session, la courbe « qui danse » reste une courbe unique (à la couleur de la substance s'il n'y en a qu'une).
- `Core/SessionSummary.swift` (`TakoSessionCurve`, `series`, `cachedCurves`), `Features/Logs.swift`, `Features/ExperienceDetail.swift`, `Features/Home.swift`, `Features/Substances.swift`, `Features/Knowledge.swift`, `Features/AdvancedSettings.swift`

## Tests
Relancer l'app (police) ; regarder le bord gauche sur l'accueil pendant 20 s ; session avec 2 substances de couleurs différentes ; activer puis couper l'unification ; onglet Plus ; défilement d'un long journal.
