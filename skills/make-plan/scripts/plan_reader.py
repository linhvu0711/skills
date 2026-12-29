"""Read a plan .md once, into the values build_page.py and prune.py use, and
judge it against every line shape and limit of ../../core/plan/plan.md.

    plan = plan_reader.read(path)
    for line in plan_reader.problems(plan): ...

The plan is one dict of text, lists of text, key-value dicts, table rows as
cell lists, and records, in the shape of ../../core/plan/plan.md. Any text reads
without an error: a missing block reads as empty. A record of a bad form sits
apart, under the plan's `bad` and each map's `bad`, so every other record is
whole. `problems` names each bad line, every one, in the order the builder
prints them.
"""
import re


FACTS = "Repo Base Test Typecheck Lint Build Run UI Open Screen Platform Standards".split()
PERF = ["Metric", "Command", "Before", "Pass rule"]
PART = re.compile(r"(Change|Approach|Blast radius|Choices|Risks|Works when|New tests|In|Out):\s*(.*)$")
BLAST = ["Touches", "Dependency", "Schema", "API", "Config", "CI"]
CHANGES = {"new", "changed", "removed", "same"}
FILE_CHANGES = {"new", "edited", "deleted", "moved"}
FLOW = re.compile(r"-\s*(M\d+)\s*(?:→|->)\s*(M\d+):\s*(.*?)\s*(?:\(([^)]*)\))?\s*$")
# A list of numbers as English writes it: `1, 2`, `1 and 2`, or `1, 2, and 3`.
JOIN = r"(?:,\s*(?:and\s+)?|\s+and\s+)"
REFS = rf"#\d+(?:{JOIN}#\d+)*"
RECORD = {
    "slice": re.compile(rf"Slice \d+, (?:proves ({REFS})|(deletes dead code)):\s*(.+)"),
    "walk": re.compile(rf"Walk \d+, proves ({REFS})"),
    "video": re.compile(rf"Video \d+, (Setup of walk (\d+)), shows walks? (\d+(?:{JOIN}\d+)*)"),
}
KINDS = {"part", "store", "outside"}
NEEDS = ["Change", "Approach", "Blast radius", "Choices", "Risks", "Works when", "New tests", "In", "Out"]
NEW_TEST = re.compile(r'`([^`]+)` "(.*?)": (.*\S)')
PROVED = re.compile(r"P\d+ (.*): (.*), (\d{4}-\d{2}-\d{2})\. Used by (.+)\.$")
# The longest text that fits a map box or a flow label in shell.html.
NAME_MAX, JOB_MAX, LABEL_MAX = 20, 30, 20
# The most lines a Review part and the Summary hold.
LINES_MAX, SUMMARY_MAX = 4, 3
# The most Decided lines in Choices, Risks, maps, and parts in one map.
# A Decided line marked (hard to undo) is not counted: Choices must hold
# each one, since /ship reads them.
DECIDED_MAX, RISKS_MAX, MAPS_MAX, PARTS_MAX = 3, 3, 2, 12
# The biggest page each Sandbox shows whole, as (width, height, the sizes a plan uses). Linux: a 1440x900 screen,
# a 20 px taskbar, 85 px of browser bars, and a 4 px browser edge on each side of the page. macOS: a 1280x800
# screen whose window opens 53 px from the top, 80 px of browser bars, and a Dock that ends the free area at
# 726 to 729 px; macOS shrinks a taller window and cuts the page.
PAGE_MAX = {"linux": (1432, 795, "1432,795 or 390,664"), "macos-outpost": (1200, 580, "1200,580 or 390,580")}
VIEWPORT = re.compile(r"""--viewport-size(?:=|[ \t]+)["']?(\d+),\s*(\d+)""")


def blocks(lines):
    got = [("head", [])]
    for line in lines:
        if line.startswith("## "):
            got.append((line[3:].strip(), []))
        else:
            got[-1][1].append(line)
    return got


def key_values(lines, keys):
    pattern = re.compile(r"(?:^|\s{2,})(" + "|".join(keys) + r"):\s*")
    values, last, indent = {}, None, 0
    for line in lines:
        pairs = list(pattern.finditer(line))
        if pairs:
            indent = len(line) - len(line.lstrip())
            for i, pair in enumerate(pairs):
                last = pair.group(1).lower()
                end = pairs[i + 1].start() if i + 1 < len(pairs) else len(line)
                values[last] = line[pair.end():end].strip()
        elif last and line.strip() and len(line) - len(line.lstrip()) > indent:
            values[last] += " " + line.strip()
    return values


