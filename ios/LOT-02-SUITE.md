# TakoLogs iOS — Suite des lots (13/12/2026, 2e passe)

Sauvegarde avant cette passe : `_backups/avant-lot02-03-2026-12-13.tgz`.
Statut : **À tester** (non compilé ici ; à valider dans Xcode et sur iPhone).

## Lot 01 — fin
- **« ✓ Pris » depuis l'écran verrouillé, app fermée** : la prise est mise en attente puis ajoutée au journal au prochain lancement. `Core/Pharmacy.swift`

## Lot 02 — navigation
- **Barre au-dessus des onglets** repensée : le texte « Ajouter une substance à une session » devient un bouton rond **+** ; sans session, le logo TakoLogs s'affiche ; pendant une session, mini-courbe + temps écoulé + heure de fin, et un toucher ouvre directement la session (avant : seulement l'onglet Logs). Le + ajoute la prise à la session en cours. `TakoLogsApp.swift` (`QuickAccessory`)

## Lot 03 — Logs et sessions
- **Créer une session** directement dans Logs (bouton « Nouvelle session »), puis ouverture de la session.
- **Favoris** : étoile dans la session, appui long dans la liste, filtre « Favoris ».
- **Recherche** élargie : titre, notes, notes horodatées, lieu, substances (nom saisi et surnom), notes des prises.
- **Filtres** : date (7 j, 30 j, 3 mois, 12 mois), substance, durée (> 2 h, 6 h, 12 h), bouton pour tout effacer.
- **Courbe de chaque session** dans la liste, avec durée.
- **Dose cumulée par substance** sous chaque session et dans le détail (« somme des doses saisies, pas une quantité dans le corps »).
- **Lieu** et **ventre vide / plein** par session (texte expliquant que les courbes n'en tiennent pas compte).
- **Intervalle depuis la prise précédente** et **estimation montée / pic / fin** par prise, seulement si la fiche a des durées documentées.
- **Bloc session en cours de l'accueil** : temps écoulé mis à jour chaque minute, bouton + (prise dans cette session) et bouton note.
- Nouveaux champs `favorite`, `location`, `stomach` dans `Experience` : lecture tolérante, anciennes données intactes, champs vides non écrits.
- Fichiers : `Core/Models.swift`, `Core/SessionSummary.swift` (nouveau), `Features/Logs.swift`, `Features/ExperienceDetail.swift`, `Features/Home.swift`, `TakoLogsApp.swift`

## Lot 04 — notes
- **Heure exacte d'une note** au moment de l'ajout.
- **Modifier une note** (texte et heure) : toucher ou appui long ; suppression depuis le menu.

## Lot 05 — courbes
- **Courbe à la couleur de la substance** quand la session n'en contient qu'une ; réglage pour désactiver (réglages avancés, carte « Courbe de session »).

## Lot 06 — « Faire un point »
- Bouton dans chaque session : corps, moral, confort (sélecteurs animés), effets indésirables, commentaire ; enregistré comme note horodatée.
- Signes graves (douleur à la poitrine, difficulté à respirer, convulsions, coup de chaleur, difficile à réveiller) → encadré rouge avec appel direct du **15** et du **112**. `Features/CheckIn.swift` (nouveau)

## Lot 11 — accueil et iOS
- **Actions rapides de l'icône** (appui long) : Ajouter une substance, Créer une session, Session en cours, Note de session, Statistiques. iOS en affiche au plus 4 : la 5e peut être masquée. `Core/QuickActions.swift` (nouveau), `Info.plist`, `TakoLogsApp.swift`
- **Réseaux sociaux** Instagram, X, TikTok dans la carte Crédits. Adresses reprises de Notion, **à vérifier avant publication** ; boutons texte, sans logos officiels (à ajouter en images si tu as les droits). `Core/Brand.swift`

## Tests à faire
1. Compiler les 3 cibles.
2. Logs : créer une session vide, l'ouvrir, ajouter une prise ; favoris ; chaque filtre ; recherche par note, lieu, surnom.
3. Ouvrir une ancienne sauvegarde / synchronisation : aucune session perdue.
4. Barre du bas avec et sans session ; bouton +.
5. Faire un point, cocher un signe grave → encadré 15 / 112.
6. Appui long sur l'icône : chaque action, app fermée puis ouverte.

## Pas encore fait
Lot 02 (sélecteurs dédiés, champs de dosage, animations de défilement), photos / audio / fichiers dans les notes, statistiques par fiche, rappels de médicaments dédiés (la Pharmacie a déjà des rappels), TakoAI étendu, social, laboratoires, sevrage, animation de lancement.
