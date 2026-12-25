#!/usr/bin/env python3
"""Paints the neon signs and posters of the megacity: art/signs.png.

    tools/make_signs.py FONT_FOLDER

The folder holds Limelight, Monoton, Fascinate, Bungee, Lobster, Yellowtail, Righteous,
Pacifico and Federo as NAME-Regular.ttf, all from Google Fonts (SIL Open Font License).

4096 x 1024. On the left 16 wide signs, four to a row, 512 x 256 each. On the right 8 tall
ones of 256 x 512, and under them 8 posters of the same size. Red is the tube itself, green its
glow, and blue tells which of a sign's two colours it has. Posters are plain pictures.
"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = sys.argv[1]
WIDE = [("COSMO", "Limelight"), ("Starlite", "Lobster"), ("JET SET", "Monoton"), ("ORBIT", "Righteous"),
        ("Moonbeam", "Pacifico"), ("ATOMIC", "Bungee"), ("ROCKET", "Fascinate"), ("Diner", "Yellowtail"),
        ("ELECTRA", "Limelight"), ("NOVA", "Monoton"), ("Swing Club", "Lobster"), ("ROBOTS", "Righteous"),
        ("SATURN", "Limelight"), ("Cocktails", "Yellowtail"), ("TOMORROW", "Federo"), ("RAYS", "Fascinate")]
TALL = [("HOTEL", "Limelight"), ("ROXY", "Bungee"), ("JAZZ", "Limelight"), ("RADIO", "Righteous"),
        ("CLUB", "Fascinate"), ("COMET", "Bungee"), ("LUNA", "Limelight"), ("BAR", "Righteous")]


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name + "-Regular.ttf"), size)


def fit(text, name, wide, tall):
    size = 300
    while size > 20:
        f = font(name, size)
        box = f.getbbox(text)
        if box[2] - box[0] <= wide and box[3] - box[1] <= tall:
            return f, box
        size -= 4
    raise SystemExit("too long: " + text)


def star(draw, x, y, r, points=8, inner=0.32, **how):
    draw.polygon([(x + math.sin(math.pi * k / points) * (r if k % 2 == 0 else r * inner),
                   y - math.cos(math.pi * k / points) * (r if k % 2 == 0 else r * inner)) for k in range(points * 2)], **how)


def neon(letters, extras):
    """Two masks to a sign: tubes of the first colour, and of the second."""
    tube = ImageChops.lighter(letters, extras)
    glow = ImageChops.lighter(tube.filter(ImageFilter.GaussianBlur(16)).point(lambda v: min(255, int(v * 1.5))),
                              tube.filter(ImageFilter.GaussianBlur(5)))
    which = extras.filter(ImageFilter.GaussianBlur(9)).point(lambda v: min(255, v * 4))
    which = ImageChops.subtract(which, letters.filter(ImageFilter.GaussianBlur(6)).point(lambda v: min(255, v * 3)))
    return Image.merge("RGB", (tube, glow, which))


def wide_sign(n, text, name):
    letters, extras = Image.new("L", (512, 256)), Image.new("L", (512, 256))
    a, b = ImageDraw.Draw(letters), ImageDraw.Draw(extras)
    f, box = fit(text, name, 410, 118)
    x, y = 256 - (box[0] + box[2]) / 2, 128 - (box[1] + box[3]) / 2
    a.text((x, y), text, font=f, fill=255)
    frame = n % 4
    if frame == 0:  # speed lines and a star
        for k in range(3):
            b.line([(30 + k * 26, 212 + k * 11), (482 - k * 60, 212 + k * 11)], fill=255, width=4)
        star(b, 440, 40, 27, outline=255, width=4)
        b.line([(30, 40), (390, 40)], fill=255, width=4)
    elif frame == 1:
        b.rounded_rectangle((14, 14, 497, 241), 60, outline=255, width=5)
        b.rounded_rectangle((28, 28, 483, 227), 48, outline=255, width=3)
    elif frame == 2:  # bulbs all round
        for k in range(24):
            for yy in (18, 238):
                b.ellipse((14 + k * 21 - 5 + 1, yy - 5, 14 + k * 21 + 6, yy + 5), fill=255)
        for k in range(1, 10):
            for xx in (17, 496):
                b.ellipse((xx - 5, 18 + k * 22 - 5, xx + 5, 18 + k * 22 + 5), fill=255)
    else:  # an arrow that sweeps around
        b.arc((20, 12, 492, 330), 192, 348, fill=255, width=5)
        b.line([(28, 222), (440, 222)], fill=255, width=5)
        b.polygon([(440, 204), (486, 222), (440, 240)], fill=255)
    return neon(letters, extras)


def tall_sign(n, text, name):
    letters, extras = Image.new("L", (256, 512)), Image.new("L", (256, 512))
    a, b = ImageDraw.Draw(letters), ImageDraw.Draw(extras)
    room = 400 / len(text)
    for k, c in enumerate(text):
        f, box = fit(c, name, 130, room - 14)
        a.text((128 - (box[0] + box[2]) / 2, 56 + room * (k + 0.5) - (box[1] + box[3]) / 2), c, font=f, fill=255)
    if n % 2:
        for k in range(18):
            for x in (26, 230):
                b.ellipse((x - 6, 36 + k * 26 - 6, x + 6, 36 + k * 26 + 6), fill=255)
        star(b, 128, 30, 24, fill=255)
        star(b, 128, 482, 24, fill=255)
    else:
        for x in (18, 32):
            b.line([(x, 60), (x, 452)], fill=255, width=4)
            b.line([(255 - x, 60), (255 - x, 452)], fill=255, width=4)
        b.arc((18, 10, 237, 112), 180, 360, fill=255, width=4)
        b.arc((18, 400, 237, 502), 0, 180, fill=255, width=4)
    return neon(letters, extras)


def poster(n):
    """A picture of its own, drawn at twice its size."""
    grounds = ["1d3f5e", "8c2f3a", "20564f", "3b2d66", "b5622a", "123048", "6b2350", "2f5b38"]
    papers = ["f2dfb4", "f6d9a8", "f4e3bf", "ffcf7a", "2c1c30", "ffd98a", "ffc6d0", "f7e7b0"]
    words = ["FLY TO MARS", "ROBO-MAID", "ATOM-COLA", "SPACE BALL", "RAY-O-MAT", "MOON HOTEL", "MISS ORBIT", "HOVER SEDAN"]
    im = Image.new("RGB", (512, 1024), "#" + grounds[n])
    d = ImageDraw.Draw(im)
    paper = "#" + papers[n]
    red, blue, pale = "#e8553c", "#3fa6b0", "#fff4da"
    for k in range(20):  # rays behind everything
        a = math.tau * k / 20
        d.polygon([(256, 440), (256 + math.cos(a) * 900, 440 + math.sin(a) * 900), (256 + math.cos(a + 0.157) * 900, 440 + math.sin(a + 0.157) * 900)],
                  fill=tuple(int(v * 1.28) for v in im.getpixel((2, 2))))
    d = ImageDraw.Draw(im)
    if n == 0:
        d.ellipse((60, 500, 660, 1100), fill=red)
        d.polygon([(300, 130), (356, 260), (352, 470), (212, 470), (216, 260)], fill=pale)
        d.polygon([(300, 130), (340, 222), (246, 222)], fill=red)
        d.polygon([(214, 370), (150, 520), (222, 480)], fill=red)
        d.polygon([(350, 370), (414, 520), (344, 480)], fill=red)
        d.ellipse((252, 270, 314, 332), fill=blue, outline="#c79a4e", width=8)
        d.polygon([(232, 480), (334, 480), (284, 640)], fill="#ffb040")
    elif n == 1:
        d.rounded_rectangle((166, 200, 346, 350), 40, fill="#b8c6ce")
        d.rounded_rectangle((190, 240, 322, 290), 24, fill="#22303c")
        for x in (216, 278):
            d.ellipse((x, 248, x + 32, 280), fill="#ffd34d")
        d.line([(256, 200), (256, 150)], fill="#b8c6ce", width=10)
        d.ellipse((238, 122, 274, 158), fill=red)
        d.polygon([(176, 372), (336, 372), (400, 700), (112, 700)], fill="#b8c6ce")
        d.polygon([(206, 400), (306, 400), (346, 690), (166, 690)], fill=pale)
        d.line([(172, 400), (80, 520)], fill="#b8c6ce", width=34)
        d.line([(340, 400), (440, 330)], fill="#b8c6ce", width=34)
        d.ellipse((380, 270, 500, 306), fill=pale)
    elif n == 2:
        d.polygon([(226, 170), (286, 170), (290, 290), (336, 380), (336, 680), (176, 680), (176, 380), (222, 290)], fill="#7a2a1c")
        d.rectangle((176, 440, 336, 580), fill=red)
        d.rectangle((220, 146, 292, 176), fill="#ffd34d")
        for tilt in range(3):
            layer = Image.new("RGBA", im.size)
            ImageDraw.Draw(layer).ellipse((36, 440, 476, 580), outline="#ffd34d", width=8)
            layer = layer.rotate(60 * tilt, center=(256, 510))
            im.paste(layer, (0, 0), layer)
        d = ImageDraw.Draw(im)
        d.ellipse((226, 480, 286, 540), fill=pale)
    elif n == 3:
        for k in range(26):
            star(d, (k * 197) % 500, (k * 311) % 760, 6 + k % 9, 4, 0.2, fill=pale)
        d.ellipse((126, 300, 386, 560), fill="#e58a2c")
        for k in range(4):
            d.arc((126, 300 + k * 18, 386, 520 + k * 22), 20, 160, fill="#b4502e", width=9)
        d.ellipse((20, 390, 492, 480), outline=paper, width=16)
        d.pieslice((126, 300, 386, 560), 180, 360, fill="#e58a2c")
    elif n == 4:
        d.polygon([(60, 330), (380, 290), (430, 330), (430, 380), (380, 410), (250, 410), (210, 620), (130, 620), (160, 410), (60, 400)], fill=red)
        for k in range(3):
            d.ellipse((392 + k * 26, 296 - k * 14, 420 + k * 26, 414 + k * 14), outline="#ffd34d", width=9)
        d.polygon([(60, 330), (20, 240), (130, 322)], fill=blue)
        d.ellipse((230, 316, 300, 386), fill="#ffd34d")
    elif n == 5:
        d.ellipse((90, 140, 422, 472), fill=paper)
        for x, y, r in ((190, 230, 30), (310, 330, 42), (230, 380, 20), (330, 220, 16)):
            d.ellipse((x - r, y - r, x + r, y + r), fill="#e0b768")
        for k, h in enumerate((420, 560, 660, 540, 400)):
            d.rectangle((90 + k * 68, 1000 - h, 152 + k * 68, 800), fill=("#2f7f86", "#3fa6b0")[k % 2])
            for y in range(1016 - h, 790, 34):
                d.rectangle((104 + k * 68, y, 138 + k * 68, y + 14), fill="#ffcf5a")
    elif n == 6:
        d.ellipse((176, 170, 336, 330), fill="#7f2a14")
        d.ellipse((202, 200, 310, 330), fill="#f0b48c")
        d.pieslice((186, 160, 326, 280), 180, 360, fill="#7f2a14")
        d.ellipse((150, 140, 362, 352), outline="#a8e6ef", width=9)
        d.polygon([(212, 350), (300, 350), (356, 480), (320, 720), (192, 720), (156, 480)], fill=red)
        d.rectangle((168, 470, 344, 502), fill="#ffd34d")
        d.line([(180, 390), (70, 300)], fill="#f0b48c", width=26)
        d.line([(332, 390), (420, 480)], fill="#f0b48c", width=26)
        star(d, 62, 268, 46, 5, 0.45, fill="#ffd34d")
        d.arc((230, 260, 282, 300), 20, 160, fill="#b02a2a", width=8)
    else:
        d.pieslice((130, 300, 390, 520), 180, 360, fill="#a8e6ef")
        d.polygon([(30, 420), (110, 390), (430, 390), (496, 440), (470, 500), (60, 500)], fill=red)
        d.polygon([(30, 420), (16, 310), (120, 394)], fill=red)
        d.line([(50, 450), (486, 450)], fill=pale, width=10)
        d.ellipse((440, 416, 484, 460), fill="#ffd34d")
        for x in (130, 380):
            d.ellipse((x - 60, 510, x + 60, 546), fill="#7fe8ff")
    d.rectangle((0, 800, 512, 1024), fill=paper)
    f, box = fit(words[n], ["Limelight", "Righteous", "Lobster", "Fascinate"][n % 4], 450, 120)
    ink = "#ffcf5a" if n == 4 else "#" + grounds[n]
    d.text((256 - (box[0] + box[2]) / 2, 912 - (box[1] + box[3]) / 2), words[n], font=f, fill=ink)
    d.rectangle((8, 8, 503, 1015), outline=paper, width=14)
    return im.resize((256, 512), Image.LANCZOS)


sheet = Image.new("RGB", (4096, 1024))
for n, (text, name) in enumerate(WIDE):
    sheet.paste(wide_sign(n, text, name), (n % 4 * 512, n // 4 * 256))
for n, (text, name) in enumerate(TALL):
    sheet.paste(tall_sign(n, text, name), (2048 + n * 256, 0))
for n in range(8):
    sheet.paste(poster(n), (2048 + n * 256, 512))
sheet.save(os.path.join(ROOT, "art/signs.png"))
