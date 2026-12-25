---
name: bestclient-build-checks
description: Чек-лист BestClient перед пушем и после: grep по удалённым модулям, CMake и Rust, сборка CircleCI на нужной ветке, testrunner, Info.plist, размер ipa и SHA256, замена файла в Dropbox и ссылка.
---

# Чек-лист сборки BestClient

Применяй перед каждым пушем и после него. Пропуск любого шага — повод не выпускать сборку.

## Перед пушем

1. **Проверка удалённых модулей.** Если что-то удалялось (голос, Metal, музыка/видео/Discord/автообновление, старые файлы), выполни grep по имени во всём репозитории (кроме `.git` и `.claude`):
   - `CMakeLists.txt`, `scripts/`, `.circleci/`;
   - Rust: `Cargo.toml`, `Cargo.lock`, `src/**/lib.rs`, `src/rust-bridge/`;
   - C/C++/ObjC: `#include`, вызовы, регистрации компонентов, конфиги, переводы, `Info.plist.in`.
   Для голоса проверялись, например: `src/game/client/components/bestclient/voice`, `voice/transport.rs`, `microphone`, `NSMicrophoneUsageDescription`, `AVAudioSession` (последний остаётся только как `IosAudioSessionDeactivate`, не возвращай микрофонный путь).
2. **CMake и Rust.** Убедись, что новые/удалённые файлы корректно перечислены в `CMakeLists.txt` (в т.ч. в `GAME_CLIENT`, `GAME_SERVER`, `game-shared`, `SERVER_SRC`), `Cargo.toml` и `lib.rs` согласованы, нет дублей символов между `game-client` и `game-server-without-main` (серверные классы `CServer*`, `g_pData=g_pServerData`).
3. **Локальные проверки, если доступны.** В Linux-облаке без Xcode можно проверить статику и, при наличии окружения, конфигурацию/сборку не-iOS частей; iOS-сборка — только в CircleCI. Запусти `testrunner`/`run_tests` там, где это возможно; в CMake есть target `testrunner`, `run_tests` включает `run_rust_tests`.
4. **Секреты и ветка.** Коммит и пуш — только по просьбе. Целевая ветка: `main`, если пользователь не указал другую. **В `freebuff/b03c9fdac194c20e572c9892` не пушить без прямой просьбы.** Убедись, что в коммит не попали токены и личные файлы.

## После пуша

5. **CircleCI на нужной ветке.** Проект `circleci/KyT7bQF2V7emo5UDZLuvMK/NJz6Ez3XHFDTx4cGai5kSz`, конфиг `.circleci/config.yml`, workflow `bestclient-ios`, job `build-ios` (macOS/Xcode, `scripts/ios/cmake_ios.sh device BestClient com.bestclient.ios Release build-ios-device`). Проверь, что pipeline запущен для твоего SHA и job зелёный. При падении смотри шаг (`Submodules`, `Tools`, `Build device app`, `Package IPA`); сборка может идти до 45 минут.
6. **Артефакт.** Скачай `bestclient-ios/BestClient.ipa`, проверь, что он не пустой и распаковывается (`Payload/BestClient.app/...`).
7. **Info.plist.** Внутри IPA: `CFBundleIdentifier` = `com.bestclient.ios`, `CFBundleExecutable`/`CFBundleDisplayName` = `BestClient`, заданы `CFBundleShortVersionString` и `CFBundleVersion`, ориентации только LandscapeLeft/Right, `UIRequiredDeviceCapabilities` содержит `opengles-3`, `UIDeviceFamily` = только 1, нет микрофонных ключей, есть `CADisableMinimumFrameDurationOnPhone`.
8. **Размер и SHA256.** Посчитай `sha256sum` (или `shasum -a 256`) и размер в байтах; сравни с прошлой сборкой, если есть, и зафиксируй в отчёте.
9. **Dropbox.** Аккаунт `lopatyuk268@gmail.com` (интеграция `dropbox_dess-rastle`). Папка `/BestClient/`, файл `/BestClient/BestClient.ipa`. В папке должен быть только один `.ipa` — старый удалить/перезаписать, не создавать копии. Ссылка на скачивание должна заканчиваться на `dl=1`; проверь, что она отдаёт новый файл (размер/имя).
10. **Отчёт.** Укажи SHA коммита, ветку, статус CircleCI, ссылку `dl=1`, версию/номер сборки, SHA256, размер и список изменений. Отдельно — что проверено кодом/сборкой, а что требует устройства.

Не выкладывай IPA в Dropbox и не публикуй ссылку, если сборка не зелёная или проверки Info.plist/SHA256 не пройдены. Если что-то проверить нельзя (нет секрета, нет доступа к CircleCI, нет устройства) — скажи прямо и остановись на этом шаге.
