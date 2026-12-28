from PIL import Image
from pathlib import Path
root=(Path(__file__).resolve().parents[3] / "pak-get/tools")
im=Image.open(root/"grip2-rear.png")
box=(0,120,760,640)
im.crop(box).resize(((box[2]-box[0])*2,(box[3]-box[1])*2),Image.Resampling.LANCZOS).save(root/"grip2-rear-crop.png")
im=Image.open(root/"grip2-front.png")
box=(300,200,1100,760)
im.crop(box).resize(((box[2]-box[0])*2,(box[3]-box[1])*2),Image.Resampling.LANCZOS).save(root/"grip2-front-crop.png")
im=Image.open(root/"grip2-top.png")
box=(350,250,1000,760)
im.crop(box).resize(((box[2]-box[0])*2,(box[3]-box[1])*2),Image.Resampling.LANCZOS).save(root/"grip2-top-crop.png")
