#!/usr/bin/env python3
"""Master-stack tiling ("accordion" mode) for sway.

sway has no native idea of a "master area". This daemon fakes it: it listens
to window events through i3ipc and, on each change, puts the focused
workspace back into a canonical shape: the active window wide ON THE RIGHT,
the others stacked ON THE LEFT in a vertical container, all visible:

    ├── container (splitv)   ← the stack, left column
    ├── container (splitv)   ← the stack, left column
    │   ├── window_1
    │   └── window_…
    └── master_window         ← right, width = remembered ppt

Focusing a window of the stack PROMOTES it to the master area (true
accordion); the old master goes back down into the stack. Promotion uses
`swap`, which exchanges the two containers IN PLACE: the new master inherits
the slot, so its width, with no rebuild and no flicker.

The master width is set by the user (keyboard resize mode, dragging the
border with the mouse); sway sends NO event for a tiled resize, so we read
it lazily (at each normalisation
and through a poll every 0.75 s) and store it under ~/.local/state.

⚠ Trap: sway has `focus_follows_mouse yes` by default. Without turning it
off, each rearrangement slides a window under the pointer → hover = focus →
promotion → rearrangement → ENDLESS LOOP. The accordion.sh wrapper turns
`focus_follows_mouse` off while this daemon runs (and restores it after).

Needs python3-i3ipc (package `python3-i3ipc`, on Fedora as on Debian).
"""

import asyncio
import os

from i3ipc import Event
from i3ipc.aio import Connection

# --- width persistence ------------------------------------------------------
STATE_DIR = os.path.join(
    os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")),
    "sway-accordion",
)
WIDTH_FILE = os.path.join(STATE_DIR, "width")
PID_FILE = os.path.join(STATE_DIR, "pid")   # read by accordion.sh (state detection)
DEFAULT_WIDTH = 62          # default ppt of the master area
MIN_WIDTH, MAX_WIDTH = 20, 85

# Buffer workspace, while emptying and rebuilding flat. Unlikely name so it
# hits no real workspace; sway destroys an empty workspace by itself.
TEMP_WS = "__acc_tmp"


def load_width():
    try:
        with open(WIDTH_FILE) as fh:
            v = int(fh.read().strip())
        return v if MIN_WIDTH <= v <= MAX_WIDTH else DEFAULT_WIDTH
    except (OSError, ValueError):
        return DEFAULT_WIDTH


def save_width(ppt):
    try:
        os.makedirs(STATE_DIR, exist_ok=True)
        tmp = WIDTH_FILE + ".tmp"
        with open(tmp, "w") as fh:
            fh.write(str(ppt))
        os.replace(tmp, WIDTH_FILE)
    except OSError:
        pass


# --- tree helpers -----------------------------------------------------------
def leaves_of(node):
    """Tiled leaf windows under `node` (skips floating)."""
    out = []
    for child in node.nodes:            # .nodes = tiled; .floating_nodes = floating
        if child.nodes:
            out.extend(leaves_of(child))
        else:
            out.append(child)
    return out


