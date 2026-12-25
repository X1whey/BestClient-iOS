---
name: bestclient-release
description: Как выпускать сборку BestClient iOS: пуш в нужную ветку, CircleCI, проверка job и артефакта bestclient-ios/BestClient.ipa, проверка Info.plist и SHA256, замена BestClient.ipa в Dropbox, ссылка dl=1 и обязательный список изменений.
---

# Выпуск сборки BestClient iOS

Выпуск — это: собрать IPA в CI, проверить артефакт, выложить его в Dropbox и написать список изменений. Ничего не выкладывай, пока сборка не зелёная и артефакт не проверен.

## 1. Ветка и пуш

- CI (`.circleci/config.yml`) запускается на push в любую ветку (фильтра нет). Портал проекта: `circleci/KyT7bQF2V7emo5UDZLuvMK/NJz6Ez3XHFDTx4cGai5kSz`.
- Для релиза сборка должна быть собрана из нужной ветки:
  - `main` — основной релиз.
  - `freebuff/b03c9fdac194c20e572c9892` — там живут локальный сервер, каталог ассетов (HUD/Extras фикс) и текущие правки, пока ветка не влита в `main`. Если релиз делается из неё — явно укажи это в списке изменений. **Никогда не пушь в эту ветку без прямой просьбы.**
- Если нужных правок нет в `main`, а просили релиз из `main` — сначала скажи, что их нет, и предложи влить ветку или собрать из неё.
- Коммит и пуш — только по просьбе; по умолчанию в `main` (если пользователь не указал другую ветку).

## 2. CircleCI

Токен CircleCI и ключи держи в секретах проекта (Freebuff Settings → Project settings → Secrets), не в файлах и не в чате. Если нужного секрета нет — попроси пользователя сохранить его и остановись.

Проверь:
1. Последний pipeline на нужной ветке запущен для твоего коммита (SHA).
2. Job `build-ios` workflow `bestclient-ios` завершён успешно. При падении смотри шаг (`Submodules`, `Tools`, `Build device app`, `Package IPA`) и лог; `Build device app` может идти до 45 минут без вывода.
3. Скачай артефакт с путём `bestclient-ios/BestClient.ipa` (в конфиге `store_artifacts destination: bestclient-ios`, файл `artifacts/BestClient.ipa`). Убедись, что артефакт не пустой.

CI-сборка: `scripts/ios/cmake_ios.sh device BestClient com.bestclient.ios Release build-ios-device`, затем `Payload/BestClient.app`, ad-hoc `codesign --force --deep --sign -`, zip в `BestClient.ipa`.

## 3. Проверка IPA перед выкладкой

Распакуй (или прочитай через unzip) и проверь `Payload/BestClient.app/Info.plist` (шаблон — `scripts/ios/files/Info.plist.in`):
- `CFBundleIdentifier` = `com.bestclient.ios`;
- `CFBundleExecutable` и `CFBundleDisplayName` = `BestClient`;
- `CFBundleShortVersionString` (из `PROJECT_VERSION`) и `CFBundleVersion` (из `IOS_BUILD_NUMBER`) заданы и не пустые;
- `UISupportedInterfaceOrientations` — только `UIInterfaceOrientationLandscapeLeft` и `UIInterfaceOrientationLandscapeRight`;
- `UIRequiredDeviceCapabilities` содержит `opengles-3`;
- `UIDeviceFamily` = только `1` (iPhone);
- нет `NSMicrophoneUsageDescription`/голосовых ключей (голос и микрофон удалены);
- есть `CADisableMinimumFrameDurationOnPhone` = true, `UIFileSharingEnabled` = true, `ITSAppUsesNonExemptEncryption` = false.

Посчитай `SHA256` (`sha256sum`/`shasum -a 256`) и размер файла. Запиши их для списка изменений.

## 4. Dropbox

- Аккаунт Dropbox: `lopatyuk268@gmail.com` (интеграция `dropbox_dess-rastle`).
- Целевая папка: `/BestClient/`. Файл: `/BestClient/BestClient.ipa`.
- **В папке должен быть только один `.ipa`.** Удали старый `BestClient.ipa` (или перезапиши) и проверь, что других `.ipa` там нет.
- Загрузи новый файл под именем `BestClient.ipa` (перезапись содержимого, не создавай `BestClient (1).ipa`).
- Публичная/расшаренная ссылка должна иметь `dl=1` в конце (прямое скачивание). Проверь, что ссылка открывает именно новый файл (размер/имя).

## 5. Обязательный список изменений

В отчёте о выпуске (и в ответе пользователю) обязательно укажи:
- дату и коммит/диапазон коммитов (SHA), ветку, из которой собрана сборка;
- CircleCI: номер pipeline/job и статус;
- ссылку на Dropbox с `dl=1`;
- версию (`CFBundleShortVersionString`) и номер сборки (`CFBundleVersion`);
- SHA256 и размер `BestClient.ipa`;
- **список изменений в сборке** — конкретные правки, что добавлено/исправлено/удалено, с привязкой к функциям (HUD, чат, тач, каталог ассетов, локальный сервер, Training и т.п.); если локальный сервер/каталог есть только в ветке и не вошли — скажи это прямо.

Не выкладывай файл и не публикуй ссылку, если хотя бы один пункт проверки не прошёл.
