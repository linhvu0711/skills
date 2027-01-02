# Screens

For a plan with a Done-when line on a screen: the look, the walks, the before shots, and the videos. It fills the `UI walks` and `Videos` blocks of `plan.md` § Shape.

## Look

The executor has no taste, so the plan holds every look decision. A slice on a screen names in `Change` the mockup frame it matches and the component or screen it copies, `file:line`: the one the Standard names for that job when it names one, else the nearest. What the mockup and the repo leave open (spacing, copy, empty and error text, a color) is a small fork: pick, write it under `Decided`. No mockup and no rule to copy: a big fork, ask.

## UI walks

Every step names an exact label, route, key, or element. `Setup` is the commands that put the app in the state the line assumes, each in backticks, run in order, or `none`. Saved data comes from the repo's seed or e2e helper, which the walker runs in the Sandbox through `proofbox exec`. No such helper: the app's own HTTP API, called with `curl` the way its page calls it. Neither: the first slice that needs the data adds a seed command beside the repo's e2e helpers. A login is a saved session the starter loads with `--storage
<file>`, made by a Setup command, or the login written as `Steps`. A walk that needs a clean start moves the old data aside in `Setup`, `[ ! -e <path> ] || mv <path> "$(mktemp -d)"`, which passes when there is none; never `rm`, which the walker's host may refuse. A
walk that opens its own page puts the `walk-browser` command last. `../../skills/make-plan/scripts/build_page.py` refuses a `Setup` with no backtick command that is not `none`. Each `See` item is visible at the walk's `Screen` size in the state its `Setup` makes: a row the seed or fixture holds, on the screen the steps reach, with no scroll or filter the steps do not take. A `See` names no value that follows the real clock, such as a date the sample data moves to today or a time like `2 days ago`; it names a value the `Setup` fixes, or the clock is set as below. A walk whose `See` depends on the date or the time of day sets the clock in `Setup`, to a named time: in a web walk the starter's `--clock <time>`, else the hook the repo's tests use (a fake timer, a seed date), so the walk shows the same at any hour and never waits for the real clock. No such hook in the repo: a big fork, ask. A `See` state that lasts under about 1 s, such as a loading spinner, a flash, or a toast that fades, names in its walk's `Setup` a fake, a test scenario, or a delay hook the repo has that keeps it on screen, so the walk can stop on it. With no such hook, that line is proved by a test or a one-time check, as `slices.md` § New tests picks, not by a walk. `Must not` is the negative check. In a web walk it is often what the screenshot cannot show: `no console error` and `no failed request`, which the walker reads from the browser log each video saves. In a terminal walk it is text the screen shows or must not show, as in `no line starting Error:`, never `stderr` or `stdout`, which a terminal shows mixed; `../../skills/make-plan/scripts/build_page.py` refuses those words there. One walk per row on a screen, happy and unhappy. No two walks end in the same picture: the screenshot is the proof, so a walk whose `See` matches another walk's proves nothing on its own. Change the steps until each walk ends in its own state; a `Cancel` walk first types a new value, then cancels, and `See` names the old value.

A step is one action: one click, one key, or one command typed and sent with `Return`. Text to type, a command or a value, sits in backticks right after the word `type`. A command stands alone: never two joined with `;` or `&&`, never two in one step, and never `clear` first, since a viewer of the video must see each command and its result. `../../skills/make-plan/scripts/build_page.py` refuses a step that breaks this, naming the walk or video and the step. In a terminal:

```markdown
  1. Type `tally status`, press Return.
  2. Type `tally rules list`, press Return.
```

never one step that types `clear; tally status; tally rules list`.

## Before shots

A walk's `Before` line names steps when its screen exists on the base and the change alters what a person sees there: a fix for a bug on a screen, a new look, layout, or text, or new behavior on a screen that exists, such as a new sort order or a new button on an old page. The line names the steps, from the walk's `Setup`, that reach the same screen on the base, and what the screen shows there now, as exact as `See`; for a bug, the wrong state. A step that needs what the change adds is left out: the base has no `Undo` button, so the shot is the screen before that click. `Before: none` for a new page, a new dialog, or new output where there was none: there is nothing to compare. Two walks whose before shots would be the same picture: the first names the steps, the rest say `as walk n` and share its shot. The shot uses the walk's `Setup` data and the `Screen` size, so the two pictures line up. A Setup command that a slice adds is not on the base: the `Before` line starts with the base's own command for the same data, in backticks, or is `none` with a `Decided` line that says why.

## Videos

The fewest recordings that show every walk. Walks that share a `Setup` go in one video, ordered so each walk's end state is the next walk's start state, or with a reset step between them. Start a new video only when the `Setup` differs, or a walk leaves a state no in-video step can undo. Numbered steps, exact labels; a `Shows` line ties each walk's `See` to the step where it appears, and the screenshot is that frame.
