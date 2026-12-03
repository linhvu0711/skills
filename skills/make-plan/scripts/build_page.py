#!/usr/bin/env python3
"""Build a plan page from its Markdown, the only source of the page.

    build_page.py <plan-slug.md>

Prints `page: <html path>` and exits 0. Prints each problem on stderr and
exits 1 without changing the old page when a block is bad.
"""
import argparse
import importlib.util
import os
import sys

import plan_reader

# page.py sits in the core, off sys.path, so it is loaded by path.
_spec = importlib.util.spec_from_file_location("page", os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "..", "core", "page", "page.py"))
page = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(page)


FACTS = ("repo", "base", "test", "typecheck", "lint", "build", "run", "ui", "open", "screen", "platform", "standards")


def text(values):
    return " ".join(v.strip() for v in values if v.strip())


def top_review(parts):
    rv = {k: text(parts.get(p, [])) for k, p in
          [("change", "Change"), ("approach", "Approach"), ("in", "In"), ("out", "Out")]}
    blast = parts.get("Blast radius", {})
    rv["blast"] = {k: blast.get(b, "") for k, b in
                   [("dependency", "Dependency"), ("schema", "Schema"), ("api", "API"), ("config", "Config"), ("ci", "CI")]}
    rv["blast"]["touches"] = blast.get("Touches", [])
    rv["risks"] = [{"belief": r["belief"], "ifWrong": r["ifWrong"], "proved": r["proved"]} for r in parts.get("Risks", [])]
    return rv


def layer_review(parts):
    choices = parts.get("Choices", [])
    return ({"choices": [{"ref": c["ref"], "text": c["text"]} for c in choices],
             "works": [w["text"] for w in parts.get("Works when", [])]},
            [pick(c["fork"], ("question", "pick")) for c in choices if c["fork"]])


def page_maps(maps):
    got = []
    for m in maps:
        if m["none"]:
            continue
        parts = [{"ref": p["ref"], "name": p["name"], "job": p["job"], "change": p["change"], "group": p["group"],
                  "kind": p["kind"], "at": p["at"], "x": p["x"] or 0, "y": p["y"] or 0, "layer": p["layer"]}
                 for p in m["parts"]]
        flows = [pick(f, ("from", "to", "label", "change", "layer")) for f in m["flows"]]
        got.append({"area": m["area"], "parts": parts, "flows": flows})
    return got


def pick(record, keys):
    # A key the plan lacks stays absent: the page shows a Before row for any walk whose before is not null.
    return {k: record[k] for k in keys if k in record}


def page_slice(s):
    tests = [pick(t, ("file", "name", "given", "when", "then", "red", "mutate")) for t in s["tests"]]
    return {**pick(s, ("seam", "proves", "change", "docs", "deletes")), "tests": tests}


def page_walk(w):
    page = pick(w, ("proves", "steps", "setup", "where", "see", "before"))
    if "must not" in w:
        page["mustNot"] = w["must not"]
    return page


def page_video(v):
    return pick(v, ("title", "setup", "walks", "steps", "shows"))


def page_layer(layer, issue):
    review, forks = layer_review(layer["review"])
    proof = [{k: r[k] for k in ("line", "test", "walk", "video", "artifact")} for r in layer["proof"] if r["cells"] == 6]
    gates = layer["gates"]
    page = {"issue": issue, "title": layer["title"], "summary": " ".join(layer["summary"]), "review": review,
            "forks": forks, "seams": [pick(s, ("name", "at", "why")) for s in layer["seams"]], "proof": proof,
            "slices": [page_slice(s) for s in layer["slices"]],
            "walks": [page_walk(w) for w in layer["walks"]], "videos": [page_video(v) for v in layer["videos"]],
            "gates": {"slice": gates.get("slice done", ""), "task": gates.get("task done", "")},
            "decided": [pick(d, ("what", "why")) for d in layer["decided"]], "out": layer["out"],
            "files": [{k: f[k] for k in ("path", "from", "change", "generated", "slices", "note")} for f in layer["files"]]}
    if layer["perf"] is not None:
        page["perf"] = pick(layer["perf"], ("metric", "command", "before", "pass rule"))
    return page


def page_data(plan):
    number, title, facts = plan["number"] or 0, plan["title"], plan["facts"]
    issue = {"size": plan["size"]}
    if number:
        issue = {"number": number, "url": f"https://github.com/{facts.get('repo', '')}/issues/{number}", **issue}
    parts = plan["reviews"][0]["parts"] if plan["reviews"] else {}
    proved = [{"fact": p["fact"], "ran": p["ran"], "date": p["date"], "usedBy": p["usedBy"]}
              for p in plan["proved"] if p["fact"] is not None]
    layers = []
    if plan["run"]:
        stack = {int(r["n"]): r for r in plan["stack"] if r["n"].isdecimal()}
        for layer in plan["layers"]:
            row = stack.get(layer["n"], {})
            layer_issue = {"number": layer["issue"],
                           "url": f"https://github.com/{facts.get('repo', '')}/issues/{layer['issue']}",
                           "size": row.get("size") or ""}
            page = page_layer(layer, layer_issue)
            page["review"]["change"] = text(layer["review"].get("Change", []))
            page["targets"] = row.get("base") or ""
            page["points"] = row.get("points") or 0
            layers.append(page)
    else:
        layers.append(page_layer(plan["layers"][0], dict(issue)))
    if plan["kind"]:
        issue["kind"] = plan["kind"]
    data = {"title": title, "issue": issue, "date": plan["date"], "run": plan["run"],
            "review": top_review(parts), "maps": page_maps(plan["maps"]), "facts": pick(facts, FACTS), "proved": proved,
            "layers": layers}
    if plan["run"]:
        data["points"] = plan["points"]
    no_map = next((m["none"] for m in plan["maps"] if m["none"]), None)
    if no_map:
        data["noMap"] = no_map
    return data


def strings(node, path=""):
    if isinstance(node, str):
        yield path, node
    elif isinstance(node, dict):
        for k, v in node.items():
            yield from strings(v, f"{path}.{k}" if path else k)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            yield from strings(v, f"{path}[{i}]")


def tick_problems(data):
    for where, text in strings(data):
        if text.count("`") % 2:
            yield f"{where}: odd number of backticks, one shows raw: {text[:80]}"


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("plan", help="the plan .md")
    path = ap.parse_args().plan
    plan = plan_reader.read(path)
    if not plan["reviews"]:
        sys.exit(f"stop: not a make-plan .md: {os.path.basename(path)}")
    data = page_data(plan)
    problems = [*plan_reader.problems(plan), *tick_problems(data)]
    if problems:
        sys.exit("\n".join(problems))
    assets = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(__file__))), "assets")
    with open(os.path.join(assets, "shell.html"), encoding="utf-8") as f:
        shell = f.read()
    with open(os.path.join(assets, "layout.js"), encoding="utf-8") as f:
        layout = f.read()
    output = os.path.splitext(path)[0] + ".html"
    page.write(output, page.fill(shell, data).replace('<script src="layout.js"></script>', "<script>\n" + layout + "</script>"))


if __name__ == "__main__":
    main()
