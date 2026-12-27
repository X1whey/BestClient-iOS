# Client checklist

## Navigation styles
- [ ] Open Settings -> BestClient tab (new nav style) — RenderSettingsNavNewStyle (settings_nav.cpp); ok after alpha gating fix
- [ ] Open Settings -> BestClient tab (old nav style) — RenderSettingsContentLegacyStyle (settings_nav.cpp); ok
- [ ] Open every settings tab and sub-tab (new nav) — IsLeafVisible/ApplyLeaf (settings_nav.cpp); ok
- [ ] Open every settings tab and sub-tab (old nav) — RenderSettingsPage (menus_settings.cpp); ok

## Settings rows / controls
- [ ] Toggle (checkbox) on all settings pages — DoButton_CheckBox_Common (menus.cpp:362) returns DoButtonLogic; DrawItemHighlight moved after logic; ok (static)
- [ ] Slider — DoScrollbar*/DoSliderWithScaledValue (ui.cpp, ui_scrollregion.cpp); ok
- [ ] Dropdown — DoDropDown (ui.cpp); ok
- [ ] Text field — DoEditBox (ui.cpp); ok
- [ ] Button — DoButton_Menu/DoButton_MenuTab (menus.cpp); ok (alpha gating fixed)

## Connection paths
- [ ] Connect to regular server — Client()->Connect; ok
- [ ] Connect to local server — CLocalServer::Update; fixed to 127.0.0.1 + Client()->Connect(address, password)
- [ ] Connect to training server — unavailable on iOS (warning); ok
- [ ] Reconnect after minimize/resume — IosAppBecameActive socket handling; ok

## Config / identity
- [ ] Config save/load, nickname, skin, password — config.cpp; ok

## HUD / chat / input
- [ ] HUD, chat, text input, score table — standard DDNet; ok

## Files
- [ ] Logs/reports/screenshots in Documents — storage paths; ok

## Asset catalog
- [ ] Asset preview thumbnails — fixed WebP suffix (ThumbUrl = FileUrl)

## Motion blur
- [ ] Motion blur FBO completeness — fixed: glCheckFramebufferStatus added before blit; device check still needed

## Local server
- [ ] Local server tab renders without crash — DoSliderWithScaledValue uses ms_LinearScrollbarScale (known pitfall 10); ok
- [ ] Local server start/stop/restart — CLocalServer (local_server.cpp); ok (static)
- [ ] Client settings survive embedded server — g_Config isolation (known pitfall 3); ok (static)