def list_items(lines):
    got = []
    for line in lines:
        if line.startswith("- "):
            got.append(line[2:].strip())
        elif got and line[:1].isspace() and line.strip():
            got[-1] += " " + line.strip()
    return got


def table_rows(lines):
    for line in lines:
        if line.strip().startswith("|"):
            yield [c.strip().replace(r"\|", "|") for c in re.split(r"(?<!\\)\|", line.strip())[1:-1]]


def reviews(named):
    got = []
    for name, body in named:
        if name.lower() != "review":
            continue
        rv = {"parts": {}}
        got.append(rv)
        part, last = None, None
        for line in body:
            if not line.strip():
                continue
            if (m := PART.match(line)):
                part = rv["parts"].setdefault(m.group(1), {"text": [], "items": [], "keys": {}})
                last = None
                if m.group(2).strip():
                    part["text"].append(m.group(2).strip())
            elif part is not None and line[:1].isspace():
                t = line.strip()
                if t.startswith("- "):
                    part["items"].append(t[2:].strip())
                    last = (part["items"], len(part["items"]) - 1)
                elif (k := re.match(r"(" + "|".join(BLAST) + r"):\s*(.*)$", t)):
                    part["keys"][k.group(1)] = k.group(2).strip()
                    last = (part["keys"], k.group(1))
                elif last:
                    last[0][last[1]] += " " + t
                else:
                    part["text"].append(t)
        rv["parts"] = {name: review_part(name, raw) for name, raw in rv["parts"].items()}
    return got


def listed(raw):
    # A lone `- none` says the part was checked and holds nothing.
    return [] if [x.lower() for x in raw["items"]] == ["none"] else raw["items"]


def choice(line):
    ref, _, text = line.partition(": ")
    fork = None
    if ref == "Fork":
        question, _, pick = text.partition(" → ")
        fork = {"question": question, "pick": pick.removesuffix(" (user)")}
    return {"line": line, "ref": None if ref == "Fork" else ref, "text": text, "fork": fork}


def risk(line):
    belief, _, rest = line.partition(" If wrong:")
    wrong, _, proved = rest.partition(" Proved:")
    return {"line": line, "belief": belief, "ifWrong": wrong.strip().removesuffix("."), "proved": proved.strip()}


def works(line):
    return {"line": line, "text": re.sub(r"^#\d+\s+", "", line)}


def new_test(line):
    m = NEW_TEST.fullmatch(line)
    return {"line": line, "file": m and m.group(1), "name": m and m.group(2), "harm": m and m.group(3)}


def review_part(name, raw):
    """One Review part as its parts: text lines, the Blast radius keys, or a list of cut lines."""
    if name == "Blast radius":
        keys = dict(raw["keys"])
        if "Touches" in keys:
            keys["Touches"] = keys["Touches"].split(", ") if keys["Touches"] else []
        return keys
    cut = {"Choices": choice, "Risks": risk, "Works when": works, "New tests": new_test}.get(name)
    return [cut(x) for x in listed(raw)] if cut else raw["text"]


def maps(named):
    got = []
    for name, body in named:
        if not name.lower().startswith("change map"):
            continue
        area = name.split("·", 1)[1].strip() if "·" in name else ""
        cur = {"area": area, "none": False, "parts": [], "flows": [], "bad": {"parts": [], "flows": []}}
        got.append(cur)
        header, in_flows = None, False
        for line in body:
            t = line.strip()
            if not t:
                continue
            if t.lower().startswith("none:"):
                cur["none"] = t
            elif t.startswith("|"):
                cells = next(table_rows([t]))
                if cells and cells[0] == "Ref":
                    header = cells
                elif header and cells and re.match(r"M\d+$", cells[0]):
                    part = map_part(dict(zip(header, cells)))
                    (cur["parts"] if part["x"] is not None else cur["bad"]["parts"]).append(part)
            elif t.lower().startswith("flows:"):
                in_flows = True
            elif in_flows and t.startswith("-"):
                m = FLOW.match(t)
                if not m:
                    cur["bad"]["flows"].append(t)
                    continue
                tags = [x.strip() for x in (m.group(4) or "").split(",") if x.strip()]
                cur["flows"].append({"from": m.group(1), "to": m.group(2), "label": m.group(3),
                                     "change": next((x for x in tags if x in CHANGES), "same")})
    return got


