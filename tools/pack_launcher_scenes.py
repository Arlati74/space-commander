#!/usr/bin/env python3
"""Turns the pictures from make_launcher_scenes.gd into the layers the launcher draws.

tools/pack_launcher_scenes.py FOLDER     (needs Pillow and numpy)

For each scene, in launcher/art: NAME.webp is the place, NAME_0.webp the near ship and
NAME_1.webp the far one, cut out, each with NAME_0f.webp, the light of its engines, to be
added on top. scenes.json says where each piece goes, as parts of the picture's size.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "launcher", "art")
ORDER = ["relay", "dusk", "titan", "frost", "station"]


def main():
    folder, places = sys.argv[1], {}

    def load(name):
        return Image.open(os.path.join(folder, name + ".png")).convert("RGB")

    for scene in ORDER:
        load(f"{scene}_place").save(os.path.join(ART, f"{scene}.webp"), quality=86, method=6)
        places[scene] = []
        for n in range(2):
            black, white, lit = (np.asarray(load(f"{scene}_{n}_{kind}"), np.int32) for kind in ("black", "white", "lit"))
            clear = int((white[4, 4] - black[4, 4]).max())  # not 255, because of the game's tone curve
            alpha = 255 - np.clip((white - black).max(axis=2) * 255 // clear, 0, 255)
            alpha[alpha < 6] = 0
            color = np.clip(black * 255 // np.maximum(alpha, 1)[..., None], 0, 255)
            flame = Image.fromarray(np.clip(lit - black, 0, 255).astype(np.uint8))
            # The game's bloom, which can't be taken apart from the place
            wide = flame.reduce(4).filter(ImageFilter.GaussianBlur(9 if n == 0 else 4)).resize(flame.size, Image.BILINEAR)
            flame = np.clip(np.asarray(flame, np.int32) + np.asarray(wide, np.int32) * 3 // 4, 0, 255)
            flame = np.clip(flame - 3, 0, 255)
            seen = (alpha > 0) | (flame.max(axis=2) > 0)
            rows, cols = np.flatnonzero(seen.any(axis=1)), np.flatnonzero(seen.any(axis=0))
            top, bottom, left, right = max(rows[0] - 2, 0), rows[-1] + 3, max(cols[0] - 2, 0), cols[-1] + 3
            cut = np.dstack([color, alpha]).astype(np.uint8)[top:bottom, left:right]
            Image.fromarray(cut, "RGBA").save(os.path.join(ART, f"{scene}_{n}.webp"), quality=90, method=6)
            Image.fromarray(flame.astype(np.uint8)[top:bottom, left:right]).save(os.path.join(ART, f"{scene}_{n}f.webp"), quality=80, method=6)
            tall, across = alpha.shape
            places[scene].append([round(float(v), 5) for v in
                                  (left / across, top / tall, cut.shape[1] / across, cut.shape[0] / tall)])
    with open(os.path.join(ART, "scenes.json"), "w") as f:
        json.dump(places, f, indent=1)


if __name__ == "__main__":
    main()
