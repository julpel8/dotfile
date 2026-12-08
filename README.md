# dotfile

Public part of my config, managed by [chezmoi](https://www.chezmoi.io/).
Sway desktop (swayfx), waybar, dunst, rofi, alacritty, swaylock, kanshi.
Base16 palettes by [flavours](https://github.com/Misterio77/flavours):
`dot_config/flavours/templates/julpel/` rewrites sway, dunst and swaylock.
Zsh, bash and tmux shells.

Names follow chezmoi conventions: `dot_config/` becomes `~/.config/`,
`executable_` makes the file executable, `.tmpl` marks a template. Templates
read variables (`.desktop`, `.profile`…) set by the private config, so this
repo does not apply on its own.

This repo is a submodule of a private repo that keeps secrets, VPN and
services.
