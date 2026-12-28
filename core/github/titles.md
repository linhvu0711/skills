# Titles

The shape of every PR title and issue title these skills write, a capture's too. The repo's own shape comes first; ours serves a repo that has none. A caller brings the kind, `pr` or `issue`, a **word** (a type, `epic`, `seed`, or `bug`), and what the title says. This file alone decides the shape, and if and how the word shows.

PRs and issues are picked apart, each from its own facts: a repo can have one shape for each.

## 1. Read

```bash
python3 title_facts.py <owner/repo> pr|issue
```

The script sits next to this file. `<owner/repo>` is the repo the title goes to. It prints one JSON object: `rules`, the lines about titles in the files that can hold a title rule, each with the lines after it, and the whole config of a title check; and `titles`, the newest titles people wrote. It takes 2 to 4 seconds; run it once per kind and run, for a repo you know too, since its rule can be new. `stop:` on stderr: show it, stop.

## 2. Pick

The first of three that holds:

1. **Written.** An entry in `rules`, or a rule for this repo you hold already, from its files or from the user, says how a title of this kind looks: a sentence in a doc, the `title:` or a hint of the template this title falls under, the types and scopes a CI check allows. It wins over every past title. A rule that runs on past its `text`, or that points to another file, such as a config or a script: read the rest with `gh api repos/<owner/repo>/contents/<path> -H 'Accept: application/vnd.github.raw'`. These set no shape: a rule about commit messages alone, a workflow that only passes a title on, an empty `title:`.
2. **Shared.** Write down the shape the most entries in `titles` have, and count them. More than half: that is the shape. Any shape counts: `Area: what you see`, a type word, or a plain sentence with no prefix.
3. **Ours.** No shape has more than half, or `titles` is empty. A PR: `type(scope): summary`, per `pr-shape.md` § Title. An issue: `[word] noun phrase`, as `[feat] Export orders as CSV`, `[epic] Teams`, `[seed] Cache user avatars on the profile page`, or `[bug] Nightly job skips rows with null email`.

## 3. Fill

- **The shape has a place for a type**, as `fix: …` or `[Bug] …`: the word goes there, in the repo's word for it and its letter case, as `bug` where the repo writes `[bug]` for our `fix`. The repo has no word for it: ours. A written rule that lists the words it allows: the nearest one on the list, as `feat` for a `seed`.
- **It has none**, as `Area: what you see` or a plain sentence: the title shows no word. The label holds it.
- **It has an area or a scope**: one the repo's titles use; none fits: the part of the product the title is about, named as the repo names it. A shape that makes it optional: only when one clearly fits.
- **The rest** says what the caller brought, worded as the repo words it: its mood, its capital letters, its end mark. An issue title is under 70 characters and a PR title 72 at most, with no trailing period, unless the repo's shape says otherwise.
