"""What Claude Code puts at the start of a user message the user did not type.

The finder and the extractor next to this file both skip such a message. One
harness's marker can open a real prompt in another, so each harness keeps its
own list.
"""

# Claude Code's command output and shell wrappers.
INJECTED = (
    "<local-command-caveat>",
    "<local-command-stdout>",
    "<command-stdout>",
    "<bash-stdout>",
    "<bash-input>",
)
