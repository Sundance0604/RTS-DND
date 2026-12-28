from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = (Path(__file__).resolve().parents[3] / "pak-get/godot_warcraft3-copy/.local/motion")
OUT = (Path(__file__).resolve().parents[3] / "pak-get/tools/ashe-contact.png")
CLIPS = [
    ("Attack1", "107"), ("Attack2", "107"), ("Crit", "107"), ("Spell1_In", "017"), ("Spell1", "092"),
    ("Spell2", "092"), ("Spell3", "083"), ("Spell4", "107"), ("Channel_Wndup", "050"), ("Channel", "050"),
    ("Idle1", "467"), ("Idle2", "330"), ("Idle3", "200"), ("Run", "360"), ("Run2", "450"),
    ("Idle4", "320"), ("Idle5", "300"), ("Run3", "450"), ("Dance", "340"), ("Death", "097"),
    ("Laugh", "158"), ("Taunt", "220"), ("Joke", "447"), ("Taunt_Lissandra", "220"), ("Taunt_Sejuani", "220"),
]

crop = (400, 50, 1040, 770)
thumb = (256, 288)
label_h = 24
cols, rows = 5, 5
margin = 16
header_h = 50
cell_w, cell_h = thumb[0], thumb[1] + label_h
W = margin * 2 + cols * cell_w
H = margin * 2 + header_h + rows * cell_h
sheet = Image.new("RGB", (W, H), (11, 20, 27))
draw = ImageDraw.Draw(sheet)
font = ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", 15)
header_font = ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", 24)
draw.text((margin, 10), "ASHE  /  82 BONES  /  25 CLIPS  /  50%", font=header_font, fill=(237, 202, 139))

for idx, (clip, time) in enumerate(CLIPS):
    src = ROOT / f"ashe-f-{clip}-{time}.png"
    img = Image.open(src).convert("RGB").crop(crop).resize(thumb, Image.Resampling.LANCZOS)
    x = margin + (idx % cols) * cell_w
    y = margin + header_h + (idx // cols) * cell_h
    sheet.paste(img, (x, y))
    draw.rectangle((x, y + thumb[1], x + cell_w, y + cell_h), fill=(19, 33, 43))
    draw.text((x + 8, y + thumb[1] + 3), clip, font=font, fill=(225, 237, 240))

sheet.save(OUT)
print(OUT, sheet.size)
