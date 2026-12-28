from pathlib import Path
from PIL import Image
import glob, os
for p in sorted(glob.glob(str(Path(__file__).resolve().parents[3] / "godot_warcraft3/.local/motion/ak-f-*.png")))[:3]+sorted(glob.glob(str(Path(__file__).resolve().parents[3] / "godot_warcraft3/.local/motion/leo-f-*.png")))[:2]:
    print(os.path.basename(p), Image.open(p).size, Image.open(p).mode)
for p in [str(Path(__file__).resolve().parents[3] / "godot_warcraft3/.local/motion/akali-review.png"),str(Path(__file__).resolve().parents[3] / "godot_warcraft3/.local/motion/leona-review.png")]:
    print(os.path.basename(p), Image.open(p).size)
