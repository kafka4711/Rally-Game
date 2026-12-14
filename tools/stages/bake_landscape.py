"""Erzeugt kachelbare Bodenproben mit 4 m Kantenlänge und eine gemeinsame Reliefkarte."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

OUT = Path(__file__).resolve().parents[2] / "godot/landscape"
SIZE = 512
rng = np.random.default_rng(4331)
y, x = np.indices((SIZE, SIZE))


def noise(radius):
    field = gaussian_filter(rng.normal(size=x.shape), radius, mode="wrap")
    return field / field.std()


def sample(color, variation):
    return np.array(color)[None, None, :] + variation[:, :, None]


def save(name, value):
    Image.fromarray(np.uint8(np.clip(value, 0, 255))).save(OUT / (name + ".jpg"), quality=93)


def stone():
    # Vereinzelte Splitter sitzen in einer feineren, sandigen Matrix. Fugen laufen nicht durch die ganze Kachel.
    sand = noise(0.7)*7 + noise(3.2)*4 + noise(24)*4
    color = sample([134, 123, 110],sand)
    relief = 0.30 + noise(1.0)*0.032
    for count, max_radius in [(4200, 4.0), (870, 8.0), (190, 15.0)]:
        sites = rng.uniform(0, SIZE, (count, 2))
        warped = np.stack([(x + noise(5)*0.8) % SIZE, (y + noise(5)*0.8) % SIZE], -1)
        _, idx = cKDTree(sites, boxsize=SIZE).query(warped)
        delta = (warped-sites[idx]+SIZE/2) % SIZE - SIZE/2
        angle = rng.uniform(0,2*np.pi,count)[idx]
        u = delta[:,:,0]*np.cos(angle) + delta[:,:,1]*np.sin(angle)
        v = delta[:,:,1]*np.cos(angle) - delta[:,:,0]*np.sin(angle)
        radius = rng.uniform(0.27,1.0,count)[idx]*max_radius
        u /= radius
        v /= radius*rng.uniform(0.37,0.82,count)[idx]
        outline = np.maximum(np.abs(u)*0.85+np.abs(v)*0.42,np.abs(v+u*0.15)+np.abs(u)*0.24)
        mask = np.clip((1-outline)*radius*0.9,0,1)
        crown = np.minimum(1-outline,0.55+0.12*u-0.09*v)
        stone_color = sample([146,138,130],rng.normal(0,14,count)[idx] + noise(0.5)*7 + crown*17)
        color = color*(1-mask[:,:,None]) + stone_color*mask[:,:,None]
        relief += mask*(0.02+0.65*np.maximum(crown,0)*radius/15)
    return color, relief


def meadow():
    # Abgestufte Halme mit dunkler Unterlage. Die Überläufe schließen die Kachel nahtlos.
    floor = sample([121, 105, 75], noise(6)*10 + noise(0.8)*7)
    image = Image.fromarray(np.uint8(np.clip(floor, 0, 255)))
    height = Image.fromarray(np.uint8(np.clip(88+noise(4)*10, 0, 255)))
    brush, bump = ImageDraw.Draw(image), ImageDraw.Draw(height)
    for _ in range(26000):
        a, b = rng.integers(0, SIZE, 2)
        angle = rng.uniform(-np.pi, np.pi)
        length = rng.uniform(2, 17)
        end = np.array([a + length*np.cos(angle), b + length*np.sin(angle)])
        width = int(rng.choice([1, 1, 2]))
        value = rng.uniform(-24, 28)
        tone = tuple(np.uint8(np.array([141, 132, 90]) + value))
        for dx in ([0, SIZE, -SIZE] if a < 18 or a > SIZE-18 else [0]):
            for dy in ([0, SIZE, -SIZE] if b < 18 or b > SIZE-18 else [0]):
                line = (int(a+dx), int(b+dy), int(end[0]+dx), int(end[1]+dy))
                brush.line(line, fill=tone, width=width)
                bump.line(line, fill=int(150+value), width=width)
    return np.asarray(image), np.asarray(height)/255


def main():
    rock, rock_h = stone()
    straw, straw_h = meadow()
    humus = sample([89, 84, 55], noise(0.6)*11 + noise(2)*9 + noise(12)*8)
    moss = np.clip(noise(13)*0.6 + noise(1)*0.16, 0, 1)
    humus += moss[:, :, None]*[16, 26, 4]
    soil_h = np.clip(0.4 + noise(2)*0.10 + moss*0.25, 0, 1)
    save("granit", rock)
    save("trockenrasen", straw)
    save("waldboden", humus)
    Image.fromarray(np.uint8(np.clip(np.stack([rock_h, straw_h, soil_h], -1), 0, 1)*255)).save(OUT / "bodenrelief.png")


if __name__ == "__main__":
    main()
