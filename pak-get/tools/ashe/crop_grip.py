from PIL import Image
from pathlib import Path
root=(Path(__file__).resolve().parents[3] / "pak-get/tools")
for name in ["closeup-idle-front","closeup-idle-side2"]:
    im=Image.open(root/(name+".png"))
    # crop around the bow hand / grip area
    box=(560,200,1000,650) if name.endswith("front") else (500,250,980,700)
    im.crop(box).resize(((box[2]-box[0])*2,(box[3]-box[1])*2),Image.Resampling.LANCZOS).save(root/(name+"-grip.png"))
    print(name,box)