def file_rows(lines):
    """The File changes table: one record per file row, keyed by the header's names."""
    got, header = [], None
    for cells in table_rows(lines):
        if cells and cells[0] == "File":
            header = cells
        elif header and cells and not re.fullmatch(r":?-+:?", cells[0]):
            row = dict(zip(header, cells))
            old, arrow, new = row.get("File", "").partition("→")
            change, *tags = [t.strip() for t in row.get("Change", "").split(",")]
            got.append({"path": (new if arrow else old).strip().strip("`"),
                        "from": old.strip().strip("`") if arrow else None,
                        "change": change, "generated": "generated" in tags,
                        "slices": [int(n) for n in re.findall(r"S(\d+)", row.get("Slices", ""))],
                        "note": row.get("Note", "")})
    return got


def map_part(row):
    """One Change map row as its parts: `at` the files, each backtick span whole; `cell` the Grid text."""
    at = [re.sub(r"^`(.*)`$", r"\1", entry.strip())
          for entry in re.findall(r"(?:`[^`]*`|[^,])+", row.get("At", "")) if entry.strip()]
    xy = grid(row.get("Grid"))
    x, y = (int(v) if v.is_integer() else v for v in xy) if xy else (None, None)
    return {"ref": row.get("Ref"), "name": row.get("Part"), "job": row.get("Job"), "change": row.get("Change"),
            "group": row.get("Group", ""), "kind": row.get("Kind"), "at": at, "cell": row.get("Grid"),
            "x": x, "y": y}


def proves(value):
    return [int(x) for x in re.findall(r"#(\d+)", value)]


def records(lines, kind):
    got, current, last = [], None, None
    for line in lines:
        t = line.strip()
        if (m := RECORD[kind].fullmatch(t)):
            n = int(re.match(r"\w+ (\d+)", t).group(1))
            if kind == "slice":
                current = {"n": n, "seam": m.group(3), "proves": proves(m.group(1) or ""),
                           "reuses": [], "change": [], "docs": [], "check": [], "tests": []}
                if m.group(2):
                    current["deletes"] = True
            elif kind == "walk":
                current = {"n": n, "proves": proves(m.group(1)), "steps": []}
            else:
                current = {"n": n, "title": m.group(1), "setup": "walk " + m.group(2),
                           "walks": [int(x) for x in re.findall(r"\d+", m.group(3))], "steps": []}
            got.append(current)
            last = None
        elif current is None or not t:
            continue
        elif kind == "slice" and (m := re.match(r'Test `([^`]+)` "(.*)"$', t)):
            current["tests"].append({"file": m.group(1), "name": m.group(2)})
            last = None
        elif kind == "video" and (m := re.match(r"\d+\.\s*(.*)", t)):
            current["steps"].append(m.group(1))
            last = (current["steps"], len(current["steps"]) - 1)
        elif (m := re.match(r"(Reuses|Change|Docs|Check|Given|When|Then|Red|Mutate|Setup|Where|Steps|See|Must not|Before|Shows):\s*(.*)", t)):
            key, value = m.group(1).lower(), m.group(2)
            target = current["tests"][-1] if key in ("given", "when", "then", "red", "mutate") and current.get("tests") else current
            if key in ("reuses", "change", "docs", "check", "steps"):
                target[key].append(value)
                last = (target[key], len(target[key]) - 1)
            else:
                target[key] = value
                last = (target, key)
        elif last and line[:1].isspace():
            last[0][last[1]] += " " + t
    return got


def proved(items):
    """The Proved lines as (good records, the refs of lines of a bad form)."""
    good, bad = [], []
    for item in items:
        if (m := PROVED.fullmatch(item)):
            fact, ran, date, used = m.groups()
            good.append({"fact": fact, "ran": ran, "date": date, "usedBy": used})
        else:
            bad.append(item.split()[0] if item.split() else "")
    return good, bad


