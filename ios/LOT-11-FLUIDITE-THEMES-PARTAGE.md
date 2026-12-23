# TakoLogs iOS — 11e passe (14/12/2026) : fluidité, thèmes, partage

Version 51.0 (51). Sauvegarde avant la passe : `_backups/avant-themes-social-perf-20261213-2331`. Statut : **à tester sur iPhone 12**.

## Fluidité
- Le bouton Run d'Xcode compile maintenant en **Release** (avant : Debug, beaucoup plus lent). Pour déboguer : Product > Scheme > Edit Scheme > Run > Debug.
- Journal : lignes précalculées et mises en cache, recherche, encodage, écriture et sauvegarde hors du fil d'affichage.
- Particules des thèmes animées par le système (`Core/ThemeEffects.swift`), donc possibles sur iPhone 12.
- Sur les iPhone modestes, les longues listes utilisent un verre dessiné plus simple.

## Thèmes
- GTA VI, Gold, Breaking Bad, Matrix : couleurs, décor, particules et icône. Dessins originaux, aucun logo officiel.
- GTA VI, Breaking Bad et Matrix sont des marques : prévoir d'autres noms pour une publication sur l'App Store.

## Communauté (Plus > Communauté et partage)
- Session partagée : code, lien `takologs://join?code=`, QR code, membres, courbe par membre, messages, actualisation toutes les 10 s.
- Envoyé : titre, pseudo, substance, voie, heure ; dose seulement si activée. Jamais depuis le journal leurre.
- Récits publics : lire, publier avec confirmation, supprimer, masquer.
- Compte du site (`/beta/auth-api.php`) et API existante (`/cms-api/shared/*`, `/cms-api/stories`). Aucun changement côté serveur.

## Corrigé
- Le journal leurre remplaçait la vraie sauvegarde automatique.

## À savoir côté serveur
- La connexion de Plus > Compte (synchro du journal) envoie un mot de passe là où `/auth-api.php` attend une clé dérivée : elle échoue.
- `workers/takologs-cms` : `PUT` et `DELETE /admin/posts/:id` sans contrôle administrateur : corrigé dans le code le 14/12/2026, **pas encore déployé**.
- `/shared/get` : tout compte connecté qui a le code peut lire la session sans l'avoir rejointe.
