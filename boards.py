from PIL import Image, ImageChops, ImageDraw

from print_assets import font

KINDS = [
    "comparison",
    "browser",
    "mobile",
    "native",
    "web-worker",
    "service-worker",
    "cloud-run-service",
    "cloud-run-job",
    "cloud-run-pool",
    "firebase-functions",
    "mastra-platform",
    "livekit-cloud",
    "database",
    "storage",
    "queue",
    "scheduler",
    "auth",
    "cache",
    "search",
    "external",
    "edge",
    "cli",
    "ci",
]
LINKS = {
    "call": ("Function call", "e6372c"),
    "rpc": ("HTTP / RPC", "1679ed"),
    "subscription": ("Live updates", "07955d"),
    "event": ("Event / message", "f58918"),
    "storage": ("Database / file", "9847d0"),
    "shared": ("Shared code", "78818c"),
}


def write(g, x, y, w, t, s, face="consolab", ink="#25302c"):
    f = font(face, s)
    if f.getlength(t) > w:
        f = font(face, max(9, int(s * w / f.getlength(t))))
    g.text((x, y), t, fill=ink, font=f, anchor="lt")


def board_file(b, w, h, path):
    W = round(w * 736)
    H = round(h * 736)
    tint = {
        "comparison": "#e8cf93",
        "browser": "#acc4b7",
        "mobile": "#b4c9d7",
        "database": "#cfb6d2",
        "firebase-functions": "#e9b879",
        "livekit-cloud": "#b3c5a5",
        "mastra-platform": "#d7b6ac",
        "cloud-run-pool": "#b2c7ba",
        "cli": "#bacbd3",
    }.get(b["kind"], "#dfbc89")
    im = Image.new("RGB", (W, H), tint)
    g = ImageDraw.Draw(im)
    g.rectangle((15, 15, W - 16, H - 16), outline="#866f50", width=2)
    for x in [27, 35]:
        g.line((x, 18, x, H - 18), fill="#a18663", width=2)
    g.rounded_rectangle((56, 32, W - 56, 154), 7, fill="#fff5d9")
    write(g, 80, 46, W - 158, b["title"], 67, "segoeprb")
    for x in [50, W - 85]:
        g.polygon([(x - 18, 56), (x + 50, 16), (x + 69, 50), (x, 90)], fill="#e9cd88")
    write(g, 67, 177, W - 130, b["host"], 36, "arialbd")
    write(g, 67, 246, W - 130, b["entry"], 35, "consolab", "#723628")
    im = ImageChops.add(im, Image.effect_noise(im.size, 6).convert("RGB"), offset=-128)
    im.save(path, quality=91)


def legend(path):
    im = Image.new("RGB", (2160, 300), "#ffedab")
    g = ImageDraw.Draw(im)
    write(g, 47, 83, 283, "Key", 102, "segoeprb")
    g.line((42, 220, 248, 203), "#a34a37", 7)
    for i, (tag, (name, color)) in enumerate(LINKS.items()):
        x = 331 + (i % 3) * 613
        y = 78 + i // 3 * 139
        if tag == "shared":
            for j in range(4):
                g.line((x + j * 32, y, x + j * 32 + 19, y), "#" + color, 12)
        else:
            g.line((x, y, x + 115, y), "#" + color, 13)
            g.polygon(
                [(x + 135, y), (x + 94, y - 26), (x + 94, y + 26)], fill="#" + color
            )
        write(g, x + 161, y - 29, 420, name, 55, "arialbd")
    im.save(path)


def layout(d, work, sheet):
    boards = []
    pages = []
    envs = d["environments"]
    # 15.4 world units = 2000 mm, code is printed at 14 pt.
    ppu = 32 / (14 * 25.4 / 72 * 15.4 / 2000)
    for b in envs:
        ps = [p for p in d["pages"] if p["environment"] == b["id"]]
        if not ps:
            continue
        lanes = sorted({p["column"] for p in ps})
        w = 1.77
        bw = (w + 0.26) * len(lanes) + 0.13
        heights = [0.46] * len(lanes)
        for p in ps:
            i = lanes.index(p["column"])
            anchors, h = sheet(
                p, d["pages"].index(p), w, 0, work / (p["id"] + ".png"), ppu
            )
            x = (i - (len(lanes) - 1) / 2) * (w + 0.26)
            pages.append(
                {
                    "id": p["id"],
                    "title": p["title"],
                    "x": x,
                    "z": heights[i] + h / 2,
                    "w": w,
                    "h": h,
                    "anchors": anchors,
                    "environment": b["id"],
                }
            )
            heights[i] += h + 0.115
        if b["kind"] == "comparison":
            rows = [
                [r for r in pages if r["environment"] == b["id"] and r["x"] * side > 0]
                for side in (-1, 1)
            ]
            if len(lanes) != 2 or len(rows[0]) != len(rows[1]):
                raise ValueError("Provide a before and after for every row")
            y = 0.46
            for pair in zip(*rows):
                for card in pair:
                    card["z"] = y + card["h"] / 2
                y += max(card["h"] for card in pair) + 0.115
            heights = [y]
        bh = max(heights) + 0.03
        tex = "board-" + b["id"] + ".jpg"
        board_file(b, bw, bh, work / tex)
        boards.append(dict(b, w=bw, h=bh, texture=tex))
    cols = sorted({b["column"] for b in boards})
    widths = [max(b["w"] for b in boards if b["column"] == c) for c in cols]
    gap = 0.28 if len(cols) == 4 else 0.54
    if sum(widths) > 10:
        gap = min(gap, 0.43)
    total = sum(widths) + (len(cols) - 1) * gap
    if total > 11.59:
        raise ValueError("Too wide for the desk. Use fewer card columns.")
    left = -total / 2
    for c, width in zip(cols, widths):
        group = [b for b in boards if b["column"] == c]
        length = sum(b["h"] for b in group) + (len(group) - 1) * 0.34
        if length > 6.82:
            raise ValueError("Too tall for the desk. Split the column.")
        top = -length / 2 - 0.06
        for b in group:
            b.update(x=left + width / 2, z=top + b["h"] / 2)
            for p in pages:
                if p["environment"] == b["id"]:
                    p["x"] += b["x"]
                    p["z"] += top
            top += b["h"] + 0.34
        left += width + gap
    legend(work / "key.png")
    boards.append(
        {
            "id": "@key",
            "x": 4.43,
            "z": 3.51,
            "w": 2.28,
            "h": 0.317,
            "texture": "key.png",
        }
    )
    return pages, boards
