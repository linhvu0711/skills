# Hooks fail open

A hook that hits an error prints nothing, exits 0, and lets the chat go on, a gate too. Failing closed looks safer for a gate, but these hooks run in every chat on the machine. One bug would stop every chat until someone fixed it by hand, and the chat that would fix it is blocked too. The cost: a broken gate lets through what it should stop, with no message, so the tests in `tests/hooks/` are the guard. Hooks never use `set -e`.
