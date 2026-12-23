"""Check the real Chinese bitmap fonts used by the bar card (16 Dec 2026)."""
import json
from pathlib import Path
import re
import sys


def check(game):
    folder = Path(__file__).resolve().parents[2] / "42/media/lua/shared/Translate"
    labels = json.loads((folder / "CN/IG_UI.json").read_text(encoding="utf-8-sig"))
    captions = {k: v for k, v in labels.items()
                if k.startswith(("IGUI_KnoxWinter_", "IGUI_KnoxSC_Winter_"))}
    if not captions or any(not value.strip() for value in captions.values()):
        raise SystemExit("Missing winter captions")
    used = set("".join(captions.values()))
    fonts = sorted((game / "media/fonts/CN").glob("*x/zomboid*Chinese.fnt"))
    if not fonts:
        raise SystemExit("Chinese game fonts not found")
    for font in fonts:
        source = font.read_text(encoding="utf-8-sig")
        glyphs = {chr(int(i)) for i in re.findall(r"^char\s+id=\s*(\d+)", source, re.M)}
        missing = used - glyphs
        if missing:
            broken = [k for k, v in captions.items() if not missing.isdisjoint(v)]
            raise SystemExit(f"{font.name} missing {ascii(''.join(sorted(missing)))} in {broken}")
    print("Winter CN:", len(used), "glyphs,", len(captions), "labels,", len(fonts), "game fonts")


if __name__ == "__main__":
    check(Path(sys.argv[1]))
