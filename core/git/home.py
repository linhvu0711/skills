#!/usr/bin/env python3
"""Name the GitHub repo that holds each file.

    home.py <path>...

Prints [{"path", "home", "file"}], one per path: the `owner/name` of the repo
that holds the path's real file, by checkout.sh next to this file, and the
file's path in it, or {"path", "unknown"} with "in no git repo" or "no GitHub
remote". Shared by the skills audit-agent-sessions, audit-agent-speed,
and cut-agent-cost.
"""

import argparse
import json
import os
import subprocess

CHECKOUT = os.path.join(os.path.dirname(os.path.realpath(__file__)), "checkout.sh")


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("paths", nargs="+", metavar="path")
    rows = []
    for path in ap.parse_args().paths:
        real = os.path.realpath(path)
        d = real if os.path.isdir(real) else os.path.dirname(real)
        # A file the fix will add is placed by the nearest folder that exists.
        while not os.path.isdir(d):
            d = os.path.dirname(d)
        top = subprocess.run(["git", "-C", d, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if top.returncode != 0:
            rows.append({"path": path, "unknown": "in no git repo"})
            continue
        top = os.path.realpath(top.stdout.strip())
        slug = subprocess.run(["bash", CHECKOUT, "slug", top], capture_output=True, text=True)
        if slug.returncode != 0:
            rows.append({"path": path, "unknown": "no GitHub remote"})
            continue
        rows.append({"path": path, "home": slug.stdout.strip(), "file": os.path.relpath(real, top)})
    print(json.dumps(rows))


if __name__ == "__main__":
    main()
