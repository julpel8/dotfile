#!/usr/bin/env python3
"""Fabrique le fond d'écran de swaylock : « Mot de passe : » au-dessus de l'anneau.

swaylock 1.8 ne sait afficher aucun texte tant qu'aucune touche n'est frappée :
il n'existe pas d'option pour une invite au repos. On la peint donc dans
l'image de fond, une par sortie, aux dimensions exactes de celle-ci.

Usage : prompt.py <couleur-fond> <couleur-texte>  (hex RRGGBB, sans #)
Écrit les PNG dans $XDG_RUNTIME_DIR et affiche sur la sortie standard les
arguments `-i <sortie>:<chemin>` à passer à swaylock, un par ligne.
"""
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

TEXTE = "Mot de passe :"
POLICE = os.path.expanduser(
    "~/.local/share/fonts/JetBrainsMonoNerdFont/JetBrainsMonoNerdFont-Regular.ttf"
)
# Doit rester cohérent avec indicator-radius + indicator-thickness du config,
# sinon le texte chevauche l'anneau.
RAYON_ANNEAU = 110 + 12
ECART = 48


def main() -> int:
    fond, texte = ("#" + c for c in sys.argv[1:3])
    sorties = json.loads(
        subprocess.run(
            ["swaymsg", "-t", "get_outputs", "-r"], capture_output=True, check=True
        ).stdout
    )
    runtime = os.environ.get("XDG_RUNTIME_DIR", "/tmp")

    for sortie in sorties:
        echelle = sortie.get("scale", 1) or 1
        largeur = round(sortie["rect"]["width"] * echelle)
        hauteur = round(sortie["rect"]["height"] * echelle)
        image = Image.new("RGB", (largeur, hauteur), fond)
        dessin = ImageDraw.Draw(image)
        police = ImageFont.truetype(POLICE, round(32 * echelle))
        # Ancre « ms » : milieu horizontal, bas du texte — le bas se cale juste
        # au-dessus de l'anneau, centré comme lui sur la sortie.
        dessin.text(
            (largeur / 2, hauteur / 2 - (RAYON_ANNEAU + ECART) * echelle),
            TEXTE,
            font=police,
            fill=texte,
            anchor="ms",
        )
        chemin = os.path.join(runtime, f"swaylock-{sortie['name']}.png")
        image.save(chemin)
        print(f"-i{sortie['name']}:{chemin}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
