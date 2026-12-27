<div align="center">
  <img src="https://badges4noxy.vercel.app/badges/bestclient/bc_logo.webp" alt="BestClient" width="640" />

  <p>Custom DDNet client fork focused on comfort, customization, native tooling, and competitive quality-of-life features.</p>

  <p>
    <a href="https://github.com/BestProjectTeam/BestClient/releases/latest"><img src="https://img.shields.io/badge/Download-latest_release-238636?style=for-the-badge" alt="Download the latest release" /></a>
  </p>

  <p>
    <a href="https://bestclient.fun"><img src="https://badges4noxy.vercel.app/badges/bestclient/website.svg" alt="Website" /></a>
    <a href="https://discord.gg/bestclient"><img src="https://badges4noxy.vercel.app/badges/bestclient/discord.svg" alt="Discord" /></a>
    <a href="https://t.me/bestddnet"><img src="https://badges4noxy.vercel.app/badges/bestclient/telegram.svg" alt="Telegram" /></a>
  </p>

  <img src="docs/screenshots/mainmenu.jpg" alt="BestClient main menu in version 2.0" width="100%" />
  <p><sub>Main menu screenshot from BestClient 2.0.</sub></p>
</div>

## Highlights

<table>
<tr>
<td width="50%" valign="top" align="left">
<strong>Clans</strong><br><br>
<p align="center"><img src="docs/screenshots/clans.jpg" width="100%" alt="Clans" /></p>
<ul>
<li>Register/login, create or join clans, roles, applications and announcements</li>
<li>Online member status and in-game clan tag sync</li>
<li>Unread badge on the menu button</li>
</ul>
</td>
<td width="50%" valign="top" align="left">
<strong>Multimapping</strong><br><br>
<p align="center"><img src="docs/screenshots/multimapping.png" width="100%" alt="Multimapping" /></p>
<ul>
<li>Create a room or join with a code; live cursors for all participants</li>
<li>Full editor sync: tiles, layers, quads, groups, images, sounds</li>
<li>Map transfer for late join; <strong>MULTIMAPPING</strong> badge on the Editor button</li>
</ul>
</td>
</tr>
<tr>
<td width="50%" valign="top" align="left">
<strong>HUD Editor</strong><br><br>
<p align="center"><img src="docs/screenshots/hud_editor.jpg" width="100%" alt="HUD Editor" /></p>
<ul>
<li>Drag, drop, and resize HUD modules in real time</li>
<li>Chat, votes, music player, keystrokes, voice HUD, and more</li>
<li>Per-module reset and animated Reset All</li>
</ul>
</td>
<td width="50%" valign="top" align="left">
<strong>Fast Practice</strong><br><br>
<p align="center"><img src="docs/screenshots/fast_practice.jpg" width="100%" alt="Fast Practice" /></p>
<ul>
<li>Toggle from ingame menu or <code>fast_practice_toggle</code></li>
<li>Practice chat commands: <code>/rescue</code>, <code>/tp</code>, <code>/weapon</code>, <code>/invincible</code>, and more</li>
<li>Ghost tee and anchor saving; requires a dummy on the server</li>
</ul>
</td>
</tr>
</table>

## Downloads

### iOS (this fork: X1whey/BestClient-iOS)

