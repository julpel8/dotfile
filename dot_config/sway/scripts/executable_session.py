#!/usr/bin/env python3
"""Sauvegarde et restauration des fenêtres d'une session sway.

Sway n'a AUCUNE restauration de session, et — contrairement à i3 — pas de
commande `append_layout` : la recette i3 classique (`i3-save-tree` puis
placeholders qui « avalent » les fenêtres) n'est pas transposable, sway ne
connaît tout simplement pas la commande. Vérifiable en une ligne :

    swaymsg append_layout /tmp/x.json
    -> Unknown/invalid command 'append_layout'

Ce script fait donc le travail autrement : il relit l'arbre des conteneurs, note
pour chaque fenêtre la commande qui l'a lancée (`/proc/<pid>/cmdline`) et son
répertoire courant, puis REJOUE cet arbre à la session suivante en ouvrant les
applications dans l'ordre et en armant les découpages entre chacune — la
manœuvre décrite dans wm-cheatsheet.md, exécutée par un programme.

Ce qui revient : les applications, leur bureau, leur place dans l'arbre, les
dispositions en onglets et en pile, le répertoire de travail des terminaux, la
position et la taille des fenêtres flottantes.

Ce qui ne revient PAS, et ne peut pas revenir : le CONTENU. Un terminal rouvre
un shell neuf dans le bon répertoire, pas la commande qui y tournait. Les
applications qui savent restaurer leur propre état (navigateur, éditeur) le font
elles-mêmes, indépendamment de ce script.

Usage :
    session.py save       enregistre l'état courant
    session.py restore    rejoue le dernier état enregistré
    session.py autosave   enregistre en boucle, toutes les AUTOSAVE_PERIOD s
    session.py clear      oublie l'état enregistré
"""

import json
import os
import subprocess
import sys
import time
from datetime import datetime

# --- Réglages ----------------------------------------------------------------

STATE_DIR = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
STATE_FILE = os.path.join(STATE_DIR, "sway-session.json")

# Verrou de restauration. Sans lui, la sauvegarde périodique lancée au démarrage
# écraserait l'état enregistré par l'état À MOITIÉ restauré — la session se
# vidant alors un peu plus à chaque démarrage.
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
LOCK_FILE = os.path.join(RUNTIME_DIR, "sway-session.restoring")

AUTOSAVE_PERIOD = 120        # secondes entre deux sauvegardes automatiques
AUTOSAVE_FIRST_DELAY = 90    # laisse le temps à une restauration de finir
WINDOW_TIMEOUT = 20          # attente max de l'apparition d'une fenêtre

# Fenêtres qu'on ne restaure jamais : elles sont ouvertes à la demande, pour
# quelques secondes, et les retrouver au démarrage serait une gêne. Ce sont les
# app_id posés par la config sway et par les modules de la barre.
SKIP_APP_IDS = {
    "cheatsheet", "nmtui", "rofi", "pavucontrol", "blueman-manager",
    "nm-connection-editor", "wdisplays", "swaynag",
}

# Commandes qu'on ne relance pas non plus, quel que soit l'app_id : ce sont des
# processus de session, déjà lancés par la config sway.
SKIP_COMMANDS = {"waybar", "dunst", "swaybg", "swayidle", "blueman-applet"}


# --- Dialogue avec sway ------------------------------------------------------

def swaymsg(*args):
    """Appelle swaymsg et renvoie sa sortie décodée."""
    out = subprocess.run(
        ["swaymsg", "-r"] + list(args),
        capture_output=True, text=True, check=False,
    )
    try:
        return json.loads(out.stdout)
    except (json.JSONDecodeError, ValueError):
        return None


def cmd(command):
    """Envoie une commande à sway. La sortie ne nous intéresse pas."""
    subprocess.run(["swaymsg", "--", command],
                   capture_output=True, text=True, check=False)


def get_tree():
    return swaymsg("-t", "get_tree")


# --- Lecture de /proc --------------------------------------------------------

def proc_cmdline(pid):
    """argv du processus, ou None s'il a disparu ou qu'on n'y a pas accès."""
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
    """Répertoire courant du processus. C'est ce qui rend un terminal restauré
    utile : il rouvre là où on travaillait."""
    try:
        return os.readlink("/proc/%d/cwd" % pid)
    except OSError:
        return None


# --- Sauvegarde --------------------------------------------------------------

def is_window(node):
    """Une feuille de l'arbre : ni conteneur de tuilage, ni conteneur flottant."""
    return not node.get("nodes") and not node.get("floating_nodes")


