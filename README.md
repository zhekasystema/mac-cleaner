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

Нативная программа для macOS (SwiftUI) — свободная альтернатива CCleaner и CleanMyMac. Работает без интернета, ничего не стирает сама: все, что вы отметите, уходит в Корзину, и его можно вернуть.

### Зачем эта программа: реальная история

Программа выросла из чистки одного MacBook Air M4 на 512 ГБ. Сначала было **19 ГБ свободно, в итоге стало 214 ГБ.** Большая часть места пряталась там, куда ни Finder, ни «Хранилище» macOS не ведут:

| Что нашлось | Сколько | Где пряталось |
|---|---|---|
| Тестовый файл зависшего бенчмарка диска (AmorphousDiskMark) | **67 ГБ** | В песочнице программы (`~/Library/Containers`). Finder его не показывает, удалить из Терминала нельзя: macOS закрывает контейнер |
| Плагин СБИС | **25 ГБ** | `/Library/Sbis3Plugin`, системная папка вне домашней |
| Данные Telegram из App Store после перехода на версию с сайта | **~9 ГБ**, 4 аккаунта | `~/Library/Group Containers/…Telegram/appstore`. Новая версия эту папку не читает, а в Telegram «Хранилище» показывает только свое |
| Лог ошибок MySQL, который рос каждый день | **4,8 ГБ** | `/usr/local/mysql/data`: давно забытый сервер, запускавшийся сам |
| Модель ИИ, которую Chrome скачал сам | **4,3 ГБ** | `~/Library/Application Support/Google/Chrome/OptGuideOnDeviceModel` |
| Остатки давно удаленных программ (Steam, Dr.Fone, Insta360, CleanMyMac) и их «мертвые» автозапуски | **~2 ГБ** | `~/Library/Application Support`, `~/Library/LaunchAgents` |
| Скачанные и не установленные обновления (Xmind и др.) | **~2 ГБ** | `Application Support/Xmind/…/auto-updater`, `Caches/*-updater/pending` |

Первые находки пришлось искать вручную, по одной. Каждая стала правилом в программе: тревога про забытый тестовый файл, растущий лог, вернувшийся плагин. Остальное программа уже нашла сама: старые данные Telegram, модель ИИ в Chrome, обновления, остатки и автозапуски удаленных программ. Теперь такие места проверяются при каждом запуске.

**Что выяснилось по дороге:**
- **Без полного доступа к диску** macOS прячет данные сотен программ. Чистильщик видит «0 Б» и молчит. Mac Cleaner в таком случае честно пишет «нет доступа».
- **Если программу запустил другой процесс** (терминал, ассистент, скрипт), macOS может применить его права, и полный доступ «не сработает». Запускайте программу сами.
- **У Telegram для macOS отдельная папка на каждую сборку.** Сменили версию из App Store на версию с сайта — гигабайты и аккаунты остаются в старой папке. Медиа оттуда можно удалить, не выходя из аккаунтов.

### Что умеет

| Раздел | Что показывает |
|---|---|
| **Обзор** | Свободное место, сколько изменилось с прошлой проверки, тревоги (растущие логи, новые файлы автозапуска) |
| **Куда ушло место** | Крупные папки и файлы от 200 МБ деревом, что выросло с прошлой проверки, сверка с занятым местом (тома APFS, снимки Time Machine, невидимый остаток). Только просмотр |
| **Программы** | Размер программы вместе с ее данными, дата последнего запуска, Intel / Apple Silicon. Подсказки «что в данных и как почистить, не удаляя программу» для Telegram, Docker, Claude, браузеров, VS Code, Zoom, Xcode и других |
| **Остатки удаленных** | Папки в `~/Library` от программ, которых уже нет |
| **Кэши** | `~/Library/Caches` и логи, кэши внутри программ, временные файлы (сборки Remotion, черновики сессий Claude старше 7 дней): чей кэш и что будет после удаления |
| **Загрузки** | Установщики уже установленных программ, большие файлы |
| **Разработка** | Xcode DerivedData, DeviceSupport, симуляторы, npm, Gradle, Homebrew, pip, Go, модели Ollama, старые версии Claude Code |
| **Большие и старые** | Файлы от 500 МБ, файлы, не открывавшиеся больше года, резервные копии iPhone |
| **Забытые данные** | Скрытые гигабайты внутри программ (см. ниже) |
| **Автозапуск** | LaunchAgents и LaunchDaemons: чей файл и жива ли еще программа |

