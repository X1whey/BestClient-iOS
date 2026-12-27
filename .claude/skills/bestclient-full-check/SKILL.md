---
name: bestclient-full-check
description: Full check of the BestClient client and the whole project. Use when Nimiks asks for a "full fix", "run everything", "check all", "audit", "full test", "check the client", and after any edit before saying "done".
---

# Full BestClient Check

## Main Rule

A complaint from Nimiks is one line in the list, not the whole list.
Fixing only what he pointed at and saying "done" is forbidden.
Work is finished only after the whole list below is checked.

## Step 1. Build the Checklist

Open `.claude/memory/checklists/client.md`.
If the file does not exist, create it from the repository code.
If it exists, add everything new that appeared in the code since last time.

The checklist must have a separate item for each:
- screen, tab and sub-tab, in both navigation styles;
- settings row: tap, expand, open;
- toggle, slider, dropdown, text field, button;
- connection path: regular server, local server, training, reconnect;
- config save and load, nickname, skin, password;
- HUD, chat, text input, score table;
- files in Documents: logs, reports, screenshots;
- behavior after minimizing and returning to the game.

Write each item so Nimiks can do it by hand on iPhone.

## Step 2. Walk the Checklist

For each item find the code that runs on that action.
Check the whole function, the whole file and everything it calls. Not only the line from the complaint.
Look for: null pointer, out-of-bounds access, wrong index or id, early return, thread races, dead branch, mismatched constants, leftover code.

Give each item one result:
- `ok` — with function and line, why it works;
- `bug` — with cause and fix plan;
- `not checked` — with the reason.

Compare with working DDNet (`X1whey/ddnet`), as Nimiks requires.
Do not guess. If the code does not show it, say so.

## Step 2b. iPhone Reality Check

BestClient runs on iPhone only. Every feature must be checked against iPhone reality, not desktop.
For each item ask: can a finger on an iPhone touch screen do this?

Search the whole code for desktop-only things and mark each one:
- on-screen keyboard, key press or text input that expects a hardware keyboard (`SDL_TEXTINPUT`, `KeyEvent`, `Shift`, `Ctrl`, `Alt`, `Tab`);
- mouse hover, mouse wheel, right click, cursor position, cursor image, tooltips, drag with title bar; scroll by wheel instead of touch drag;
- window resize, fullscreen, minimize, multiple windows, `SDL_ShowCursor`, `SetWindowTitle`;
- desktop-only menus: `Connect`, `Play`, `Configs`, `Fun`, map editor keys and hotkeys, console commands that need typing;
- file picker, file path text field, copy and paste through system clipboard that needs desktop input;
- Steam, Discord, updater, `system()` calls, external links that open a desktop browser;
- any button or menu row whose handler only works on desktop, or does nothing, or is hidden on iOS.

Give each such item one result:
- `works on iPhone` — with function and line, how a finger uses it;
- `broken on iPhone` — feature exists in UI or hotkey but cannot be used without a keyboard or mouse; give cause and a fix plan (touch replacement) or mark it as removed/hidden;
- `missing touch UI` — the feature works in code but has no iPhone button or gesture to reach it.

A control that is shown on screen but does nothing on iPhone is a bug, same as a crash. Report every one, even small.
Never say a feature works just because desktop DDNet has it.

## Step 3. Fix

Fix every bug found, not only the first two.
After a fix, check the neighbor branches of the same function: the same bug often sits next to it.
Keep the fix minimal. Add no extra code.

## Step 4. Prove It

Before the word "done":
- run the build through GitHub Actions (`build-ios.yml`, `macos-26-intel`);
- check that the build passed and take the run link;
- put the ipa in Dropbox `/BestClient` as one file, delete the old one;
- check that every checklist item is closed or honestly marked.

Without a build and a full checklist walk, the words "fixed" and "done" are forbidden.

## Step 5. Report

At the end give:
- a table: item, result, cause, how it was checked;
- every flaw found, even small ones;
- what changed in the new build;
- run link, ipa link, size, SHA256;
- what Nimiks must check on iPhone by hand.

## Memory

After the work, append the result to `.claude/memory/log.md` per the `project-memory` skill.
If a new bug was found, add an item to `.claude/memory/checklists/client.md`.