Install with [AltStore](https://altstore.io) / SideStore:

1. Open this AltStore source on the iPhone: [apps.json](https://raw.githubusercontent.com/X1whey/BestClient-iOS/main/apps.json)
2. AltStore picks the newest IPA from [GitHub Releases](https://github.com/X1whey/BestClient-iOS/releases) (`ios-build-*` prereleases).

Version chain: `src/game/version.h` (`TCLIENT_VERSION`, e.g. 10.9.0) → `CMakeLists.txt` (`project(TClient VERSION ...)`) → `scripts/ios/files/Info.plist.in` (`CFBundleShortVersionString`) → `apps.json`. The build number (`CFBundleVersion`) comes from the CI run id (`IOS_BUILD_NUMBER`), so every build is unique for AltStore.


Get the package for your platform from the [latest GitHub release](https://github.com/BestProjectTeam/BestClient/releases/latest).

| Platform | Package |
| --- | --- |
| Windows | `BestClient-windows.zip` |
| Linux | `BestClient-linux.tar.xz` |
| macOS | `BestClient-macos.dmg` |

## More about BestClient

BestClient builds on [DDNet](https://github.com/ddnet/ddnet) and works with DDNet servers. Alongside the highlights above, it offers its own rendering, input, and interface tools, plus **471** `bc_*` settings.

<details>
<summary>Settings screenshots</summary>

Screenshots from BestClient 2.0.

#### Visuals

<p align="center">
  <img src="docs/screenshots/visuals_1.jpg" width="32%" alt="Visuals 1" />
  <img src="docs/screenshots/visuals_2.jpg" width="32%" alt="Visuals 2" />
  <img src="docs/screenshots/visuals_3.jpg" width="32%" alt="Visuals 3" />
</p>

#### Gameplay · Others

<p align="center">
  <img src="docs/screenshots/gameplay.jpg" width="32%" alt="Gameplay" />
  <img src="docs/screenshots/others_1.jpg" width="32%" alt="Others 1" />
  <img src="docs/screenshots/others_2.jpg" width="32%" alt="Others 2" />
</p>

#### Games · Info

<p align="center">
  <img src="docs/screenshots/fun.jpg" width="49%" alt="Fun" />
  <img src="docs/screenshots/info.jpg" width="49%" alt="Info" />
</p>

</details>

<details>
<summary>Full feature overview</summary>

### Visuals

- **Gradient** — gradient nicknames, clans, skins, or all text (skin / custom / rainbow)
- **Hook Combo** — combo popups and sounds (hook / hammer / both)
- **Jelly Tee** — tee deformation (self / others)
- **3D Particles** — cubes/hearts/mixed, glow, player push
- **Media Background** — video/image in menus and ingame background
- **Sweat Weapon (Crystal Laser)** — crystal laser and shotgun effects
- **Flying Name Plates** — kite-style trailing name plates
- **Motion Blur** — previous-frame blending (BETA)
- **Animations** — UI reveal, chat/killfeed/main menu animations
- **Music Player** — HUD player with visualizer and cover colors
- **Keystrokes** — Classic / Minecraft keyboard and mouse HUD
- **Custom Aspect Ratio** — presets and arbitrary num:den input
- **Chat Bubbles** — bubbles above players (from Entity-Client)
- **Physic Balls** — spawn physics balls with map/player collisions (from Entity-Client)

Demo playback only (Demo Player): **Camera Drift**, **Dynamic FOV**.

### Gameplay

- **Inputs** — Fast, Best (smoothing/latency/interpolation), Saiko, Delta, F + Auto Margin
- **Snap Tap** — instant opposite left/right switching (with community blocklist)
- **Optimizer** — disable particles, FPS Fog, process priorities
- **Gores mode** — entity-like mode with auto-disable while holding weapons
- **Self timeCP** — personal checkpoints (tee / cursor placement)
- **Fast Actions** — quick command selector
- **Speedrun timer** — H/M/S/ms timer
- **Finish Prediction** — finish progress prediction on race maps
- **Focus Mode** — hide distracting HUD/UI elements

### Others

- **Misc** — auto update, silent typing, cinematic camera, better spectate (`+specpause` radio), spec moved notify, extend zoom, UI/wheel/scoreboard scale, and more
- **Browser Utils** — auto server list refresh, short EGO/KoG server names
- **Chat Filter** — regex/censor list, player whitelist (from RushieClient)
- **Voice Binds** — push-to-talk and voice moderation key
- **Voice Chat** — Opus PTT/VAD, radius/team0, per-player volume/mute, voice mod tab in admin panel
- **Client Indicator** — BestClient icon in nameplates/scoreboard + browser filter

### Outside settings menu

- **Admin Panel** — say/broadcast/mute/ban/kick/respawn/pause + voice moderation
- **Translate** — incoming/outgoing chat translation (button in chat UI)
- **Clans** — register/login, create or join clans, roles, applications, announcements, online status, in-game clan tag sync
- **Multimapping** — collaborative map editing with room codes, live cursors, full editor sync, map transfer for late join
- **Fast Practice** — local practice world with dummy ghost, practice chat commands, `fast_practice_toggle`
- **Assets Editor** — mix assets, prepare exports, jump into the name plate workflow from a fullscreen editor

### Games

The mini-games are opened with the **Games** button in the **Info** tab.

- Casino
- Snake
- Minesweeper
- Chess
- Memory
- Pong
- Brick Breaker

</details>

## Build from source

<details>
<summary>Build and test commands</summary>

Initialize submodules first:

```bash
git submodule update --init --recursive
```

Quick build:

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug -DDEV=ON -DVULKAN=ON
cmake --build build --target everything
```

CI-like build:

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug -DDOWNLOAD_GTEST=ON -DDEV=ON
cmake --build build --target everything
```

Run tests:

```bash
cmake --build build --target run_tests
```

Headless test build:

```bash
cmake -S . -B headless -G Ninja -DHEADLESS_CLIENT=ON -DCMAKE_BUILD_TYPE=Debug -DDOWNLOAD_GTEST=ON -DDEV=ON
cmake --build headless --target run_tests
```

</details>

## Full `bc_*` config list

Source: `src/engine/shared/config_variables_bestclient.h` (471 variables, generated).

<details>
<summary>Expand full list</summary>

```cfg
bc_player_client_side_skin
bc_dummy_client_side_skin
bc_frozen_skin
bc_frozen_skin_darken
bc_bestclient_settings_tabs
bc_silent_typing
bc_chat_alt_command_layout
bc_chat_message_actions
bc_notify_saves_on_map
bc_chat_only_tags_and_whispers
bc_translate_incoming_source
bc_translate_incoming_ignore_languages
bc_translate_outgoing_source
bc_translate_outgoing_target
bc_translate_outgoing_strip_punctuation
bc_translate_shift_click_target
bc_translate_message_button
bc_casino_balance
bc_casino_last_claim
bc_twitch_chat_nick
bc_custom_aspect_ratio_mode
bc_custom_aspect_ratio_apply_mode
bc_custom_aspect_ratio
bc_custom_aspect_ratio_num
bc_custom_aspect_ratio_den
bc_custom_aspect_ratio_cursor_native
bc_watermark
bc_watermark_show_name
bc_watermark_show_ping
bc_watermark_show_fps
bc_watermark_show_time
bc_animated_skin
bc_animated_skin_file
bc_shared_gunpacks
bc_shared_gunpacks_url
bc_skip_motd
bc_show_tee_coords
bc_show_real_hitbox
bc_show_real_hitbox_color
bc_showhud_dummy_coord_indicator
bc_show_correct_checkpoint
bc_show_points_in_tab
bc_scoreboard_friendmark
bc_show_spectator_names
bc_show_vote_percentage
bc_display_max_fps
bc_scoreboard_scale
bc_wheel_scale
bc_physic_balls_skin
bc_physic_balls_spawn_count
bc_cursor_trail
bc_cursor_trail_mode
bc_cursor_trail_trail_image
bc_cursor_trail_trail_size
bc_cursor_trail_number_of_frames
bc_cursor_trail_opacity
bc_cursor_trail_sampling_fps
bc_cursor_trail_disable_movement
bc_confirm_quit
bc_cinematic_camera
bc_cinematic_camera_strength
bc_spec_moved_notify
bc_spec_moved_notify_text
bc_auto_team_lock
bc_auto_team_lock_delay
bc_extend_zoom
bc_better_spectate
bc_spec_pause_show_delay
bc_camera_drift
bc_camera_drift_amount
bc_camera_drift_smoothness
bc_camera_drift_reverse
bc_dynamic_camera
bc_dynamic_camera_strength
bc_dynamic_camera_speed
bc_freeview_numpad
bc_freeview_speed
bc_freeview_smoothness
bc_dynamic_fov
bc_dynamic_fov_amount
bc_dynamic_fov_smoothness
bc_prev_mouse_max_distance_45_degrees
bc_prev_inp_mousesens_45_degrees
bc_toggle_45_degrees
bc_prev_inp_mousesens_small_sens
bc_toggle_small_sens
bc_input_debounce
bc_inputs
bc_best_input_amount
bc_best_input_smoothing
bc_best_input_latency_comp
bc_best_input_interpolation
bc_best_input_others
bc_saiko_input_amount
bc_saiko_input_others
bc_delta_input_amount
bc_delta_input_others
bc_f_input_amount
bc_f_input_others
bc_cloud_input_amount
bc_cloud_input_others
bc_meow_input_amount
bc_meow_input_others
bc_snow_input_amount
bc_snow_input_hook_amount_enabled
bc_snow_input_hook_amount
bc_snow_input_others
bc_next_input_amount
bc_next_input_others
bc_auto_margin
bc_ping_margin_tuned
bc_mute_others_hook
bc_mute_others_hammer
bc_mute_others_airjump
bc_gores_mode
bc_gores_mode_disable_weapons
bc_fast_actions
bc_snap_tap
bc_snap_tap_delay
bc_enchantment
bc_enchantment_skin
bc_enchantment_weapon
bc_enchantment_players
bc_enchantment_color
bc_enchantment_pattern
bc_enchantment_density
bc_enchantment_angle
bc_enchantment_size
bc_enchantment_speed
bc_enchantment_weapon_players
bc_enchantment_weapon_color
bc_enchantment_weapon_pattern
bc_enchantment_weapon_density
bc_enchantment_weapon_angle
bc_enchantment_weapon_size
bc_enchantment_weapon_speed
bc_enchantment_blur
bc_enchantment_weapon_blur
bc_jelly_tee
bc_jelly_tee_others
bc_jelly_tee_strength
bc_jelly_tee_duration
bc_nameplate_gradient
bc_nameplate_gradient_clan
bc_nameplate_gradient_mode
bc_nameplate_gradient_color_count
bc_nameplate_gradient_color1
bc_nameplate_gradient_color2
bc_nameplate_gradient_color3
bc_nameplate_gradient_color4
bc_nameplate_gradient_skin
bc_nameplate_gradient_everything
bc_nameplate_gradient_animate_speed
bc_nameplate_gradient_target
bc_flying_name_plates
bc_flying_name_plates_hide_line
bc_flying_name_plates_lift
bc_flying_name_plates_drag
bc_flying_name_plates_follow
bc_3d_particles
bc_3d_particles_type
bc_3d_particles_density
bc_3d_particles_size_max
bc_3d_particles_speed
bc_3d_particles_depth
bc_3d_particles_alpha
bc_3d_particles_push_radius
bc_3d_particles_push_strength
bc_3d_particles_collide
bc_3d_particles_view_margin
bc_3d_particles_color_mode
bc_3d_particles_color
bc_3d_particles_glow
bc_laser_glow
bc_laser_glow_power
bc_laser_glow_mode
bc_laser_glow_color
bc_shotgun_glow
bc_shotgun_glow_power
bc_shotgun_glow_mode
bc_shotgun_glow_color
bc_rocket_glow
bc_rocket_glow_power
bc_rocket_glow_mode
bc_rocket_glow_color
bc_meme_nuke_explosion
bc_meme_nuke_shake
bc_meme_nuke_scale
bc_profile_assets
bc_better_preview
bc_menu_ui_style
bc_menu_ui_new_checkbox
bc_menu_ui_new_scrollbar
bc_menu_ui_new_tab_option
bc_menu_ui_tab_side
bc_menu_ui_new_color_picker
bc_menu_ui_better_font
bc_show_style_picker
bc_settings_nav_expanded
bc_ui_themes
bc_seasonal_decorations
bc_ui_theme_element
bc_custom_ui_background
bc_custom_ui_gradient_animate_speed
bc_custom_ui_text
bc_custom_ui_text_color
bc_custom_ui_text_gradient
bc_custom_ui_text_gradient_color
bc_custom_ui_text_animate_speed
bc_custom_ui_text_use_accent
bc_custom_ui_text_accent_color
bc_custom_ui_checkbox
bc_custom_ui_checkbox_color
bc_custom_ui_checkbox_gradient
bc_custom_ui_checkbox_gradient_color
bc_custom_ui_checkbox_animate_speed
bc_custom_ui_checkbox_use_accent
bc_custom_ui_checkbox_accent_color
bc_custom_ui_scrollbar
bc_custom_ui_scrollbar_color
bc_custom_ui_scrollbar_gradient
bc_custom_ui_scrollbar_gradient_color
bc_custom_ui_scrollbar_animate_speed
bc_custom_ui_scrollbar_use_accent
bc_custom_ui_scrollbar_accent_color
bc_custom_ui_button
bc_custom_ui_button_color
bc_custom_ui_button_gradient
bc_custom_ui_button_gradient_color
bc_custom_ui_button_animate_speed
bc_custom_ui_button_use_accent
bc_custom_ui_button_accent_color
bc_custom_ui_dropdown
bc_custom_ui_dropdown_color
bc_custom_ui_dropdown_gradient
bc_custom_ui_dropdown_gradient_color
bc_custom_ui_dropdown_animate_speed
bc_custom_ui_dropdown_use_accent
bc_custom_ui_dropdown_accent_color
bc_custom_ui_editbox
bc_custom_ui_editbox_color
bc_custom_ui_editbox_gradient
bc_custom_ui_editbox_gradient_color
bc_custom_ui_editbox_animate_speed
bc_custom_ui_editbox_use_accent
bc_custom_ui_editbox_accent_color
bc_custom_ui_block
bc_custom_ui_block_color
bc_custom_ui_block_gradient
bc_custom_ui_block_gradient_color
bc_custom_ui_block_animate_speed
bc_custom_ui_block_use_accent
bc_custom_ui_block_accent_color
bc_custom_ui_block_opacity
bc_custom_ui_main_panel
bc_custom_ui_main_panel_color
bc_custom_ui_main_panel_gradient
bc_custom_ui_main_panel_gradient_color
bc_custom_ui_main_panel_animate_speed
bc_custom_ui_main_panel_use_accent
bc_custom_ui_main_panel_accent_color
bc_custom_ui_main_panel_opacity
bc_custom_ui_nav_tab
bc_custom_ui_nav_tab_color
bc_custom_ui_nav_tab_gradient
bc_custom_ui_nav_tab_gradient_color
bc_custom_ui_nav_tab_animate_speed
bc_custom_ui_nav_tab_use_accent
bc_custom_ui_nav_tab_accent_color
bc_custom_ui_nav_tab_opacity
bc_custom_ui_badge
bc_custom_ui_badge_color
bc_custom_ui_badge_gradient
bc_custom_ui_badge_gradient_color
bc_custom_ui_badge_animate_speed
bc_custom_ui_badge_use_accent
bc_custom_ui_badge_accent_color
bc_custom_ui_bind
bc_custom_ui_bind_color
bc_custom_ui_bind_gradient
bc_custom_ui_bind_gradient_color
bc_custom_ui_bind_animate_speed
bc_custom_ui_bind_use_accent
bc_custom_ui_bind_accent_color
bc_auto_server_list_refresh
bc_auto_server_list_refresh_seconds
bc_use_short_kog_server_name
bc_show_finished_map_on_ego
bc_show_finished_map_on_legit
bc_mastersrv
bc_server_map_preview
bc_client_indicator_detect_other_clients
bc_client_indicator_versions
bc_nameplate_client_indicator_offset_x
bc_nameplate_client_indicator_offset_y
bc_client_indicator_in_name_plate
bc_client_indicator_in_name_plate_above_self
bc_client_indicator_in_name_plate_size
bc_client_indicator_in_name_plate_dynamic
bc_client_indicator_in_scoreboard
bc_client_indicator_in_scoreboard_size
bc_client_indicator_server_address
bc_client_indicator_browser_url
bc_client_indicator_token_url
bc_client_indicator_shared_token
bc_client_indicator_secret_key
bc_optimizer
bc_optimizer_disable_particles
bc_optimizer_disable_quads
bc_optimizer_disable_high_detail
bc_optimizer_fps_fog
bc_optimizer_fps_fog_mode
bc_optimizer_fps_fog_radius_tiles
bc_optimizer_fps_fog_zoom_percent
bc_optimizer_fps_fog_render_rect
bc_optimizer_fps_fog_cull_map_tiles
bc_high_process_priority
bc_discord_normal_process_priority
bc_chat_bubbles
bc_chat_bubbles_self
bc_chat_bubbles_demo
bc_chat_bubble_size
bc_chat_bubble_showtime
bc_chat_bubble_fadeout
bc_chat_bubble_fadein
bc_chat_bubble_animation
bc_chat_bubble_custom_colors
bc_chat_bubble_bg_color
bc_chat_bubble_text_color
bc_chat_bubble_outline_color
bc_chat_bubble_rounding
bc_animations
bc_module_ui_reveal_animation
bc_module_ui_reveal_animation_ms
bc_chat_animation
bc_chat_animation_ms
bc_chat_open_animation
bc_chat_open_animation_ms
bc_chat_typing_animation
bc_chat_typing_animation_ms
bc_killfeed_animation
bc_killfeed_animation_ms
bc_main_menu_animation
bc_main_menu_animation_speed
bc_chat_animation_type
bc_motion_blur
bc_motion_blur_strength
bc_hud_chat_x
bc_hud_chat_y
bc_hud_chat_scale
bc_hud_votes_x
bc_hud_votes_y
bc_hud_votes_scale
bc_keystrokes_style
bc_keystrokes_keyboard
bc_keystrokes_keyboard_preset
bc_keystrokes_mouse
bc_keystrokes_mouse_preset
bc_keystrokes_mc_layout
bc_keystrokes_mc_show_lmb
bc_keystrokes_mc_show_rmb
bc_keystrokes_mc_show_space
bc_keystrokes_mc_pressed_opacity
bc_finish_prediction
bc_finish_prediction_show_always
bc_finish_prediction_time_mode
bc_finish_prediction_show_time
bc_finish_prediction_show_percentage
bc_finish_prediction_show_millis
bc_finish_prediction_consider_freeze_walls
bc_corner_indicator
bc_corner_indicator_only_in_team
bc_corner_indicator_show_alive
bc_corner_indicator_show_frozen
bc_corner_indicator_indicate_last_teammate
bc_corner_indicator_proximity
bc_corner_indicator_proximity_range
bc_corner_indicator_proximity_min_size
bc_corner_indicator_ninja_frozen
bc_corner_indicator_size_alive
bc_corner_indicator_size_frozen
bc_corner_indicator_last_teammate_size
bc_corner_indicator_custom_colors
bc_corner_indicator_color_alive
bc_corner_indicator_color_frozen
bc_corner_indicator_last_teammate_color
bc_freeze_lightning
bc_freeze_lightning_color
bc_freeze_lightning_height
bc_freeze_lightning_thickness
bc_freeze_lightning_branches
bc_freeze_lightning_impact
bc_freeze_lightning_shake
bc_hook_style
bc_hook_rope
bc_hook_tip
bc_hook_tether
bc_hook_lasso_box
bc_air_jump
bc_air_jump_hide_particles
bc_hammer_slash
bc_hammer_hide_particles
bc_hook_charge_time
bc_hook_size
bc_hook_wind_color
bc_hook_wind_burst
bc_hook_wind_eye
bc_hook_wind_density
bc_hook_wind_spin
bc_hook_wind_thickness
bc_hook_wind_opacity
bc_hook_wind_leaf_amount
bc_hook_wind_dust
bc_hook_hole_color
bc_hook_hole_disk
bc_hook_hole_streaks
bc_hook_hole_spin
bc_hook_magic_color
bc_hook_magic_runes
bc_hook_magic_spin
bc_hook_magic_sparkles
bc_hook_rainbow_speed
bc_hook_rainbow_glitter
bc_hook_rainbow_rays
bc_hook_rainbow_width
bc_hook_fire_color
bc_hook_fire_smoke
bc_hook_fire_intensity
bc_hook_fire_embers
bc_hook_bolt_color
bc_hook_bolt_jitter
bc_hook_bolt_branches
bc_hook_bolt_sparks
bc_hook_bolt_arc
bc_hook_tentacle_color
bc_hook_tentacle_waves
bc_hook_tentacle_thickness
bc_hook_tentacle_suckers
bc_hook_tentacle_slime
bc_gathered_energy
bc_gathered_energy_amount
bc_gathered_energy_aura
bc_gathered_energy_burst
bc_freeze_pull
bc_freeze_pull_color
bc_freeze_pull_range
bc_freeze_pull_strands
bc_freeze_pull_shield
bc_freeze_pull_sparks
bc_freeze_pull_hook_color
bc_atmosphere
bc_weather
bc_weather_amount
bc_weather_snow_size
bc_weather_snow_speed
bc_weather_snow_color
bc_weather_snowflakes
bc_weather_rain_size
bc_weather_rain_speed
bc_weather_rain_tilt
bc_weather_rain_color
bc_weather_firefly_size
bc_weather_firefly_speed
bc_weather_firefly_color
bc_ambient_dust
bc_ambient_dust_color
bc_ambient_dust_amount
bc_weather_dust_size
bc_weather_dust_speed
bc_keybind_map_format
bc_profiler
```

</details>

Plain-text export: [docs/bc_config_list.txt](docs/bc_config_list.txt).

## Credits / borrowed features

Some BestClient features were adapted from other DDNet client forks:

- **Entity-Client** ([FoxNet-DDNet/Entity-Client-DDNet](https://github.com/FoxNet-DDNet/Entity-Client-DDNet)) — Physic Balls, Better Spectate (`+specpause`), Chat Bubbles
- **RushieClient** ([RushieClient/RushieClient-ddnet](https://github.com/RushieClient/RushieClient-ddnet)) — Chat Filter, Edge Info, Find Teleport, Find Finish

## License

BestClient-authored code is released under the **[MIT License](LICENSE)**.

Upstream DDNet/Teeworlds code, third-party libraries, and assets under `data/` remain under their original licenses — see [license.txt](license.txt) and per-directory `license.txt` files.
