#!/usr/bin/env python3
"""Tuilage maître-pile (mode « accordéon ») pour sway.

sway n'a aucune notion native de « zone maître ». Ce daemon la simule : il écoute
les événements de fenêtres via i3ipc et, à chaque changement, remet l'espace de
travail focalisé dans une forme canonique — la fenêtre active large À DROITE, les
autres empilées À GAUCHE dans un conteneur vertical, toutes visibles :

    workspace (splith)
    ├── conteneur (splitv)   ← la pile, colonne gauche
    │   ├── fenêtre_1
    │   └── fenêtre_…
    └── fenêtre_maître        ← droite, largeur = ppt mémorisé

Donner le focus à une fenêtre de la pile la PROMEUT dans la zone maître (vrai
accordéon) ; l'ancienne maître redescend dans la pile. La promotion se fait par
`swap`, qui échange les deux conteneurs EN PLACE : la nouvelle maître hérite du
créneau — donc de sa largeur — sans reconstruction ni scintillement.

La largeur de la maître est réglée par l'utilisateur (mode resize au clavier,
glisser-déposer de la bordure à la souris) ; sway n'émet AUCUN événement pour un
redimensionnement tuilé, donc on la relit paresseusement (à chaque normalisation
et par un sondage toutes les 0,75 s) et on la persiste sous ~/.local/state.

⚠ Piège : sway a `focus_follows_mouse yes` par défaut. Sans le désactiver, chaque
réarrangement fait glisser une fenêtre sous le curseur → survol = focus →
promotion → réarrangement → BOUCLE INFINIE. C'est le wrapper accordion.sh qui
coupe `focus_follows_mouse` pendant que ce daemon tourne (et le restaure après).

Dépend de python3-i3ipc (paquet `python3-i3ipc`, Fedora comme Debian).
"""

import asyncio
import os

from i3ipc import Event
from i3ipc.aio import Connection

# --- persistance de la largeur ----------------------------------------------
STATE_DIR = os.path.join(
    os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")),
    "sway-accordion",
)
WIDTH_FILE = os.path.join(STATE_DIR, "width")
PID_FILE = os.path.join(STATE_DIR, "pid")   # lu par accordion.sh (détection d'état)
DEFAULT_WIDTH = 62          # ppt de la zone maître par défaut
MIN_WIDTH, MAX_WIDTH = 20, 85

# Workspace tampon, le temps de vider et reconstruire à plat. Nom improbable pour
# ne heurter aucun bureau réel ; sway détruit un workspace vide tout seul.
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


# --- utilitaires d'arbre -----------------------------------------------------
def leaves_of(node):
    """Feuilles-fenêtres tuilées sous `node` (ignore le flottant)."""
    out = []
    for child in node.nodes:            # .nodes = tuilé ; .floating_nodes = flottant
        if child.nodes:
            out.extend(leaves_of(child))
        else:
            out.append(child)
    return out


