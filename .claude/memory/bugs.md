2026-12-27 | Settings "BestClient" tab did not open | DoButton_MenuTab returned 0 while alpha < 1.0 | fixed | eda299899
2026-12-27 | Kick on any server | RecreateBrokenSockets forced teardown on first app active and Connect ran without password | fixed | eda299899
2026-12-27 | Settings tab open still unverified on device | needs iPhone check | open | -
2026-12-27 | Full repository audit not completed | scope too large | open | -
2026-12-27 | Asset catalog thumbnails used WebP suffix | ThumbUrl = FileUrl + Suffix | fixed | 0f5e8ed68
2026-12-27 | Local server connect used localhost and no password | Update() now uses 127.0.0.1 + Client()->Connect(address, password) | fixed | 65d116800
2026-12-27 | Checkbox search highlight ran before input and could scroll during toggle | DrawItemHighlight moved after DoButtonLogic in DoButton_CheckBox_Common | fixed | 64c0dcd16
2026-12-27 | Motion blur FBO not checked for completeness before blit | Added glCheckFramebufferStatus checks before blit | fixed (static) | 64c0dcd16
2026-12-27 | Tests tab caused invalid settings page / dead code | Removed Tests tab completely | fixed | 4059e2f44
2026-12-27 | iOS forced socket recreation on every app activation tore down joins | Reverted to ddnet RecreateBrokenSockets() without Force | fixed (static) | 4059e2f44
2026-12-27 | App did not launch on device (build 52066817701) | SetState/PumpNetwork diagnostic file I/O during early launch | fixed | f4920cd0e
