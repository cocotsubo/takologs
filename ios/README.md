# TakoLogs iOS — 60.0

## 17e passe — version 60.0
Voir `LOT-17-V60-TAKOAPP.md` : TakoApp (messages vocaux, partage de session, fonds d’écran, appels chiffrés, Salon, raccourcis contacts), molécules 3D animées sur les fiches, articles en blocs, nouveaux thèmes, prise sur un intervalle de temps.

## 15e passe — version 51.4
Voir `LOT-15-V51.4-SITE-ADMIN-DEMO.md` : coupure noire du thème Skeuomorphisme, connexion réparée, couleur d’accent libre, affichage personnalisé, mode démo, contact, newsletter, console admin du propriétaire.

## 13e passe — version 51.2.1
Voir `LOT-13-PLUS-TAKODAY-TAKOCLOUD.md` : onglet Plus repensé (Compte, Mon TakoLogs, Réglages, Fonctions), 9 thèmes, Local / TakoCloud, gestionnaire TakoCloud, TakoDay en stories, boissons alcoolisées, graphiques des dommages, fiches animées. **À déployer : `server-patch/files-api.php`.**

## 12e passe — version 51.2
Voir `LOT-12-COURBES-CAMEL-INTRO.md` : courbes alignées sur PsychonautWiki Journal / Piru, thème Camel par défaut et logo officiel, écran de chargement animé.

## Correctif 51.1
Inscription : l’app annonçait 6 caractères pour le mot de passe alors que le serveur en exige 8. Textes corrigés, bouton pour afficher le mot de passe, nombre de caractères restants.

App SwiftUI native (iOS 26, Liquid Glass) + widgets + Live Activity + Apple Watch.

## Lot 01 — stabilisation (13/12/2026)
Voir `LOT-01-STABILISATION.md` : crash des notifications, liens profonds, boutons écran verrouillé / Centre de contrôle, scan Pharmacie, Liquid Glass, thème après mise à jour, Josefin, personnalisation des substances.

## 11e passe — version 51.0
Voir `LOT-11-FLUIDITE-THEMES-PARTAGE.md` : journal allégé pour les longues listes, thèmes GTA VI / Gold / Breaking Bad / Matrix, session partagée et récits publics.

## 10e passe
Voir `LOT-10-SUITE.md` : substances personnalisées (création, modification, import/export PW Journal) et état des tâches bloquées.

## 9e passe — version 50.0
Voir `LOT-09-V50.md` : Live Activity aux couleurs des substances, changelog 49.x → 50.0 sur l'accueil, molécules qui tournent en fond.

## 7e et 8e passes
Voir `LOT-07-POLICE.md` (compilation, Josefin imposée, diagnostic) et `LOT-08-SUITE.md` (récits par substance, compte rendu de session, accueil personnalisable, légende des courbes).

## 6e passe
Voir `LOT-06-SUITE.md` : synchronisation (suppressions, modifications hors ligne) + correctif serveur, TakoAI qui agit (session, note, rappel, recherche) avec journal des actions, rappels de note / point, historique des médicaments, blocs d'accueil.

## 5e passe
Voir `LOT-05-SUITE.md` : vitesse, Josefin, bande sombre, onglet Plus avec la mascotte, courbes à la couleur des substances.

## 4e passe
Voir `LOT-04-SUITE.md` : Josefin partout, session en cours épinglée en haut de l'accueil, thème Eden.

## 3e passe
Voir `LOT-03-SUITE.md` : champs et sélecteurs TakoLogs, pièces jointes des notes, statistiques par fiche, Sevrage, animation de lancement, rapport médecin.

## Suite (2e passe)
Voir `LOT-02-SUITE.md` : barre + / session, Logs (nouvelle session, favoris, filtres, courbes, cumuls, lieu), notes horodatées modifiables, « Faire un point », actions rapides de l'icône, réseaux sociaux.

## Nouveautés v2
- **Premier démarrage** : prénom, poids/taille/sexe/âge, tolérance par famille, traitements, thème + icône, notifications, Santé, compte (ou pas), sauvegarde iCloud Drive, import PsychonautWiki Journal / Piru.
- **« Bonjour Laurent »** partout (accueil, Tako, widgets, montre).
- **Accueil** : logo complet aux couleurs du thème, barre TakoAI, actions rapides, alertes, blog avec photos, outils, actus, crédits + GitHub.
- **Musique de session** (Apple Music via recherche iTunes, liens YouTube / Spotify / Apple Music, fichiers audio) : la courbe danse pendant la lecture, dans l'app et dans la Live Activity (bouton ▶︎).
- **Live Activity** plus aérée, fréquence cardiaque Santé, bouton lecture.
- **Widgets** : Session (petit / moyen), Tolérance (moyen / grand), écran verrouillé (cercle, rectangle, ligne), **Centre de contrôle** (Ajouter une prise, Session en cours, Demander à Tako).
- **Apple Watch** : session en cours + courbe, ajout rapide (dernière dose), tolérance.
- **Partage** story 1080×1920 ou PDF, pour une session ou une fiche substance.
- **IA** : connaît ton profil, ta session, les fiches citées et les interactions ; commandes « ajoute 100 mg de… », « mets l'app en violet », « ouvre la fiche LSD », « où j'en suis ».
- **Polices du site** (Josefin Sans / Nunito Sans), 7 icônes au choix, couleur/emoji par substance.
- **Exports** : TakoLogs, PsychonautWiki Journal, Piru, CSV.

## Installation
1. Ouvrir `TakoLogs.xcodeproj` (Xcode 26+).
2. Pour les 3 cibles (TakoLogs, TakoLogsWidgets, TakoLogsWatch) › Signing & Capabilities : vérifier la Team.
3. Lancer la cible **TakoLogs** sur l'iPhone.

## Capacités utilisées
- **App Groups** `group.com.takohelp.takologs` (app + widgets) : données des widgets.
- **HealthKit** (app) : fréquence cardiaque.
- Si la signature refuse une capacité (compte développeur gratuit), retirer la ligne correspondante dans `TakoLogs/TakoLogs.entitlements` ou `TakoLogsWidgets/TakoLogsWidgets.entitlements`.
- La sauvegarde iCloud passe par un dossier iCloud Drive choisi par l'utilisateur : pas besoin de la capacité iCloud.

## Limites
- Apple Music en entier : flux protégé, la courbe danse sur un rythme simulé. Les extraits 30 s et les fichiers audio suivent le vrai son.
- La Live Activity se met à jour quand l'app tourne (au premier plan, ou en arrière-plan pendant la lecture audio).
