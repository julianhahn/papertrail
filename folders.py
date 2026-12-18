import random
import re
import textwrap

from PIL import Image, ImageChops, ImageDraw

from print_assets import font


def cover(name, d, path):
    rng = random.Random(name)
    W, H = 1200, 1540
    kraft = ["#cda471", "#a8b699", "#dcbb86", "#bd9871"][sum(name.encode()) % 4]
    im = Image.new("RGB", (W, H), kraft)
    pen = "#222522"
    g = ImageDraw.Draw(im)

    for i in range(26000):
        x, y = rng.randrange(W), rng.randrange(H)
        g.line(
            (x, y, x + rng.randrange(-4, 7), y + rng.randrange(1, 4)),
            rng.choice(["#ac925f", "#e3c798", "#ad9872"]),
            1,
        )
    for x in [34, 48, 62]:
        g.line((x, 0, x, H), "#8e734d", 3)
        g.line((x + 3, 0, x + 3, H), "#e1c49b", 2)

    def stick(layer, x, y, a):
        obj = layer.convert("RGBA").rotate(
            a, resample=Image.Resampling.BICUBIC, expand=True
        )
        im.paste(obj, (int(x - obj.width / 2), int(y - obj.height / 2)), obj)

    label = Image.new("RGB", (1020, 580), "#fff8e4")
    l = ImageDraw.Draw(label)
    l.rectangle((19, 19, 1000, 559), outline="#cbc2ab", width=2)
    parts = [s.strip() for s in re.split(r"\s+/\s+", d["title"])]
    if len(parts) == 1 and len(parts[0]) > 16:
        parts = textwrap.wrap(parts[0], width=22)
    if len(parts) > 4:
        parts = textwrap.wrap(d["title"], width=22)
    size = min(160, 438 // len(parts))
    for j, t in enumerate(parts):
        f = font("segoeprb", size)
        if f.getlength(t) > 916:
            f = font("segoeprb", int(size * 915 / f.getlength(t)))
        y = 255 + (j - (len(parts) - 1) / 2) * (size * 1.25)
        l.text(
            (510, y), t, font=f, anchor="mm", fill=pen, stroke_width=2, stroke_fill=pen
        )
    for i in range(2):
        l.line(
            [
                (
                    x,
                    501
                    + (x - 510) ** 2 * 0.00005
                    + rng.randint(-3, 3)
                    + i * 10
                    - i * x * 0.02,
                )
                for x in range(225 - i * 26, 805 + i * 31, 24)
            ],
            "#be442e",
            8 - i * 3,
        )
    stick(label, 620, 730, rng.uniform(-3, 3))
    for x, y, a in [(210, 450, 24), (1035, 1012, 23)]:
        tape = Image.new("RGBA", (277, 82), (247, 222, 157, 164))
        stick(tape, x, y, a)
    g.text(
        (127, 160),
        "PT    /    " + str(len(d["pages"])).zfill(2) + " SHEETS",
        font=font("consolab", 43),
        fill="#473e2e",
    )
    g.line((128, 218, 554, 218), "#544832", 3)
    g.text(
        (125, 1340),
        "REV.  " + d["revision"].split("/")[-1].strip()[:18],
        font=font("consolab", 33),
        fill="#524635",
    )
    for i in range(2):
        g.line(
            [
                (815, 1310 + i * 5),
                (867, 1240 + i * 5),
                (956, 1240),
                (1009, 1310),
                (1078, 1310),
            ],
            pen,
            5,
        )
    for x, y in [(815, 1310), (956, 1240), (1078, 1310)]:
        g.ellipse((x - 21, y - 21, x + 21, y + 21), fill=kraft, outline=pen, width=6)
    noise = Image.effect_noise(im.size, 13).convert("RGB")
    ImageChops.add(im, noise, offset=-128).save(path, quality=91)