class Accordion:
    def __init__(self):
        self.saved = load_width()
        self.master = {}        # nom de workspace -> con_id de la maître
        self.busy = False       # garde de réentrance pendant qu'on émet des commandes
        self._pending = False   # une normalisation est déjà programmée (debounce)

    # --- décisions -----------------------------------------------------------
    def manageable(self, ws):
        """Feuilles à gérer, ou None si on laisse sway tranquille."""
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
        if right.id != master_id or right.nodes:      # la maître doit être une feuille à droite
            return False
        left_ids = [l.id for l in leaves_of(left)] if left.nodes else [left.id]
        if set(left_ids) != set(stack_ids):
            return False
        if len(stack_ids) > 1 and left.layout != "splitv":
            return False
        return True

    def capture_width(self, ws, master_id):
        """Relit la largeur courante de la maître et la persiste si l'utilisateur
        l'a changée. Appelé uniquement quand la forme est déjà canonique."""
        m = ws.find_by_id(master_id)
        if not m or ws.rect.width <= 0:
            return
        ppt = round(100 * m.rect.width / ws.rect.width)
        if MIN_WIDTH <= ppt <= MAX_WIDTH and ppt != self.saved:
            self.saved = ppt
            save_width(ppt)

    # --- reconstruction ------------------------------------------------------
    async def rebuild(self, ws_name, master_id, stack_ids, focus_id):
        # On NE PEUT PAS aplatir en place : `move ... to workspace current`
        # insère au niveau du conteneur focalisé (souvent profond), et sway ne
        # résorbe pas les conteneurs à enfant unique laissés par les
        # réarrangements précédents — ils s'empilent et l'arbre enfle sans fin.
        # La parade fiable : vider entièrement le workspace vers un ws temporaire
        # (ce qui résorbe TOUT l'échafaudage) puis rapatrier les fenêtres à plat.
        order = stack_ids + [master_id]     # maître en dernier => la plus à droite
        cmds = []
        # 1. tout sortir -> le workspace se vide, ses conteneurs parasites meurent
        for wid in order:
            cmds.append(f"[con_id={wid}] move container to workspace {TEMP_WS}")
        # 2. tout ramener à plat, dans l'ordre
        for wid in order:
            cmds.append(f"[con_id={wid}] move container to workspace {ws_name}")
        # 3. emballer la pile dans un conteneur vertical (marque sur la 1re, scinde,
        #    glisse les autres à côté de la marque)
        s0 = stack_ids[0]
        cmds.append(f"[con_id={s0}] mark --add _acc_anchor")
        cmds.append(f"[con_id={s0}] splitv")
        for sid in stack_ids[1:]:
            cmds.append(f"[con_id={sid}] move container to mark _acc_anchor")
        cmds.append(f"[con_id={s0}] unmark _acc_anchor")
        # 4. largeur mémorisée + focus rendu à la fenêtre d'origine (rebascule
        #    aussi la vue sur le bon workspace après le détour par le ws temporaire)
        cmds.append(f"[con_id={master_id}] resize set width {self.saved} ppt")
        cmds.append(f"[con_id={focus_id}] focus")

        self.busy = True
        try:
            await self.i3.command("; ".join(cmds))
            await asyncio.sleep(0.04)   # laisse les événements induits se vider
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
            self.capture_width(ws, master_id)     # idempotent : rien à reconstruire
            return
        await self.rebuild(ws.name, master_id, stack_ids, foc.id)

    # --- ordonnancement (debounce) ------------------------------------------
    def schedule(self):
        if self._pending:
            return
        self._pending = True
        asyncio.get_running_loop().call_later(0.05, self._fire)

    def _fire(self):
        self._pending = False
        asyncio.ensure_future(self.normalize())

    # --- gestionnaires d'événements -----------------------------------------
    async def on_focus(self, i3, event):
        """Promotion accordéon : la fenêtre focalisée passe maître, par swap."""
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
            self.schedule()          # rien à promouvoir, ou état inconnu → normaliser
            return
        stack_ids = [i for i in ids if i != master_id]
        if not self.is_canonical(ws, master_id, stack_ids):
            self.schedule()
            return
        # On fige d'abord la largeur que l'utilisateur a pu donner à la maître
        # actuelle, pour ne pas la perdre en promouvant.
        self.capture_width(ws, master_id)
        # Chemin rapide : `swap` échange position ET géométrie, donc la fenêtre
        # promue prend le grand créneau telle quelle — surtout PAS de `resize`
        # derrière, qui réimposerait la largeur par défaut et annulerait le
        # redimensionnement de l'utilisateur.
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
        """Nouvelle / fermée / déplacée / changement de workspace → normaliser."""
        self.schedule()

    # --- sondage de largeur --------------------------------------------------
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

    # --- boucle principale ---------------------------------------------------
    async def run(self):
        # Écrire le PID tôt : c'est ce fichier que le bouton Waybar (accordion.sh)
        # lit pour savoir si le mode est actif — plus fiable qu'un `pgrep -f`, qui
        # peut heurter n'importe quelle ligne de commande contenant le chemin.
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
        await self.normalize()      # met en forme l'état de départ
        await self.i3.main()


if __name__ == "__main__":
    asyncio.run(Accordion().run())