def proof_rows(rows):
    """The Proof rows as (good records, each row of any other width than 6 as its first cell and count)."""
    good, bad = [], []
    for cells in rows:
        if len(cells) != 6:
            bad.append({"n": cells[0], "cells": len(cells)})
            continue
        walk = re.search(r"walk (\d+)", cells[3])
        good.append({"n": cells[0], "line": cells[1], "test": None if cells[2] == "none" else cells[2],
                     "walk": int(walk.group(1)) if walk else None,
                     "video": None if cells[4] == "none" else cells[4], "artifact": cells[5]})
    return good, bad


def seam(item):
    m = re.match(r"(.*?):\s*`([^`]+)`\s*,\s*(.*)", item)
    return {"name": m.group(1), "at": m.group(2), "why": m.group(3)} if m else None


def decided(item):
    what, _, why = re.sub(r"^D\d+ ", "", item).partition(": ")
    return {"what": what, "why": why}


def unread(section):
    got = []
    for block, kind in [("Slices", "slice"), ("UI walks", "walk"), ("Videos", "video")]:
        for line in section.get(block, []):
            t = line.strip()
            heading = not line[:1].isspace() or re.match(r"(Slice|Walk|Video)\b", t)
            if t and heading and not RECORD[kind].fullmatch(t):
                got.append((block, t))
    return got


def brief(lines):
    if not lines:
        return None
    task = next((m.group(1) for line in lines if (m := re.fullmatch(r"Task:\s*(\S.*)", line.strip()))), "")
    done = next((i for i, line in enumerate(lines) if line.strip() == "Done when:"), None)
    return {"task": task, "done": list_items(lines[done + 1:]) if done is not None else []}


def read(path):
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    named = blocks(lines)
    top = dict(named)
    head = key_values(top["head"], ["Size", "Type", "Date", "Tickets"])
    h1 = next((re.match(r"# Plan: (?:#(\d+) )?(.*)", l) for l in top["head"] if l.startswith("# Plan: ")), None)
    got = reviews(named)
    good_proved, bad_proved = proved(list_items(top.get("Proved", [])))
    good_proof, bad_proof = proof_rows(r for r in table_rows(top.get("Proof", [])) if r and r[0].isdigit())
    return {
        "title": h1.group(2) if h1 else "",
        "kind": head.get("type", ""),
        "number": int(h1.group(1)) if h1 and h1.group(1) else None,
        "size": head.get("size", ""),
        "date": head.get("date", ""),
        "tickets": [int(n) for n in re.findall(r"#(\d+)", head.get("tickets", ""))],
        # An old plan, from when each ticket got its own PR, holds one; build_page.py refuses it.
        "stack": "Stack" in top,
        # A chat plan has no issue: its `# Plan:` line has a title and no `#<n>`.
        "chat": bool(h1) and not h1.group(1) and h1.group(2)[:1] not in ("", "#"),
        "facts": key_values(top.get("Facts", []), FACTS),
        "reviews": got,
        "review": got[0]["parts"] if got else {},
        "maps": maps(named),
        "proved": good_proved,
        "brief": brief(top.get("Brief", [])),
        # A backtick span quotes code or output as it is, so only the text outside it is prose.
        "prose": [(n, re.sub(r"`[^`]*`", "``", line)) for n, line in enumerate(lines, 1)],
        "summary": [line.strip() for line in top.get("Summary", []) if line.strip()],
        "proof": good_proof,
        "seams": [s for s in map(seam, list_items(top.get("Seams", []))) if s],
        "decided": [decided(x) for x in list_items(top.get("Decided", []))],
        "out": [re.sub(r"^O\d+ ", "", x) for x in list_items(top.get("Out of scope", []))],
        "gates": key_values(top.get("Gates", []), ["Slice done", "Task done"]),
        "perf": key_values(top["Perf"], PERF) if "Perf" in top else None,
        "slices": records(top.get("Slices", []), "slice"),
        "files": file_rows(top.get("File changes", [])),
        "has_files": "File changes" in top,
        "walks": records(top.get("UI walks", []), "walk"),
        "videos": records(top.get("Videos", []), "video"),
        "unread": unread(top),
        "bad": {"proof": bad_proof, "proved": bad_proved},
    }


