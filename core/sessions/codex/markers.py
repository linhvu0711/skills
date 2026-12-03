"""What Codex puts at the start of a user message the user did not type.

The finder and the extractor next to this file both skip such a message. One
harness's marker can open a real prompt in another, so each harness keeps its
own list.
"""

# Codex's instructions and context blocks.
INJECTED = (
    "# AGENTS.md instructions",
    "AGENTS.md instructions for",
    "<INSTRUCTIONS>",
    "<environment_context>",
    "<user_instructions>",
    "# Collaboration Mode",
    "<user_shell_environment>",
    "<recommended_plugins>",
    "========= MEMORY_SUMMARY BEGINS =========",
)
