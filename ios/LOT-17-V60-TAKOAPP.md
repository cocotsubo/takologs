# Lot 17 — TakoLogs 60.0 (build 64)

TakoApp passe un cap : messages vocaux, partage de session, appels chiffrés, Salon, fonds d'écran, molécules animées et nouveaux thèmes.

## TakoApp
- **Messages vocaux** (2 min max) : forme d'onde, lecture 1×, 1,5× ou 2×. Fichiers : `Features/TakoApp60.swift` (`ChatVoiceRecorder`, `VoicePlayer`, `VoiceBubbleContent`).
- **Partage de session** depuis la conversation ou depuis la session, avec contacts suggérés (`SharedSessionCard`, `TakoAppSendSessionSheet`). Les doses sont facultatives.
- **Fonds d'écran de conversation** : motifs, dégradés, couleurs unies ou photo perso, par discussion ou pour toutes (`ChatWallpapers`).
- **En-tête des conversations** en bulles Liquid Glass (contact, appel vidéo, appel vocal, menu).
- **Appels vocaux et vidéo chiffrés** (`Core/Calls.swift`) : WebRTC en pair à pair dans un `WKWebView`, DTLS-SRTP, signalisation chiffrée de bout en bout via la messagerie, code de 4 emojis à comparer. Pas de relais TURN : certains réseaux peuvent bloquer l'appel, l'app doit rester ouverte, et l'autre personne voit l'adresse IP.
- **Salon** (`Features/Salon.swift`) : fil public de photos, textes, sessions, temps forts et trophées, avec signalement et modération.
- **Alertes de session suivie** : une cloche sur une session partagée notifie chaque prise ajoutée (`Core/TakoApp60Core.swift`, `SessionWatch`).
- **Raccourcis contacts** : bloc d'accueil, appui long sur l'icône (2 contacts) et widget `ContactsWidget` (`Shared/ContactsShare.swift`).

## Encyclopédie
- **Molécule 3D animée** en haut à droite des fiches (`Features/MoleculeView3D.swift`). Structures issues de PubChem (domaine public), 894 substances sur 1391 ; sans donnée, aucune molécule n'est affichée. Données : `Resources/molecules3d.json`.
- Courbes propres à chaque substance (durées par voie), médicaments ajoutés.
- **Articles en blocs** (`Features/ArticleBlocks.swift`) : introduction, sections numérotées, listes et citations plus lisibles, aussi pour les articles HTML du blog.

## Thèmes
Léopard, Encyclopédie, Archives, Futuriste et Rétro 1 bit. Chaque thème fantaisie s'obtient par achat intégré ou se débloque avec des trophées.

## Journal
Saisie rapide (dernière prise, substances fréquentes), prise sur un intervalle de temps (21 h → 21 h 30), café par marque et par mg de caféine, formes de THC.

## Introduction
`AppTour.version = 4`, 12 étapes qui présentent les nouveautés de la 60.0 ; entrée « 60.0 » ajoutée à `Resources/changelog.json`.

## Serveur
Côté Worker `takologs-cms`, ajouts uniquement : types de messages voix / session / appel, sonnerie (`/social/ring`), points d'accès du Salon, suivi des sessions partagées.

## Limites connues
- Appels sans relais TURN (voir plus haut).
- Interface de conversation, appels, Salon et widget de contacts compilés (iPhone, simulateur, Mac Catalyst) mais pas encore éprouvés avec de nombreux comptes réels.
