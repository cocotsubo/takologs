# TakoLogs iOS — 8e passe (13/12/2026)

Sauvegarde : `_backups/avant-passe8-2026-12-13.tgz`. Statut : **À tester**.

## Lot 09 — expériences
- **Récits par substance** dans chaque fiche (5 plus récents sur 100 récits intégrés, Erowid / Psychoactif) : titre, source, année, auteur, texte dépliable, lien source, rappel « le vécu d'un autre ne prédit pas le tien ». `Features/SubstanceStats.swift` (`SubstanceReportsCard`)
- **Compte rendu structuré** d'une session (bouton dans la session) : intention, lieu et entourage, montée, pic, descente, lendemain, moments difficiles, ce que je referais. Gardé dans la session (champ `report`, synchronisé), inclus dans la recherche des Logs, **partage en texte** seulement si tu le décides (avec rappel d'anonymiser). `Features/ExperienceReport.swift`, `Core/Models.swift`

## Lot 11 — accueil personnalisable
- Bouton **« Personnaliser l'accueil »** en bas de l'accueil : afficher / masquer chaque bloc (actions rapides, récits, CAARUD, pharmacie, stats, alertes, blog, outils, actus, crédits). La session en cours reste toujours en haut. `Features/Home.swift` (`HomeLayout`)

## Lot 05 — courbes
- Dans le détail d'une session : **légende des couleurs** (une pastille par substance) et texte sur les **limites du modèle** (estimation théorique, pas une mesure du corps).
