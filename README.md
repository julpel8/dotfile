# dotfile

Partie publique de ma config, gérée par [chezmoi](https://www.chezmoi.io/).
Bureau sway (swayfx), waybar, dunst, rofi, alacritty, swaylock, kanshi.
Palettes base16 par [flavours](https://github.com/Misterio77/flavours) :
`dot_config/flavours/templates/julpel/` réécrit sway, dunst et swaylock.
Shell zsh, bash, tmux.

Les noms suivent les conventions de chezmoi : `dot_config/` donne
`~/.config/`, `executable_` rend le fichier exécutable, `.tmpl` marque un
modèle. Les modèles lisent des variables (`.desktop`, `.profile`…) posées
par la config privée : seul, ce dépôt ne s'applique pas tel quel.

Ce dépôt est un sous-module d'un dépôt privé qui garde secrets, VPN et
services.
