# TakoLogs iOS — 6e passe (13/12/2026) : synchro, TakoAI, rappels, accueil

Sauvegarde : `_backups/avant-passe5-2026-12-13.tgz` (+ passes précédentes). Statut : **À tester**.

## Lot 01 — connexion et synchronisation
**App iOS** (`Core/Models.swift`, `Core/JournalStore.swift`, `Core/Network.swift`) :
- **Sessions supprimées qui revenaient** : le journal garde la liste des sessions supprimées (`deleted`) et l'envoie au serveur ; une fusion ne les recrée plus.
- **Modifications hors ligne écrasées** : chaque session porte une date de modification ; à la synchro, la version la plus récente gagne, et une session modifiée sur l'iPhone depuis la dernière synchro n'est plus remplacée par l'ancienne copie du serveur.
- Les identifiants numériques (anciens exports) sont acceptés au lieu de créer des doublons.

**Serveur** (`server-patch/`, à mettre en ligne toi-même, voir `LISEZ-MOI.md`) :
- `datetime("now")` → `datetime('now')` (connexion en erreur 500 sur un SQLite récent).
- La fusion du journal respecte la liste `deleted`.
- Vérifié ici : `php -l` sans erreur et test de fusion OK.

## Lot 07 — TakoAI agit dans l'app (sur l'iPhone, sans envoyer de données)
- « nouvelle session » → crée et ouvre une session.
- « note : j'ai un peu chaud » → note horodatée dans la session en cours (ou la plus récente).
- « rappelle-moi dans 30 min de boire de l'eau » → notification locale.
- « cherche Berlin » / « retrouve MDMA » → recherche titres, notes, lieux, substances ; ouvre la plus récente.
- « ouvre les stats », « rapport », « ouvre la pharmacie / le sevrage / les réglages / la tolérance ».
- « mets le thème Eden » ajouté aux thèmes reconnus.
- **Suppressions refusées** : l'assistant explique comment supprimer soi-même (confirmation manuelle).
- **Journal des actions de TakoAI** (bouton en haut à gauche du chat) : tout ce que l'assistant a modifié, avec la date ; effaçable.
- `Features/TakoAIActions.swift` (nouveau), `Features/Chat.swift`

## Lot 06 — notifications et médicaments
- **Rappel d'écrire une note** pendant une session (désactivé par défaut ; 30 min / 1 h / 1 h 30 / 2 h).
- **« Faire un point ? »** au début du pic estimé de la dernière prise (désactivable).
- Les deux s'activent dans Réglages des notifications ; toucher la notification ouvre la session.
- **Historique des prises** de chaque médicament (fiche du médicament), avec « Annuler » par balayage (le stock est rendu).
- `Core/Notifications.swift`, `Features/Account.swift`, `Core/Pharmacy.swift`, `Features/PharmacyViews.swift`, `Resources/i18n_fr.json`, `i18n_en.json`

## Lots 09 / 11 — accueil
- Bloc **Récits d'expériences** (3 plus récents, source et année affichées, « Tout voir »).
- Bloc **Analyser un produit, parler à quelqu'un** : recherche des CAARUD / CSAPA proches dans Plans, avec la consigne de vérifier leurs services (TakoLogs n'affirme pas qu'ils analysent les produits).

## Toujours pas fait (besoin d'un serveur, de données ou de ta décision)
Partage social de session, TakoAI lisant tout le journal côté serveur, base d'interactions sourcée et datée, résultats de labos en direct, lignes mal cadrées de certains thèmes (envoie une capture).
