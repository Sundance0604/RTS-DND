from pathlib import Path
from PIL import Image

ROOT = (Path(__file__).resolve().parents[3] / "pak-get/godot_warcraft3-copy/.local/motion")
OUT = (Path(__file__).resolve().parents[3] / "pak-get/LOLBIND/ashe/ashe-review.png")
OUT.parent.mkdir(parents=True, exist_ok=True)
SIZE = (404, 380)
# 82-bone retarget + BG3 longbow/arrow. Sources are 1440x810 UI-free frames
# from render_ashe_arrow.gd (BOW attack-group camera). Each crop is 585x580.
PANELS = [
    ("arrow-idle-Idle1-4667.png", (425, 170, 1010, 750)),
    ("arrow-run-Run-2520.png", (425, 170, 1010, 750)),
    ("arrow-a1-Attack1-200.png", (470, 110, 1055, 690)),
    ("arrow-s1-Spell1-000.png", (455, 180, 1040, 760)),
]
sheet = Image.new("RGB", (SIZE[0] * len(PANELS), SIZE[1]), (11, 20, 27))
for i, (name, crop) in enumerate(PANELS):
    panel = Image.open(ROOT / name).convert("RGB").crop(crop).resize(SIZE, Image.Resampling.LANCZOS)
    sheet.paste(panel, (i * SIZE[0], 0))
sheet.save(OUT)
print(OUT, sheet.size)
