# Lot 13 – Version 51.2.1 (build 54)

Sauvegarde de l'état précédent : `_backups/avant-51.2.1-20261217`.

## Onglet Plus (`Features/MoreHub.swift`)
- Icône d'onglet `TabLogo` régénérée avec la cloche du logo (`tools/render_logo.swift`).
- **Compte** (gros bloc, `AccountHubView`) : photo, 14 avatars au logo rendus avec `ImageRenderer`, prénom, profil corps/tolérances, choix **Local / TakoCloud**, connexion, synchro, mot de passe, déconnexion, lien TakoCloud.
- **Mon TakoLogs** : `SettingsView(part: .customize)` (thèmes, icône, verre, fond, couleurs et emojis, fiches animées, clignotement).
- **Réglages** : `SettingsView(part: .settings)` (confidentialité, notifications urgentes, réglages avancés, langue, Live Activity, Santé, données, sauvegardes, serveur).
- **Fonctions** : tuiles-raccourcis avec une phrase d'explication par outil.
- **Espace développeur** (`Features/Developer.swift`) : apparaît quand on écrit le code à TakoAI. Le code n'est pas dans l'app en clair (empreinte SHA-256), n'est ni affiché dans le chat ni envoyé au serveur. Ce n'est pas une sécurité : l'espace ne contient que du diagnostic.

## Thèmes (`Core/FantasyThemes.swift`, `ThemeEffects.swift`, `GlassKit.swift`)
Fiertés, Minimal (surface plate, contrasté), Astronaute, LSD, Neige, Weed, Cyberpunk, Hermès (surface cuir + surpiqûres), Skéomorphisme (surface iOS 6, rayures). 9 icônes alternatives générées.
Skéomorphisme complet (`Core/Skeuo.swift`) : barre d'onglets Liquid Glass masquée et remplacée par une barre noire brillante façon iOS 6 (icône active bleue lumineuse), barre de navigation bleu-gris, interrupteurs « OUI / NON » bombés, contrôles segmentés en relief (UIAppearance), police Helvetica Neue partout.
Limites : le bouton retour reste le rond Liquid Glass du système, et les séparateurs entre segments ne s'affichent pas sur iOS 26. **« Hermès » est une marque déposée : renommer (ex. « Sellier ») avant l'App Store.**

## Confidentialité et notifications
- `AppSettings.storageMode` (`local` par défaut ; migré en `cloud` si un compte était connecté). La synchro auto ne tourne qu'en mode cloud.
- Notifications urgentes : niveau *time-sensitive* pour mélange, labo, redose, trip-sitter, conduite. **L'entitlement `com.apple.developer.usernotifications.time-sensitive` a été retiré** : une équipe personnelle (gratuite) ne peut pas le signer. Sans lui, iOS livre ces alertes en niveau normal. Avec un compte Apple Developer payant, l'ajouter via Signing & Capabilities → + Capability → Time Sensitive Notifications. Les alertes critiques demanderaient une autorisation Apple.

## TakoCloud (`Features/TakoCloud.swift`, `server-patch/files-api.php`)
Gestionnaire façon iCloud Drive dans une fenêtre macOS (décor Golden Gate). Local : `Application Support/TakoCloud`. Cloud : **déployer `server-patch/files-api.php` à côté de `db.php`** (25 Mo/fichier, quota 200 Mo, dossier `data/takocloud/` protégé). Testé en PHP avec un `db.php` factice. Nécessite que la connexion au compte fonctionne côté serveur (voir lot 11).

## TakoDay (`Features/TakoDay.swift`)
Bulles en haut du Journal + page dans Plus. Stories animées par période : chiffres, podium, rythme horaire, pauses, conseils (redoses < 4 h, prises de nuit). Tap droite/gauche, appui long = pause, glisser vers le bas = fermer. Tout est calculé sur l'appareil.

## Alcool (`Features/AlcoholDrinks.swift`)
Carte « Ta boisson » quand la substance est Alcool : 27 boissons et cocktails, formats, quantité, degré. Dose = verres standard (10 g), grammes = ml × degré × 0,789. Une ligne descriptive est ajoutée aux notes.

## Dommages (`Features/HarmCharts.swift`)
Classement en barres empilées, carte dépendance × toxicité (taille = social), moyennes par famille, radar de comparaison (3 substances), détail et rang. Radar ajouté sur chaque fiche.

## Fiches substance (`Features/SubstanceMood.swift`)
Interface teintée à la couleur de la famille, molécule animée (nombre de cycles selon la classe chimique), halo rouge pulsé pour les substances très dangereuses (physique ≥ 80 ou ultra-puissantes), coupé si « Réduire les animations ». Emojis par famille de médicament.

## Sessions et crédits
Courbe tout en haut de la session ; lieu, estomac et date en dessous. Crédits : « Fait en Europe avec amour de la RDR par Takotsubo ».

## Correctif connexion / inscription (cause trouvée)
Le serveur n'est plus le PHP : takologs.com passe par le Worker Cloudflare `tako-site`, qui renvoie `auth-api.php` et `journal-api.php` vers le Worker `tako-api` (base D1). Ce Worker ne reçoit jamais le mot de passe :
- inscription et nouveau mot de passe : `passHash` = `pbkdf2$<itérations>$<sel base64>$<clé base64>` ;
- connexion : `get-kdf` (renvoie sel et itérations) puis `login` avec `{email, dk}`.
L'app envoyait encore `password` en clair → « missing » et « weak_password ». `PasswordKDF` (Core/Network.swift) dérive maintenant la clé sur l'iPhone : PBKDF2-HMAC-SHA256, 310 000 itérations, sel 16 octets, clé 32 octets.
Vérifié contre le serveur en ligne : format accepté par `parseKdf`, `get-kdf` OK, `login` va jusqu'au contrôle du mot de passe.
Conséquence : `server-patch/*.php` (dont `files-api.php`) ne servent plus ; TakoCloud en ligne demandera une route dans le Worker `tako-api`.

## Serveur (déployé le 17/12/2026 — Cloudflare Workers)

- **Comptes** : l'app (`Network.swift`) et le site n'envoient plus le mot de passe en clair.
  Inscription/réinitialisation → `passHash` (`pbkdf2$310000$sel$dk`, PBKDF2-SHA256) ;
  connexion → `get-kdf` puis `login {email, dk}`.
  Site : le Worker `tako-site` sert `/assets/takologs-accounts.js` avec une couche KDF injectée
  (en-tête `X-Tako-Kdf: 1`) et ajoute `-kdf1` à sa version dans le HTML (purge du cache).
- **TakoCloud** : `files-api.php` est géré par le Worker `tako-api`
  (actions list, usage, download, mkdir, upload multipart, rename, delete ; jeton Bearer).
  Métadonnées : D1 (`cloud_files`, `cloud_meta`). Contenu : KV `takocloud-files` (binding `FILES`).
  Limites : 25 Mo par fichier, 200 Mo par compte. Dossiers par défaut créés au premier accès.
- Routes ajoutées : `www.takohelp.com/files-api.php*`, `takohelp.com/files-api.php*`,
  `takohelp.com/auth-api.php*`, `takohelp.com/journal-api.php*` → `tako-api` ;
  `files-api.php` ajouté au relais takologs.com → takohelp.com.
- `server-patch/files-api.php` (PHP) est obsolète : le backend PHP n'est plus utilisé.
- Retour arrière possible : versions précédentes `tako-api` 02365803…, `tako-site` 25652c7c….
