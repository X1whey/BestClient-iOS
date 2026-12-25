---
name: bestclient-crash-triage
description: Как разбирать вылеты BestClient на iPhone: local_server_diag.log, известные причины (стек потока, пустой логгер, use-after-free s_pEmbeddedServer, дубли символов), отличие падения сервера от клиента и что просить у пользователя.
---

# Разбор вылетов BestClient на iPhone

В облаке нет устройства и отчётов iOS Crashing, поэтому первичные данные даёт пользователь. Не гадай — запрашивай факты и сопоставляй с известными причинами.

## Где смотреть логи

- **`local_server_diag.log`** — пишет `IosServerDiag()` из `src/ios/ios_server.cpp` в каталог `fs_storage_path("DDNet", ...)` (на iOS — Documents/DDNet; если путь не получен — текущий каталог). Файл пополняется строками (`IOFLAG_APPEND`) с префиксом `IosRunEmbeddedServer:` и записью `IosStopEmbeddedServer: requested`.
- Как читать: последние строки показывают, на каком шаге остановился запуск:
  - `start` → `scope logger set` → `server created` → `storage created` → (`training path`) → `starting Run` → `Run returned` → `finished ret=N`.
  - Обрыв после `start`/`server created` — падение при инициализации; после `starting Run` — падение в потоке сервера (стек, карта, сеть, логгер); после `Run returned` — падение при остановке/очистке.
  - `storage null` / `training config failed` — ошибка конфигурации, а не краш.
- На iOS к файлу можно добраться через Files (включён `UIFileSharingEnabled`), через Xcode Devices → Download Container, или попросить пользователя прислать файл.
- Дополнительно: системный отчёт о падении iOS (Настройки → Конфиденциальность и безопасность → Аналитика и улучшения → Аналитика → файлы `BestClient-*.ips`), Xcode Organizer → Crashes, логи Console.app при подключённом устройстве.

## Известные причины вылетов

1. **Маленький стек серверного потока.** Дефолтный pthread на iOS — 512 КБ; сервер падал. Решение: `pthread_attr_setstacksize` 8 МБ в `CLocalServer::RunServer`/`RunTraining` (`e2d5e1b44`). Проверь, что код не откатили.
2. **Пустой логгер.** `CServer::SetLoggers` не вызывался, `m_pFileLogger` был `nullptr`. Решение: `SetLoggers(log_logger_noop(), log_logger_noop())` сразу после `CreateServer()` (`418fc5aee`).
3. **Use-after-free `s_pEmbeddedServer`.** Глобальный указатель на сервер освобождается/сбрасывается при остановке, а `IosStopEmbeddedServer` или другой поток обращается к нему. Проверь: доступ только под `s_EmbeddedServerMutex`, указатель обнуляется до `delete pKernel`, `RequestStop()` вызывается под мьютексом, `pthread_join` завершён до повторного старта. Не добавляй обход мьютекса.
4. **Дубли символов при встройке сервера.** `game-client` и `game-server-without-main` линкуются вместе; одинаковые классы/глобалы (`CCharacter`, `g_pData`) ломают сборку/линковку (`5e4a6e1e7`, `97744cfdb`). Если пользователь сообщает ошибку сборки/запуска после встройки сервера — проверь, что серверные классы имеют префикс `CServer*`, а для `game-server-without-main` задан `g_pData=g_pServerData`.
5. **Сброс/порча `g_Config`.** `CConfigManager::Init()` писал дефолты в общий `g_Config` (`f35995371`, `ba6604afe`). Симптом — не краш, а слетевшие настройки; но гонка по `g_Config` между потоками может приводить к падениям. Проверь флаги `s_ConfigMutationInProgress` и `s_EmbeddedServerRunning` и восстановление `SavedConfig`.
6. **Motion blur FBO без проверки `GL_FRAMEBUFFER_COMPLETE`.** Неполный FBO на GLES может дать GL-ошибки/мусор; после правок проверяй статус FBO.
7. **Остатки удалённых модулей** (голос/Rust, Metal, музыка/видео/Discord/автообновление): падение на старте или ошибка линковки после удаления. Грепни по имени модуля весь репозиторий.

## Падение сервера или клиента — как отличить

- **Похоже на сервер**: вылет при нажатии Start/Restart в Local server, при запуске Training, при подключении к `127.0.0.1`; в `local_server_diag.log` последняя строка `starting Run` (или обрыв сразу после неё), либо в отчёте краша стек с `CServer::Run`, `CGameContext`, `CTrainingServer`, `CServerCharacter`, `CServerGameWorld`.
- **Похоже на клиент**: вылет в меню/настройках/HUD/чате без запуска сервера, при загрузке каталога/превью, на старте приложения до `IosRunEmbeddedServer: start`; в краш-логе стек с `CGameClient`, `CMenus`, `CAssetCatalog`, `CTouchControls`, `IGraphics`/`CCommandProcessorFragment_OpenGL3_3`.
- **Оба**: если сервер работает в том же процессе, падение в потоке сервера убивает всё приложение. Поэтому всегда проверяй diag-лог и стек, а не только симптом «вылетело в меню».

## Что запросить у пользователя

- Модель iPhone и версия iOS, сборка (SHA коммита / дата), branch (main или `freebuff/b03c9fdac194c20e572c9892`).
- Что делал перед вылетом (последние действия), воспроизводится ли стабильно.
- Файл `local_server_diag.log` (целиком) и файл `.ips` из Аналитики iOS (или скриншот).
- Запущен ли был локальный сервер/Training, менялись ли настройки, каталог ассетов, HUD-скин.
- Тексты ошибок с экрана (если были) и лог из Xcode/Console.app, если пользователь может подключить устройство.

Не предлагай «попробовать ещё раз» как проверку фикса: после исправления нужен повторный запуск на устройстве и новый diag-лог.
