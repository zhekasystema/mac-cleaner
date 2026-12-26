import Foundation
import AppKit

/// Что известно о папке кэша: чья, что делает, что будет после удаления.
struct Known {
    var owner: String
    var what: String
    var after: String
    var safety: Safety = .safe
}

/// Ключ — имя папки в нижнем регистре (точно) либо префикс bundle id.
let KNOWN_CACHES: [String: Known] = [
    "google": Known(owner: "Google Chrome", what: "кэш страниц, картинок и скриптов сайтов",
                    after: "Chrome создаст заново, первая загрузка сайтов будет чуть медленнее. Вкладки, пароли и вход на сайты не пострадают."),
    "com.google.chrome": Known(owner: "Google Chrome", what: "служебный кэш Chrome",
                               after: "Chrome создаст заново при следующем запуске."),
    "firefox": Known(owner: "Firefox", what: "кэш страниц сайтов",
                     after: "Firefox создаст заново, сайты первый раз загрузятся чуть медленнее. Закладки и пароли не пострадают."),
    "mozilla": Known(owner: "Firefox / Mozilla", what: "кэш обновлений и страниц",
                     after: "Пересоздается сам."),
    "yandex": Known(owner: "Яндекс Браузер", what: "кэш страниц сайтов",
                    after: "Браузер создаст заново, первая загрузка сайтов будет чуть медленнее."),
    "com.operasoftware.opera": Known(owner: "Opera", what: "кэш страниц", after: "Создастся заново."),
    "company.thebrowser.browser": Known(owner: "Arc", what: "кэш страниц", after: "Создастся заново."),
    "comet": Known(owner: "Comet (браузер Perplexity)", what: "кэш страниц", after: "Создастся заново, первая загрузка сайтов чуть медленнее."),
    "homebrew": Known(owner: "Homebrew", what: "скачанные архивы пакетов (brew install)",
                      after: "Ничего не сломается: brew скачает пакет заново, если понадобится."),
    "pip": Known(owner: "Python pip", what: "скачанные пакеты Python", after: "pip скачает заново при установке."),
    "pypoetry": Known(owner: "Poetry (Python)", what: "скачанные пакеты Python", after: "Скачаются заново при установке."),
    "yarn": Known(owner: "Yarn (Node.js)", what: "скачанные пакеты npm", after: "Скачаются заново при установке."),
    "node-gyp": Known(owner: "node-gyp", what: "заголовки Node.js для сборки модулей", after: "Скачаются заново при сборке."),
    "ms-playwright": Known(owner: "Playwright", what: "браузеры для автотестов", after: "Скачаются заново командой playwright install.", safety: .check),
    "ms-playwright-go": Known(owner: "Playwright (Go)", what: "браузеры для автотестов", after: "Скачаются заново при запуске."),
    "docker desktop": Known(owner: "Docker Desktop", what: "служебный кэш", after: "Создастся заново."),
    "codex": Known(owner: "Codex", what: "кэш программы", after: "Создастся заново."),
    "claude-cli-nodejs": Known(owner: "Claude Code", what: "логи и кэш командной строки Claude", after: "Создастся заново. Переписки и настройки хранятся в ~/.claude, их это не затронет."),
    "com.anthropic.claudefordesktop": Known(owner: "Claude", what: "кэш интерфейса программы Claude", after: "Создастся заново при запуске."),
    "com.anthropic.claudefordesktop.shipit": Known(owner: "Claude", what: "скачанные обновления Claude", after: "Обновление скачается заново, если понадобится."),
    "adobe": Known(owner: "Adobe", what: "кэш программ Adobe", after: "Пересоздастся при запуске программ Adobe."),
    "com.adobe.armdchelper": Known(owner: "Adobe Acrobat (обновлятор)", what: "кэш обновлений", after: "Создастся заново."),
    "jetpackcache": Known(owner: "macOS", what: "служебный кэш", after: "Создастся заново.", safety: .check),
    "geoservices": Known(owner: "Карты macOS", what: "кэш карт", after: "Карты докачаются заново."),
    "sentrycrash": Known(owner: "отчеты об ошибках (Sentry)", what: "неотправленные отчеты о сбоях программ", after: "Ничего не изменится."),
    "chrome_crashpad_handler": Known(owner: "Chrome", what: "отчеты о сбоях", after: "Ничего не изменится."),
    "temporaryitems": Known(owner: "macOS", what: "временные файлы", after: "Можно, если сейчас ничего не открыто.", safety: .check),
    "cloudkit": Known(owner: "iCloud (macOS)", what: "кэш синхронизации iCloud", after: "macOS скачает заново; лучше не трогать без нужды.", safety: .check),
    "familycircle": Known(owner: "Семейный доступ (macOS)", what: "служебный кэш", after: "Создастся заново.", safety: .check),
    "jna": Known(owner: "Java (JNA)", what: "распакованные библиотеки Java", after: "Распакуются заново."),
    "keepassxc": Known(owner: "KeePassXC", what: "кэш программы (не база паролей)", after: "Создастся заново. Сама база паролей лежит отдельно."),
    "novamira": Known(owner: "Novamira", what: "кэш программы", after: "Создастся заново."),
    "puppeteer": Known(owner: "Puppeteer", what: "скачанный Chrome для автотестов", after: "Скачается заново при запуске."),
    "selenium": Known(owner: "Selenium", what: "драйверы браузеров", after: "Скачаются заново."),
    "yt-dlp": Known(owner: "yt-dlp", what: "кэш загрузчика видео", after: "Создастся заново."),
    "huggingface": Known(owner: "Hugging Face", what: "скачанные модели ИИ", after: "Модели скачаются заново (могут быть гигабайты).", safety: .check),
    "vscode-ripgrep": Known(owner: "VS Code", what: "скачанный ripgrep", after: "Скачается заново."),
    "mesa_shader_cache": Known(owner: "графика (Mesa)", what: "кэш шейдеров", after: "Создастся заново."),
    "fontconfig": Known(owner: "fontconfig", what: "кэш шрифтов", after: "Создастся заново."),
    "gh": Known(owner: "GitHub CLI", what: "кэш gh", after: "Создастся заново."),
    "opencode": Known(owner: "OpenCode", what: "кэш программы", after: "Создастся заново."),
    "claude": Known(owner: "Claude Code", what: "кэш Claude Code", after: "Создастся заново."),
    "claude-seo": Known(owner: "Claude Code (SEO)", what: "кэш плагина", after: "Создастся заново."),
    "uv": Known(owner: "uv (Python)", what: "скачанные пакеты Python", after: "Скачаются заново."),
    "typescript": Known(owner: "TypeScript", what: "кэш типов", after: "Создастся заново."),
    "codex-runtimes": Known(owner: "Codex", what: "скачанные среды выполнения", after: "Скачаются заново при запуске.", safety: .check),
    "com.apple.safari": Known(owner: "Safari", what: "кэш страниц сайтов", after: "Safari создаст заново, сайты первый раз загрузятся чуть медленнее."),
    "com.apple.music": Known(owner: "Музыка", what: "кэш обложек и превью", after: "Создастся заново."),
    "com.apple.python": Known(owner: "Python (Apple)", what: "скомпилированные .pyc", after: "Создастся заново."),
    "com.microsoft.vscode": Known(owner: "VS Code", what: "кэш программы", after: "Создастся заново."),
    "com.microsoft.vscode.shipit": Known(owner: "VS Code", what: "скачанные обновления", after: "Скачается заново."),
    "ru.keepcoder.telegram": Known(owner: "Telegram", what: "кэш медиа", after: "Фото и видео из чатов скачаются заново при просмотре."),
    "com.spotify.client": Known(owner: "Spotify", what: "кэш музыки", after: "Треки докачаются заново."),
    "ollama": Known(owner: "Ollama", what: "кэш подсказок (KV) локальных моделей ИИ, сами модели лежат в ~/.ollama",
                    after: "Создастся заново. Лучше сначала закрыть Ollama."),
    "whisper": Known(owner: "Whisper", what: "модели распознавания речи", after: "Скачаются заново при следующем использовании.", safety: .check),
    "cycles": Known(owner: "Blender", what: "кэш рендера Blender (Cycles)", after: "Создастся заново при следующем рендере."),
]

