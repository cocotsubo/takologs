# TakoLogs iOS — 4e passe (13/12/2026) : Josefin, session épinglée, thème Eden

Sauvegarde : `_backups/avant-passe4-2026-12-13.tgz`. Statut : **À tester**.

## Josefin partout
- Le texte courant utilisait **Nunito Sans** (comme le site) : il passe en **Josefin Sans** (légèrement agrandi pour la lisibilité). Réglage dans le code : `TakoFonts.josefinEverywhere` (`Shared/TakoFonts.swift`) ; Nunito reste embarquée.
- Police par défaut posée aussi sur chaque page et feuille (`takoScreen()`), donc les textes sans police précise (formulaires, sections…) passent en Josefin.
- Éléments UIKit : onglets, sélecteurs segmentés, boutons de barre de navigation (titres déjà faits). `TakoLogsApp.swift`
- Widgets, Live Activity (écran verrouillé + Dynamic Island compacte) et Apple Watch : Josefin par défaut.
- Restent en police système (imposé par iOS) : alertes, menus contextuels, feuilles de partage, clavier. Si Réglages › Apparence › Police n'est pas sur « Site », l'app suit ce choix.

## Session en cours en haut de l'accueil
- Bandeau **épinglé en haut** (reste visible pendant le défilement), au-dessus du logo et de la barre TakoAI : mini-courbe, chrono qui tourne en direct, phase, bouton + (prise dans cette session), bouton pour déplier la carte complète. Un toucher ouvre la session. Il n'est plus répété dans la liste. `Features/Home.swift` (`PinnedLiveSession`)

## Thème Eden
- Nouveau thème fantaisie **Eden** (avec les autres thèmes : Noël, Amour, Néon…) : pop Y2K pailletée, rose bonbon `#ff5fae`, orange cosmique et lilas, fond prune en sombre / rose pâle en clair, paillettes ✦ et petits ♡ qui scintillent.
- Icône **IconEden** : la mascotte TakoLogs avec des oreilles de chat, dégradé rose → orange → lilas, étoiles. Ajoutée au catalogue et à `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`.
- Inspiré de l'univers de Doja Cat sans aucun nom, photo, logo ni parole de l'artiste dans l'app.
- Fichiers : `Core/FantasyThemes.swift`, `Core/Brand.swift`, `Assets.xcassets/IconEden.appiconset`, `PreviewIconEden.imageset`, `project.pbxproj`.

## Tests
Compiler ; vérifier la police sur Accueil, Logs, Réglages, une feuille d'ajout, les widgets, la Live Activity ; lancer une session puis faire défiler l'accueil ; choisir Eden avec « Changer aussi l'icône ».
