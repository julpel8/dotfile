# Sway cheat sheet

`Win` = Super key · quit this help with `q`.

## Apps and session

| Shortcut | Action |
|---|---|
| `Win` + `T` | Terminal |
| `Win` + `Space` | App launcher |
| `Win` + `Shift` + `D` | Run a command |
| `Win` + `Tab` | Search open windows |
| `Win` + `Shift` + `Q` | Close the window |
| `Win` + `Shift` + `V` | Clipboard history |
| `Win` + `Shift` + `X` | Lock the screen |
| `Win` + `Shift` + `E` | Log out, suspend, restart or power off |
| `Win` + `Shift` + `C` or `R` | Reload Sway |
| `Win` + `F1` | Show this help |

## Arranging windows

### The model: nested groups

A workspace is not a free grid, it is a **tree**. Each workspace holds a group,
which holds windows, and a group can hold another group. A group shows in four
ways: as **columns** (side by side), **rows** (stacked), **tabs** or a
**stack**. A column, a row and a set of tabs are the same thing seen
differently; that is why `Win`+`W` or `Win`+`S` change a layout without moving
anything.

The point that most often gets in the way: **`Win`+`B` and `Win`+`V` move
nothing**. They set the side where the **next** window will land next to the
focused one, and create a group around it on the way. Opening a terminal after
`Win`+`V` means "this one below that one", and the two now form a group you can
handle as one block.

Hence the basic move, always the same:

1. `Win`+`A` as many times as needed to select the target group (the coloured
   frame shows what is selected; `Win`+`Shift`+`A` goes back down);
2. `Win`+`W`, `Win`+`S` or `Win`+`E` to change how it shows.

### A full example

Editor on the left, two stacked terminals on the right:

| | |
|---|---|
| `Win`+`T` | a terminal, alone on the workspace |
| `Win`+`B`, then open the editor | it lands on the right: two columns |
| focus the terminal, `Win`+`V` | the next one goes **below** it |
| `Win`+`T` | second terminal below: the left column is a group of two |
| `Win`+`A` | selects that group of two |
| `Win`+`W` | it turns into tabs, the editor does not move |

### Navigate and move

Arrows and `H` `J` `K` `L` work the same.

| Shortcut | Action |
|---|---|
| `Win` + direction | Select the neighbour window |
| `Win` + `Shift` + direction | Move the window |
| `Win` + `A` | Select the parent group |
| `Win` + `Shift` + `A` | Go back down into the group |
| `Win` + `F` | Fullscreen on or off |

Moving a window first moves it **inside its group**; pushed past the edge, it
leaves the group and joins the one above. That is the normal way to undo a
grouping.

### Build a layout

| Shortcut | Action |
|---|---|
| `Win` + `B` | Next window opens on the right |
| `Win` + `V` | Next window opens below |
| `Win` + `E` | Switch between rows and columns |
| `Win` + `W` | Turn the group into tabs |
| `Win` + `S` | Turn the group into a stack |
| `Win` + `M` | Active window wide on the left, the others in a column on the right |

`B` and `V` target the window that **will** open; `E`, `W` and `S` act on the
group **already** there. If `W` or `S` seems to swallow everything at once, a
group too high up was selected: `Win`+`Shift`+`A` to go back down, and try
again.

`Win`+`M` tidies the whole workspace at once: the active window takes the left
three quarters, the others stack in a narrow column on the right. It is a
one-off move, not a mode: sway tiles as usual afterwards, and pressing `Win`+`M`
again on another window makes it the big one in turn, keeping the width if you
set it by hand.

### Floating, drawer and size

| Shortcut | Action |
|---|---|
| `Win` + `Shift` + `G` | Toggle tiled ↔ floating |
| `Win` + `G` | Move focus between tiled and floating |
| `Win` + `Shift` + `P` | Put the window in the drawer |
| `Win` + `P` | Show or hide the drawer |
| `Win` + `Ctrl` + `P` | Take the window out of the drawer, back to tiling |
| `Win` + `Ctrl` + arrow | Resize by 60 px |
| `Win` + `R`, then directions | Resize mode; leave with `Enter` or `Esc` |
| `Win` + left-click drag | Move a floating window |
| `Win` + right-click drag | Resize with the mouse |

## Workspaces

| Shortcut | Action |
|---|---|
| `Win` + `1`…`0` | Go to workspace 1…10 |
| `Win` + `Shift` + `1`…`0` | Send the window there |
| `Win` + `Esc` | Back to the previous workspace (back and forth) |

On an AZERTY keyboard, use the `&` `é` `"`… row directly, without `Shift`, to
change workspace.

## Several screens

These shortcuts are on `H` and `L` **and not on the arrows**: `Win` + `Ctrl` +
arrow already resizes the window. It is the only place where the two are not
the same.

| Shortcut | Action |
|---|---|
| `Win` + `Ctrl` + `H` / `L` | Move focus to the neighbour screen |
| `Win` + `Ctrl` + `Shift` + `H` / `L` | Send the current workspace there, with all it holds |

kanshi restores the screen layout when a screen is plugged in. To add a setup
(external screen, lid closed), read the output name with
`swaymsg -t get_outputs`, then uncomment and fill in the matching profile in
`~/.config/kanshi/config`. `wdisplays` stays there for a one-off setting you do
not want to keep.

## Screenshots and hardware keys

| Shortcut | Action |
|---|---|
| `Print` | Screen → clipboard |
| `Shift` + `Print` | Area → clipboard |
| `Win` + `Print` | Active window → clipboard |
| `Ctrl` + `Print` | Screen → Pictures folder |
| `Ctrl` + `Shift` + `Print` | Area → Pictures folder |
| `Win` + `Shift` + `Print` | Start / stop a video recording |
| `Win` + `Ctrl` + `Shift` + `Print` | Same, on a chosen area |

Recording stops with **the same shortcut** that started it, and the file goes
to the Videos folder. Do not kill wf-recorder another way: it must finish writing the
file, otherwise the video is unreadable.

Dedicated keys handle volume, mic, brightness and media playback, with an
on-screen gauge (SwayOSD).

## Idle and session

| | |
|---|---|
| Closing the lid | Locks the screen |
| 5 min idle | Locks the screen |
| 10 min | Turns the screen off |

To watch a video without interruption: "…" menu of the bar, "Block idle" row.
While an orange eye shows next to the menu, neither locking nor screen-off
happens. Same row to restore.

Plugging in a USB stick mounts it by itself (udiskie) and a notification says
where.
