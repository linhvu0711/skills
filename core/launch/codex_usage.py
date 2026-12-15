#!/usr/bin/env python3
"""Say whether Codex has quota left.

Usage:
  codex_usage.py

It asks Codex's own app server, which starts no thread and calls no model,
and prints one line:
  CODEX=ok       Codex can run
  CODEX=out      its included quota is used up
  CODEX=unknown  it gave no answer; a warn: line on stderr says why
Exit 0 for all three.
"""

import argparse
import json
import shutil
import subprocess
import sys
import threading

# Codex answers in about a second; a server that hangs is killed at this many.
LIMIT = 20
READ = 2
MESSAGES = (
    {"id": 1, "method": "initialize", "params": {"clientInfo": {"name": "codex-usage", "version": "1"}}},
    {"method": "initialized"},
    {"id": READ, "method": "account/rateLimits/read"},
)


def ask():
    """The app server's answer to the quota read, or None when it ends first."""
    server = subprocess.Popen(["codex", "app-server"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, text=True)
    timer = threading.Timer(LIMIT, server.kill)
    timer.start()
    try:
        # The server quits without an answer once its stdin closes, so stdin
        # stays open until the answer is in.
        for message in MESSAGES:
            server.stdin.write(json.dumps(message) + "\n")
        server.stdin.flush()
        for line in server.stdout:
            answer = json.loads(line)
            if answer.get("id") == READ:
                return answer
        return None
    finally:
        timer.cancel()
        server.kill()
        server.communicate()


def main():
    argparse.ArgumentParser(description="Say whether Codex has quota left.").parse_args()
    allowed = None
    if not shutil.which("codex"):
        why = "codex not found"
    else:
        try:
            answer = ask()
        except (OSError, ValueError) as e:
            why = str(e)
        else:
            if answer is None:
                why = "codex app-server ended with no answer"
            elif "error" in answer:
                why = answer["error"].get("message", "codex app-server gave an error")
            else:
                # Codex's own verdict: its protocol says not to work it out
                # from the percents or the reset times.
                allowed = answer["result"].get("ordinaryUsageAllowed")
                why = "Codex does not say whether use is allowed"
    if allowed is None:
        print("CODEX=unknown")
        print(f"warn: cannot read the Codex quota: {why}", file=sys.stderr)
    else:
        print("CODEX=ok" if allowed else "CODEX=out")


if __name__ == "__main__":
    main()
