---
name: bestclient-local-server
description: Встроенный локальный сервер BestClient на iOS: ios_server.*, local_server.*, вкладка Local server, изоляция g_Config, блокировка сохранения серверных настроек, поток со стеком 8 МБ, диагностика local_server_diag.log, ограничения и проверка сохранности настроек клиента.
---

# Встроенный локальный сервер BestClient (iOS)

Весь код локального сервера и Training находится в ветке `freebuff/b03c9fdac194c20e572c9892` (коммиты `032555e79`, `648795b5f`, `418fc5aee`, `e2d5e1b44`, `f35995371`, `ba6604afe`). В `main` его ещё нет: правь ветку только по прямой просьбе, в `main` не добавляй/не пушить в неё «заодно».

## Устройство

- `src/ios/ios_server.cpp/.h` — C-интерфейс `IosRunEmbeddedServer(int argc, const char **argv)` и `IosStopEmbeddedServer()`.
  - `static CServer *s_pEmbeddedServer` под мьютексом; `RequestStop()` (добавлен в `src/engine/server/server.h`) останавливает `pServer->Run()`.
  - Свой `IsInterrupted()` возвращает `false`.
  - Создаёт `CServer`, `IKernel`, `IEngine`, `IStorage` (режим SERVER), `IConsole`, `IConfigManager`, `IEngineHttp`, `IEngineAntibot`, `IGameServer`; логгеры `log_logger_noop()`, затем `CServerLogger` как дополнительный логгер.
  - Аргументы: обычный запуск — `argc/argv` (в `pConsole->ExecuteFile` autoexec_server.cfg, иначе autoexec.cfg, затем `ParseArguments`); Training — `BestClient --bc-training-v1 <mapUuid> <sessionUuid>`, конфиг через `TrainingServer().Configure(...)`.
  - Read-only переменные: `sv_max_clients`, `sv_test_cmds`, `sv_rescue`, `sv_port`, `bindaddr`, `logfile`.
- `src/game/client/components/local_server.cpp/.h` — `CLocalServer`:
  - `RunServer(args)`: генерирует/берёт `sv_rcon_password`, добавляет `sv_port_file local_server_port.<pid>.txt` и `auth_add <DEFAULT_SAVED_RCON_USER> admin <password>`; на iOS создаёт pthread со стеком **8 МБ** (`pthread_attr_setstacksize(&ThreadAttr, 8 * 1024 * 1024)`), передаёт копию аргументов (контекст `SIosServerThreadContext`), а не указатели на временные строки.
  - `RunTraining(args)`: то же, но без auth/port-file логики обычного подключения, помечает `m_Training`; путь к порту задаёт сервер.
  - `Update()`: раз в 100 мс читает port-file из `IStorage::TYPE_SAVE`, поднимает `m_Port`, при `Connect()` подключается к `localhost:<port>`; тайм-аут 5 с.
  - `RconAuthIfPossible()`: шлёт `RconAuth(DEFAULT_SAVED_RCON_USER, password, ...)` только если сервер запущен, это локальный адрес и порт совпал с `m_Port`.
  - `KillServer()`: `IosStopEmbeddedServer()` + `pthread_join`; `IsServerRunning()` проверяет флаг потока и `pthread_join`.
- Вкладка `Local server`: `RenderSettingsLocalServer` в `src/game/client/components/bestclient/menus_bestclient.cpp`, пункт вкладки в `menus_settings.cpp` (`SETTINGS_LENGTH`, `BcLocalize("Local server")`) и `ui_theme/settings_nav.cpp/.h`. Показывает статус, `127.0.0.1:<port>`, карту, uptime; кнопки Start/Stop/Restart; поля сервера (имя, карта, join/rcon пароли, max players, port, register, teams, hit, deepfly, pauseable, solo, freeze delay, warmup, tournament) и лог.
- В `CMakeLists.txt` (ветка): `game-client` линкуется с `game-server-without-main`, `SERVER=ON` в `scripts/ios/cmake_ios.sh`, для `game-server-without-main` задано `g_pData=g_pServerData`, серверные сущности переименованы в `CServer*`; `src/base/thread.cpp` на iOS поднимает стандартный стек потоков до 4 МБ.

