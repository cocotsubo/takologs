# Correctif serveur TakoLogs (connexion + synchronisation)

À copier sur le serveur à la place des fichiers existants (garde une copie des anciens).
Basé sur `auth-api.php` et `journal-api.php` de `stable.zip`.

1. `datetime("now")` → `datetime('now')` (3 endroits). Avec un SQLite récent qui refuse les chaînes entre guillemets doubles,
   l'ancienne écriture provoquait une erreur 500 à la connexion et à la vérification de session.
2. `merge_journals` : respecte la liste `deleted` envoyée par l'app iOS. Une session supprimée sur l'iPhone ne revient plus
   à la synchronisation suivante. Sans effet pour le site s'il n'envoie pas cette liste.

Vérifié : `php -l` sans erreur, et test de fusion (suppression + ajout) OK.
