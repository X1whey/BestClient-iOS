---
name: bestclient-asset-catalog
description: Устройство каталога ассетов BestClient: категории, источники TeeData/DDNet/DDStats/DDNet Workshop, API ddrace.cn, поля h/n/a/c/u/i, base и suffix, правило PNG-превью, сетки HUD/Extras 16x16, пути установки и конфиги, как безопасно добавить категорию.
---

# Каталог ассетов BestClient

Основной код: `src/game/client/components/bestclient/asset_catalog.cpp/.h` (+ `better_preview.*` для превью). Классические вкладки настроек ассетов: `src/game/client/components/menus_settings_assets.cpp`. Загрузка скинов: `src/game/client/assets.cpp` (`LoadHudSkin`, `LoadExtrasSkin`, `LoadGameSkin`, ...). Конфиги: `src/engine/shared/config_variables.h`.

## Категории

В `aCategories[]` (индексы `ECategory`, порядок не менять без миграции):

| Индекс | Категория | API TeeData | remote | local (папка) | Label UI |
| --- | --- | --- | --- | --- | --- |
| 0 | `GAME` | `gameskin` | `gameskins` | `game` | Game |
| 1 | `EMOTICONS` | `emoticon` | `emoticons` | `emoticons` | Emoji |
| 2 | `PARTICLES` | `particle` | `particles` | `particles` | Particles |
| 3 | `ENTITIES` | `entity` | `entities` | `entities` | Entities |
| 4 | `MAPRES` | `mapres` | `mapres` | `downloaded` (в `mapres/`) | Map Assets Catalog |
| 5 | `SKINS` | `skin` | `skins` | `""` | Skins |
| 6 | `CURSORS` | `cursor` | `cursors` | `cursor` | Cursors |
| 7 | `HUD` | `hud` | `hud` | `hud` | HUD |
| 8 | `EXTRAS` | `extras` | `extras` | `extras` | Extras |

## Источники

`ESource`: `SOURCE_TEEDATA`, `SOURCE_DDNET`, `SOURCE_DDSTATS`, `SOURCE_DDNET_WORKSHOP`.

- TeeData: `https://teedata.net/api/<api>/read?page=<n>&limit=100&sort=name&status=accepted` (до `MAX_PAGES=25`, индекс до 1 МБ). Поля ответа: `id`, `name`, `author`, `thumbnail_path`, `file_path` и т.п.; `AssetUrl` строит URL `https://teedata.net/databasev2/...` только для путей под `/<remote>/` с суффиксом `.png`.
- DDNet: `https://skins.ddnet.org/skin/skins.json`, база `https://skins.ddnet.org/skin/`. Только Skins.
- DDStats: `https://skins.ddstats.tw/`, превью `https://skins.ddstats.tw/static/rendered/<name>.png`. Только Skins.
- DDNet Workshop: `https://ddrace.cn/api/community/v1/textures` (до 1 МБ). Только `HUD` и `EXTRAS`.

Правило источников (`CategoryHasSource`): `SKINS` — все источники; `HUD`/`EXTRAS` — только DDNet Workshop; остальные — только TeeData. Подписи: `TeeData`, `DDNet`, `DDStats`, `DDNet Workshop`. Префиксы имён файлов: `teedata-`, `ddnet-`, `ddstats-`.

### API DDNet Workshop (`ddrace.cn`)

Ответ JSON: `code == 0`, `data.base`, `data.suffix`, `data.assets[]`.
Поля элемента:
- `h` — хеш, ровно 12 hex-символов (используется и как checksum, и как имя файла по умолчанию);
- `n` — имя;
- `a` — автор;
- `c` — категория: строка `"HUD"` для HUD, `"其他"` для Extras;
- `u` — необязательный прямой URL файла;
- `i` — необязательный URL изображения/превью.

URL файла: `u`, если задан, иначе `base + h + ".png"`. Стабильный ID: `StableId(SOURCE_DDNET_WORKSHOP, id или n)` (FNV-хеш + биты источника).

`data.suffix` (например `!/format/webp`) — это суффикс трансформации картинки у CDN. **Правило: декодер превью понимает только PNG, поэтому превью всегда PNG без суффикса.** Не приклеивай `suffix` к `ThumbUrl`. В `main` сейчас `ThumbUrl = FileUrl + Suffix` (баг), в ветке `freebuff/b03c9fdac194c20e572c9892` (коммит `ebddcc24e`) это исправлено: `ThumbUrl = FileUrl`, без суффикса. Для загрузки файла тоже нужен PNG без суффикса.

