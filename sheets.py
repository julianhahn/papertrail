"""Print syntax-highlighted excerpts for manually curated maps."""

import math
import re

from PIL import Image, ImageDraw
from pygments import lex
from pygments.lexers import get_lexer_by_name
from pygments.token import Token as T

from print_assets import font


def color(token):
    for typ, hex in [
        (T.Keyword, "#80359c"),
        (T.Literal.String, "#006048"),
        (T.Comment, "#64776b"),
        (T.Name.Builtin, "#1d4ea0"),
        (T.Name.Function, "#1658ac"),
        (T.Literal.Number, "#aa351d"),
        (T.Operator, "#7f345e"),
    ]:
        if token in typ:
            return hex
    return "#152739"


def sheet(p, index, w, h, path, ppu=0):
    W = round(w * (ppu or 300))
    H = round(h * 300) if not ppu else 500
    img = Image.new("RGB", (W, H), "#fff8e9")
    draw = ImageDraw.Draw(img)
    hue = ["#135a80", "#883c51", "#19685b", "#754492", "#875412"][index % 5]
    hue = {"before": "#a83f32", "after": "#117254"}.get(p.get("phase"), hue)
    draw.rectangle((0, 0, W, 16), fill=hue)

    def text(x, y, t, face, size, c, maxw):
        f = font(face, size)
        if f.getlength(t) > maxw:
            f = font(face, max(10, int(size * maxw / f.getlength(t))))
        draw.text((x, y), t, font=f, fill=c, anchor="lt")

    text(
        64,
        39,
        (
            {"before": "VORHER", "after": "NACHHER"}.get(
                p.get("phase"), f"{index + 1:02d}"
            )
        )
        + "   /   "
        + p["title"],
        "arialbd",
        42,
        hue,
        W - 128,
    )
    header = 111
    if p.get("note"):
        import textwrap

        for line in textwrap.wrap(p["note"], width=int((W - 140) / 19)):
            text(67, header, line, "arial", 32, "#333b44", W - 132)
            header += 45
        header += 12

    def layout(size, paint=False):
        f = font("consolab", size)
        cw = f.getlength("M")
        cap = int((W - 254) / cw)
        yy = header
        anchors = {}

        def notes(y, where):
            import textwrap

            for idx, n in enumerate(p.get("comments", [])):
                if n.get("anchor") != where:
                    continue
                left = 170 if where else 70
                right = W - 76
                rows = textwrap.wrap(
                    n["summary"], max(12, int((right - left - 90) / 21))
                )
                top = y + 19
                bottom = top + 85 + len(rows) * 48
                if paint:
                    anchors["@note" + str(idx)] = (top + bottom) / 2 / H
                    anchors["@size" + str(idx)] = (bottom - top) / H
                    draw.rectangle(
                        (left + 9, top + 11, right + 10, bottom + 12), fill="#d5c8ad"
                    )
                    draw.rectangle((left, top, right, bottom), fill="#ffeb89")
                    draw.rectangle((left, top, right, top + 55), fill="#ffdc61")
                    draw.polygon(
                        [(right - 39, bottom), (right, bottom - 39), (right, bottom)],
                        fill="#dda842",
                    )
                    tag = "L" + str(where["line"]) if where else "PR"
                    text(
                        left + 25,
                        top + 11,
                        tag + "   /   " + n["author"] + "   /   Summary",
                        "consolab",
                        32,
                        "#734416",
                        right - left - 250,
                    )
                    text(
                        right - 172,
                        top + 11,
                        "GitHub >",
                        "consolab",
                        30,
                        "#32466a",
                        155,
                    )
                    for j, row in enumerate(rows):
                        text(
                            left + 24,
                            top + 69 + j * 48,
                            row,
                            "segoeprb",
                            34,
                            "#382e20",
                            right - left - 72,
                        )
                y = bottom + 25
            return y

        yy = notes(yy, None)
        for e in p["excerpts"]:
            if paint:
                draw.line((55, yy, W - 55, yy), fill="#b9b8ad", width=2)
                text(
                    70,
                    yy + 13,
                    e["file"] + "    /    L" + str(e["start"]),
                    "consolab",
                    min(32, size + 4),
                    "#58616a",
                    W - 140,
                )
            yy += 62
            lexer = get_lexer_by_name(e["language"], stripnl=False, ensurenl=False)
            for no, line in enumerate(e["lines"], e["start"]):
                raw = line.expandtabs(4)
                if paint:
                    anchors[e["id"] + ":" + str(no)] = (yy + size * 0.55) / H
                    draw.text(
                        (142, yy),
                        str(no),
                        font=font("consola", int(size * 0.82)),
                        fill="#797e82",
                        anchor="ra",
                    )
                cuts = [0]
                while len(raw) - cuts[-1] > cap:
                    a = cuts[-1]
                    end = a + cap
                    cut = max(
                        [
                            a + match.end()
                            for match in re.finditer(r"[, (]", raw[a:end])
                            if match.end() > cap * 0.33
                        ]
                        or [end]
                    )
                    cuts.append(cut)
                chars = []
                if paint:
                    if no in e.get("highlight", []):
                        draw.rectangle(
                            (157, yy - 2, W - 34, yy + len(cuts) * size * 1.27 - 2),
                            fill="#ffdcd2" if p.get("phase") == "before" else "#d2f3df",
                        )
                    for kind, t in lex(raw, lexer):
                        chars.extend((ch, color(kind)) for ch in t)
                    for match in re.finditer(r"[A-Za-z_$][\w$]*(?=\s*\()", raw):
                        for i in range(*match.span()):
                            if i < len(chars) and chars[i][1] == "#152739":
                                chars[i] = (chars[i][0], "#095eab")
                    row = 0
                    for j, (ch, c) in enumerate(chars):
                        if row + 1 < len(cuts) and j == cuts[row + 1]:
                            row += 1
                        if not ch.isspace():
                            draw.text(
                                (171 + (j - cuts[row]) * cw, yy + row * size * 1.27),
                                ch,
                                font=f,
                                fill=c,
                            )
                yy += len(cuts) * size * 1.27
                yy = notes(yy, {"excerpt": e["id"], "line": no})
            yy += 21
        return yy, anchors

    if ppu:
        H = math.ceil(layout(32)[0] + 25)
        canvas = Image.new("RGB", (W, H), "#fff8e9")
        canvas.paste(img, (0, 0))
        draw = ImageDraw.Draw(canvas)
        anchors = layout(32, True)[1]
        canvas.save(path, compress_level=2)
        return anchors, H / ppu
    for sz in range(46, 19, -1):
        if layout(sz)[0] <= H - 9:
            break
    else:
        raise ValueError(
            "Too much code on " + p["id"] + ". Split the page or use fewer excerpts."
        )
    anchors = layout(sz, True)[1]
    img.save(path, compress_level=2)
    return anchors
