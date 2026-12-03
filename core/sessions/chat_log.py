"""Read a chat log: its JSON lines, and the text of one message.

Claude Code and Codex both keep a chat as JSON lines, and both put a
message's text in a string or in a list of typed blocks. The finders and the
extractors under sessions/ read them through two helpers: ``Rows`` gives each
line's JSON value and counts the lines that are not JSON, and ``text_of`` gives
a message's text.
"""

from __future__ import annotations

import json
from collections.abc import Iterable, Iterator

TEXT = ("text", "input_text", "output_text")
IMAGE = ("image", "input_image", "output_image")


class Rows:
    """Each line's JSON value, in order. A blank line is skipped, and so is a
    line that is not JSON; ``bad`` counts those that end in a newline. A last
    line with none is still being written, so it is not counted."""

    def __init__(self, lines: Iterable[str]):
        self.lines = lines
        self.bad = 0

    def __iter__(self) -> Iterator[object]:
        for raw in self.lines:
            line = raw.strip()
            if not line:
                continue
            try:
                yield json.loads(line)
            except ValueError:
                if raw.endswith("\n"):
                    self.bad += 1


def skipped_note(bad: int) -> list[str]:
    """A session's note on the lines skipped as not JSON; none when there are none."""
    return [f"{bad} line{'' if bad == 1 else 's'} skipped: not JSON"] if bad else []


def text_of(content, image: str | None = None) -> str:
    """A message's text: a string as it is, or a block list's text joined by
    newlines, with `image` standing for each image block when it is given."""
    if isinstance(content, str):
        return content
    if content is None:
        return ""
    if not isinstance(content, list):
        return str(content)
    parts = []
    for b in content:
        if isinstance(b, str):
            parts.append(b)
        elif isinstance(b, dict):
            if b.get("type") in TEXT:
                parts.append(b.get("text", ""))
            elif image and b.get("type") in IMAGE:
                parts.append(image)
    return "\n".join(p for p in parts if p)
