---
name: project-memory
description: Project memory for BestClient. Use at the start of every session in the repository and at the end of every task. Reads and keeps the `.claude/memory/` folder in the repository: what was done, what was found, which files and sources were read, which decisions were made.
---

# Project Memory

## Where It Lives

Memory lives in the repository, in `.claude/memory/` on branch `main`.
It travels with the code. All chats and all computers see it.

Files:
- `.claude/memory/index.md` — short map: where to find what;
- `.claude/memory/log.md` — task entries, newest on top;
- `.claude/memory/bugs.md` — bugs found, their status and fix commit;
- `.claude/memory/decisions.md` — decisions by Nimiks and why;
- `.claude/memory/checklists/client.md` — client check checklist.

## At the Start

1. Read `.claude/memory/index.md`.
2. Read recent entries in `log.md` that relate to your task.
3. Check `bugs.md` and `checklists/client.md` for open items on your topic.
4. If the folder does not exist, create it from this skill.

Do not search from scratch for what is already written. Do not trust an entry blindly:
if the code changed since then, update the entry.

## At the End

Append a new entry to `log.md`, newest on top, using this template:

```
## YYYY-MM-DD — short task name

What Nimiks asked: ...
What was done: ...
Commit: ...
Files read: ...
Sources: DDNet links, docs, other chats.
Commands and result: build, run, ipa link.
Open: ...
```

If a bug was found, add it to `bugs.md`:
`date | short description | cause | status (open/fixed) | commit`.
If a decision was made that must not change silently, add it to `decisions.md`.

## Rules

- Write short, in facts, no chat recap.
- Use today's date.
- Never delete or rewrite other entries. Append only.
- Fix a wrong old entry with a new dated line.
- Never write passwords, keys or personal data.
- Write only what will help next time.
- Commit memory edits to `main` together with your task.
