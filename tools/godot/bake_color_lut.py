"""Erzeugt die 33³-Farbkorrektur als verlustfreien Streifen aus RGB-Schnitten."""
from pathlib import Path

from PIL import Image

SIZE = 33
OUT = Path(__file__).resolve().parents[2] / "godot/rendering/rallye_vivid.png"


def grade(rgb):
    # Leichte S-Kurve mit festen Endpunkten. Die neutrale Grauachse bleibt neutral.
    base = [v + 0.26 * v * (1 - v) * (2 * v - 1) for v in rgb]
    luma = sum(v * w for v, w in zip(base, (0.2126, 0.7152, 0.0722)))
    low, high = min(base), max(base)
    if high > low:
        # Verfügbarer Abstand zum RGB-Würfelrand entlang derselben Farbrichtung.
        room = min(luma / (luma - low), (1 - luma) / (high - luma)) - 1
        boost = 0.60 * (1 - (high - low)) * (0.55 + 1.8 * luma * (1 - luma))
        if room > 0 and boost > 0:
            gain = 1 + boost * room / (boost + room)
            base = [luma + (v - luma) * gain for v in base]
    return tuple(round(v * 255) for v in base)


if __name__ == "__main__":
    image = Image.new("RGB", (SIZE * SIZE, SIZE))
    # Rot wächst innerhalb des Schnitts nach rechts, Grün nach unten, Blau von Schnitt zu Schnitt.
    for blue in range(SIZE):
        for green in range(SIZE):
            for red in range(SIZE):
                rgb = (red / (SIZE-1), green / (SIZE-1), blue / (SIZE-1))
                image.putpixel((blue * SIZE + red, green), grade(rgb))
    image.save(OUT, optimize=True)