def grid(cell):
    m = re.fullmatch(r"\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*", cell or "")
    return tuple(float(x) for x in m.groups()) if m else None



def review_problems(plan):
    reviews = plan["reviews"]
    if len(reviews) != 1:
        yield f"review: the .md has {len(reviews)} `## Review` block(s), a plan needs 1"
        return
    parts = reviews[0]["parts"]
    for p in NEEDS:
        if p not in parts:
            yield f"review: no `{p}` part"
    for p in ("Change", "Approach", "In", "Out"):
        if p in parts and len(parts[p]) > LINES_MAX:
            yield f"review: `{p}` has {len(parts[p])} lines, the limit is {LINES_MAX}"
        if p in parts and not parts[p]:
            yield f"review: `{p}` is empty"
    if "Blast radius" in parts:
        keys = parts["Blast radius"]
        for k in BLAST:
            if not keys.get(k):
                yield f"review: `Blast radius` has no `{k}` line"
    if "Choices" in parts:
        got = [c["line"] for c in parts["Choices"]]
        odd = [x for x in got if not re.match(r"(Fork|D\d+):", x)]
        if odd:
            yield f"review: each `Choices` line starts `Fork:` or `D<n>:`, not: {odd[0][:60]}"
        decided = [x for x in got
                   if re.match(r"D\d+:", x) and not x.endswith("(hard to undo)")]
        if len(decided) > DECIDED_MAX:
            yield f"review: `Choices` has {len(decided)} `Decided` lines, the limit is {DECIDED_MAX}"
    if "Risks" in parts:
        got = [x["line"] for x in parts["Risks"]]
        if len(got) > RISKS_MAX:
            yield f"review: `Risks` has {len(got)} lines, the limit is {RISKS_MAX}"
        for x in got:
            if "If wrong:" not in x or "Proved:" not in x:
                yield f"review: a risk needs `If wrong:` and `Proved:`: {x[:60]}"
    if "Works when" in parts:
        got = [x["line"] for x in parts["Works when"]]
        rows = len(plan["proof"]) + len(plan["bad"]["proof"])
        if len(got) != rows:
            yield f"review: `Works when` has {len(got)} lines, its Proof has {rows} rows"
        for j, x in enumerate(got, 1):
            if not x.startswith(f"#{j} "):
                yield f"review: `Works when` line {j} must start `#{j} `"


def new_test_problems(plan):
    listed = plan["review"].get("New tests")
    if listed is None:
        return
    bad = [t["line"] for t in listed if not t["file"]]
    for line in bad:
        yield f'review: a `New tests` line is not `` `<file>` "<case>": <harm> ``: {line[:60]}'
    # A slice heading or a list line the reader could not read is named once; the match would only repeat it.
    if bad or any(block == "Slices" for block, _ in plan["unread"]):
        return
    named = {(t["file"], t["name"]) for t in listed}
    # A delete slice's tests are old ones, or a search.
    built = {(t["file"], t["name"]): s["n"] for s in plan["slices"] if not s.get("deletes") for t in s["tests"]}
    for file, name in built:
        if (file, name) not in named:
            yield f'review: `New tests` lacks `{file}` "{name}", which slice {built[file, name]} adds'
    for t in listed:
        if (t["file"], t["name"]) not in built:
            yield f'review: `New tests` lists `{t["file"]}` "{t["name"]}", which no slice adds'


def file_problems(plan):
    if not plan["has_files"]:
        yield "file changes: no `## File changes` block"
        return
    if not plan["files"]:
        yield "file changes: no file row"
        return
    # A slice heading the reader could not read is named once by record_problems; its slice refs would only repeat it.
    check_slices = not any(block == "Slices" for block, _ in plan["unread"])
    slices = {s["n"]: s for s in plan["slices"]}
    seen = set()
    for f in plan["files"]:
        path, where = f["path"], f"file changes: `{f['path']}`"
        named = [p.rsplit("/", 1)[-1] for p in (path, f["from"]) if p]
        missing = next((k for k in f["slices"] if k not in slices), None)
        silent = next((k for k in f["slices"] if k in slices and not any(
            name in " ".join(slices[k]["change"] + slices[k]["docs"] + [t["file"] for t in slices[k]["tests"]])
            for name in named)), None)
        if f["change"] not in FILE_CHANGES:
            yield f"{where} change `{f['change']}` is not new, edited, deleted, or moved"
        elif f["change"] == "moved" and not f["from"]:
            yield f"{where} is moved and needs `<old> → <new>`"
        elif f["change"] != "moved" and f["from"]:
            yield f"{where} has `→`, and only a moved row has it"
        elif not f["slices"]:
            yield f"{where} names no slice"
        elif check_slices and missing is not None:
            yield f"{where} names S{missing}; the plan has no slice {missing}"
        elif check_slices and not f["generated"] and silent is not None:
            yield f"{where} names S{silent}, and slice {silent} does not name it"
        elif path in seen:
            yield f"{where} is listed twice"
        seen.add(path)


