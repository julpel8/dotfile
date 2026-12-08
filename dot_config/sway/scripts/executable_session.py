#!/usr/bin/env python3
"""Saves and restores the windows of a sway session.

Sway has NO session restore, and unlike i3 no `append_layout` command:
the classic i3 recipe (`i3-save-tree`, then placeholders that "swallow"
windows) does not carry over, sway simply does not know the command.
One line to check it:

    swaymsg append_layout /tmp/x.json
    -> Unknown/invalid command 'append_layout'

So this script does the job another way: it reads the container tree, notes
for each window the command that started it (`/proc/<pid>/cmdline`) and its
working directory, then REPLAYS that tree at the next session by opening the
apps in order and setting up the splits between each one: the move
described in wm-cheatsheet.md, done by a program.

What comes back: the apps, their workspace, their place in the tree, tabbed
and stacked layouts, the working directory of terminals, the position and
size of floating windows.

What does NOT come back, and cannot: the CONTENT. A terminal reopens a fresh
shell in the right directory, not the command that ran in it. Apps that can
restore their own state (browser, editor) do it themselves, regardless of
this script.

Usage:
    session.py save       saves the current state
    session.py restore    replays the last saved state
    session.py autosave   saves in a loop, every AUTOSAVE_PERIOD s
    session.py clear      forgets the saved state
"""

import json
import os
import subprocess
import sys
import time
from datetime import datetime

# --- Settings -----------------------------------------------------------------

STATE_DIR = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
STATE_FILE = os.path.join(STATE_DIR, "sway-session.json")

# Restore lock. Without it, the periodic save started at login would
# overwrite the saved state with the HALF-restored state, the session then
# emptying a bit more at each login.
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
LOCK_FILE = os.path.join(RUNTIME_DIR, "sway-session.restoring")

AUTOSAVE_PERIOD = 120        # seconds between two automatic saves
AUTOSAVE_FIRST_DELAY = 90    # leaves time for a restore to finish
WINDOW_TIMEOUT = 20          # max wait for a window to appear

# Windows never restored: they are opened on demand, for a few seconds,
# and finding them at login would be a nuisance. These are the app_ids set
# by the sway config and the bar modules.
SKIP_APP_IDS = {
    "cheatsheet", "nmtui", "rofi", "pavucontrol", "blueman-manager",
    "nm-connection-editor", "wdisplays", "swaynag",
}

# Commands not started again either, whatever the app_id: these are
# session processes, already started by the sway config.
SKIP_COMMANDS = {"waybar", "dunst", "swaybg", "swayidle", "blueman-applet"}


# --- Talking to sway -----------------------------------------------------------

def swaymsg(*args):
    """Calls swaymsg and returns its decoded output."""
    out = subprocess.run(
        ["swaymsg", "-r"] + list(args),
        capture_output=True, text=True, check=False,
    )
    try:
        return json.loads(out.stdout)
    except (json.JSONDecodeError, ValueError):
        return None


def cmd(command):
    """Sends a command to sway. We do not care about the output."""
    subprocess.run(["swaymsg", "--", command],
                   capture_output=True, text=True, check=False)


def get_tree():
    return swaymsg("-t", "get_tree")


# --- Reading /proc --------------------------------------------------------------

def proc_cmdline(pid):
    """argv of the process, or None if it is gone or not accessible."""
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as fh:
            raw = fh.read()
    except OSError:
        return None
    argv = [a for a in raw.split(b"\0") if a]
    if not argv:
        return None
    return [a.decode("utf-8", "replace") for a in argv]


def proc_cwd(pid):
    """Working directory of the process. That is what makes a restored
    terminal useful: it reopens where you were working."""
    try:
        return os.readlink("/proc/%d/cwd" % pid)
    except OSError:
        return None


# --- Save -----------------------------------------------------------------------

def is_window(node):
    """A leaf of the tree: neither a tiling container nor a floating one."""
    return not node.get("nodes") and not node.get("floating_nodes")


def window_id(node):
    """Readable name of a window, for messages and filtering."""
    return node.get("app_id") or (node.get("window_properties") or {}).get("class") or ""


