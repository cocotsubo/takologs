# TakoLogs iOS — Lot 01 : stabilisation (13/12/2026)

Suivi : « TakoLogs — Product & Development Hub » (Notion), chantier 01.
Sauvegarde du code avant modifications : `_backups/avant-lot01-2026-12-13.tgz`.
Statut de toutes les corrections : **À tester** (pas de compilation possible depuis l'environnement de Claude ; à valider dans Xcode et sur iPhone).

## Corrections

| Bug (Notion) | Cause trouvée | Correctif | Fichiers |
|---|---|---|---|
| Crash en touchant une notification | Délégué en variantes `async` (appelées hors du fil principal) sur un objet `@MainActor` ; délégué installé tard (après le lancement) | Nouveau délégué `TakoNotificationDelegate`, variantes à completion handler, installé dans `TakoLogsApp.init()` | `Core/NotificationRouter.swift` (nouveau), `Core/Notifications.swift`, `TakoLogsApp.swift` |
| Liens profonds / bonne page | Le toucher d'une notification n'ouvrait aucune page | Chaque type de notification ouvre sa page : pharmacie, tolérance, astuces, session, session précise (point de suivi), Logs. Lien mis en attente si l'app démarre à froid | `NotificationRouter.swift`, `Shared/TakoIntents.swift`, `TakoLogsApp.swift` (`experience`, `logs`) |
| Boutons de l'écran verrouillé / Centre de contrôle sans effet | Les intents renvoyaient `OpenURLIntent` avec un schéma `takologs://`, ignoré depuis l'extension | `openAppWhenRun = true` : l'intent s'exécute dans l'app et passe par le même routeur | `Shared/TakoIntents.swift` |
| « Pas top » (point de suivi) n'ouvrait pas Astuces à froid | Notification interne envoyée avant que l'interface écoute | Passe par le lien en attente | `Core/CareScheduler.swift` |
| Pharmacie : scan qui ne fait rien | 1) Le scanner restait « indisponible » car l'accès à l'appareil photo n'était jamais demandé. 2) La fiche s'ouvrait pendant que la feuille du scanner était encore affichée (SwiftUI refuse deux feuilles) | Demande d'accès + écran « Ouvrir les Réglages » si refusé ; résultat du scan appliqué à la fermeture du scanner | `Features/PharmacyViews.swift`, `Info.plist` (texte d'autorisation) |
| Liquid Glass disparu après la mise à jour | Le mode compatibilité « Auto » remplaçait le verre par un matériau mat sur les iPhone 4 Go (ex. iPhone 13) et figeait le mode Économie d'énergie au lancement | En Auto, le Liquid Glass reste ; seules les animations sont allégées. Le verre mat n'est utilisé que si l'utilisateur force « Activé » | `Core/AppSettings.swift`, `Core/GlassKit.swift`, `Features/AdvancedSettings.swift` |
| Thème réinitialisé après une mise à jour | Décodage strict : un nouveau réglage ajouté faisait échouer la lecture du thème | Fusion avec les valeurs par défaut (comme les réglages avancés) | `Core/Theme.swift` |
| Titre / logo pas en Josefin | Widgets et Live Activity sans `UIAppFonts` ; si une graisse manquait, retour direct à la police système | `UIAppFonts` ajouté à l'extension ; repli sur une autre graisse Josefin/Nunito avant la police système | `TakoLogsWidgets/Info.plist`, `Shared/TakoFonts.swift` |
| Personnalisation des substances absente de Logs | Logs, détail de session et accueil affichaient le nom brut ; la couleur mémorisée dans la prise au moment de l'ajout passait avant la couleur personnalisée actuelle | Source de vérité unique dans `UserPrefs` (`displayName`, `emoji(for:name:)`, `color(for:substance:)`) utilisée par Logs, frise, détail, partage, accueil, Live Activity | `Core/UserPrefs.swift`, `Features/Logs.swift`, `Features/ExperienceDetail.swift`, `Features/Home.swift`, `Core/LiveActivityManager.swift` |

Aucune fonctionnalité supprimée ; aucune donnée migrée ou effacée.

## Tests à faire dans Xcode (critère de sortie du lot 01)
1. Compiler les 3 cibles (TakoLogs, TakoLogsWidgets, TakoLogsWatch).
2. Notifications : toucher une notification app **ouverte**, **en arrière-plan**, **fermée** (forcer la fermeture) → pas de crash, bonne page ouverte. Boutons « ✓ Pris », « Dans 15 min », « Pas top » depuis l'écran verrouillé.
3. Centre de contrôle et widget : « Ajouter une prise », « Session en cours », « Demander à Tako » → l'app s'ouvre sur la bonne page.
4. Pharmacie : premier scan (alerte d'autorisation), refus puis réautorisation, scan d'une boîte connue (+1 boîte) et inconnue (fiche pré-remplie), enregistrer, modifier, supprimer, fermer/rouvrir l'app.
5. Liquid Glass : Réglages › Performances en Auto sur un iPhone 4 Go et en Économie d'énergie → le verre reste.
6. Changer le nom, l'emoji et la couleur d'une substance → vérifier Logs, frise, détail de session, accueil, Live Activity, puis redémarrer l'app.
7. Titre et logo en Josefin dans l'app, les widgets et la Live Activity.

## Non traité dans ce lot (à reproduire sur appareil)
- Lignes mal cadrées avec certains thèmes : demande une capture du problème.
- Connexion / synchronisation : le code iOS correspond à l'API du site. Point à vérifier côté serveur : `auth-api.php` et `journal-api.php` écrivent `datetime("now")` avec des guillemets doubles ; sur un SQLite compilé sans « double-quoted strings », la connexion échoue (erreur 500). Remplacer par `datetime('now')`. Vérifier aussi que le format du journal web se décode dans `JournalDB` (sinon la fusion iOS ↔ site est ignorée sans message).
- Prise « ✓ Pris » depuis l'écran verrouillé avec « Noter aussi dans le journal » : le stock baisse, mais la prise n'est pas ajoutée au journal si l'app était fermée.
