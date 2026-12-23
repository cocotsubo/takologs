# Lot 14 — Version 51.3 : courbes cohérentes, lecture au doigt, logo partout

## Courbes
- `Catalog.amplitude` : conversion d'unités (µg/mg/g/kg) vers l'unité de la fiche ; échelle absolue
  seuil 12 % · léger 30 % · commun 55 % · fort 80 % · lourd 100 % (interpolation logarithmique, max 125 %),
  × poids de classe (`perceivedWeight` : psychédéliques/stimulants/empathogènes/dissociatifs 1,0,
  opioïdes 0,92, cannabinoïdes 0,85, dépresseurs 0,78, médicaments 0,65, nootropiques 0,45).
  Bug corrigé : 10 « mg » de cannabis comparés à une fiche en g comptaient 20× la dose lourde.
  `doseLevel` et `isHeavy` utilisent aussi la conversion.
- `CurveMath.normalize` ne gonfle plus les amplitudes (réduit seulement au-delà du plafond).
- `CurveMath.combined` : union 1 − Π(1 − aᵢ·Iᵢ) au lieu d'une somme coupée à 1 (plus de plateau plat).
- `CurveMath.phaseProgress` : progression dans la phase.

## Lecture de la courbe (`Features/CurveInsight.swift`)
- Repères Montée / Pic xx % / Descente sur la courbe d'une session (ExperienceDetail).
- Appui long + glisser : heure, intensité %, stade global, stade de chaque prise (Montée x %, Pic 100 %,
  Descente x %), BPM le plus proche (±12 min) des données Santé/saisies.
- DEBUG : `-tlScrub 0.65` pour capturer la lecture au doigt.

## Logo
- `tools/render_logo.swift` : 18 icônes « pieuvre » redessinées avec la courbe (même ambiance), plus l'icône watchOS.
  Usage : `swift tools/render_logo.swift TakoLogs/Assets.xcassets IconX,IconY[,Watch] TakoLogsWatch/Assets.xcassets`.
- `LogoGlyph` (widgets/montre) redessiné ; `TakoBellShape` + `TakoLogoGlyph` déplacés dans `Shared/SharedUI.swift`.
- Boutons Ajouter de l'accueil, accessoire flottant, widget circulaire, widgets/Live Activity/Dynamic Island/montre
  sans emoji : logo courbe au lieu de « + » / 🐙.
- Sauvegardes : `_backups/v51.3/`.
