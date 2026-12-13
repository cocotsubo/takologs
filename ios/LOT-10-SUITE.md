# TakoLogs iOS — 10e passe (13/12/2026) : substances personnalisées

Sauvegarde : `_backups/avant-passe10-2026-12-13.tgz`. Statut : **À tester**.

## Substances personnalisées (comme PsychonautWiki Journal)
- Onglet **Substances** : bouton **« Créer une substance personnalisée »** (reprend le texte de la recherche comme nom) et filtre **« 🧪 Perso »**.
- Formulaire : nom, autres noms, emoji, couleur, famille, description ; dosage facultatif (voie, unité, seuil / léger / commun / fort / lourd) ; durées (montée, début du pic, durée totale) avec **aperçu de la courbe** ; précautions.
- La substance devient une vraie fiche : recherche, ajout de prise, échelle de doses, courbes, Live Activity, statistiques, TakoAI (« ajoute 20 mg de … »). Elle passe avant une fiche du site portant le même nom (avertissement affiché).
- Fiche d'une substance perso : bouton de modification à la place du pinceau ; suppression avec confirmation (les prises déjà notées restent).
- **Import / export PsychonautWiki Journal** : les `customSubstances` sont importées (nom, unité, description) et exportées.
- Avertissement : les valeurs sont celles de l'utilisateur, TakoLogs ne les vérifie pas.
- `Features/CustomSubstances.swift` (nouveau), `Core/Catalog.swift`, `Features/Substances.swift`, `Core/Exporters.swift`, `Core/JournalStore.swift`.

## Lot 05 — tolérance
- Texte sur les limites du suivi de tolérance (repères généraux, jamais une incitation à augmenter la dose).

## État des tâches Notion non réalisables ici
| Tâche | Pourquoi | Ce qu'il faut |
|---|---|---|
| Lignes mal cadrées avec certains thèmes | Non reproduit sans appareil | Capture de l'écran et nom du thème |
| Partage de session en direct, contacts, invitations (lot 08) | Demande un serveur temps réel et des comptes | Choisir l'hébergement (ex. ton serveur PHP + WebSocket, ou CloudKit) |
| Alertes quand un résultat de labo est publié (lot 09) | Demande un flux de données à jour | Source choisie (SINTES, Druglab…) et droit de réutilisation |
| Base d'interactions dangereuses sourcée et datée (lot 10) | Doit venir d'une source médicale vérifiée | Source choisie (ex. tableau TripSit) et licence |
| Indicateurs de charge des récepteurs (lot 05) | Notion : seulement avec un modèle scientifique validé | Non fait volontairement |
| Action rapide « Ajouter un son » (lot 11) | iOS n'affiche que 4 actions rapides et 5 sont déjà prévues | Choisir laquelle remplacer |
