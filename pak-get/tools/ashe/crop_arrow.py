from PIL import Image
from pathlib import Path
m=(Path(__file__).resolve().parents[3] / "pak-get/godot_warcraft3-copy/.local/motion")
root=(Path(__file__).resolve().parents[3] / "pak-get/tools")
im=Image.open(m/"arrow-a1-Attack1-200.png")
box=(590,240,800,420)
im.crop(box).resize(((box[2]-box[0])*5,(box[3]-box[1])*5),Image.Resampling.LANCZOS).save(root/"arrow-draw-hands.png")
im=Image.open(m/"arrow-idle-Idle1-4667.png")
box=(590,250,800,430)
im.crop(box).resize(((box[2]-box[0])*5,(box[3]-box[1])*5),Image.Resampling.LANCZOS).save(root/"arrow-idle-hands.png")
im=Image.open(m/"arrow-a1-Attack1-450.png")
im.crop(box).resize(((box[2]-box[0])*5,(box[3]-box[1])*5),Image.Resampling.LANCZOS).save(root/"arrow-release-hands.png")
print("ok")