def window_id(node):
    """Nom lisible d'une fenêtre, pour les messages et le filtrage."""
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
    """Convertit un nœud de l'arbre sway en nœud de notre format, ou None si
    rien de restaurable ne s'y trouve."""
    if is_window(node):
        return serialize_window(node)

    children = []
    for child in node.get("nodes", []):
        ser = serialize(child)
        if ser:
            children.append(ser)

    if not children:
        return None
    # Un conteneur qui n'a plus qu'un enfant après filtrage n'apporte plus rien :
    # on le supprime, sinon la restauration créerait un niveau d'imbrication que
    # l'utilisateur n'avait pas.
    if len(children) == 1 and node.get("layout") in ("splith", "splitv"):
        return children[0]

    return {
        "type": "container",
        "layout": node.get("layout") or "splith",
        "children": children,
    }


def save():
    if os.path.exists(LOCK_FILE):
        print("restauration en cours — sauvegarde ignorée", file=sys.stderr)
        return 0

    tree = get_tree()
    if not tree:
        print("sway ne répond pas", file=sys.stderr)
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

            # `serialize` renvoie le contenu du workspace ; si c'est une fenêtre
            # unique, on l'enveloppe pour que la restauration ait toujours la
            # même forme à traiter.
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
    # Écriture atomique : la sauvegarde tourne en boucle pendant que la session
    # vit, et un fichier lu à mi-chemin serait un fichier perdu.
    tmp = STATE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(state, fh, ensure_ascii=False, indent=1)
    os.replace(tmp, STATE_FILE)

    count = sum(count_windows(ws) for ws in workspaces)
    print("session enregistrée : %d fenêtres sur %d bureaux"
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


# --- Restauration ------------------------------------------------------------

def current_ids():
    """Identifiants de tous les conteneurs de fenêtre présents."""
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
    """Lance une application et attend que SA fenêtre apparaisse.

    L'attente n'est pas un confort : sway pose chaque fenêtre sur le bureau
    visible au moment où elle apparaît, et l'insère à côté de celle qui a le
    focus. Enchaîner deux lancements sans attendre suffit à obtenir un arbre
    dans le désordre, ou des fenêtres sur le mauvais bureau.
    """
    before = current_ids()

    kwargs = {"start_new_session": True,
              "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
    cwd = window.get("cwd")
    if cwd and os.path.isdir(cwd):
        # Le répertoire courant est hérité : inutile de connaître l'option de
        # chaque terminal (`--working-directory` et ses variantes).
        kwargs["cwd"] = cwd

    try:
        subprocess.Popen(window["cmd"], **kwargs)
    except OSError as exc:
        print("échec du lancement de %s : %s" % (window["cmd"][0], exc),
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

    print("fenêtre jamais apparue : %s" % " ".join(window["cmd"]), file=sys.stderr)
    window["_id"] = None


def witness(node):
    """Première fenêtre du sous-arbre, et sa distance au nœud.

    C'est le repère qui permet de retrouver un conteneur après coup : sway
    n'expose pas d'identifiant pour les conteneurs qu'on vient de créer, mais on
    peut toujours focaliser une fenêtre connue et remonter de N niveaux.
    """
    depth = 0
    while node["type"] == "container":
        if not node["children"]:
            return None, 0
        node = node["children"][0]
        depth += 1
    return node, depth


def focus_container(node):
    """Place le focus sur ce nœud, fenêtre ou conteneur. Renvoie False si la
    fenêtre témoin n'a jamais pu être ouverte."""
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
    """Reconstruit un sous-arbre. Les dispositions en onglets et en pile sont
    mises de côté et appliquées à la fin : les poser au fur et à mesure
    déplacerait le focus de façon difficile à suivre, alors qu'après coup on
    retrouve chaque conteneur par sa fenêtre témoin."""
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
            # Le frère précédent n'a pas pu s'ouvrir : on continue quand même,
            # la fenêtre suivante se posera où sway voudra plutôt que nulle part.
            build(child, pending_layouts)
            continue
        if index == 0:
            cmd(SPLIT_OF.get(node["layout"], "splith"))
        build(child, pending_layouts)

    if node["layout"] in ("tabbed", "stacking"):
        pending_layouts.append(node)


def restore():
    if not os.path.exists(STATE_FILE):
        print("aucune session enregistrée", file=sys.stderr)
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

            # Du plus profond au plus haut : appliquer d'abord la disposition
            # d'un conteneur extérieur changerait la profondeur de ceux qu'il
            # contient.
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

    print("session restaurée (enregistrée le %s)"
          % state.get("saved_at", "?"), file=sys.stderr)
    return 0


# --- Entrée ------------------------------------------------------------------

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
        print("session oubliée", file=sys.stderr)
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
