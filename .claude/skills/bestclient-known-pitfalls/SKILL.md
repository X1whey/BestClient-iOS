---
name: bestclient-known-pitfalls
description: Журнал реальных ошибок BestClient iOS с причинами и правильными решениями: превью каталога, высота вкладок, g_Config, стек потока, логгеры, дубли символов, остатки Rust после удаления голоса, Metal, motion blur FBO.
---

# Известные ошибки BestClient и как их не повторять

Каждый пункт — реальный случай из истории проекта. Перед правкой похожего места сверься с решением ниже.

## 1. Превью каталога с суффиксом `!/format/webp`

- **Причина**: API DDNet Workshop (`https://ddrace.cn/api/community/v1/textures`) отдаёт `data.suffix` (например `!/format/webp`). Код приклеивал суффикс к `ThumbUrl` (`ThumbUrl = FileUrl + Suffix`), и превью приходило в WebP. Декодер превью (`DecodePng` в `asset_catalog.cpp`) читает только PNG и отклонял такой ответ.
- **Решение**: превью всегда PNG без суффикса: `ThumbUrl = FileUrl` (или `i`/`u`, если заданы). `suffix` не использовать ни для превью, ни для скачивания файла. Исправлено в ветке `freebuff/b03c9fdac194c20e572c9892` (коммит `ebddcc24e`), в `main` баг ещё может быть — при работе с каталогом проверь `CDDNetWorkshopJob`.

## 2. Вкладки каталога наезжали на поиск

- **Причина**: блок вкладок имел фиксированную высоту 40 px, а вкладок три строки (`aOrder` в `Render`). Третья строка вылезала на поле поиска.
- **Решение**: высоту считать по числу строк (в ветке `ebddcc24e` — 60 px на три строки), а не ставить константой «на глаз». При добавлении категорий пересчитывай высоту и проверяй на 844x390 pt.

## 3. Встроенный сервер сбрасывал настройки клиента

- **Причина**: `CConfigManager::Init()` (и инициализация сервера) перезаписывает общий `g_Config` значениями по умолчанию. Встроенный сервер в `src/ios/ios_server.cpp` работал в том же процессе, что и клиент, поэтому слетали ник, скин и настройки клиента. Дополнительно клиентский `CConfigManager::Save()` мог записать временные серверные значения в конфиг.
- **Решение** (коммиты `f35995371`, `ba6604afe`):
  - сохранить `CConfig SavedConfig = g_Config` до инициализации сервера;
  - выставить флаг `s_ConfigMutationInProgress` на время `pEngine->Init()`, `pConsole->Init()`, `pConfigManager->Init()`; `Save()` в `src/engine/shared/config.cpp` при этом ничего не пишет;
  - сразу после `Init()` восстановить `g_Config = SavedConfig`;
  - на время `pServer->Run()` поднять флаг `s_EmbeddedServerRunning`; `Save()` пропускает переменные с `CFGFLAG_SERVER`;
  - после остановки вернуть только `CFGFLAG_SERVER`-переменные из `SavedConfig` через `VisitVariables`, сохранив клиентские правки, сделанные во время работы сервера.
- Не заменяй это на полный `g_Config = SavedConfig` в конце и не убирай флаги.

## 4. Серверный поток падал с дефолтным стеком 512 КБ

- **Причина**: на iOS `pthread` по умолчанию получает маленький стек (512 КБ). Серверу (`CServer::Run()`, обработка карты/сети/игровой логики) этого не хватало — падение в рабочем потоке.
- **Решение** (коммит `e2d5e1b44`): создавать поток сервера через `pthread_attr_setstacksize(&ThreadAttr, 8 * 1024 * 1024)` в `CLocalServer::RunServer`/`RunTraining` (`src/game/client/components/local_server.cpp`). Дополнительно в `src/base/thread.cpp` на iOS стандартные потоки поднимают до 4 МБ. Не откатывай размер стека.

## 5. `CServer::SetLoggers` не вызывался

- **Причина**: после создания сервера `m_pFileLogger` (и серверный логгер) оставался `nullptr`, а логирование шло в него — падение/пустой вывод при старте сервера.
- **Решение** (коммит `418fc5aee`): сразу после `CreateServer()` вызывать `pServer->SetLoggers(std::shared_ptr<ILogger>(log_logger_noop()), std::shared_ptr<ILogger>(log_logger_noop()))`, а `log_set_scope_logger` и `CServerLogger` настраивать до `Run()`. Диагностику писать в `local_server_diag.log` через `IosServerDiag`.

