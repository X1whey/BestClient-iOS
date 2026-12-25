---
name: bestclient-ddnet-parity
description: Как перед починкой в BestClient сверяться с рабочим DDNet X1whey/ddnet (master), находить отличия и объяснять их; список намеренных отличий BestClient от DDNet.
---

# BestClient и DDNet: паритет поведения

BestClient — форк DDNet. Большинство багов в BestClient — это либо регрессия относительно DDNet, либо сломанный BestClient-специфичный код. Поэтому перед любой починкой сначала выясни, как это работает в рабочем DDNet.

## Порядок действий

1. Сформулируй, что должно происходить (ожидаемое поведение) и где это проявляется.
2. Открой исходник DDNet: репозиторий `X1whey/ddnet`, ветка `master`. Найди тот же файл/функцию (`src/game/client/components/...`, `src/engine/...`, `src/game/server/...`).
3. Сравни логику: поток данных, условия, флаги конфига, обработку ввода/тача, пути к ассетам, формат файлов.
4. Составь список отличий BestClient от DDNet в этом месте.
5. Раздели отличия на две группы:
   - **Намеренные** (см. список ниже) — не «исправляй» их обратно в DDNet-поведение.
   - **Случайные/подозрительные** — это и есть кандидаты на исправление.
6. Объясни в ответе/комментарии, почему отличие есть и что меняешь. Не копируй DDNet-код слепо: адаптируй под iOS (OpenGL ES, тач, safe area).
7. Проверь, что правка не ломает намеренные отличия и не удаляет рабочие функции.

Полезно: `git log --oneline -- <файл>`, поиск `bestclient`/`// bestclient` в коде, сравнение `git diff` нужных файлов с апстримом.

## Намеренные отличия BestClient (не считать багами)

- **iOS-сборка без standalone-сервера в `main`**, но в ветке `freebuff/b03c9fdac194c20e572c9892` сервер встроен в приложение:
  - `src/ios/ios_server.cpp` запускает `CServer` в pthread (стек 8 МБ), `IsInterrupted()` всегда `false`, логгеры noop + `CServerLogger`.
  - В `CMakeLists.txt` серверные объекты линкуются в `game-client`, `g_pData` для `game-server-without-main` переименован в `g_pServerData`, сущности переименованы в `CServer*` (`CServerCharacter`, `CServerGameWorld`, `CServerEntity`), `SERVER=ON` в `scripts/ios/cmake_ios.sh`.
  - Изоляция `g_Config` для встроенного сервера (см. `bestclient-local-server`).
- **Каталог ассетов** (`src/game/client/components/bestclient/asset_catalog.*`): источники TeeData, DDNet, DDStats, DDNet Workshop (`https://ddrace.cn/api/community/v1/textures`), категории HUD и Extras, установка в `assets/<категория>` в save-хранилище, превью только PNG. В `main` ещё есть старый баг с `suffix` у превью, исправленный в ветке `ebddcc24e`.
- **HUD и Extras скины**: `LoadHudSkin`/`LoadExtrasSkin` в `src/game/client/assets.cpp`, конфиги `m_ClAssetHud`, `m_ClAssetExtras`, спрайтсеты `hud` и `extras` 16x16 (`datasrc/content.py`).
- **Safe area только со стороны выреза**: `IosDisplayCutoutInsets` в `src/ios/ios_main.mm`.
- **Клавиатура и размер UI на iOS**: `IosKeyboardHeight`, `IosKeyboardViewOffset`, адаптация меню и консоли под клавиатуру, UI scale 120% (`1795a515e`, `ef40caa09`).
- **Тач-управление**: раскладка из `data/touch_controls.json` восстановлена из DDNet, кнопки не трогать; на iOS добавлены touch chat scroll, touch hints, открытие меню удержанием extra-кнопки (`6abc730e3`, `24fcbd8bc`).
- **OpenGL ES без Metal**: Metal-рендерер удалён (`24fcbd8bc`), рендер только через GLES-путь.
- **Голос/микрофон удалены** (`e51635c28`, `9134a8e15`).
- **Удалены/отключены**: музыка, видео-фоны, Discord RPC, автообновление (`9521941bf`, `0fd6c94d1`). Не возвращать.
- **iOS-настройки рендера**: принудительный vsync/120 fps на iOS, обработка старого `gfx_vsync=0` (`ca8ee901a`, `eebc00950`).
- **Прочее из BestClient**: `prediction margin` по умолчанию 1 мс (`b114dafa6`), BestClient-компоненты в `src/game/client/components/bestclient/`, TClient-компоненты и конфиги `src/engine/shared/config_variables_tclient.h`, `data/tclient/`.

## Что делать, если отличие не описано

Если отличие найдено, но не входит в список выше, выясни по `git log`/комментариям, зачем оно. Если это работает — не трогай. Если это явная ошибка — исправляй минимально, опираясь на поведение DDNet, и опиши отличие в ответе.
