"""Name the program a shell command ran, so the same work falls in one group.

`program(command)` reads the command as a shell does: a word in quotes or in a
heredoc is text, a `cd` before the real work is skipped, and what comes after
a pipe only trims the output. A loop that sleeps, and a long sleep, is
`wait loop`, whatever it waits for.
"""

import os
import re
import shlex

WAIT_LOOP = "wait loop"
LONG_SLEEP = 5  # seconds; a shorter one only lets a server start

HEREDOC = re.compile(r"(?<!<)<<(?!<)-?[ \t]*(['\"]?)([\w.]+)\1([^\n]*)\n.*?(?:^[ \t]*\2[ \t]*$|\Z)", re.S | re.M)
DESCRIPTOR = re.compile(r"\d*>&\d+|&>>?")
OPERATORS = ";&|()\n"
ASSIGNMENT = re.compile(r"[A-Za-z_]\w*\+?=")
NUMBER = re.compile(r"\d+(\.\d+)?[smhd]?")
SUBCOMMAND = re.compile(r"[a-z][a-z-]*")
LOOPS = {"while", "until", "for"}
KEYWORDS = {"if", "then", "elif", "else", "fi", "do", "done", "while", "until", "!", "{", "}", "$", "time"}
# Each runs the command after it, past its own options and numbers.
WRAPPERS = {"env", "timeout", "nohup", "sudo", "nice", "command", "exec"}
VALUE_NEXT = {"-u", "-s", "-k"}  # their options that take the next word
# A command line often does small things around its real work. These rank below
# it, so the line is named by the work: first the ones that only set up, then
# quick ones, then searches.
SETUP = {"cd", "echo", "printf", "export", "set", "unset", "source", ".", "true", "false", ":", "test", "[", "[[", "for",
         "case", "esac", "sleep", "local", "read", "wait", "trap", "return", "exit", "kill", "continue", "break", "#"}
QUICK = {"cat", "head", "tail", "sed", "awk", "cut", "sort", "tr", "ls", "wc", "pwd", "date", "mkdir", "touch", "cp", "mv",
         "rm", "ln", "chmod", "stat", "which", "basename", "dirname", "realpath", "mktemp", "jq", "diff", "tee", "env", "ps",
         "git add", "git status", "git diff", "git log", "git show", "git rev-parse", "git branch", "git stash",
         "git checkout", "git switch", "git config", "git remote", "git merge-base", "git ls-files"}
SEARCH = {"grep", "rg", "find", "fd"}
INTERPRETERS = {"bash", "sh", "zsh", "python", "python3", "node", "ruby", "perl", "tsx", "deno"}
# Each tool whose first word says what it does, with how many such words to keep.
TOOLS = {"git": 1, "gh": 2, "npm": 1, "pnpm": 1, "yarn": 1, "bun": 1, "bunx": 1, "npx": 1, "cargo": 1, "docker": 1,
         "go": 1, "uv": 1, "make": 1, "kubectl": 1, "turbo": 1}
PASS_ON = {"run", "exec", "dlx", "--"}
TAKES_VALUE = {"-C", "-c", "-F", "-w", "-R", "--filter", "--dir", "--prefix", "--cwd", "--workspace", "--repo"}


def parts(command: str) -> list[tuple[str, list[str]]]:
    """The command's parts, each with the operator before it and its words."""
    text = HEREDOC.sub(lambda m: f"{m[3]}\n", command.replace("\\\n", " "))
    lexer = shlex.shlex(DESCRIPTOR.sub(" ", text), posix=True, punctuation_chars=OPERATORS)
    lexer.whitespace, lexer.whitespace_split, lexer.commenters = " \t\r", True, ""
    out, before, words = [], "", []
    for token in lexer:
        if token and set(token) <= set(OPERATORS):
            if words:
                out.append((before, words))
            before, words = token.strip("\n") or "\n", []
        else:
            words.append(token)
    return out + ([(before, words)] if words else [])


def bare(words: list[str]) -> list[str]:
    """The words from the program on, past keywords, assignments, and wrappers."""
    i = 0
    while i < len(words):
        w = words[i]
        if w in KEYWORDS or ASSIGNMENT.match(w):
            i += 1
        elif w in WRAPPERS:
            i += 1
            while i < len(words) and (words[i].startswith("-") or words[i - 1] in VALUE_NEXT or ASSIGNMENT.match(words[i]) or NUMBER.fullmatch(words[i])):
                i += 1
        else:
            break
    return words[i:]


def name(words: list[str]) -> str:
    tool, rest = os.path.basename(words[0]), words[1:]
    if tool in INTERPRETERS:
        for i, w in enumerate(rest):
            if w == "-m" and i + 1 < len(rest):
                return f"{tool} -m {rest[i + 1]}"
            if w in ("-c", "-e"):
                return f"{tool} {w}"
            if w == "-":
                break
            if not w.startswith("-"):
                # A folder held in a variable differs from run to run, so it is no part of the name.
                return f"{tool} {'/'.join(p for p in w.split('/')[-2:] if '$' not in p) or w}"
        return tool
    if tool not in TOOLS:
        return tool
    kept, skip = [], False
    for w in rest:
        if skip:
            skip = False
        elif w in TAKES_VALUE:
            skip = True
        elif not w.startswith("-") and w not in PASS_ON:
            if kept and not SUBCOMMAND.fullmatch(w):
                break
            kept.append(w)
        if len(kept) == TOOLS[tool]:
            break
    return " ".join([tool, *kept])


def rank(name: str) -> int:
    return 0 if name in SETUP else 1 if name in QUICK else 2 if name in SEARCH else 3


def program(command: str) -> str:
    try:
        found = parts(command)
    except ValueError:
        # A quote that never closes: the shell could not have read it either.
        return os.path.basename((command.split() or [""])[0])
    sleeps = [w for _, words in found if (w := bare(words)) and w[0] == "sleep"]
    if sleeps and any(words[0] in LOOPS for _, words in found):
        return WAIT_LOOP
    if any(len(w) > 1 and NUMBER.fullmatch(w[1]) and (w[1][-1] in "mhd" or float(w[1].rstrip("s")) >= LONG_SLEEP) for w in sleeps):
        return WAIT_LOOP
    functions = {words[-1] for (_, words), (after, _) in zip(found, found[1:]) if after.startswith("()")}
    ran = [w for before, words in found if not (before.startswith("|") and before != "||") and (w := bare(words)) and w[0] not in functions]
    if not ran:
        return os.path.basename((command.split() or [""])[0])
    return max(map(name, ran), key=rank)
