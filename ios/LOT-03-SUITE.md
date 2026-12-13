# TakoLogs iOS — 3e passe (13/12/2026)

Sauvegarde avant cette passe : `_backups/avant-passe3-2026-12-13.tgz`. Statut : **À tester** (non compilé ici).

## Lot 02 — design system
- **Champs de saisie TakoLogs** (`.takoField()`) : remplacent tous les champs noirs `.roundedBorder` (alcoolémie, pureté, compte, BPM, notes…), contour couleur du thème au focus. `Core/TakoFields.swift`
- **Sélecteur − / + animé** (`TakoValueField`) avec unité, utilisé dans le calculateur d'alcoolémie.
- **Fondu au défilement** (`.takoScrollFade()`) sur la liste des sessions ; coupé si « Réduire les animations ».

## Lot 04 — notes et fiches
- **Photo, note vocale, fichier** dans les notes de session (ajout, aperçu iOS, suppression ; supprimés aussi avec la note ou la session). Fichiers gardés sur l'iPhone dans `NoteMedia` (non synchronisés, non inclus dans la sauvegarde JSON). Autorisation micro ajoutée à `Info.plist`. `Features/NoteAttachments.swift`, `Core/Models.swift` (`NoteAttachment`)
- **Mes statistiques** dans chaque fiche substance : sessions, prises, dose moyenne (si une seule unité), première et dernière fois, prises par mois sur 6 mois, dernières sessions cliquables. `Features/SubstanceStats.swift`
- **Animation thématique** autour du badge : éclairs (stimulants), Zzz (dépresseurs, opioïdes), spirale (psychédéliques), flocon (dissociatifs), cœur (empathogènes)… sobre, désactivable.

## Lot 10 — Sevrage et objectifs (Plus › Santé)
- Objectifs **arrêt / pause / réduction** par substance, avec date de début, échéance et raison personnelle.
- **Jours sans** calculés à partir du journal et des notes, progression, ou jours de consommation sur 7 pour une réduction.
- **Journal quotidien** : envie 0–10, humeur, « j'en ai pris » (message sans jugement), notes ; courbe des envies.
- Avertissement : sevrage d'alcool, benzodiazépines, GHB/GBL ou opioïdes = avis médical.
- Lignes d'écoute vérifiées sur sante.fr et santepubliquefrance.fr (13/12/2026) : Drogues Info Service 0 800 23 13 13, Alcool Info Service 0 980 980 930, Écoute Cannabis 0 980 980 940, Tabac Info Service 39 89 ; urgences 15 / 112. `Features/Sevrage.swift`

## Lot 12 — lancement
- **Animation « Curve »** après l'écran de lancement iOS : la courbe se dessine, le logo apparaît, fondu (≈ 1,6 s), une fois par lancement ; désactivée si animations coupées, mode allégé ou « Réduire les animations ». `Features/LaunchIntro.swift`

## Exports
- **Rapport pour un médecin** (Logs › Statistiques) : PDF A4 avec période, substances (prises, jours, total noté, dernière prise), traitements de Ma pharmacie en option, prénom en option. Aperçu avant création, partage uniquement par l'utilisateur ; mention « données saisies / calculs / rien de mesuré ». `Features/DoctorReport.swift`

## Tests à faire
Compiler ; note avec photo + vocal + fichier puis suppression ; fiche d'une substance déjà prise ; objectif de sevrage + 3 jours de notes ; intro au lancement (et absente avec « Réduire les animations ») ; rapport PDF sur 30 j et 1 an ; champs en mode sombre.

## Limites connues
- Dans « Modifier la note », supprimer une pièce jointe l'efface tout de suite, même si on annule.
- Le rapport tient sur une page (22 substances max).
