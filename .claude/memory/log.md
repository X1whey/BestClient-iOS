## 2026-12-27 — Launch fix and new IPA

What Nimiks asked: Fix device launch failure of build 52066817701; compare with pre-Tests-tab build; provide IPA.
What was done: Root cause: SetState diagnostic file I/O (and PumpNetwork offline diagnostic) added in 984f7d2ee ran during early launch (LoadMap SetState/PumpNetwork) and broke launch on device. Removed those diagnostic calls; kept Connect diagnostics. Built run 52106428179 (success). Simulator workflow run 52109190803 (success, 20 screenshots). Uploaded IPA to Dropbox /BestClient; deleted old file. Created GitHub release build-52106428179.
Commit build branch: f4920cd0e
Run: https://github.com/X1whey/BestClient-iOS/actions/runs/52106428179
Simulator run: https://github.com/X1whey/BestClient-iOS/actions/runs/52109190803
IPA: https://www.dropbox.com/scl/fi/ha6brznslp4h74qd824co/BestClient.ipa?rlkey=bs15xxv29f7cwc012hj395q3q&dl=0
Size: 54776800 bytes
SHA256: f2cbacc32730a99c78356f8b13fdee289d1f64a719516f26f7f626826337de57
Open: Device launch still needs on-device verification; Connect diagnostics retained for join investigation.

## 2026-12-27 — Tests removed, socket fix, skills added

What Nimiks asked: Remove Tests tab, fix BestClient tab and join ejections, build IPA, add 20 skills.
What was done: Removed SETTINGS_TESTS, RenderSettingsTests, tab entry, diag hooks, report/screenshot writer. Reverted iOS socket recreation to ddnet behavior (no forced teardown; no password copy; PumpNetwork calls RecreateBrokenSockets() only). Added invalid settings page fallback. Built run 52049200739 (success). Uploaded IPA to Dropbox /BestClient.
Commit build branch: 4059e2f44
Run: https://github.com/X1whey/BestClient-iOS/actions/runs/52049200739
IPA: https://www.dropbox.com/scl/fi/v9bwy272n336prfvzby02/BestClient.ipa?rlkey=13iwyo8e2r6kvu325rn74xvo5&dl=0
Size: 54774689 bytes
SHA256: c79b6eda5c6b7e9359e9fa52bad42f911b711861c0e105d2b65bf0f93db3b33d
Added 20 skills (82 files) to .claude/skills.

## 2026-12-27 — Full check and build (final)

What Nimiks asked: Full bestclient-full-check, fix all bugs, build, upload IPA.
What was done: Fixed asset catalog thumbnail WebP suffix; fixed local server connect path; moved checkbox search highlight after input in DoButton_CheckBox_Common; added motion blur FBO completeness check; updated checklist. Built run 52046970946 (success). Uploaded new IPA to Dropbox /BestClient.
Commit build branch: 64c0dcd16
Run: https://github.com/X1whey/BestClient-iOS/actions/runs/52046970946
IPA: https://www.dropbox.com/scl/fi/ejn7mda7xczcf38cudqdy/BestClient.ipa?rlkey=51ox4vubrc9i9zhl253a2uoow&dl=0
Size: 54778685 bytes
SHA256: d4884ad12567a62a90b0ea264830689067b9b645440535ffa4c5940b1c08aae7
Open: motion blur FBO completeness needs on-device verification.

## 2026-12-27 — Full check and build

What Nimiks asked: Run full bestclient-full-check, fix all bugs, build, upload IPA.
What was done: Fixed asset catalog thumbnail WebP suffix (ThumbUrl = FileUrl); fixed local server connect path to 127.0.0.1 with password; updated client checklist. Built run 52042655408 (success). Uploaded new IPA to Dropbox /BestClient.
Commit: 0f5e8ed68 (main), 65d116800 (freebuff build branch)
Run: https://github.com/X1whey/BestClient-iOS/actions/runs/52042655408
IPA: https://www.dropbox.com/scl/fi/nr7zqapwk6y1r60tykiqy/BestClient.ipa?rlkey=g6vr39frnet8zvcb69sgk398o&dl=0
Size: 54778538 bytes
SHA256: ab14b6318bbe2dc53203f3cde73c07241ed3de2ab99097c505337f2f420d3535
Open: toggle root cause not confirmed; needs on-device verification.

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
