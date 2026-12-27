## 2026-12-27 — Add skills and project memory

What Nimiks asked: Add three skills to BestClient, commit to main, push. No build.
What was done: Added .claude/skills/{bestclient-full-check,project-memory,caveman}/SKILL.md and .claude/memory/*.
Commit: 123eebec79759aad056ed2455bdb41498422ede8
Files read: attached SKILL.md docs.
Open: none.

## 2026-12-27 — Fix settings tab and server connect

What Nimiks asked: Fix BestClient settings tab open and connect kicks on any server.
What was done: Fixed DoButton_MenuTab alpha gating; fixed iOS app-active socket recreate and password. Build run 52039458886 passed; IPA uploaded.
Commit: eda299899ca15287d0a861ea6fe52b9313c56e44
Files read: settings_nav.cpp, local_server.cpp, ios_server.cpp, client.cpp, menus.cpp, ios_main.mm.
Open: on-device verification of both fixes; full repository audit.