## Изоляция `g_Config` (важно)

Сервер и клиент используют один глобальный `g_Config`.

1. В начале `IosRunEmbeddedServer` сохраняется копия `CConfig SavedConfig = g_Config`.
2. Во время `pEngine->Init()`, `pConsole->Init()`, `pConfigManager->Init()` выставлен флаг `s_ConfigMutationInProgress` — на этот момент `CConfigManager::Save()` в `src/engine/shared/config.cpp` возвращает `true` и не пишет файл (иначе в настройки клиента попали бы значения сервера).
3. Сразу после `Init()` клиентский конфиг восстанавливается: `g_Config = SavedConfig`.
4. На время `pServer->Run()` поднят флаг `s_EmbeddedServerRunning`; `Save()` пропускает переменные с `CFGFLAG_SERVER`, чтобы временные серверные значения не сохранялись в конфиг клиента.
5. После остановки сервера переменные только с `CFGFLAG_SERVER` возвращаются из `SavedConfig` через `VisitVariables`, а клиентские настройки, изменённые во время работы сервера, сохраняются.

Не заменяй это на полный `g_Config = SavedConfig` в конце (потеряются изменения клиента) и не убирай флаги: на этом держится сохранность настроек.

## Диагностика

`IosServerDiag()` пишет строки с префиксом `IosRunEmbeddedServer:` в `local_server_diag.log` в каталоге `fs_storage_path("DDNet", ...)` (если путь не получен — в текущий каталог). Покрывает: start, создание logger/storage/server, training-путь, ошибки, start Run, Run returned, finished ret=N, запросы `IosStopEmbeddedServer`. Используй этот файл для разбора зависаний/паданий на устройстве.

## Ограничения текущей реализации

- `sv_team` в UI — чекбокс, переключает только `0`/`1`, хотя сервер понимает `0..3` (`config_variables.h`: `SV_TEAM_*`). Не считай это поддержкой 2/3 в локальном сервере.
- Лог сервера во вкладке читается целиком через `Storage()->ReadFileStr("autoexec_server.log", IStorage::TYPE_SAVE)` и копируется в буфер `s_aLog[16384]` — длинный лог обрезается до 16 КБ и не обновляется сам по себе (чтение при отрисовке). Сам сервер пишет в этот файл через `CServerLogger`.
- Карта выбирается кнопкой Pick перебором: `ListDirectory("maps")` собирает `.map`, следующее нажатие переходит к следующей карте по списку (с закольцовыванием), а не открывает список.
- Rcon-авторизация только через `auth_add <DEFAULT_SAVED_RCON_USER> admin <password>` при старте; `RconAuthIfPossible` работает только для `localhost` и совпавшего порта.
- Клиентский `Save()` не прерывается полностью — он лишь пропускает серверные переменные и молчит во время мутации конфига.

## Как проверить, что настройки клиента не слетают

1. На устройстве (или в сборке из ветки) задай клиентские настройки: имя, скин/HUD-ассет, `cl_asset_hud`, пару геймплейных параметров; убедись, что они записаны в `settings_ddnet.cfg` в save-хранилище.
2. Открой Settings → Local server, поменяй серверные поля (имя, карту, пароль, порт), запусти сервер.
3. Во время работы сервера поменяй клиентскую настройку (например, HUD-ассет) и сохрани.
4. Останови сервер, закрой настройки/приложение и снова открой. Проверь:
   - клиентские настройки, включая изменённую во время работы, на месте;
   - временные серверные значения (порт, пароль, карта из запуска) не перезаписали `settings_ddnet.cfg`;
   - Training запускается и подключается, после возврата конфиг тоже не сброшен.
5. Посмотри `local_server_diag.log` на наличие `finished ret=0` и ошибок.
