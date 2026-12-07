<div align="center">

<img src="docs/icon.png" width="128" alt="Mac Cleaner icon">

# Mac Cleaner

**Честная очистка Mac: показывает, что занимает место, объясняет и удаляет только в Корзину.**<br>
**An honest Mac cleaner: shows what takes up space, explains it, and only ever moves things to the Trash.**

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Apple Silicon + Intel](https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-blue)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-orange?logo=swift)
![Offline](https://img.shields.io/badge/network-none-green)
![License: MIT](https://img.shields.io/badge/license-MIT-lightgrey)

[Русский](#русский) · [English](#english)

<br>

<img src="docs/screenshots/1-overview.jpg" width="820" alt="Mac Cleaner — обзор / overview">

</div>

---

## Русский

Нативная программа для macOS (SwiftUI) — свободная альтернатива CCleaner и CleanMyMac. Работает без интернета, ничего не стирает сама: всё, что вы отметите, уходит в Корзину, и его можно вернуть.

### Что умеет

| Раздел | Что показывает |
|---|---|
| **Обзор** | Свободное место, сколько изменилось с прошлой проверки, тревоги (растущие логи, новые файлы автозапуска) |
| **Программы** | Размер программы вместе с её данными, дата последнего запуска, Intel / Apple Silicon. Подсказки «что в данных и как почистить, не удаляя программу» для Telegram, Docker, Claude, браузеров, VS Code, Zoom, Xcode и других |
| **Остатки удалённых** | Папки в `~/Library` от программ, которых уже нет |
| **Кэши** | `~/Library/Caches` и логи: чей кэш и что будет после удаления |
| **Загрузки** | Установщики уже установленных программ, большие файлы |
| **Разработка** | Xcode DerivedData, DeviceSupport, симуляторы, npm, Gradle, Homebrew, pip, Go, старые версии Claude Code |
| **Большие и старые** | Файлы от 500 МБ, файлы, не открывавшиеся больше года, резервные копии iPhone |
| **Забытые данные** | Скрытые гигабайты внутри программ (см. ниже) |
| **Автозапуск** | LaunchAgents и LaunchDaemons: чей файл и жива ли ещё программа |

**Забытые данные — то, что другие чистильщики не видят:**
- **Telegram:** данные старой сборки (App Store ↔ сайт). Новая сборка их не читает, а там могут лежать гигабайты и аккаунты. Можно удалить только медиа и сохранить входы в аккаунты.
- **Браузеры на Chromium** (Chrome, Яндекс, Brave, Edge, Comet, Opera, Vivaldi, Arc): встроенные модели ИИ на несколько ГБ и профили, которые давно не открывались.
- **Скачанные и не установленные обновления** (Xmind, `*-updater/pending`), старые профили Dolphin Anty, голосовые модели.

### Скриншоты

| Программы: размер с данными и подсказки | Кэши: чей кэш и что будет после удаления |
|---|---|
| <img src="docs/screenshots/2-apps.jpg" alt="Программы"> | <img src="docs/screenshots/3-caches.jpg" alt="Кэши"> |
| **Разработка: Xcode, симуляторы, кэши инструментов** | **Обзор: свободное место и тревоги** |
| <img src="docs/screenshots/4-developer.jpg" alt="Разработка"> | <img src="docs/screenshots/1-overview.jpg" alt="Обзор"> |

### Безопасность
- **Метки:** 🟢 *безопасно* (программа создаст заново) · 🟠 *проверьте* · 🔴 *не трогать*. По умолчанию отмечено только «безопасно».
- **Удаление** — только по кнопке, после окна со списком путей и только в Корзину. Системные пути — через штатное окно пароля macOS, пароль программа не видит.
- **Запретный список** проверяется ещё раз в момент удаления: криптокошельки (Ethereum, Bitcoin, Electrum, Exodus, Ledger Live), CryptoPro, виртуальные машины Claude. Свои пути можно добавить в `~/Library/Application Support/Mac Cleaner/never-touch.txt`, по одному в строке.
- **Без сети:** программа ничего не отправляет. История проверок и карта данных хранятся локально.

### Установка

Нужны macOS 14+ и Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/jekfev/mac-cleaner.git
cd mac-cleaner/swift && ./build.sh
ditto "build.noindex/Mac Cleaner.app" "/Applications/Mac Cleaner.app"
```

Готовая сборка есть в [Releases](https://github.com/jekfev/mac-cleaner/releases). Она не нотаризована, поэтому при первом запуске macOS её заблокирует: откройте **Системные настройки → Конфиденциальность и безопасность → «Всё равно открыть»**.

Для точных размеров выдайте программе **Полный доступ к диску** (Конфиденциальность и безопасность → Полный доступ к диску → «+»). Без него macOS закрывает данные сотен контейнеров, и программа честно пишет «нет доступа».

> Совет: запускайте программу сами (из Dock или Launchpad). Если её запускает другая программа — терминал, ассистент, скрипт, — macOS может применить права запустившего, и полного доступа к диску не будет.

### Перенос на другой Mac
Отправьте `Mac Cleaner.app` по AirDrop, положите в «Программы», при первом запуске нажмите «Всё равно открыть» и выдайте полный доступ к диску.

---

## English

A native macOS app (SwiftUI) — a free alternative to CCleaner and CleanMyMac. Works fully offline and never deletes anything by itself: everything you select goes to the Trash, so it can be restored.

> The interface is in Russian for now. Pull requests with localization are welcome.

### Features

| Section | What it shows |
|---|---|
| **Overview** | Free space, change since the last scan, alerts (growing logs, new launch agents) |
| **Apps** | App size including its data, last launch date, Intel / Apple Silicon. Tips on "what's in the data and how to clean it without removing the app" for Telegram, Docker, Claude, browsers, VS Code, Zoom, Xcode and more |
| **Leftovers** | `~/Library` folders of apps that are no longer installed |
| **Caches** | `~/Library/Caches` and logs: whose cache it is and what happens if you remove it |
| **Downloads** | Installers of already installed apps, large files |
| **Developer** | Xcode DerivedData, DeviceSupport, simulators, npm, Gradle, Homebrew, pip, Go, old Claude Code versions |
| **Large & old** | Files over 500 MB, files not opened for over a year, iPhone backups |
| **Forgotten data** | Hidden gigabytes inside apps (see below) |
| **Login items** | LaunchAgents and LaunchDaemons: who owns each file and whether the app still exists |

**Forgotten data — what other cleaners miss:**
- **Telegram:** data of an old build (App Store ↔ website). The new build doesn't read it, but it can hold gigabytes and accounts. You can remove just the media and keep the account logins.
- **Chromium browsers** (Chrome, Yandex, Brave, Edge, Comet, Opera, Vivaldi, Arc): multi-GB on-device AI models and profiles that haven't been opened in a long time.
- **Downloaded but never installed updates** (Xmind, `*-updater/pending`), old Dolphin Anty profiles, voice models.

### Screenshots

| Apps: size with data, plus cleaning tips | Caches: whose cache and what happens after removal |
|---|---|
| <img src="docs/screenshots/2-apps.jpg" alt="Apps"> | <img src="docs/screenshots/3-caches.jpg" alt="Caches"> |
| **Developer: Xcode, simulators, tool caches** | **Overview: free space and alerts** |
| <img src="docs/screenshots/4-developer.jpg" alt="Developer"> | <img src="docs/screenshots/1-overview.jpg" alt="Overview"> |

### Safety
- **Labels:** 🟢 *safe* (the app will recreate it) · 🟠 *check* · 🔴 *never touch*. Only "safe" items are preselected.
- **Removal** only happens on a button press, after a dialog listing every path, and only to the Trash. System paths go through the standard macOS password prompt; the app never sees your password.
- **Protected list**, re-checked at removal time: crypto wallets (Ethereum, Bitcoin, Electrum, Exodus, Ledger Live), CryptoPro, Claude virtual machines. Add your own paths to `~/Library/Application Support/Mac Cleaner/never-touch.txt`, one per line.
- **No network:** the app sends nothing anywhere. Scan history and the data map stay on your Mac.

### Install

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/jekfev/mac-cleaner.git
cd mac-cleaner/swift && ./build.sh
ditto "build.noindex/Mac Cleaner.app" "/Applications/Mac Cleaner.app"
```

A prebuilt app is available in [Releases](https://github.com/jekfev/mac-cleaner/releases). It is not notarized, so macOS blocks the first launch: go to **System Settings → Privacy & Security → "Open Anyway"**.

For exact sizes, grant the app **Full Disk Access** (Privacy & Security → Full Disk Access → "+"). Without it, macOS hides the data of hundreds of containers, and the app says "no access" instead of guessing.

> Tip: launch the app yourself (Dock or Launchpad). If another program — a terminal, an assistant, a script — launches it, macOS may apply the launcher's permissions, and Full Disk Access won't apply.

---

## Для разработчиков · For developers

```
swift/
  build.sh            сборка без Xcode-проекта (universal, arm64 + x86_64) · build without an Xcode project
  Sources/            SwiftUI-код · SwiftUI sources
    Scanner.swift       разделы и поиск · sections and scanning
    Apps.swift          программы и их данные · apps and their data
    AppGuides.swift     подсказки по программам · per-app cleaning tips
    TelegramLeftovers.swift, ForgottenData.swift   забытые данные · forgotten data rules
    DataMap.swift       карта больших папок (data-map.json) · large-folder map
    Cleaner.swift       перенос в Корзину · moving to the Trash
    Util.swift          запретный список (NEVER_TOUCH) · protected list
  tools/make_icon.swift
```

Самопроверка · self-test: `"Mac Cleaner.app/Contents/MacOS/Mac Cleaner" --selftest <dir>` сохраняет снимки всех разделов и `selftest.json` · saves snapshots of every section and `selftest.json`.

Идеи взяты у [Pearcleaner](https://github.com/alienator88/Pearcleaner) (поиск данных программ) и [Mole](https://github.com/tw93/Mole) (кэши разработки). · Inspired by Pearcleaner (app data discovery) and Mole (developer caches).

**Ключевые слова:** очистка Mac, освободить место на диске, чистка кэша macOS, аналог CCleaner для Mac, альтернатива CleanMyMac, удалить остатки программ, Telegram занимает много места.<br>
**Keywords:** mac cleaner, free up disk space, macOS cache cleaner, CCleaner for Mac, CleanMyMac alternative, app leftovers, Telegram storage.

## Лицензия · License

[MIT](LICENSE)
