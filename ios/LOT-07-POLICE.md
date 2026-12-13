# TakoLogs iOS — 7e passe (13/12/2026) : compilation + police Josefin

Sauvegarde : `_backups/avant-passe7-2026-12-13.tgz`.

## Erreur de compilation corrigée
- `Reference to member 'frame' cannot be resolved without a contextual type` : `.frame(height:)` posé sur un `if/else`. Entouré d'un `Group` dans `Home.swift` (carte de session) et `ExperienceDetail.swift` (courbe).

## Police Josefin imposée
- `Font.tako(...)` utilise **toujours** Josefin Sans : l'ancien réglage « Police » (Arrondie, Standard, Serif, Mono) ne peut plus remplacer Josefin. `Core/Theme.swift`
- Suppression de `.fontDesign(...)` à la racine, qui pouvait remplacer la police personnalisée par une police système. `Core/GlassKit.swift`
- `UIAppFonts` liste les polices à la racine de l'app **et** dans un dossier `Fonts/` (selon la façon dont Xcode copie le dossier). `Info.plist` de l'app et des widgets.
- **Diagnostic** à la place du sélecteur de police (Réglages, carte Liquid Glass) : une ligne d'exemple en Josefin, une ligne en police système, l'état de chaque fichier (✓ / ✗) et le nombre de fichiers .ttf trouvés dans l'app.

Si le texte n'est toujours pas en Josefin, une capture de ce diagnostic indique la cause :
- ✗ partout et « 0 fichier » → les .ttf ne sont pas copiés dans l'app : dans Xcode, sélectionner `Shared/Fonts/*.ttf` › inspecteur › Target Membership : cocher TakoLogs (et TakoLogsWidgets).
- ✓ partout mais texte en police système → envoyer la capture d'un écran concerné.
