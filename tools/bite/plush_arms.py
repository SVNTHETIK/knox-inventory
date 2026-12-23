"""Only the arms of KnoxBite's actor. Read the actual skinned meshes at build time."""
from pathlib import Path
import sys
import struct
import numpy as np

root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / "tools/bite"))
from xmesh import XMesh

def thumb_basis(xyz, idx, thumb):
    """Preserve the volume of the thenar pad as the thumb opposes the palm.

    Solve the differential coordinates once for each of the four nonzero
    weights in this actor. A shared point has a single displacement even
    across UV splits. At runtime only the four joint rotations change.
    """
    palm = xyz * (1.22 * 1500 * .70)
    angle = np.deg2rad(19)
    c, s = np.cos(angle), np.sin(angle)
    palm[:, :2] = palm[:, :2] @ np.array([[c, s], [-s, c]])
    p, unique, remap = np.unique(palm.round(3), axis=0, return_index=True, return_inverse=True)
    w = thumb[unique]
    faces = remap.ravel()[idx.reshape(-1, 3)]
    edge = np.vstack([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    a, b = np.unique(np.sort(edge, axis=1), axis=0).T
    edges = p[a] - p[b]
    stiffness = (10 / np.maximum(.25, np.linalg.norm(edges, axis=1))) ** 1.2
    # Keep the wrist, little-finger side and knuckles fixed. Let the web
    # distribute strain between the thumb tip and the soft part of the palm.
    fixed = (p[:, 0] < 19) | (p[:, 0] > 96) | (p[:, 2] > 0)
    tip = np.clip((p[:, 0] - 80) / 18, 0, 1)
    anchor = np.where(w == 1, .34 * (.1 + .9 * tip**2),
                      np.where(w > 0, .005, np.where(fixed, 2e5, .55)))
    lap = np.zeros((len(p), len(p)))
    lap[a, b] = lap[b, a] = -stiffness
    np.fill_diagonal(lap, anchor - lap.sum(axis=1))
    groups = (w[:, None] == [.25, .50, .75, 1.]).astype(float)
    rhs = ((p - [50, -12, -29]) * anchor[:, None])[:, None, :] * groups[:, :, None]
    force = .5 * (groups[a] + groups[b]) * stiffness[:, None]
    np.add.at(rhs, a, force[:, :, None] * edges[:, None, :])
    np.add.at(rhs, b, -force[:, :, None] * edges[:, None, :])
    basis = np.linalg.solve(lap, rhs.reshape(len(p), -1)).reshape(-1, 4, 3)
    # The relaxed thumb already points 24 degrees away from the knuckles.
    c, s = np.cos(np.deg2rad(24)), np.sin(np.deg2rad(24))
    basis[:, :, [0, 2]] = basis[:, :, [0, 2]] @ np.array([[c, s], [-s, c]])
    basis[np.abs(basis) < .001] = 0
    return basis[remap.ravel()]


with open(root / "42/media/knox/bar_arms.bin", "wb") as out:
    for name in ("Knox_NarratorBody", "Clothes/Knox_JacketRolled"):
        m = XMesh(root / ("42/media/models_X/Skinned/" + name + ".x"))
        rows = m.text.split("TextureCoords c1 {")[1].splitlines()
        uv = np.array([list(map(float, s.split(";")[:2])) for s in rows[2:2+len(m.verts)]])
        for sign, side in ((-1, "Bip01_L_"), (1, "Bip01_R_")):
            wrist = m.bind(side + "Hand")[:3, 3]
            upper = m.weights(side + "UpperArm")
            x = m.verts[:, 0] * -sign
            # The shirt hides the body below the cuff. Keep the whole jacket sleeve
            # up to the shoulder so panning up at minimum zoom cannot reveal a cut.
            if name == "Knox_NarratorBody":
                keep = x > .31
            else:
                keep = (x > .09) & (m.verts[:, 1] > .69) & ((x > .13) | (upper > .8))
            faces = m.faces[np.all(keep[m.faces], axis=1)]
            ids, idx = np.unique(faces.ravel(), return_inverse=True)
            xyz = (m.verts[ids] - wrist) * [-sign, 1, 1]
            normals = m.normals[ids] * [-sign, 1, 1]
            # Both roll bones follow the forearm with the jacket buttoned.
            thumb, fingers = [m.weights(side + bone)[ids] for bone in ("Finger0", "Finger1")]
            hand = (m.weights(side + "Hand")[ids] + thumb + fingers).clip(0, 1)
            out.write(struct.pack(">ii", len(ids), idx.size))
            out.write(np.column_stack([xyz, normals, uv[ids], hand, thumb, fingers]).astype(">f4").tobytes())
            out.write(idx.reshape(-1, 3)[:, ::-1].astype(">i4").tobytes())
            out.write(upper[ids].astype(">f4").tobytes())
            if name == "Knox_NarratorBody":
                out.write(thumb_basis(xyz, idx, thumb).astype(">f4").tobytes())
