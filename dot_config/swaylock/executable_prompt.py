#!/usr/bin/env python3
"""Builds the swaylock background: "Password:" above the ring.

swaylock 1.8 cannot show any text until a key is pressed: there is no option
for a prompt at rest. So we paint it into the background image, one per
output, at the exact size of that output.

Usage: prompt.py <background-colour> <text-colour>  (hex RRGGBB, no #)
Writes the PNG files to $XDG_RUNTIME_DIR and prints the `-i <output>:<path>`
arguments to pass to swaylock, one per line.
"""
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

TEXT = "Mot de passe :" if os.environ.get("LANG", "").startswith("fr") else "Password:"
FONT = os.path.expanduser(
    "~/.local/share/fonts/JetBrainsMonoNerdFont/JetBrainsMonoNerdFont-Regular.ttf"
)
# Must match indicator-radius + indicator-thickness of the config, otherwise
# the text overlaps the ring.
RING_RADIUS = 110 + 12
GAP = 48


def main() -> int:
    background, colour = ("#" + c for c in sys.argv[1:3])
    outputs = json.loads(
        subprocess.run(
            ["swaymsg", "-t", "get_outputs", "-r"], capture_output=True, check=True
        ).stdout
    )
    runtime = os.environ.get("XDG_RUNTIME_DIR", "/tmp")

    for output in outputs:
        scale = output.get("scale", 1) or 1
        width = round(output["rect"]["width"] * scale)
        height = round(output["rect"]["height"] * scale)
        image = Image.new("RGB", (width, height), background)
        draw = ImageDraw.Draw(image)
        font = ImageFont.truetype(FONT, round(32 * scale))
        # Anchor "ms": horizontal middle, text bottom. The bottom sits just
        # above the ring, centred on the output like the ring.
        draw.text(
            (width / 2, height / 2 - (RING_RADIUS + GAP) * scale),
            TEXT,
            font=font,
            fill=colour,
            anchor="ms",
        )
        path = os.path.join(runtime, f"swaylock-{output['name']}.png")
        image.save(path)
        print(f"-i{output['name']}:{path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
