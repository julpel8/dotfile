#!/usr/bin/env python3
"""Tidies the workspace once as "master-stack": the active window
wide on the left, the others stacked in a narrow column on the right, all
visible.

    workspace (splith)
    ├── active_window         ← left, width = WIDTH ppt
    └── container (splitv)   ← the stack, narrow right column
        ├── window_1
        └── window_…

Unlike the accordion.py daemon (which listened to events and reshaped the
tree all the time), this script acts ONCE then returns: sway tiles
normally afterwards. No daemon, so no need to touch
`focus_follows_mouse`.

Usage: master-layout.py [width_in_ppt]   (default 78, clamped to 20-90)

Needs python3-i3ipc.
"""

import sys

from i3ipc import Connection

DEFAULT_WIDTH = 78          # ppt of the master; the stack takes the rest
MIN_WIDTH, MAX_WIDTH = 20, 90

# Buffer workspace, while emptying and rebuilding flat. Unlikely name so it
# hits no real workspace; sway destroys an empty workspace by itself.
TEMP_WS = "__master_tmp"


def leaves_of(node):
    """Tiled leaf windows under `node` (skips floating)."""
    out = []
    for child in node.nodes:            # .nodes = tiled; .floating_nodes = floating
        if child.nodes:
            out.extend(leaves_of(child))
        else:
            out.append(child)
    return out


def is_canonical(ws, master_id, stack_ids):
    """Does the tree already have the wanted shape, apart from which window is master?"""
    if ws.layout != "splith" or len(ws.nodes) != 2:
        return False
    left, right = ws.nodes
    if left.nodes:                      # the master must be a leaf, on the left
        return False
    right_ids = [l.id for l in leaves_of(right)] if right.nodes else [right.id]
    if set(right_ids) | {left.id} != set(stack_ids) | {master_id}:
        return False
    if len(right_ids) > 1 and right.layout != "splitv":
        return False
    return True


def width_arg():
    if len(sys.argv) > 1:
        try:
            v = int(sys.argv[1])
            if MIN_WIDTH <= v <= MAX_WIDTH:
                return v
        except ValueError:
            pass
    return DEFAULT_WIDTH


def main():
    i3 = Connection()
    tree = i3.get_tree()
    foc = tree.find_focused()
    if not foc or foc.nodes:            # nothing focused, or a container
        return
    ws = foc.workspace()
    if not ws:
        return

    leaves = leaves_of(ws)
    if len(leaves) < 2:                 # a single window: nothing to tidy
        return
    if any(getattr(l, "fullscreen_mode", 0) == 1 for l in leaves):
        return

    master_id = foc.id
    stack_ids = [l.id for l in leaves if l.id != master_id]

    # Fast path: the shape is already right, only the master window changes.
    # `swap` exchanges position AND geometry: the promoted window lands in the
    # big slot but with ITS thumbnail size, and the stack inherits the width
    # of the old master. So we read the width BEFORE the swap and set it again
    # after. It is the measured width, not the default, otherwise a manual
    # setting would be overwritten at each promotion.
    if is_canonical(ws, master_id, stack_ids):
        current_master = ws.nodes[0]
        if current_master.id == master_id:
            return                      # already in place, nothing to do
        ppt = width_arg()
        if ws.rect.width > 0:
            measured = round(100 * current_master.rect.width / ws.rect.width)
            if MIN_WIDTH <= measured <= MAX_WIDTH:
                ppt = measured
        i3.command(
            f"[con_id={master_id}] swap container with con_id {current_master.id}; "
            f"[con_id={master_id}] resize set width {ppt} ppt; "
            f"[con_id={master_id}] focus"
        )
        return

    # Full rebuild. We CANNOT flatten in place: `move ... to workspace
    # current` inserts at the level of the focused container (often deep),
    # and sway does not collapse the single-child containers left behind:
    # they pile up and the tree swells. The way out: empty the whole workspace
    # into a temporary one (which collapses ALL the scaffolding), then bring
    # windows back flat.
    order = [master_id] + stack_ids     # master first => leftmost
    cmds = []
    for wid in order:
        cmds.append(f"[con_id={wid}] move container to workspace {TEMP_WS}")
    # The workspace itself may be `splitv` (stacked columns): without setting
    # it back to `splith`, the stack ends up ABOVE the master instead of
    # BESIDE it. We do it NOW, while it is empty: `layout` takes no criteria
    # and acts on the parent of the focused window. Applied later, it would
    # wrap the windows in one more container instead of changing the
    # workspace. On an empty, focused workspace, it targets the workspace
    # itself.
    cmds.append(f"workspace --no-auto-back-and-forth {ws.name}")
    cmds.append("layout splith")
    for wid in order:
        cmds.append(f"[con_id={wid}] move container to workspace {ws.name}")
    # Wrap the stack in a vertical container: mark the first, split, slide
    # the others next to the mark.
    s0 = stack_ids[0]
    cmds.append(f"[con_id={s0}] mark --add _master_anchor")
    cmds.append(f"[con_id={s0}] splitv")
    for sid in stack_ids[1:]:
        cmds.append(f"[con_id={sid}] move container to mark _master_anchor")
    cmds.append(f"[con_id={s0}] unmark _master_anchor")
    # Wanted width, then focus back to the master (also switches the view
    # back to the right workspace after the detour through the temporary one).
    cmds.append(f"[con_id={master_id}] resize set width {width_arg()} ppt")
    cmds.append(f"[con_id={master_id}] focus")

    i3.command("; ".join(cmds))


if __name__ == "__main__":
    main()
