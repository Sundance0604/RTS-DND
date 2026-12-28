from PIL import Image
from pathlib import Path
root=(Path(__file__).resolve().parents[3] / "pak-get")
im=Image.open(root/"godot_warcraft3-copy"/".local"/"motion"/"final-f-Attack1-317.png")
box=(590,230,810,470)
im.crop(box).resize(((box[2]-box[0])*4,(box[3]-box[1])*4),Image.Resampling.LANCZOS).save(root/"tools"/"final-attack1-hands.png")
im=Image.open(root/"godot_warcraft3-copy"/".local"/"motion"/"final-f-Spell1-000.png")
box=(600,330,860,520)
im.crop(box).resize(((box[2]-box[0])*4,(box[3]-box[1])*4),Image.Resampling.LANCZOS).save(root/"tools"/"final-spell1-hands.png")
print("ok")