**Забытые данные — то, что другие чистильщики не видят:**
- **Telegram:** данные старой сборки (App Store ↔ сайт). Новая сборка их не читает, а там могут лежать гигабайты и аккаунты. Можно удалить только медиа и сохранить входы в аккаунты.
- **Браузеры на Chromium** (Chrome, Яндекс, Brave, Edge, Comet, Opera, Vivaldi, Arc): встроенные модели ИИ на несколько ГБ и профили, которые давно не открывались.
- **Скачанные и не установленные обновления** (Xmind, `*-updater/pending`), старые профили Dolphin Anty, голосовые модели.

### Скриншоты

Данные на снимках демонстрационные.

| Программы: размер с данными и подсказки | Кэши: чей кэш и что будет после удаления |
|---|---|
| <img src="docs/screenshots/2-apps.jpg" alt="Программы"> | <img src="docs/screenshots/3-caches.jpg" alt="Кэши"> |
| **Разработка: Xcode, симуляторы, кэши инструментов** | **Куда ушло место: что выросло и сверка с диском** |
| <img src="docs/screenshots/4-developer.jpg" alt="Разработка"> | <img src="docs/screenshots/5-space.jpg" alt="Куда ушло место"> |

### Безопасность
- **Метки:** 🟢 *безопасно* (программа создаст заново) · 🟠 *проверьте* · 🔴 *не трогать*. По умолчанию отмечено только «безопасно».
- **Не трогать** (видно в списке с причиной): настройки VPN и прокси (Amnezia, WireGuard, OpenVPN, Tunnelblick, Outline, Hiddify, V2Ray, sing-box, Clash, Shadowsocks, Mullvad, ProtonVPN, NordVPN, Tailscale, ZeroTier и другие), менеджеры паролей (1Password, Bitwarden, KeePass, Dashlane, LastPass, Enpass), Termius (кэш чистить можно), `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.kube`, связка ключей, окружения Poetry.
- **Запущенное** не отмечается. У остатков удаленных программ «безопасно» только кэши и логи.
- **Отмена:** в окне результата можно открыть Корзину или вернуть последнее удаление.
- **Удаление** — только по кнопке, после окна со списком путей и только в Корзину. Системные пути — через штатное окно пароля macOS, пароль программа не видит.
- **Запретный список** проверяется еще раз в момент удаления: криптокошельки (Ethereum, Bitcoin, Electrum, Exodus, Ledger Live), CryptoPro, виртуальные машины Claude. Свои пути можно добавить в `~/Library/Application Support/Mac Cleaner/never-touch.txt`, по одному в строке.
- **Без сети:** программа ничего не отправляет. История проверок и карта данных хранятся локально.

### Установка

