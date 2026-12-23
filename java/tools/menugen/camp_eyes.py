"""Build the camp plush from the finished bar mesh. Run after a plush revision."""
from pathlib import Path
from math import dist

models = Path(__file__).resolve().parents[3] / "42/media/models_X/knoxmenu"
lines = (models / "bar_raccoon.x").read_text(encoding="ascii").splitlines()


def section(name):
    start = next(i for i, line in enumerate(lines) if line.strip() == name + " {")
    count = int(lines[start + 1].strip(" ;"))
    if count != 16560:
        raise ValueError("Revisit eye mapping for the new plush topology")
    return start + 2


def values(i):
    return tuple(map(float, lines[i].strip().rstrip(";,").split(";")))


# The camp has no glass shader. Map a small group of outward-facing facets
# on each bead to the ivory swatch, keeping the fire tint and shadow response.
uv = section("MeshTextureCoords c1")
normals = section("MeshNormals")
vertices = section("Mesh raccoon")
spots = [0, 0]
for i in range(0, 16560, 3):
    u, v = values(uv + i)
    if abs(u * 2048 - 1490) > 33 or abs(v * 4096 - 1878) > 33:
        continue
    face = [values(normals + i + j) for j in range(3)]
    mean = tuple(sum(axis) / 3 for axis in zip(*face))
    if dist(mean, (.45, .39, .78)) > .24:
        continue
    spots[int(values(vertices + i)[0] > .041)] += 1
    for j, (x, y) in enumerate(((1576, 1832), (1592, 1832), (1584, 1848))):
        k = uv + i + j
        lines[k] = f"{x / 2048:.8f};{y / 4096:.8f};{lines[k][-1]}"

if spots[0] != spots[1] or not 3 <= spots[0] <= 7:
    raise ValueError(f"Unexpected catchlight faces {spots}")
(models / "camp_raccoon.x").write_bytes(("\n".join(lines) + "\n").encode("ascii"))
