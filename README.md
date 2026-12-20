Branche servie par le Worker Cloudflare tako-site sur www.takologs.com/app/ (page de téléchargement iOS + Android).
Ne pas fusionner dans main.

## site/ — habillage de www.takologs.com (version 42.0)

Le Worker `tako-site` sert ces fichiers à la place de ceux déployés avec le site :
`/` et `/index.html` (index.html), `/assets/tako-site-v42.css|js`, les icônes
(`/favicon.svg`, `/favicon-16.png`, `/favicon-32.png`, `/icon-192.png`, `/icon-512.png`,
`/apple-touch-icon.png`, `/site.webmanifest`) et les logos de `/medias/`.
Si un fichier est introuvable ici, le Worker retombe sur la version déployée.
La source de vérité reste le dépôt privé takologs-web (dossier `app/`) : recopier ici après chaque modification.