Нужны macOS 14+ и Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/zhekasystema/mac-cleaner.git
cd mac-cleaner/swift && ./build.sh
ditto "build.noindex/Mac Cleaner.app" "/Applications/Mac Cleaner.app"
```

Готовая сборка есть в [Releases](https://github.com/zhekasystema/mac-cleaner/releases). Она не нотаризована, поэтому при первом запуске macOS ее заблокирует: откройте **Системные настройки → Конфиденциальность и безопасность → «Все равно открыть»**.

Для точных размеров выдайте программе **Полный доступ к диску** (Конфиденциальность и безопасность → Полный доступ к диску → «+»). Без него macOS закрывает данные сотен контейнеров, и программа честно пишет «нет доступа».

> Совет: запускайте программу сами (из Dock или Launchpad). Если ее запускает другая программа — терминал, ассистент, скрипт, — macOS может применить права запустившего, и полного доступа к диску не будет.

### Перенос на другой Mac
Отправьте `Mac Cleaner.app` по AirDrop, положите в «Программы», при первом запуске нажмите «Все равно открыть» и выдайте полный доступ к диску.

---

## English

A native macOS app (SwiftUI) — a free alternative to CCleaner and CleanMyMac. Works fully offline and never deletes anything by itself: everything you select goes to the Trash, so it can be restored.

> The interface is in Russian for now. Pull requests with localization are welcome.

### Why it exists: a real story

The app grew out of cleaning up one MacBook Air M4 with 512 GB. **Free space went from 19 GB to 214 GB.** Most of it was hidden where neither Finder nor macOS Storage settings lead:

| What was found | Size | Where it was hiding |
|---|---|---|
| Test file of a hung disk benchmark (AmorphousDiskMark) | **67 GB** | Inside the app's sandbox (`~/Library/Containers`). Finder doesn't show it, and Terminal can't delete it because macOS locks the container |
| SBIS plugin (Russian e-document software) | **25 GB** | `/Library/Sbis3Plugin`, a system folder outside the home folder |
| Telegram App Store data after switching to the website build | **~9 GB**, 4 accounts | `~/Library/Group Containers/…Telegram/appstore`. The new build doesn't read it, and Telegram's own Storage screen shows only its current data |
| MySQL error log growing every day | **4.8 GB** | `/usr/local/mysql/data`: a long-forgotten server that kept starting itself |
| AI model Chrome downloaded on its own | **4.3 GB** | `~/Library/Application Support/Google/Chrome/OptGuideOnDeviceModel` |
| Leftovers of long-removed apps (Steam, Dr.Fone, Insta360, CleanMyMac) and their dead login items | **~2 GB** | `~/Library/Application Support`, `~/Library/LaunchAgents` |
| Downloaded but never installed updates (Xmind and others) | **~2 GB** | `Application Support/Xmind/…/auto-updater`, `Caches/*-updater/pending` |

The first finds had to be tracked down by hand, one at a time. Each became a rule in the app: an alert about a forgotten test file, a growing log, a plugin that came back. The rest the app found on its own: old Telegram data, Chrome's AI model, updates, leftovers and login items of removed apps. Now these places are checked on every launch.

**Lessons learned:**
- **Without Full Disk Access**, macOS hides the data of hundreds of apps. A cleaner sees "0 B" and stays silent. Mac Cleaner says "no access" instead.
- **If another process launched the app** (a terminal, an assistant, a script), macOS may apply that process's permissions, and Full Disk Access won't take effect. Launch the app yourself.
- **Telegram for macOS keeps a separate folder per build.** Switch from the App Store build to the website build, and gigabytes plus accounts stay in the old folder. You can remove the media there without logging out.

### Features

| Section | What it shows |
|---|---|
| **Overview** | Free space, change since the last scan, alerts (growing logs, new launch agents) |
| **Where the space went** | A tree of folders and files over 200 MB, what grew since the last scan, reconciliation with used space (APFS volumes, Time Machine snapshots, unseen remainder). View only |
| **Apps** | App size including its data, last launch date, Intel / Apple Silicon. Tips on "what's in the data and how to clean it without removing the app" for Telegram, Docker, Claude, browsers, VS Code, Zoom, Xcode and more |
| **Leftovers** | `~/Library` folders of apps that are no longer installed |
| **Caches** | `~/Library/Caches` and logs, in-app caches, temporary files (Remotion bundles, Claude session scratchpads older than 7 days): whose cache it is and what happens if you remove it |
| **Downloads** | Installers of already installed apps, large files |
| **Developer** | Xcode DerivedData, DeviceSupport, simulators, npm, Gradle, Homebrew, pip, Go, Ollama models, old Claude Code versions |
| **Large & old** | Files over 500 MB, files not opened for over a year, iPhone backups |
| **Forgotten data** | Hidden gigabytes inside apps (see below) |
| **Login items** | LaunchAgents and LaunchDaemons: who owns each file and whether the app still exists |

**Forgotten data — what other cleaners miss:**
- **Telegram:** data of an old build (App Store ↔ website). The new build doesn't read it, but it can hold gigabytes and accounts. You can remove just the media and keep the account logins.
- **Chromium browsers** (Chrome, Yandex, Brave, Edge, Comet, Opera, Vivaldi, Arc): multi-GB on-device AI models and profiles that haven't been opened in a long time.
- **Downloaded but never installed updates** (Xmind, `*-updater/pending`), old Dolphin Anty profiles, voice models.

### Screenshots

The screenshots use demo data.

| Apps: size with data, plus cleaning tips | Caches: whose cache and what happens after removal |
|---|---|
| <img src="docs/screenshots/2-apps.jpg" alt="Apps"> | <img src="docs/screenshots/3-caches.jpg" alt="Caches"> |
| **Developer: Xcode, simulators, tool caches** | **Where the space went: growth and reconciliation** |
| <img src="docs/screenshots/4-developer.jpg" alt="Developer"> | <img src="docs/screenshots/5-space.jpg" alt="Where the space went"> |

### Safety
- **Labels:** 🟢 *safe* (the app will recreate it) · 🟠 *check* · 🔴 *never touch*. Only "safe" items are preselected.
- **Never touch** (listed with a reason): VPN and proxy settings (Amnezia, WireGuard, OpenVPN, Tunnelblick, Outline, Hiddify, V2Ray, sing-box, Clash, Shadowsocks, Mullvad, ProtonVPN, NordVPN, Tailscale, ZeroTier and more), password managers (1Password, Bitwarden, KeePass, Dashlane, LastPass, Enpass), Termius (its cache can be cleaned), `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.kube`, the keychain, Poetry environments.
- **Running apps** are not preselected. For leftovers only caches and logs are "safe".
- **Undo:** the result window can open the Trash or restore the last removal.
- **Removal** only happens on a button press, after a dialog listing every path, and only to the Trash. System paths go through the standard macOS password prompt; the app never sees your password.
- **Protected list**, re-checked at removal time: crypto wallets (Ethereum, Bitcoin, Electrum, Exodus, Ledger Live), CryptoPro, Claude virtual machines. Add your own paths to `~/Library/Application Support/Mac Cleaner/never-touch.txt`, one per line.
- **No network:** the app sends nothing anywhere. Scan history and the data map stay on your Mac.

### Install

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/zhekasystema/mac-cleaner.git
cd mac-cleaner/swift && ./build.sh
ditto "build.noindex/Mac Cleaner.app" "/Applications/Mac Cleaner.app"
```

A prebuilt app is available in [Releases](https://github.com/zhekasystema/mac-cleaner/releases). It is not notarized, so macOS blocks the first launch: go to **System Settings → Privacy & Security → "Open Anyway"**.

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
    Protection.swift    защищенные группы программ · protected app groups
    SpaceMap.swift, SpaceView.swift   куда ушло место · where the space went
    Temp.swift          временные файлы · temporary files
    Running.swift       запущенные программы и открытые файлы · running apps and open files
  tools/make_icon.swift
```

Самопроверка · self-test: `"Mac Cleaner.app/Contents/MacOS/Mac Cleaner" --selftest <dir>` сохраняет снимки всех разделов и `selftest.json` · saves snapshots of every section and `selftest.json`.

Идеи взяты у [Pearcleaner](https://github.com/alienator88/Pearcleaner) (поиск данных программ) и [Mole](https://github.com/tw93/Mole) (кэши разработки). · Inspired by Pearcleaner (app data discovery) and Mole (developer caches).

**Ключевые слова:** очистка Mac, освободить место на диске, чистка кэша macOS, аналог CCleaner для Mac, альтернатива CleanMyMac, удалить остатки программ, Telegram занимает много места.<br>
**Keywords:** mac cleaner, free up disk space, macOS cache cleaner, CCleaner for Mac, CleanMyMac alternative, app leftovers, Telegram storage.

## Лицензия · License

[MIT](LICENSE)