/// Имена в ~/Library/Caches, которые не считаем «остатками» (системные службы, вендорские папки).
let SYSTEM_CACHE_NAMES: Set<String> = [
    "amsdatamigratortool", "animoji", "cloudkit", "familycircle", "gamekit", "geoservices", "passkit",
    "siritts", "temporaryitems", "askpermissiond", "jna", "jetpackcache", "sentrycrash", "cbsreport",
    "installation", "rootdependence", "homebrew", "pip", "pypoetry", "yarn", "node-gyp", "ms-playwright",
    "ms-playwright-go", "chrome_crashpad_handler", "claude-cli-nodejs", "claude-hostloop-plugins",
    "mesa_shader_cache", "fontconfig", "puppeteer", "selenium", "vscode-ripgrep", "yt-dlp", "gh", "uv",
    "metadata", "familysettings", "com.plausiblelabs.crashreporter.data", "minilauncher",
]

func knownInfo(for name: String) -> Known? {
    let low = name.lowercased()
    if let k = KNOWN_CACHES[low] { return k }
    // загрузки обновлятора: «termius-updater», «@scope-name-updater»
    if low.hasSuffix("-updater") {
        let owner = String(name.dropLast("-updater".count)).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        return Known(owner: owner, what: "скачанное обновление",
                     after: "Безопасно, если программа не запущена: обновление скачается заново.")
    }
    // bundle id: ищем самый длинный известный префикс
    var best: (String, Known)? = nil
    for (key, k) in KNOWN_CACHES where key.contains(".") && (low == key || low.hasPrefix(key + ".")) {
        if best == nil || key.count > best!.0.count { best = (key, k) }
    }
    return best?.1
}

func looksLikeBundleID(_ name: String) -> Bool {
    let parts = name.split(separator: ".")
    guard parts.count >= 3 else { return false }
    let tld = parts[0].lowercased()
    return ["com", "org", "net", "ru", "io", "de", "co", "ai", "app", "me", "us", "uk", "jp", "cn", "fr", "dev", "tv", "info", "pro", "it"].contains(tld)
        || tld.count == 10 // TEAMID.bundle (group containers)
}

/// Имя программы по bundle id через LaunchServices (только если путь существует и не в Корзине).
func installedAppURL(bundleID: String) -> URL? {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
    let p = url.path
    if p.contains("/.Trash/") || !FileManager.default.fileExists(atPath: p) { return nil }
    return url
}

func appName(bundleID: String) -> String? {
    guard let url = installedAppURL(bundleID: bundleID) else { return nil }
    return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
}
