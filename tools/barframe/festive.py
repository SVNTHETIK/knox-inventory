"""Build the stand-alone holiday preview. No game launch, save or mod writes.

Usage: python -B tools/barframe/festive.py <empty scratch directory> [rgr]
Pass -Dbar.festive=<same directory> to Harness. The temporary meshes use the
installed game models and the actual bar clips, never bundle them with Knox.
"""
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import clips
import poses
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bite"))
from xmesh import XMesh

MOD = Path(__file__).resolve().parents[2]
BASE = MOD / "42" / "media"
GAME = Path(clips.GAME).parents[1]
SEAT = re.compile(r'{x = (-?[\d.]+), z = (-?[\d.]+), y = (-?[\d.]+), face = (-?[\d.]+), anim = "(\w+)"')


def mesh(path, pose, name):
    """Skin with the .X inverse bind matrices. The hat is rigid on Bip01_Head."""
    source = XMesh(GAME / "models_X" / (name + ".x"))
    uv = source.text.rsplit("MeshTextureCoords", 1)[1].split("}")[0].split("{")[1]
    uv = np.fromstring(uv.replace(";", " ").replace(",", " "), sep=" ")[1:].reshape(-1, 2)
    assert len(uv) == len(source.verts)
    matrix = np.zeros((len(uv), 4, 4))
    if source.skin:
        for b in source.skin:
            bone = pose.world(b["bone"])
            transform = bone @ np.array(b["off"]).reshape(4, 4).T
            matrix[b["idx"]] += np.array(b["w"])[:, None, None] * transform
    else:
        matrix[:] = pose.world("Bip01_Head")
    assert np.allclose(matrix[:, 3, 3], 1, atol=.002)
    mirror = np.array([1., 1., -1.])
    pos = np.einsum("ijk,ik->ij", matrix[:, :3, :3], source.verts) + matrix[:, :3, 3]
    normal = np.einsum("ijk,ik->ij", matrix[:, :3, :3], source.normals)
    with path.open("w", encoding="ascii") as f:
        def array(a, fmt="%.6f"):
            print(f"{len(a)};", file=f)
            np.savetxt(f, a, fmt=fmt, delimiter=";", newline=";,\n")
        print("xof 0303txt 0032\n Mesh preview {", file=f)
        array(pos * mirror * poses.SCALE)
        array(np.column_stack((np.full(len(source.faces), 3), source.faces[:, ::-1])), "%d")
        print(" MeshNormals {", file=f)
        array(normal * mirror)
        print(" }\n MeshTextureCoords {", file=f)
        array(uv)
        print(" }\n}", file=f)


