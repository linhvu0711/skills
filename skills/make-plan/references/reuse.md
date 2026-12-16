# Reuse search

Before the plan writes new code, it finds the code the repo already has for each job the change needs. A match the planner never saw is the miss this search is for, so the helper gets the jobs and none of the planner's view.

## The list

Write it yourself, from the facts in hand, in the words of someone who has never seen this code:

- `Where:` the place in the product the change is for, as a user would say it.
- `J1:`, `J2:`, …: one job per line, each thing the code must do after the change that it does not do right today. Name what goes in, what comes out, and the case that makes it hard. The small jobs count too: a cut, a check, a format, a merge, a record kept for later. A job that several places need is one line. Most changes have one to four.
- `T1:`, …: the setup its tests need, usually one line: the state to make, and the result to read.

A line holds no code name, no file, and no way to do it. A name leads the helper to what you know already.

```
Where: the page that lists a shop's orders, and the file a person downloads from it
J1: turn one order into one line of a table file; a note with a comma or a line break stays in one field
J2: remember which orders a person picked, so they are still picked after a reload
T1: a shop with three orders, one of them refunded; read the file the person gets
```

`J1: add escapeCsv() to the exporter` is a bad line: it names code and picks the fix.

## The brief

The brief is the text below with the folder and the list filled in, and nothing else.

```
Find code to reuse. Read only the code in <BASE_WT>. For each job in the list, find what this repo already has that does it, or comes closest. A job says in plain words what code must do. The repo may call it something else, so judge each hit by what its code does. Why the code near it is wrong, and how to fix it, is someone else's work: leave both out.

<the list>

Search each job in these four ways. Do all four, even when the first one finds a match:

1. Near: find the code that does what `Where` describes. Then go through the data it holds, passes on, and saves: open each type or record, and for each field find the lines that fill it and the lines that read it. A field, a list, or a flag that already holds what a job needs is a match, also when only one branch uses it today.
2. Siblings: find the other places in the repo that meet the same case, and see what each one calls or keeps for it.
3. Words: search the whole repo with at least six words per job: the action, other words for the action, the data, what goes wrong without it, and the technical term for that. Search comments, docs, and agent rule files too, since they often name the code to use.
4. Tests: search the test files and their helpers for code that makes the state in each `T` line.

Open each hit and read its code before you report it. Name the smallest piece that does the job, a helper, a type, or a field, never the long function around it.

Before you answer, go back over each line you are about to write under `Does not cover`. Where it says the job is done in one case and not in another, find what the code reads in the case that works. That field, type, or helper is a match of its own, under its own name, and often the closest one.

Your answer is this and nothing more, with one to four matches per line of the list, the closest first:

J1
- `path:line` `name`: <what it does, one sentence>. Used by: <how many places>, as `path:line`, `path:line`. Does not cover: <what the job needs that it lacks, one sentence, or nothing>
Searched: <the words>

When nothing does a job, give the closest code all the same, and say in `Does not cover` what it lacks.
```