## Превью и валидация

- `DecodePng`: строгий парсер PNG (сигнатура, IHDR, IDAT, IEND, только разрешённые чанки) и `CImageLoader::LoadPng`. WebP/JPEG/анимированные форматы не принимаются. Поэтому любые URL превью и файлов должны отдавать PNG.
- Лимиты: индекс 1 МБ (DDStats 4 МБ), превью 1 МБ, ассет 8 МБ, до 72 превью, 2 установки одновременно, очередь 8, повтор превью через 30 с.
- `CheckSpriteLayout` проверяет формат RGBA и сетку спрайтов:
  - `HUD` — сетка спрайтсета `hud` (`SPRITE_HUD_AIRJUMP`), **16x16** (`set_hud = SpriteSet("hud", image_hud, 16, 16)`), ширина и высота кратны 16;
  - `EXTRAS` — сетка спрайтсета `extras` (`SPRITE_PART_SNOWFLAKE`), **16x16** (`set_extras = SpriteSet("extras", image_extras, 16, 16)`), ширина и высота кратны 16;
  - `ENTITIES` — 16x16; `SKINS` — сетка `tee` (8x4); `GAME`/`EMOTICONS`/`PARTICLES` — соответствующие сетки; `MAPRES` — любая; `CURSORS` — только RGBA.

## Установка и применение

- Папка: `Folder()` = `assets/<local>` (HUD → `assets/hud`, Extras → `assets/extras`), для Skins — `skins`, для Map Assets — `mapres/downloaded`. Всё пишется в save-хранилище (`IStorage::TYPE_SAVE`).
- Имя файла: для Workshop — санитизированное имя (`n`), иначе checksum, иначе ID; расширение всегда `.png`. Рядом квитанция `.<имя>.sha256` (`ReceiptPath`). Установка атомарная через временный файл `.teedata-<token>.tmp`.
- Конфиги: `m_ClAssetHud` (`cl_asset_hud`), `m_ClAssetExtras` (`cl_asset_extras`), по умолчанию `"default"`. При применении: `str_copy(g_Config.m_ClAssetHud, name)` + `Game.LoadHudSkin(g_Config.m_ClAssetHud)`; аналогично Extras (см. `ApplySelection`, `menus_settings_assets.cpp` и `profile_assets.cpp`).
- `LoadHudSkin` (`src/game/client/assets.cpp`) грузит PNG из `assets/hud/<name>.png` (или папки `AsDir`), проверяет кратность сетке 16x16 через `SPRITE_HUD_AIRJUMP` и RGBA, при ошибке пробует `"default"`, затем папку. `LoadExtrasSkin` устроен так же (`SPRITE_PART_SNOWFLAKE`). Старые настройки и профили хранят имена файлов — их формат менять нельзя.
- Смена конфига из консоли идёт через `ConchainAssetHud`/`ConchainAssetExtras` в `menus_settings_assets.cpp`.

## Как добавить категорию без поломки старых

1. Не меняй порядок и значения существующих `ECategory`, `ESource`, локальные папки (`m_pLocal`) и префиксы имён — от них зависят уже установленные файлы, квитанции, конфиги и профили. Новую категорию добавляй в конец перед `NUM_CATEGORIES`.
2. Добавь запись в `aCategories[]` (api, remote, local, label).
3. Обнови `CategoryHasSource`, `SourcePrefix`, `SourceLabel` (если нужен новый источник — добавь в конец `ESource` и новую job-обработку).
4. Добавь проверку раскладки в `CheckSpriteLayout`.
5. Добавь конфиг `m_ClAsset<Name>` с `CFGFLAG_SAVE | CFGFLAG_CLIENT`, обработай его в `CurrentSelection`, `ApplySelection`, `Conchain*`, в `profile_assets.cpp` (экспорт/импорт профиля) и в `menus_settings_assets.cpp` (вкладка, сброс на `default`, список).
6. В `Render` добавь кнопку категории в сетку `aOrder`, учти `Context.m_pEditor` и лимит высоты, обнови статус источника (`TeeData` / `DDNet Workshop` / `Skins`), переводы строк в локализации.
7. Проверь старые категории: их вкладки, превью, установка и применение должны работать как раньше; новые имена файлов не должны совпадать со старыми (`SourcePrefix` + id). Протестируй установку HUD/Extras и повторный запуск с сохранённым конфигом.