def build(root, colours):
    if root.is_relative_to(MOD) or root.is_relative_to(GAME.parent):
        raise SystemExit("Use a scratch directory outside both the game and mod")
    assets = root / "media"
    for folder in ("models_X", "textures", "knox"):
        (assets / folder).mkdir(parents=True, exist_ok=True)
    idle = poses.Pose(clips.Clip("Bob_Idle"))
    clips.GAME = str(BASE / "anims_X/Bob")
    actors = [poses.Pose(clips.Clip(name)) for name in ("Knox_BarStool", "Knox_BarSmoke")] + [idle]
    scene = (BASE / "lua/client/Knox/KnoxMenuSceneBar.lua").read_text(encoding="utf-8")
    seats = SEAT.findall(scene.split("local SEATS = {")[1].split("\n}")[0])
    assert len(seats) == len(actors) and re.fullmatch("[gr]{3}", colours)
    declarations, props = [], []
    for i, (pose, (x, z, y, yaw, _)) in enumerate(zip(actors, seats)):
        if i == 0:
            # Turn the resting cheek toward the counter, clear of the collar.
            pose.turn_world("Bip01_Head", poses.axis_turn((1, 0, 0), 12))
            pose.turn_world("Bip01_Head", poses.axis_turn((0, 0, 1), -32))
        green = colours[i] == "g"
        suffix = "Green" if green else ""
        def part(piece, model, texture, tint="1, 1, 1"):
            # Static preview meshes lack the character pass's doorway occlusion.
            occlusion = (0.73, 1.0, 0.22)[i]
            tint = ", ".join(str(float(c) * occlusion) for c in tint.split(","))
            name = f"BarMock{i}{piece}"
            mesh(assets / "models_X" / (name + ".x"), pose, model)
            declarations.append(f"    model {name}\n    {{\n        mesh = {name},\n"
                                f"        texture = {texture},\n        shader = knoxBar,\n    }}")
            props.append(f'{{id = "kb_{name}", model = "KnoxMenuBarVp.{name}", x = {x}, z = {z}, '
                         f'y = {y}, yaw = {yaw}, tint = {{{tint}}}}},')
        # In B42 Santa trousers use a base-texture layer on the character.
        skin = Image.open(GAME / "textures/Body" / f"MaleBody0{i+1}.png").convert("RGBA")
        layers = ["Trousers_Mesh/Trousers_Santa" + suffix, "Shoes_Socks_Textres/ArmyBoots"]
        masks = GAME / "textures/Clothes/JacketLong/Masks"
        if i != 1:
            # Line both hands through the cuff under the leather's worn patches.
            for hand in ("LeftHand", "RightHand"):
                area = Image.open(masks / (hand + ".png")).convert("RGBA").getchannel("A")
                skin.paste((30, 25, 22, 255), (0, 0, *skin.size), area)
            layers.append("Gloves/LeatherGloves_Black")
        for layer in layers:
            skin.alpha_composite(Image.open(GAME / "textures/Clothes" / (layer + ".png")).convert("RGBA"))
        # JacketLong_Santa masks 3, 5, 13, 14 and 15. Keep the exposed
        # regions from its underlay pack, including gloves and the neckline.
        exposed = ("Head", "Chest", "LeftHand", "RightHand", "LeftLeg",
                   "RightLeg", "LeftFoot", "RightFoot")
        alpha = np.maximum.reduce([np.asarray(Image.open(masks / (key + ".png"))
                                              .convert("RGBA").getchannel("A")) for key in exposed])
        skin.putalpha(Image.fromarray(np.minimum(alpha, np.asarray(skin.getchannel("A")))))
        skin.save(assets / "textures" / f"mockskin{i}.png")
        part("Body", "Skinned/MaleBody", f"mockskin{i}")
        part("Coat", "Skinned/Clothes/Bob_JacketLong", "Clothes/JacketLong/JacketLong_Santa" + suffix)
        part("Hat", "Static/Clothes/M_SantaHat", "Clothes/Hat/SantaHat_" + ("Green" if green else "Red"))
        # The close-up exposes hair clipping through the seam of the Santa hat.
        if i != 0:
            part("Hair", "Skinned/Hair/Bob_Hair_Short", "F_Hair_White", "0.12, 0.085, 0.06")
        if i in (0, 1):
            part("Beard", "Skinned/Beards/Bob_Beard_Full", "F_Hair_White", "0.095, 0.07, 0.05")
        if i == 2:
            part("Bag", "Skinned/BackPacks/M_Duffelbag", "Clothes/Bag/Bag_MedicalBag")
    original = (BASE / "knox/bar_vp.txt").read_text(encoding="utf-8")
    out = original.rsplit("}", 1)[0] + "\n".join(declarations) + "\n}\n"
    (assets / "knox/bar_vp.txt").write_text(out, encoding="utf-8")
    (root / "figures.lua").write_text("\n".join(props) + "\n", encoding="ascii")
    print(f"{len(props)} preview parts in {root}")


if __name__ == "__main__":
    build(Path(sys.argv[1]).resolve(), sys.argv[2] if len(sys.argv)>2 else "rgr")
