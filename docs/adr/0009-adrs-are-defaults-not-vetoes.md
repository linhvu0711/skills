# ADRs are defaults, not vetoes

ADRs are defaults that stop fresh agents from undoing deliberate choices, re-proposing rejected options, or breaking hidden constraints. Keeping superseded files and amendment chains on disk grew `docs/adr/` past 100 files and forced skills to scan stale text on every run. We now edit an ADR in place when a decision changes and delete it when it stops applying. Git history keeps past versions.

Write or keep an ADR only if deleting it would lead a fresh agent to make the wrong choice, and neither the code, a short comment, `CONTEXT.md`, nor a one-line `Why:` in `CODING_STANDARDS.md` stops that mistake. An ADR states only the non-obvious reason or constraint and leaves out behavior other files already show. Skills still need user approval in the task or plan before editing or deleting an ADR.
