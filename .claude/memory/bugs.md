2026-12-27 | Settings "BestClient" tab did not open | DoButton_MenuTab returned 0 while alpha < 1.0 | fixed | eda299899
2026-12-27 | Kick on any server | RecreateBrokenSockets forced teardown on first app active and Connect ran without password | fixed | eda299899
2026-12-27 | Settings tab open still unverified on device | needs iPhone check | open | -
2026-12-27 | Full repository audit not completed | scope too large | open | -
2026-12-27 | Asset catalog thumbnails used WebP suffix | ThumbUrl = FileUrl + Suffix | fixed | 0f5e8ed68
2026-12-27 | Local server connect used localhost and no password | Update() now uses 127.0.0.1 + Client()->Connect(address, password) | fixed | 65d116800