def serialize_window(node):
    pid = node.get("pid")
    if not pid:
        return None

    argv = proc_cmdline(pid)
    if not argv:
        return None

    app_id = window_id(node)
    if app_id in SKIP_APP_IDS:
        return None
    if os.path.basename(argv[0]) in SKIP_COMMANDS:
        return None

    rect = node.get("rect") or {}
    return {
        "type": "window",
        "app_id": app_id,
        "name": node.get("name") or "",
        "cmd": argv,
        "cwd": proc_cwd(pid),
        "rect": {k: rect.get(k, 0) for k in ("x", "y", "width", "height")},
    }


def serialize(node):
    """Turns a node of the sway tree into a node of our format, or None if
    nothing restorable is in it."""
    if is_window(node):
        return serialize_window(node)

    children = []
    for child in node.get("nodes", []):
        ser = serialize(child)
        if ser:
            children.append(ser)

    if not children:
        return None
    # A container left with one child after filtering adds nothing: we drop
    # it, otherwise the restore would create a nesting level the user did
    # not have.
    if len(children) == 1 and node.get("layout") in ("splith", "splitv"):
        return children[0]

    return {
        "type": "container",
        "layout": node.get("layout") or "splith",
        "children": children,
    }


def save():
    if os.path.exists(LOCK_FILE):
        print("restore in progress, save skipped", file=sys.stderr)
        return 0

    tree = get_tree()
    if not tree:
        print("sway does not answer", file=sys.stderr)
        return 1

    workspaces = []
    focused = None

    for output in tree.get("nodes", []):
        for ws in output.get("nodes", []):
            if ws.get("type") != "workspace" or ws.get("name") == "__i3_scratch":
                continue

            tiled = serialize(ws)
            floating = [w for w in
                        (serialize_window(n) for n in ws.get("floating_nodes", []))
                        if w]
            if not tiled and not floating:
                continue

            # `serialize` returns the content of the workspace; if it is a
            # single window, we wrap it so the restore always gets the same
            # shape to handle.
            if tiled and tiled["type"] == "window":
                tiled = {"type": "container", "layout": ws.get("layout") or "splith",
                         "children": [tiled]}

            workspaces.append({
                "name": ws.get("name"),
                "num": ws.get("num"),
                "output": ws.get("output"),
                "layout": ws.get("layout") or "splith",
                "tiled": tiled,
                "floating": floating,
            })
            if ws.get("focused") or any_focused(ws):
                focused = ws.get("name")

    state = {
        "saved_at": datetime.now().isoformat(timespec="seconds"),
        "focused": focused,
        "workspaces": workspaces,
    }

    os.makedirs(STATE_DIR, exist_ok=True)
    # Atomic write: the save runs in a loop while the session lives, and a
    # file read half-way would be a lost file.
    tmp = STATE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(state, fh, ensure_ascii=False, indent=1)
    os.replace(tmp, STATE_FILE)

    count = sum(count_windows(ws) for ws in workspaces)
    print("session saved: %d windows on %d workspaces"
          % (count, len(workspaces)), file=sys.stderr)
    return 0


def any_focused(node):
    if node.get("focused"):
        return True
    return any(any_focused(c) for c in
               node.get("nodes", []) + node.get("floating_nodes", []))


def count_windows(ws):
    def walk(n):
        if n["type"] == "window":
            return 1
        return sum(walk(c) for c in n["children"])
    total = len(ws["floating"])
    if ws["tiled"]:
        total += walk(ws["tiled"])
    return total


# --- Restore --------------------------------------------------------------------

def current_ids():
    """Ids of all window containers present."""
    ids = set()

    def walk(node):
        if node.get("pid"):
            ids.add(node.get("id"))
        for child in node.get("nodes", []) + node.get("floating_nodes", []):
            walk(child)

    tree = get_tree()
    if tree:
        walk(tree)
    return ids


