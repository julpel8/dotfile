# dotfile

Sway (swayfx) desktop with waybar, dunst, rofi, alacritty, swaylock and
kanshi. Base16 themes, light and dark. Zsh and tmux.

## Install

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply julpel8/dotfile
```

Made for Ubuntu. Install scripts ask for sudo to add packages and build
swayfx. Screen name and scale default to `eDP-1` and `1`; to change them, add
to `~/.config/chezmoi/chezmoi.toml`:

```toml
[data]
    sway_output = "eDP-1"
    sway_scale = "1.5"
```

## Shortcuts

`Win` is the Super key. `Win` + `F1` shows the full list.

| Keys | Action |
|---|---|
| `Win` + `T` | Terminal |
| `Win` + `Space` | App launcher |
| `Win` + `Tab` | Search open windows |
| `Win` + `Shift` + `Q` | Close window |
| `Win` + `Shift` + `V` | Clipboard history |
| `Win` + `Shift` + `X` | Lock screen |
| `Win` + arrows or `H` `J` `K` `L` | Focus neighbour window |
| `Win` + `Shift` + arrows | Move window |
| `Win` + `F` | Fullscreen |
| `Win` + `B` / `V` | Next window opens right / below |
| `Win` + `W` / `S` / `E` | Tabs / stack / split |
| `Win` + `M` | Main window left, others stacked right |
| `Win` + `1`…`0` | Go to workspace |
| `Win` + `Shift` + `1`…`0` | Send window to workspace |
| `Print` | Screenshot to clipboard |
| `Shift` + `Print` | Area screenshot to clipboard |
| `Ctrl` + `Win` + `N` | Switch light / dark theme |