def map_problems(blocks):
    if not blocks:
        yield "change map: the .md has no `## Change map` block; write a map, or `None: no part or flow changes.`"
        return
    if any(b["none"] for b in blocks):
        if len(blocks) > 1 or blocks[0]["parts"] or blocks[0]["flows"] or any(blocks[0]["bad"].values()):
            yield "change map: a `None:` line stands alone, with no map beside it"
        return
    if len(blocks) > MAPS_MAX:
        yield f"change map: {len(blocks)} maps, the limit is {MAPS_MAX}"
    seen = set()
    for n, b in enumerate(blocks, 1):
        name = f"change map {n}" if len(blocks) > 1 else "change map"
        parts = b["parts"] + b["bad"]["parts"]
        if not parts:
            yield f"{name}: no parts"
        if len(parts) > PARTS_MAX:
            yield f"{name}: {len(parts)} parts, the limit is {PARTS_MAX}; merge the `same` ones first"
        refs, cells = {}, {}
        for p in parts:
            ref = p["ref"]
            if ref in seen:
                yield f"{name}: {ref} is used twice"
            seen.add(ref)
            refs[ref] = p
            if not p["name"] or not p["job"]:
                yield f"{name}: {ref} needs a part name and a job"
            if len(p["name"] or "") > NAME_MAX:
                yield f"{name}: {ref} part name is {len(p['name'])} characters, the limit is {NAME_MAX}"
            if len(p["job"] or "") > JOB_MAX:
                yield f"{name}: {ref} job is {len(p['job'])} characters, the limit is {JOB_MAX}"
            if p["change"] not in CHANGES:
                yield f"{name}: {ref} change `{p['change']}` is not new, changed, removed, or same"
            if p["kind"] not in KINDS:
                yield f"{name}: {ref} kind `{p['kind']}` is not part, store, or outside"
            if p["kind"] != "outside" and not p["at"]:
                yield f"{name}: {ref} has no files and no slice in `At`"
            g = None if p["x"] is None else (p["x"], p["y"])
            if g is None:
                yield f"{name}: {ref} grid `{p['cell']}` is not `column,row` with both 0 or more"
            elif g in cells:
                yield f"{name}: {ref} and {cells[g]} share the grid cell {p['cell']}"
            else:
                cells[g] = ref
        # A group's gray area spans its cells; a part of no such group inside it misstates the map.
        groups = {}
        for p in parts:
            if p["group"] and p["x"] is not None:
                groups.setdefault(p["group"], []).append((p["x"], p["y"]))
        for gname, gcells in groups.items():
            xs, ys = [c[0] for c in gcells], [c[1] for c in gcells]
            for c, ref in cells.items():
                if refs[ref]["group"] != gname and min(xs) <= c[0] <= max(xs) and min(ys) <= c[1] <= max(ys):
                    yield f"{name}: {ref} sits inside the area of group `{gname}`; put the group's parts in cells next to each other"
        touched = set()
        for t in b["bad"]["flows"]:
            yield f"{name}: a flow line is not `- M1 → M2: what moves (change)`: {t[:60]}"
        for f in b["flows"]:
            for end in (f["from"], f["to"]):
                if end not in refs:
                    yield f"{name}: flow {f['from']} → {f['to']} names {end}, which is not a part of this map"
            if not f["label"] or re.fullmatch(r"imports?", f["label"].strip(), re.I):
                yield f"{name}: flow {f['from']} → {f['to']} must name what moves, not `{f['label']}`"
            elif len(f["label"].strip()) > LABEL_MAX:
                yield f"{name}: flow {f['from']} → {f['to']} label is {len(f['label'].strip())} characters, the limit is {LABEL_MAX}"
            if f["change"] != "same":
                touched.update((f["from"], f["to"]))
        for ref, p in refs.items():
            if p["change"] == "same" and ref not in touched:
                yield f"{name}: {ref} has no change and no changed flow touches it; leave it out"


