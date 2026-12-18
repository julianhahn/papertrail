"""Define and validate the manual map format and its source-line connections."""

import fastjsonschema
from pygments.lexers import get_lexer_by_name

import boards


def obj(**kw):
    return {
        "type": "object",
        "properties": kw,
        "required": list(kw),
        "additionalProperties": False,
    }


def string(n):
    return {"type": "string", "minLength": 1, "maxLength": n}


def arr(item, n, lo=1):
    return {"type": "array", "items": item, "minItems": lo, "maxItems": n}


ident = {"type": "string", "pattern": "^[a-z][a-z0-9-]{0,47}$"}
num = {"type": "integer", "minimum": 1, "maximum": 10000000}
excerpt = obj(
    id=ident,
    file=string(300),
    language=string(25),
    start=num,
    lines=arr({"type": "string", "maxLength": 220}, 36),
)
page = obj(
    id=ident,
    title=string(52),
    column={"type": "integer", "minimum": 1, "maximum": 3},
    excerpts=arr(excerpt, 8),
)
anchor = obj(excerpt=ident, line=num)
link = obj(source=anchor, target=anchor)
page["properties"]["note"] = string(150)
schema = obj(
    title=string(68), revision=string(64), pages=arr(page, 18), calls=arr(link, 32, 0)
)

env = obj(
    id=ident,
    title=string(50),
    kind={"enum": boards.KINDS},
    host=string(74),
    entry=string(85),
    column={"type": "integer", "minimum": 1, "maximum": 3},
)
env["properties"]["column"]["minimum"] = 0
sticky = obj(
    author=string(50),
    summary=string(200),
    url={
        "type": "string",
        "pattern": r"^https://github[.]com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+#(discussion_r|issuecomment-|pullrequestreview-)[0-9]+$",
    },
)
sticky["properties"]["anchor"] = anchor
page["properties"]["comments"] = arr(sticky, 20, 0)
page["properties"]["phase"] = {"enum": ["before", "after"]}
excerpt["properties"]["highlight"] = arr(num, 36)
schema["properties"]["environments"] = arr(env, 6)
page["properties"]["environment"] = ident
link["properties"].update(kind={"enum": list(boards.LINKS)}, label=string(30))
schema["properties"]["pull_url"] = {
    "type": "string",
    "pattern": r"^https://github[.]com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+$",
}
schema["properties"]["stack_id"] = ident
schema["properties"]["trace"] = arr(ident, 18, 0)
schema["$schema"] = "http://json-schema.org/draft-07/schema#"


def check(d):
    fastjsonschema.compile(schema)(d)
    trace = d.get("trace", [])
    if len(set(trace)) != len(trace) or set(trace) - {p["id"] for p in d["pages"]}:
        raise ValueError("Trace requires unique existing page IDs")
    envs = {b["id"]: b for b in d.get("environments", [])}
    if len(envs) != len(d.get("environments", [])):
        raise ValueError("Duplicate environment")
    if any(sum(b["column"] == i for b in envs.values()) > 2 for i in range(1, 4)):
        raise ValueError("Use at most two boards per column")
    for b in envs.values():
        if (b["kind"] == "comparison") != (b["column"] == 0):
            raise ValueError("Column zero is for comparisons")
    owners = {}
    ids = set()
    refs = {}
    edges = set()
    for p in d["pages"]:
        if (envs or "environment" in p) and p.get("environment") not in envs:
            raise ValueError("Missing runtime for " + p["id"])
        for x in [p] + p["excerpts"]:
            if x["id"] in ids:
                raise ValueError("Duplicate ID " + x["id"])
            ids.add(x["id"])
        for e in p["excerpts"]:
            if any(
                i not in range(e["start"], e["start"] + len(e["lines"]))
                for i in e.get("highlight", [])
            ):
                raise ValueError("Highlight outside excerpt")
            owners[e["id"]] = p.get("environment")
            get_lexer_by_name(e["language"])
            for i, line in enumerate(e["lines"], e["start"]):
                refs[e["id"], i] = line.strip()
    for p in d["pages"]:
        for note in p.get("comments", []):
            a = note.get("anchor")
            if a and (
                not refs.get((a["excerpt"], a["line"]))
                or not any(e["id"] == a["excerpt"] for e in p["excerpts"])
            ):
                raise ValueError("Comment outside its page: " + note["url"])
    for c in d["calls"]:
        pair = tuple((c[k]["excerpt"], c[k]["line"]) for k in ["source", "target"])
        if pair in edges or pair[0] == pair[1] or not all(refs.get(x) for x in pair):
            raise ValueError("Duplicate, self or missing connection " + str(pair))
        if c.get("kind", "call") == "call" and owners[pair[0][0]] != owners[pair[1][0]]:
            raise ValueError("A cross-runtime link needs a transport kind")
        if c.get("kind", "call") != "call" and not c.get("label"):
            raise ValueError("Describe the connection mechanism")
        edges.add(pair)