def launch(window):
    """Starts an app and waits for ITS window to appear.

    Waiting is not a comfort: sway puts each window on the workspace visible
    when it appears, and inserts it next to the focused one. Chaining two
    launches without waiting is enough to get a tree out of order, or
    windows on the wrong workspace.
    """
    before = current_ids()

    kwargs = {"start_new_session": True,
              "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
    cwd = window.get("cwd")
    if cwd and os.path.isdir(cwd):
        # The working directory is inherited: no need to know the option of
        # each terminal (`--working-directory` and its variants).
        kwargs["cwd"] = cwd

    try:
        subprocess.Popen(window["cmd"], **kwargs)
    except OSError as exc:
        print("failed to start %s: %s" % (window["cmd"][0], exc),
              file=sys.stderr)
        window["_id"] = None
        return

    deadline = time.time() + WINDOW_TIMEOUT
    while time.time() < deadline:
        time.sleep(0.25)
        new = current_ids() - before
        if new:
            window["_id"] = new.pop()
            return

    print("window never appeared: %s" % " ".join(window["cmd"]), file=sys.stderr)
    window["_id"] = None


def witness(node):
    """First window of the subtree, and its depth below the node.

    That is the landmark to find a container afterwards: sway exposes no id
    for containers just created, but we can always focus a known window
    and go up N levels.
    """
    depth = 0
    while node["type"] == "container":
        if not node["children"]:
            return None, 0
        node = node["children"][0]
        depth += 1
    return node, depth


def focus_container(node):
    """Puts the focus on this node, window or container. Returns False if
    the landmark window could never be opened."""
    leaf, depth = witness(node)
    if not leaf or not leaf.get("_id"):
        return False
    cmd("[con_id=%d] focus" % leaf["_id"])
    for _ in range(depth):
        cmd("focus parent")
    return True


SPLIT_OF = {"splith": "splith", "splitv": "splitv",
            "tabbed": "splith", "stacking": "splith"}


def build(node, pending_layouts):
    """Rebuilds a subtree. Tabbed and stacked layouts are put aside and
    applied at the end: setting them along the way would move the focus in
    ways hard to follow, while afterwards each container is found through
    its landmark window."""
    if node["type"] == "window":
        launch(node)
        return

    children = node["children"]
    if not children:
        return

    build(children[0], pending_layouts)

    for index, child in enumerate(children[1:]):
        previous = children[index]
        if not focus_container(previous):
            # The previous sibling could not open: carry on anyway, the next
            # window will land where sway wants rather than nowhere.
            build(child, pending_layouts)
            continue
        if index == 0:
            cmd(SPLIT_OF.get(node["layout"], "splith"))
        build(child, pending_layouts)

    if node["layout"] in ("tabbed", "stacking"):
        pending_layouts.append(node)


def restore():
    if not os.path.exists(STATE_FILE):
        print("no saved session", file=sys.stderr)
        return 0

    with open(STATE_FILE, encoding="utf-8") as fh:
        state = json.load(fh)

    open(LOCK_FILE, "w").close()
    try:
        for ws in state.get("workspaces", []):
            cmd("workspace %s" % ws["name"])

            pending_layouts = []
            if ws.get("tiled"):
                build(ws["tiled"], pending_layouts)

            # Deepest first: applying the layout of an outer container first
            # would change the depth of the ones it holds.
            for node in reversed(pending_layouts):
                if focus_container(node):
                    cmd("layout %s" % node["layout"])

            if ws.get("layout") in ("tabbed", "stacking") and ws.get("tiled"):
                if focus_container(ws["tiled"]):
                    cmd("layout %s" % ws["layout"])

            for window in ws.get("floating", []):
                launch(window)
                if not window.get("_id"):
                    continue
                rect = window.get("rect") or {}
                cmd("[con_id=%d] floating enable" % window["_id"])
                if rect.get("width") and rect.get("height"):
                    cmd("[con_id=%d] resize set %d %d"
                        % (window["_id"], rect["width"], rect["height"]))
                    cmd("[con_id=%d] move position %d %d"
                        % (window["_id"], rect.get("x", 0), rect.get("y", 0)))
    finally:
        try:
            os.unlink(LOCK_FILE)
        except OSError:
            pass

    if state.get("focused"):
        cmd("workspace %s" % state["focused"])

    print("session restored (saved on %s)"
          % state.get("saved_at", "?"), file=sys.stderr)
    return 0


# --- Entry ----------------------------------------------------------------------

def main():
    action = sys.argv[1] if len(sys.argv) > 1 else "save"

    if action == "save":
        return save()
    if action == "restore":
        return restore()
    if action == "clear":
        for path in (STATE_FILE, LOCK_FILE):
            try:
                os.unlink(path)
            except OSError:
                pass
        print("session forgotten", file=sys.stderr)
        return 0
    if action == "autosave":
        time.sleep(AUTOSAVE_FIRST_DELAY)
        while True:
            save()
            time.sleep(AUTOSAVE_PERIOD)

    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