def before_kind(value):
    v = value.strip().strip("`").strip().lower()
    if not v:
        return "blank"
    if v.startswith("none"):
        return "none"
    m = re.match(r"as walk (\d+)\b", v)
    return f"as walk {m.group(1)}" if m else "steps"


def md_before_problems(walks):
    for w in walks:
        name = f"walk {w['n']}"
        kind = w["kind"]
        if kind is None:
            yield f"{name}: the .md has no `Before` line"
        elif kind == "blank":
            yield f"{name}: the .md `Before` line is blank"
        elif kind.startswith("as walk "):
            t = int(kind.split()[-1])
            target = next((x for x in walks if x["n"] == t), None)
            if t >= w["n"] or target is None or target["kind"] != "steps":
                yield f"{name}: `{kind}` must name an earlier walk whose `Before` names steps"


TYPED = re.compile(r"\btype\s+`([^`]+)`", re.I)
# `type` that starts a step or a clause, with no backtick span after it.
UNTYPED = re.compile(r"(?:(?:^|[,;])\s*|\b(?:and|then)\s+)type\s+(?=[^\s`])", re.I)


def typed_problems(name, step):
    # Each backtick span is emptied first: a `,` or a `type` inside quoted output is not a clause.
    if UNTYPED.search(re.sub(r"`[^`]*`", "``", step)):
        yield f"{name}: put the text to type in backticks right after `type`"
    # A typed command is the backtick span right after `type`; a See or Before line quotes output in backticks too.
    for cmd in TYPED.findall(step):
        cmd = cmd.strip()
        # An escaped or quoted `;` is part of one command.
        join = re.search(r";|&&", re.sub(r"\\.|'[^']*'|\"(?:\\.|[^\"\\])*\"", "", cmd))
        if join:
            yield f"{name}: `{cmd}` joins commands with `{join.group()}`; type one command per step"
        if re.match(r"clear(?:\s|;|&|$)", cmd):
            yield f"{name}: `{cmd}` starts with `clear`; never clear the screen in a walk"


def step_problems(plan, terminal):
    for walk in plan["walks"]:
        for step in walk["steps"]:
            yield from typed_problems(f"walk {walk['n']} steps", step)
        yield from typed_problems(f"walk {walk['n']} before", walk.get("before", ""))
        # The walker runs a Setup as commands, so data never comes from clicks in the video.
        setup = walk.get("setup", "").strip()
        if "`" not in setup and setup != "none":
            yield f"walk {walk['n']} setup: names no command; write the seed or fixture command in backticks, or none"
        # A terminal shows stdout and stderr mixed, so a walk can only check text on the screen.
        if terminal and (m := re.search(r"\b(stderr|stdout)\b", walk.get("must not", ""), re.I)):
            yield (f"walk {walk['n']} must not: names `{m.group(1)}`; a terminal shows stdout and stderr"
                   " mixed, so name text on the screen, as in `no line starting Error:`")
    for video in plan["videos"]:
        for k, step in enumerate(video["steps"], 1):
            where = f"video {video['n']} step {k}"
            typed = len(TYPED.findall(step))
            if typed > 1:
                yield f"{where}: types {typed} commands; type one command per step"
            yield from typed_problems(where, step)


FORMS = {
    "Slices": "Slice <n>, proves #<n>: <seam>` or `Slice 1, deletes dead code: <area>",
    "UI walks": "Walk <n>, proves #<n>",
    "Videos": "Video <n>, Setup of walk <n>, shows walks <n>",
}


def record_problems(plan):
    for block, t in plan["unread"]:
        name = block if block == "UI walks" else block.lower()
        yield f"{name}: {t} is not a `{FORMS[block]}` heading"


