from PIL import Image
from pathlib import Path
root=(Path(__file__).resolve().parents[3] / "pak-get/tools")
im=Image.open(root/"closeup-idle-front.png")
box=(540,200,960,560)
im.crop(box).resize(((box[2]-box[0])*2,(box[3]-box[1])*2),Image.Resampling.LANCZOS).save(root/"closeup-grip-final.png")
im=Image.open(root/"grip2-bottom.png")
box=(420,230,1120,760)
im.crop(box).resize(((box[2]-box[0])*2,(box[3]-box[1])*2),Image.Resampling.LANCZOS).save(root/"closeup-grip-axial.png")
print("ok")
