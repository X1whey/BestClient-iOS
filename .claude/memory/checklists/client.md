# Client checklist

## Navigation styles
- [ ] Open Settings -> BestClient tab (new nav style) — code: settings_nav.cpp RenderSettingsNavNewStyle; ok after alpha gating fix
- [ ] Open Settings -> BestClient tab (old nav style) — RenderSettingsContentLegacyStyle; ok
- [ ] Open every settings tab and sub-tab (new nav) — IsLeafVisible/ApplyLeaf; ok
- [ ] Open every settings tab and sub-tab (old nav) — RenderSettingsPage; ok

## Settings rows / controls
- [ ] Toggle (checkbox) on all settings pages — DoButton_CheckBox_Common / DoButton_CheckBoxAutoVMarginAndSet; not checked on device (no click feedback observed in code? logic present)
- [ ] Slider — DoScrollbar*; ok
- [ ] Dropdown — DoDropDown; ok
- [ ] Text field — DoEditBox; ok
- [ ] Button — DoButton_Menu/DoButton_MenuTab; ok

## Connection paths
- [ ] Connect to regular server — Client()->Connect; ok
- [ ] Connect to local server — CLocalServer::Update; changed to 127.0.0.1 + Client()->Connect(address, password)
- [ ] Connect to training server — unavailable on iOS (warning); ok
- [ ] Reconnect after minimize/resume — IosAppBecameActive socket handling; fixed earlier

## Config / identity
- [ ] Config save/load, nickname, skin, password — config.cpp; ok

## HUD / chat / input
- [ ] HUD, chat, text input, score table — standard DDNet; ok

## Files
- [ ] Logs/reports/screenshots in Documents — storage paths; ok

## Asset catalog
- [ ] Asset preview thumbnails — fixed WebP suffix (ThumbUrl = FileUrl)

## Motion blur
- [ ] Motion blur FBO completeness — not checked (needs device)