def brief_problems(brief):
    if brief is None:
        yield "brief: a chat plan needs a `## Brief` block"
        return
    if not brief["task"]:
        yield "brief: no `Task:` line"
    if not any(brief["done"]):
        yield "brief: no `Done when:` list"


# Marks a plan writes plainly: a long dash and a curly quote, outside backtick spans.
MARKS = [
    (re.compile("[\u2013\u2014]"), "long dash; write a comma, a colon, or two sentences"),
    (re.compile("[\u2018\u2019\u201c\u201d]"), "curly quote; write a straight quote"),
]


def prose_problems(prose):
    for n, line in prose:
        for mark, fix in MARKS:
            if mark.search(line):
                yield f"line {n}: {fix}"


def viewport_problems(plan):
    # Only the commands a walk runs: a note that quotes an old size opens nothing.
    places = [("facts open", plan["facts"].get("open", ""))]
    for walk in plan["walks"]:
        places.append((f"walk {walk['n']} setup", walk.get("setup", "")))
        places += [(f"walk {walk['n']} steps", step) for step in walk["steps"]]
        places.append((f"walk {walk['n']} before", walk.get("before", "")))
    for video in plan["videos"]:
        places += [(f"video {video['n']} step {k}", step) for k, step in enumerate(video["steps"], 1)]
    platform = "macos-outpost" if plan["facts"].get("platform", "").strip() == "macos-outpost" else "linux"
    width_max, height_max, sizes = PAGE_MAX[platform]
    for where, text in places:
        for m in VIEWPORT.finditer(text):
            width, height = int(m.group(1)), int(m.group(2))
            too = [f"{width} px wide"] * (width > width_max) + [f"{height} px tall"] * (height > height_max)
            if too:
                yield (f"{where}: `--viewport-size={width},{height}` is {' and '.join(too)}; the {platform} Sandbox"
                       f" shows a page at most {width_max}x{height_max}, so use {sizes}")


def problems(plan):
    yield from prose_problems(plan["prose"])
    yield from viewport_problems(plan)
    if not plan["title"]:
        yield "head: no `# Plan:` line"
    if plan["chat"]:
        yield from brief_problems(plan["brief"])
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", plan["date"]):
        yield "head: no `Date: YYYY-MM-DD` line under `# Plan:`"
    if not re.fullmatch(r"size/(XS|S|M|L|XL|XXL)", plan["size"]):
        yield "head: no `Size: size/<x>` line"
    if not plan["kind"]:
        yield "head: no `Type: <type>` line"
    yield from review_problems(plan)
    yield from new_test_problems(plan)
    yield from map_problems(plan["maps"])
    yield from record_problems(plan)
    for k, s in enumerate(plan["slices"], 1):
        if s.get("deletes") and k > 1:
            yield f"slices: slice {k} deletes dead code; only slice 1 may"
        elif s["n"] != k:
            # The page names each slice card by its place, so a file row's `S<k>` must be the k-th slice.
            yield f"slices: slice {k} is headed `Slice {s['n']}`; number the slices 1, 2, 3 in order"
    yield from file_problems(plan)
    for row in plan["bad"]["proof"]:
        yield f"proof: row {row['n']} has {row['cells']} cells, needs 6"
    if not plan["summary"]:
        yield "summary: no `## Summary` block"
    elif len(plan["summary"]) > SUMMARY_MAX:
        yield f"summary: {len(plan['summary'])} lines, the limit is {SUMMARY_MAX}"
    for key in ("Slice done", "Task done"):
        if not plan["gates"].get(key.lower()):
            yield f"gates: no `{key}:` line"
    if plan["kind"] == "perf" and plan["perf"] is None:
        yield "perf: a `Type: perf` plan with no `## Perf` block"
    if plan["perf"] is not None:
        for key in PERF:
            if not plan["perf"].get(key.lower()):
                yield f"perf: no `{key}:` line"
    for ref in plan["bad"]["proved"]:
        yield f"proved: {ref} needs `, <YYYY-MM-DD>. Used by <refs>.` at its end"
    walks = [{"n": walk["n"], "kind": before_kind(walk["before"]) if "before" in walk else None}
             for walk in plan["walks"]]
    yield from md_before_problems(walks)
    yield from step_problems(plan, plan["facts"].get("ui") == "terminal")