class Accordion:
    def __init__(self):
        self.saved = load_width()
        self.master = {}        # workspace name -> con_id of the master
        self.busy = False       # reentrancy guard while we send commands
        self._pending = False   # a normalisation is already scheduled (debounce)

    # --- decisions --------------------------------------------------------------
    def manageable(self, ws):
        """Leaves to manage, or None if we leave sway alone."""
        leaves = leaves_of(ws)
        if len(leaves) < 2:
            return None
        if any(getattr(l, "fullscreen_mode", 0) == 1 for l in leaves):
            return None
        return leaves

    def pick_master(self, ws, leaves):
        ids = [l.id for l in leaves]
        foc = ws.find_focused()
        prev = self.master.get(ws.name)
        if foc is not None and not foc.nodes and foc.id in ids:
            master_id = foc.id
        elif prev in ids:
            master_id = prev
        else:
            master_id = ids[-1]
        self.master[ws.name] = master_id
        return master_id

    def is_canonical(self, ws, master_id, stack_ids):
        if ws.layout != "splith" or len(ws.nodes) != 2:
            return False
        left, right = ws.nodes
        if right.id != master_id or right.nodes:      # the master must be a leaf on the right
            return False
        left_ids = [l.id for l in leaves_of(left)] if left.nodes else [left.id]
        if set(left_ids) != set(stack_ids):
            return False
        if len(stack_ids) > 1 and left.layout != "splitv":
            return False
        return True

    def capture_width(self, ws, master_id):
        """Reads the current master width and stores it if the user changed
        it. Only called when the shape is already canonical."""
        m = ws.find_by_id(master_id)
        if not m or ws.rect.width <= 0:
            return
        ppt = round(100 * m.rect.width / ws.rect.width)
        if MIN_WIDTH <= ppt <= MAX_WIDTH and ppt != self.saved:
            self.saved = ppt
            save_width(ppt)

    # --- rebuild ----------------------------------------------------------------
    async def rebuild(self, ws_name, master_id, stack_ids, focus_id):
        # We CANNOT flatten in place: `move ... to workspace current` inserts
        # at the level of the focused container (often deep), and sway does
        # not collapse the single-child containers left by earlier
        # rearrangements: they pile up and the tree swells endlessly.
        # The reliable way out: empty the whole workspace into a temporary one
        # (which collapses ALL the scaffolding), then bring the windows back flat.
        order = stack_ids + [master_id]     # master last => rightmost
        cmds = []
        # 1. move everything out -> the workspace empties, its stray containers die
        for wid in order:
            cmds.append(f"[con_id={wid}] move container to workspace {TEMP_WS}")
        # 2. bring everything back flat, in order
        for wid in order:
            cmds.append(f"[con_id={wid}] move container to workspace {ws_name}")
        # 3. wrap the stack in a vertical container (mark the first, split,
        #    slide the others next to the mark)
        s0 = stack_ids[0]
        cmds.append(f"[con_id={s0}] mark --add _acc_anchor")
        cmds.append(f"[con_id={s0}] splitv")
        for sid in stack_ids[1:]:
            cmds.append(f"[con_id={sid}] move container to mark _acc_anchor")
        cmds.append(f"[con_id={s0}] unmark _acc_anchor")
        # 4. remembered width + focus back to the original window (also
        #    switches the view back to the right workspace after the detour)
        cmds.append(f"[con_id={master_id}] resize set width {self.saved} ppt")
        cmds.append(f"[con_id={focus_id}] focus")

        self.busy = True
        try:
            await self.i3.command("; ".join(cmds))
            await asyncio.sleep(0.04)   # let induced events drain
        finally:
            self.busy = False

    async def normalize(self):
        if self.busy:
            return
        tree = await self.i3.get_tree()
        foc = tree.find_focused()
        if not foc:
            return
        ws = foc.workspace()
        if not ws:
            return
        leaves = self.manageable(ws)
        if not leaves:
            return
        master_id = self.pick_master(ws, leaves)
        stack_ids = [l.id for l in leaves if l.id != master_id]
        if self.is_canonical(ws, master_id, stack_ids):
            self.capture_width(ws, master_id)     # idempotent: nothing to rebuild
            return
        await self.rebuild(ws.name, master_id, stack_ids, foc.id)

    # --- scheduling (debounce) ---------------------------------------------------
    def schedule(self):
        if self._pending:
            return
        self._pending = True
        asyncio.get_running_loop().call_later(0.05, self._fire)

    def _fire(self):
        self._pending = False
        asyncio.ensure_future(self.normalize())

    # --- event handlers -----------------------------------------------------------
    async def on_focus(self, i3, event):
        """Accordion promotion: the focused window becomes master, by swap."""
        if self.busy:
            return
        tree = await i3.get_tree()
        foc = tree.find_focused()
        if not foc or foc.nodes:
            return
        ws = foc.workspace()
        if not ws:
            return
        leaves = self.manageable(ws)
        if not leaves:
            return
        master_id = self.master.get(ws.name)
        ids = [l.id for l in leaves]
        if foc.id == master_id or master_id not in ids:
            self.schedule()          # nothing to promote, or unknown state → normalise
            return
        stack_ids = [i for i in ids if i != master_id]
        if not self.is_canonical(ws, master_id, stack_ids):
            self.schedule()
            return
        # First freeze the width the user may have given the current master,
        # so it is not lost when promoting.
        self.capture_width(ws, master_id)
        # Fast path: `swap` exchanges position AND geometry, so the promoted
        # window takes the big slot as is. Above all NO `resize` after it,
        # which would force the default width back and undo the user's
        # resize.
        self.busy = True
        try:
            await i3.command(
                f"[con_id={foc.id}] swap container with con_id {master_id}; "
                f"[con_id={foc.id}] focus"
            )
            self.master[ws.name] = foc.id
            await asyncio.sleep(0.03)
        finally:
            self.busy = False

    async def on_struct(self, i3, event):
        """New / closed / moved / workspace change → normalise."""
        self.schedule()

    # --- width polling ------------------------------------------------------------
    async def poll(self):
        while True:
            await asyncio.sleep(0.5)
            if self.busy:
                continue
            try:
                tree = await self.i3.get_tree()
                foc = tree.find_focused()
                if not foc:
                    continue
                ws = foc.workspace()
                if not ws:
                    continue
                leaves = self.manageable(ws)
                if not leaves:
                    continue
                master_id = self.master.get(ws.name)
                if master_id is None:
                    continue
                stack_ids = [l.id for l in leaves if l.id != master_id]
                if self.is_canonical(ws, master_id, stack_ids):
                    self.capture_width(ws, master_id)
            except Exception:
                pass

    # --- main loop ----------------------------------------------------------------
    async def run(self):
        # Write the PID early: the Waybar button (accordion.sh) reads this file
        # to know whether the mode is on. More reliable than `pgrep -f`, which
        # can hit any command line containing the path.
        try:
            os.makedirs(STATE_DIR, exist_ok=True)
            with open(PID_FILE, "w") as fh:
                fh.write(str(os.getpid()))
        except OSError:
            pass
        self.i3 = await Connection(auto_reconnect=True).connect()
        self.i3.on(Event.WINDOW_FOCUS, self.on_focus)
        self.i3.on(Event.WINDOW_NEW, self.on_struct)
        self.i3.on(Event.WINDOW_CLOSE, self.on_struct)
        self.i3.on(Event.WINDOW_MOVE, self.on_struct)
        self.i3.on(Event.WORKSPACE_FOCUS, self.on_struct)
        asyncio.ensure_future(self.poll())
        await self.normalize()      # shapes the starting state
        await self.i3.main()


if __name__ == "__main__":
    asyncio.run(Accordion().run())