## 6. Дубли символов при встройке сервера

- **Причина**: на iOS `game-client` и `game-server-without-main` линкуются в один бинарник. Одинаковые имена классов и глобальных данных (`CCharacter`, `CGameWorld`, `CGameContext`, `g_pData` и др.) давали ошибки линковки.
- **Решение** (коммиты `5e4a6e1e7`, `97744cfdb`): серверные классы переименованы в `CServer*` (`CServerCharacter`, `CServerEntity`, `CServerGameWorld`, `CServerGameContext` и т.п.); для `game-server-without-main` задано `target_compile_definitions(... PRIVATE g_pData=g_pServerData)`; `training_file.cpp`/`training_map.cpp` перенесены в `game-shared`, чтобы не дублироваться. При добавлении серверных файлов проверяй, что нет новых общих глобалов/классов с клиентом.

## 7. После удаления голоса остался Rust-модуль и сборка упала

- **Причина**: при удалении голоса (`e51635c28`) из CMake убрали `voice/transport.rs`, но ссылка на модуль осталась в `src/engine/shared/lib.rs` — Rust-сборка падала.
- **Решение** (коммит `9134a8e15`): удалить модуль из `lib.rs` и все ссылки. Правило: после удаления большой функции проверять не только C++, но и Rust (`Cargo.toml`, `lib.rs`, `rust-bridge`), `CMakeLists.txt` и линковку (`grep` по имени модуля по всему репозиторию).

## 8. Metal дал 10 FPS и был удалён

- **Причина**: нативный Metal-рендерер (коммиты `4e2676032`…`da3d56c22`) на устройстве работал очень медленно (около 10 FPS), плюс тянул за собой ошибки сборки и отдельный селектор рендерера.
- **Решение** (коммит `24fcbd8bc`): Metal удалён полностью. Рендер только через OpenGL ES. Не возвращай Metal-файлы, выбор рендерера и Metal-ветки; новые эффекты делай в GLES-пути (`motion_blur_opengl.inl` и т.п.).

## 9. Motion blur: FBO без проверки `GL_FRAMEBUFFER_COMPLETE`

- **Причина**: в `src/game/client/components/bestclient/motion_blur_opengl.inl` (GLES-путь для iOS) создаётся `m_Framebuffer`, к нему прикрепляется текстура через `glFramebufferTexture2D`, после чего сразу делается `glBlitFramebuffer`. Если FBO неполный (неподдерживаемый формат/размер, нет привязки), blit не работает или даёт мусор/GL-ошибки, а код считает кадр валидным.
- **Решение**: после привязки текстуры проверять `glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE` (а лучше `GL_DRAW_FRAMEBUFFER` после `glFramebufferTexture2D`). При неполном FBO не делать blit, отключать motion blur на этот кадр (сбросить `m_HistoryValid`/флаг) и писать предупреждение в лог, а не падать. Проверяй FBO на реальном iPhone: в облаке GLES не выполнить.

## 10. Вылет вкладки «Локальный сервер» при открытии: `DoSliderWithScaledValue(..., nullptr)`

- **Причина**: в `RenderSettingsLocalServer` (`src/game/client/components/bestclient/menus_bestclient.cpp`) для слайдера «Max players» в аргумент `pScale` передавали `nullptr`. `DoSliderWithScaledValue` сразу разыменовывает указатель (`pScale->ToAbsolute/ToRelative`), поэтому страница падала при первой же отрисовке. До сборки 83 вкладка не открывалась вообще: `ui_settings_page` имел max=15, а `SETTINGS_LOCAL_SERVER=16`; после поднятия лимита до 16 страница отрисовалась впервые и упала.
- **Решение** (коммит `caf078428`): передавать `&CUi::ms_LinearScrollbarScale` вместо `nullptr`.
- **Правило**: любой указатель в аргументах UI-функций проверяй по их телу (разыменовывает ли функция без проверки). Страница, которая раньше не открывалась, считается непроверенным кодом: после первой правки проверяй всю страницу, ищи такие же вызовы по всему репозиторию и не пиши «исправлено» без лога с устройства.
