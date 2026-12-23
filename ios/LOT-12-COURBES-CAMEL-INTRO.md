# TakoLogs iOS — 12e passe (17/12/2026) : courbes, Camel, écran de chargement

Version 51.2 (53). Sauvegarde avant la passe : `_backups/avant-courbes-camel-intro-20261217`. Statut : compile, vérifié dans le simulateur, **à tester sur iPhone 12**.

## Courbes alignées sur PsychonautWiki Journal / Piru (`Shared/CurveMath.swift`)
- Cause de l'écart : `peakMin` des fiches est la **durée** du pic (sens PsychonautWiki), mais il était lu comme l'**heure** de début du pic. Les pics arrivaient beaucoup trop tard.
- Nouveau modèle en 4 phases, comme PW Journal : délai (rien), montée, pic (plateau), descente. Chaque durée prise au milieu de sa fourchette.
- Les fiches n'ont pas de durée de montée / descente séparée : le temps restant est partagé 1/4 montée, 3/4 descente.
- Exemples (début du pic, avant → après) : LSD 4 h 00 → 2 h 00, MDMA 2 h 15 → 1 h 07, psilocybine 2 h 15 → 1 h 11, amphétamine 3 h 00 → 1 h 18, cocaïne 22 → 13 min.
- Corrige aussi les notifications de pic et les estimations « montée / pic / fin » d'une session.
- Substances personnalisées : « Durée du pic » remplace « Début du pic ». Les fiches existantes sont converties au chargement.
- Inchangé : la hauteur des courbes (dose / dose forte) et la courbe cumulée de TakoLogs.

## Thème Camel par défaut
- Nouvelle installation et « Réinitialiser le thème » : Camel.
- Mise à jour : passe une fois sur Camel seulement si le thème n'avait jamais été modifié. Un autre choix est conservé.
- L'icône Camel devient l'icône principale (`AppIcon`). L'ancienne icône devient « Sable » (`IconSand`). Un ancien choix « IconCamel » revient sur l'icône principale.
- Écran de lancement iOS à la couleur du fond Camel (`LaunchBackground`, clair / sombre) : plus de flash blanc avant l'intro.

## Écran de chargement (`Features/LaunchIntro.swift`)
- Une courbe de session (calculée avec le vrai modèle) se dessine, puis se resserre sur la cloche du logo pendant que le carré camel apparaît, puis « TakoLogs ». Environ 2,2 s.
- Jouée aussi en mode allégé (iPhone 12) : avant, elle y était toujours coupée. Toujours coupée si « Réduire les animations » est activé.
