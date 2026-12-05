#!/usr/bin/env python3
"""Range une fois l'espace de travail en « maître-pile » : la fenêtre active
large à gauche, les autres empilées dans une colonne étroite à droite, toutes
visibles.

    workspace (splith)
    ├── fenêtre_active        ← gauche, largeur = WIDTH ppt
    └── conteneur (splitv)   ← la pile, colonne droite étroite
        ├── fenêtre_1
        └── fenêtre_…

Contrairement au daemon accordion.py (qui écoutait les événements et remettait
l'arbre en forme sans arrêt), ce script agit UNE FOIS puis rend la main : sway
retuile ensuite normalement. Pas de daemon, donc pas besoin de toucher à
`focus_follows_mouse`.

Usage : master-layout.py [largeur_en_ppt]   (défaut 62, borné à 20-85)

Dépend de python3-i3ipc.
"""

import sys

from i3ipc import Connection

DEFAULT_WIDTH = 78          # ppt de la maître ; la pile prend le reste
MIN_WIDTH, MAX_WIDTH = 20, 90

# Workspace tampon, le temps de vider et reconstruire à plat. Nom improbable pour
# ne heurter aucun bureau réel ; sway détruit un workspace vide tout seul.
TEMP_WS = "__master_tmp"


def leaves_of(node):
    """Feuilles-fenêtres tuilées sous `node` (ignore le flottant)."""
    out = []
    for child in node.nodes:            # .nodes = tuilé ; .floating_nodes = flottant
        if child.nodes:
            out.extend(leaves_of(child))
        else:
            out.append(child)
    return out


def is_canonical(ws, master_id, stack_ids):
    """L'arbre a-t-il déjà la forme voulue, à la place du maître près ?"""
    if ws.layout != "splith" or len(ws.nodes) != 2:
        return False
    left, right = ws.nodes
    if left.nodes:                      # la maître doit être une feuille, à gauche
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
    if not foc or foc.nodes:            # rien de focalisé, ou un conteneur
        return
    ws = foc.workspace()
    if not ws:
        return

    leaves = leaves_of(ws)
    if len(leaves) < 2:                 # une seule fenêtre : rien à ranger
        return
    if any(getattr(l, "fullscreen_mode", 0) == 1 for l in leaves):
        return

    master_id = foc.id
    stack_ids = [l.id for l in leaves if l.id != master_id]

    # Chemin rapide : la forme est déjà bonne, seule la fenêtre maître change.
    # `swap` échange position ET géométrie : la fenêtre promue arrive dans le
    # grand créneau mais avec SA taille de vignette, et la pile hérite de la
    # largeur de l'ancienne maître. On relit donc la largeur AVANT l'échange et
    # on la réimpose après — c'est bien la largeur mesurée, pas la valeur par
    # défaut, sinon un réglage manuel serait écrasé à chaque promotion.
    if is_canonical(ws, master_id, stack_ids):
        current_master = ws.nodes[0]
        if current_master.id == master_id:
            return                      # déjà en place, rien à faire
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

    # Reconstruction complète. On NE PEUT PAS aplatir en place : `move ... to
    # workspace current` insère au niveau du conteneur focalisé (souvent profond),
    # et sway ne résorbe pas les conteneurs à enfant unique laissés derrière — ils
    # s'empilent et l'arbre enfle. La parade : vider entièrement le workspace vers
    # un ws temporaire (ce qui résorbe TOUT l'échafaudage) puis rapatrier à plat.
    order = [master_id] + stack_ids     # maître en premier => la plus à gauche
    cmds = []
    for wid in order:
        cmds.append(f"[con_id={wid}] move container to workspace {TEMP_WS}")
    # Le workspace lui-même peut être en `splitv` (colonnes empilées) : sans le
    # remettre en `splith`, la pile se retrouve AU-DESSUS de la maître au lieu
    # d'être À CÔTÉ. On le fait MAINTENANT, pendant qu'il est vide : `layout`
    # n'accepte pas de critère et agit sur le parent de la fenêtre focalisée —
    # appliqué plus tard, il emballerait les fenêtres dans un conteneur de plus
    # au lieu de changer le workspace. Sur un workspace vide et focalisé, il
    # vise le workspace lui-même.
    cmds.append(f"workspace --no-auto-back-and-forth {ws.name}")
    cmds.append("layout splith")
    for wid in order:
        cmds.append(f"[con_id={wid}] move container to workspace {ws.name}")
    # Emballer la pile dans un conteneur vertical : marque sur la 1re, scinde,
    # glisse les autres à côté de la marque.
    s0 = stack_ids[0]
    cmds.append(f"[con_id={s0}] mark --add _master_anchor")
    cmds.append(f"[con_id={s0}] splitv")
    for sid in stack_ids[1:]:
        cmds.append(f"[con_id={sid}] move container to mark _master_anchor")
    cmds.append(f"[con_id={s0}] unmark _master_anchor")
    # Largeur voulue, puis focus rendu à la maître (rebascule aussi la vue sur le
    # bon workspace après le détour par le ws temporaire).
    cmds.append(f"[con_id={master_id}] resize set width {width_arg()} ppt")
    cmds.append(f"[con_id={master_id}] focus")

    i3.command("; ".join(cmds))


if __name__ == "__main__":
    main()
