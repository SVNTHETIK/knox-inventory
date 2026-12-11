# The first run window's pictures (2026-11-17, the author: "переноси в игру ... максимально схоже с макетом"),
# .claude/mockups/first_run - what the mockup's canvas drew with gradients and the logo's own picture:
#   glow      a soft round glow (the menu cards' warm / cold light under the mouse)
#   veil      the dark under the end's logo (a radial gradient, 60 -> 820 px of 820)
#   vignette  the veil over the menu, darker to the corners (the mockup's .5 -> .78 radial)
#   shadow    a blurred box for 9 slices: the cards' and the window's shadows and glows (blur 40 px)
#   flake     a soft snowflake (the bar card's gust)
#   streak    a spark's streak (the camp card's sparks)
#   hgrad / vgrad   a straight fade, left to right / top to bottom
#   logo_*    Knox's logo (tools/art/knox_logo_clear[_winter].png, 2240 x 760) in parts: K, N, O as they are; the X,
#             INVENTORY and the whole as white masks (tinted with the skin's colour in the game)
# Run: python tools/make_first_run_art.py  (needs Pillow and numpy)
import os
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, '42', 'media', 'ui', 'firstrun')
ART = os.path.join(ROOT, 'tools', 'art')
os.makedirs(OUT, exist_ok=True)


def save(name, rgba):
    Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), 'RGBA').save(os.path.join(OUT, name + '.png'), optimize=True)


def white(alpha):
    h, w = alpha.shape
    out = np.zeros((h, w, 4), np.float64)
    out[..., :3] = 255
    out[..., 3] = alpha * 255
    return out


def radial(n):
    c = (n - 1) / 2
    y, x = np.mgrid[0:n, 0:n]
    return np.hypot(x - c, y - c) / (n / 2)


# glow: the mockup's 17 stops, alpha (1 - t)^3
t = np.clip(radial(256), 0, 1)
save('glow', white((1 - t) ** 3))
# veil: 1 inside 60/820, to 0 at the edge, straight
save('veil', white(np.clip((1 - t) / (1 - 60 / 820), 0, 1)))
# vignette: over a 0.5 black plate it makes the mockup's 0.5 -> 0.78 to the corners
y, x = np.mgrid[0:256, 0:256]
u, v = (x - 127.5) / 127.5, (y - 127.5) / 127.5
save('vignette', white(0.56 * np.clip(np.hypot(u, v) / np.sqrt(2), 0, 1)))
# shadow: a box 60..196 of 256, blurred (gaussian, sigma 20 = a 40 px CSS blur)
box = np.zeros((256, 256))
box[60:196, 60:196] = 1
k = np.exp(-0.5 * (np.arange(-80, 81) / 20.0) ** 2)
k /= k.sum()
blur = np.apply_along_axis(lambda r: np.convolve(r, k, 'same'), 0, box)
blur = np.apply_along_axis(lambda r: np.convolve(r, k, 'same'), 1, blur)
save('shadow', white(blur / blur.max()))
# flake: the mockup's stops (225,235,245,1) -> (210,225,240,.55) at .35 -> nothing
t = np.clip(radial(32), 0, 1)
fl = np.zeros((32, 32, 4))
a = np.where(t < 0.35, 1 - (1 - 0.55) * t / 0.35, 0.55 * (1 - (t - 0.35) / 0.65))
for i, (c0, c1, c2) in enumerate(zip((225, 235, 245), (210, 225, 240), (200, 215, 235))):
    fl[..., i] = np.where(t < 0.35, c0 + (c1 - c0) * t / 0.35, c1 + (c2 - c1) * (t - 0.35) / 0.65)
fl[..., 3] = np.clip(a, 0, 1) * 255
save('flake', fl)
# streak: a capsule, 64 x 16, soft edged
y, x = np.mgrid[0:16, 0:64]
cx = np.clip(x + 0.5, 8, 56)
d = np.hypot(x + 0.5 - cx, y + 0.5 - 8)
save('streak', white(np.clip(8 - d, 0, 1)))
# straight fades
save('hgrad', white(np.tile(np.linspace(1, 0, 256), (4, 1))))
save('vgrad', white(np.tile(np.linspace(1, 0, 256)[:, None], (1, 4))))

# the logo's parts (the mockup's BL: its own pixels)
K, N, O = (574, 817), (833, 1053), (1087, 1340)
TOP = (112, 512)
XR = (1350, 1720)
LOW = (530, 625)
XPAD = (1260, 60, 1810, 610)   # the X's texture: room round it for the brush's band (knoxBrushPass's quads)
INV = (560, 1700)
SIL = (560, 100, 1730, 630)
for sfx in ('', '_winter'):
    im = np.asarray(Image.open(os.path.join(ART, 'knox_logo_clear%s.png' % sfx)).convert('RGBA')).astype(np.float64)
    w = '_w' if sfx else ''
    for name, (x0, x1) in (('k', K), ('n', N), ('o', O)):
        save('logo_%s%s' % (name, w), im[TOP[0]:TOP[1], x0:x1])
    if sfx:   # (the winter logo's shape is the clear one's: its masks are the same - only K, N, O differ)
        continue
    al = im[..., 3] / 255
    xm = np.zeros((XPAD[3] - XPAD[1], XPAD[2] - XPAD[0]))
    xm[TOP[0] - XPAD[1]:TOP[1] - XPAD[1], XR[0] - XPAD[0]:XR[1] - XPAD[0]] = al[TOP[0]:TOP[1], XR[0]:XR[1]]
    save('logo_x', white(xm))
    save('logo_inv', white(al[LOW[0]:LOW[1], INV[0]:INV[1]]))
    save('logo_sil', white(al[SIL[1]:SIL[3], SIL[0]:SIL[2]]))
    ys, xs = np.nonzero(al > 0.02)
    print('logo%s ink: x %d..%d, y %d..%d' % (sfx, xs.min(), xs.max(), ys.min(), ys.max()))
print('written to', OUT)
