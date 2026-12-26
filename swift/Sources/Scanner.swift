import Foundation
import AppKit
import CoreServices

// MARK: - Вспомогательное

func norm(_ s: String) -> String {
    s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
}

func lastUsedDate(_ path: String) -> Date? {
    guard let item = MDItemCreate(kCFAllocatorDefault, path as CFString) else { return nil }
    return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
}

/// Если папка содержит запретное внутри — вместо нее берем ее содержимое без запретного (до 3 уровней).
func expandAroundProtected(_ path: String, depth: Int = 0) -> [String] {
    if !isProtected(path) { return [path] }
    // сам запретный или внутри запретного — ничего
    if ownProtectionReason(path) != nil { return [] }
    let rp = realPath(path)
    for n in NEVER_TOUCH where rp == n || rp.hasPrefix(n + "/") || path == n || path.hasPrefix(n + "/") { return [] }
    if NEVER_TOUCH_SUBSTR.contains(where: { path.lowercased().contains($0) }) { return [] }
    guard depth < 3, isDirectory(path) else { return [] }
    return children(path).flatMap { expandAroundProtected($0, depth: depth + 1) }
}

/// Архитектура исполняемого файла по заголовку Mach-O.
func machOArch(_ exe: String) -> String {
    guard let fh = FileHandle(forReadingAtPath: exe) else { return "—" }
    defer { try? fh.close() }
    let data = fh.readData(ofLength: 4096)
    guard data.count >= 8 else { return "—" }
    func be32(_ o: Int) -> UInt32 { data.count >= o + 4 ? data[o..<o+4].reduce(0) { ($0 << 8) | UInt32($1) } : 0 }
    func le32(_ o: Int) -> UInt32 { data.count >= o + 4 ? data[o..<o+4].reversed().reduce(0) { ($0 << 8) | UInt32($1) } : 0 }
    let CPU_X86_64: UInt32 = 0x01000007, CPU_ARM64: UInt32 = 0x0100000C
    var types = Set<UInt32>()
    let magicBE = be32(0)
    if magicBE == 0xCAFEBABE || magicBE == 0xCAFEBABF {
        let n = Int(be32(4))
        let step = magicBE == 0xCAFEBABE ? 20 : 32
        if n > 0 && n < 20 { for i in 0..<n { types.insert(be32(8 + i * step)) } }
    } else {
        let magicLE = le32(0)
        if magicLE == 0xFEEDFACF || magicLE == 0xFEEDFACE { types.insert(le32(4)) }
        else { return "—" }
    }
    let arm = types.contains(CPU_ARM64), intel = types.contains(CPU_X86_64)
    if arm && intel { return "Universal" }
    if arm { return "Apple Silicon" }
    if intel { return "Intel" }
    return "—"
}

// MARK: - Разработка

struct DevSpec { let path: String; let title: String; let what: String; let after: String; let safety: Safety }

func devSpecs() -> [DevSpec] {
    var s: [DevSpec] = [
        DevSpec(path: H("Library/Developer/Xcode/DerivedData"), title: "Xcode — DerivedData",
                what: "Промежуточные файлы сборки проектов Xcode", after: "Xcode пересоберет проекты заново, первая сборка будет дольше.", safety: .safe),
        DevSpec(path: H("Library/Developer/Xcode/iOS DeviceSupport"), title: "Xcode — iOS DeviceSupport",
                what: "Символы для отладки на подключавшихся iPhone/iPad", after: "Xcode скачает заново при следующем подключении устройства (несколько минут).", safety: .safe),
        DevSpec(path: H("Library/Developer/Xcode/watchOS DeviceSupport"), title: "Xcode — watchOS DeviceSupport",
                what: "Символы для отладки на Apple Watch", after: "Скачаются заново при подключении часов.", safety: .safe),
        DevSpec(path: H("Library/Developer/Xcode/iOS Device Logs"), title: "Xcode — логи устройств",
                what: "Логи сбоев с подключавшихся устройств", after: "Ничего не сломается.", safety: .safe),
        DevSpec(path: H("Library/Developer/Xcode/Archives"), title: "Xcode — Archives",
                what: "Архивы сборок, отправленных в App Store", after: "Без них не разобрать отчеты о сбоях у пользователей уже выпущенных версий.", safety: .check),
        DevSpec(path: H("Library/Developer/CoreSimulator/Devices"), title: "Симуляторы iPhone (CoreSimulator)",
                what: "Симуляторы со всеми установленными в них программами и данными", after: "Xcode создаст симуляторы заново, все внутри пропадет. Аккуратнее: Xcode → Settings → Components.", safety: .check),
        DevSpec(path: H("Library/Developer/CoreSimulator/Caches"), title: "Симуляторы — кэш",
                what: "Кэш симуляторов", after: "Создастся заново.", safety: .safe),
        DevSpec(path: H("Library/Caches/com.apple.dt.Xcode"), title: "Xcode — кэш",
                what: "Служебный кэш Xcode", after: "Создастся заново при запуске Xcode.", safety: .safe),
        DevSpec(path: H(".npm/_cacache"), title: "npm — кэш пакетов",
                what: "Скачанные пакеты Node.js", after: "npm скачает заново при установке.", safety: .safe),
        DevSpec(path: H(".npm/_npx"), title: "npx — временные пакеты",
                what: "Пакеты, запускавшиеся через npx", after: "Скачаются заново при следующем запуске.", safety: .safe),
        DevSpec(path: H(".gradle/caches"), title: "Gradle — кэш",
                what: "Скачанные библиотеки и результаты сборок Gradle (Android/Java)", after: "Скачаются заново при сборке, первая сборка будет дольше.", safety: .safe),
        DevSpec(path: H(".gradle/wrapper/dists"), title: "Gradle — дистрибутивы",
                what: "Скачанные версии самого Gradle", after: "Скачаются заново при сборке.", safety: .safe),
        DevSpec(path: H("Library/Caches/Homebrew"), title: "Homebrew — кэш",
                what: "Скачанные архивы пакетов brew", after: "Ничего не сломается: brew скачает заново, если понадобится.", safety: .safe),
        DevSpec(path: H("Library/Caches/pip"), title: "pip — кэш",
                what: "Скачанные пакеты Python", after: "pip скачает заново при установке.", safety: .safe),
        DevSpec(path: H("Library/Caches/pypoetry/cache"), title: "Poetry — кэш", what: "Пакеты Python (окружения проектов не трогаются)", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H("Library/Caches/pypoetry/artifacts"), title: "Poetry — скачанные архивы", what: "Пакеты Python (окружения проектов не трогаются)", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H(".ollama/models"), title: "Ollama: модели ИИ", what: "Скачанные и свои модели Ollama",
                after: "Скачанная модель загрузится заново, своя пропадет. Удалять лучше командой ollama rm.", safety: .check),
        DevSpec(path: H("Library/Caches/Yarn"), title: "Yarn — кэш", what: "Пакеты Node.js", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H("Library/Caches/node-gyp"), title: "node-gyp", what: "Заголовки Node.js для сборки модулей", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H("Library/Caches/ms-playwright"), title: "Playwright — браузеры", what: "Браузеры для автотестов", after: "Скачаются заново командой playwright install.", safety: .check),
        DevSpec(path: H("Library/Caches/ms-playwright-go"), title: "Playwright (Go) — браузеры", what: "Браузеры для автотестов", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H("Library/Caches/CocoaPods"), title: "CocoaPods — кэш", what: "Скачанные библиотеки iOS", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H(".bun/install/cache"), title: "Bun — кэш", what: "Скачанные пакеты", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H(".m2/repository"), title: "Maven — репозиторий", what: "Скачанные библиотеки Java", after: "Скачаются заново при сборке (может быть долго).", safety: .check),
        DevSpec(path: H(".conda/pkgs"), title: "Conda — пакеты", what: "Скачанные пакеты conda", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H(".cargo/registry/cache"), title: "Rust cargo — кэш", what: "Скачанные пакеты", after: "Скачаются заново.", safety: .safe),
        DevSpec(path: H("go/pkg/mod/cache"), title: "Go — кэш модулей", what: "Скачанные модули", after: "Скачаются заново.", safety: .safe),
    ]
    // ~/.cache/* — по отдельности
    for p in children(H(".cache")) {
        let name = (p as NSString).lastPathComponent
        let k = knownInfo(for: name)
        s.append(DevSpec(path: p, title: "~/.cache/\(name)" + (k != nil ? " — \(k!.owner)" : ""),
                         what: k?.what.capitalizedFirst ?? "Кэш утилиты командной строки",
                         after: k?.after ?? "Обычно создается заново, но программа неизвестна — проверьте.",
                         safety: k?.safety ?? .check))
    }
    // старые версии Claude Code (текущую оставляем)
    let vdir = H(".local/share/claude/versions")
    let vers = children(vdir)
    if vers.count > 1 {
        let current = realPath(H(".local/bin/claude"))
        let newest = vers.max(by: { (modDate($0) ?? .distantPast) < (modDate($1) ?? .distantPast) })
        for v in vers where v != newest && !current.hasPrefix(v) {
            s.append(DevSpec(path: v, title: "Claude Code — старая версия \((v as NSString).lastPathComponent)",
                             what: "Предыдущая версия Claude Code, текущая не тронута", after: "Ничего не изменится, работает новая версия.", safety: .safe))
        }
    }
    return s
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

func scanDev() -> [CleanItem] {
    let specs = devSpecs().filter { exists($0.path) && !isProtected($0.path) }
    let sz = sizes(of: specs.map { $0.path })
    var out: [CleanItem] = []
    for s in specs {
        let r = sz[s.path] ?? SizeResult(bytes: 0, denied: false)
        if r.bytes < 1024 * 1024 && !r.denied { continue }
        let group = s.path.hasPrefix(H(".ollama")) ? "Модели ИИ" : s.path.contains("/Developer/") || s.path.contains("com.apple.dt") ? "Xcode и симуляторы"
            : s.path.hasPrefix(H(".cache")) ? "~/.cache" : s.path.contains("claude/versions") ? "Claude Code" : "Менеджеры пакетов"
        out.append(CleanItem(id: s.path, title: s.title, subtitle: s.what, detail: s.after, paths: [s.path],
                             size: r.bytes, denied: r.denied, safety: s.safety, group: group, date: modDate(s.path), dateLabel: "изменено"))
    }
    // Образы симуляторов: удалять только через Xcode
    let vol = "/Library/Developer/CoreSimulator/Volumes"
    if exists(vol) {
        let r = dirSize(vol)
        if r.bytes > 1024 * 1024 { out.append(CleanItem(id: vol, title: "Образы iOS для симуляторов", subtitle: "Системные образы iOS (runtime)",
                             detail: "Удалять только в Xcode → Settings → Components, иначе Xcode запутается.", paths: [],
                             size: r.bytes, denied: r.denied, safety: .never, group: "Xcode и симуляторы")) }
    }
    return out
}

// MARK: - Кэши

let BROWSERS: Set<String> = ["google", "firefox", "mozilla", "yandex", "com.apple.safari", "comet", "com.operasoftware.opera", "company.thebrowser.browser"]

func scanCaches(claimed: Set<String>, remnantPaths: Set<String>, running: RunningSet, appNames: [String] = []) -> [CleanItem] {
    let root = H("Library/Caches")
    let all = children(root).filter { !claimed.contains($0) && !remnantPaths.contains($0) }
    let paths = all.filter { !isProtected($0) }
    let sz = sizes(of: paths)
    var out: [CleanItem] = protectedItems(all.compactMap { p in protectionReason(p).map { (p, $0) } })
    for p in paths {
        let r = sz[p]!
        if r.bytes < 1024 * 1024 && !r.denied { continue }
        let name = (p as NSString).lastPathComponent
        let low = name.lowercased()
        var owner = name, what = "кэш программы", after = "Программа создаст кэш заново.", safety = Safety.safe
        var bundleForRun: String? = nil
        if let k = knownInfo(for: name) {
            owner = k.owner; what = k.what; after = k.after; safety = k.safety
            if looksLikeBundleID(name) { bundleForRun = name }
        } else if looksLikeBundleID(name) {
            bundleForRun = name
            if low.hasPrefix("com.apple.") {
                owner = "macOS (\(name.dropFirst(10)))"; what = "служебный кэш macOS"
                after = "macOS создаст заново. Без нужды лучше не трогать."; safety = .check
            } else if let n = appName(bundleID: name) ?? prefixAppName(name) {
                owner = n; what = "кэш программы \(n)"; after = "\(n) создаст кэш заново; первый запуск может быть чуть дольше."
            } else {
                what = "кэш программы (не найдена среди установленных)"; safety = .check
            }
        } else if SYSTEM_CACHE_NAMES.contains(low) {
            what = "служебный кэш"; after = "Создастся заново."; safety = .check
        } else if let ws = NSWorkspace.shared.fullPath(forApplication: name), exists(ws) {
            owner = name; what = "кэш программы \(name)"
        } else if let an = appNames.first(where: { let n = norm($0); return n.count >= 4 && norm(name).hasPrefix(n) }) {
            owner = an; what = "кэш программы \(an)"; after = "\(an) создаст кэш заново."
        } else {
            what = "кэш (программа не определена)"; after = "Обычно кэш создается заново, но владелец неизвестен — проверьте."; safety = .check
        }
        var badge = ""
        if bundleForRun.map({ running.has(bundleID: $0) }) == true || running.has(folder: name) {
            badge = RUNNING_BADGE
        }
        let group = BROWSERS.contains(low) ? "Браузеры" : (low.hasPrefix("com.apple.") || SYSTEM_CACHE_NAMES.contains(low)) ? "macOS и службы" : "Программы"
        out.append(CleanItem(id: p, title: owner, subtitle: what.capitalizedFirst, detail: after, paths: [p], size: r.bytes,
                             denied: r.denied, safety: safety, group: group, badge: badge, date: modDate(p), dateLabel: "изменено"))
    }
    // Логи программ
    let logs = H("Library/Logs")
    if exists(logs) && !claimed.contains(logs) {
        // логи защищенных программ остаются на месте
        let parts = expandAroundProtected(logs)
        let logSizes = sizes(of: parts)
        let r = SizeResult(bytes: logSizes.values.reduce(0) { $0 + $1.bytes }, denied: logSizes.values.contains { $0.denied })
        if r.bytes > 1024 * 1024 {
            out.append(CleanItem(id: logs, title: "Логи программ", subtitle: "Журналы работы и отчеты о сбоях (~/Library/Logs)",
                                 detail: "Программы начнут новые логи. Пригодятся, только если разбираете какой-то сбой.",
                                 paths: parts, size: r.bytes, denied: r.denied, safety: .safe, group: "macOS и службы"))
        }
    }
    return out
}

let RUNNING_BADGE = "запущена, лучше закрыть"
let PROTECTED_GROUP = "Под защитой"

/// Строки «не трогать» для защищенного: видно, что это и почему, удалить нельзя.
func protectedItems(_ found: [(String, String)]) -> [CleanItem] {
    let sz = sizes(of: found.map { $0.0 })
    return found.map { p, why in
        let r = sz[p] ?? SizeResult(bytes: 0, denied: false)
        return CleanItem(id: p, title: (p as NSString).lastPathComponent, subtitle: tildePath(p), detail: why, paths: [],
                         size: r.bytes, denied: r.denied, safety: .never, group: PROTECTED_GROUP,
                         date: modDate(p), dateLabel: "изменено")
    }
}

/// Кэши, которые программы держат не в Library/Caches, а в своей папке Application Support.
/// Service Worker не трогаем: там бывают данные сайтов и расширений.
let APP_CACHE_DIRS: Set<String> = ["Cache", "Cache.noindex", "Code Cache", "GPUCache", "CachedData"]

func scanAppCaches(claimed: Set<String>, remnantPaths: Set<String>, appItems: [CleanItem]) -> [CleanItem] {
    let root = H("Library/Application Support")
    func isLink(_ p: String) -> Bool { (try? FileManager.default.destinationOfSymbolicLink(atPath: p)) != nil }
    var out: [CleanItem] = []
    for prog in children(root) where isDirectory(prog) && !isLink(prog) && !claimed.contains(prog) && !remnantPaths.contains(prog) {
        let name = (prog as NSString).lastPathComponent
        if name == "Caches" || name == "Mac Cleaner" || ownProtectionReason(prog) != nil { continue }
        var found: [String] = []
        for c in children(prog) where isDirectory(c) && !isLink(c) {
            if APP_CACHE_DIRS.contains((c as NSString).lastPathComponent) { found.append(c); continue }
            for d in children(c) where APP_CACHE_DIRS.contains((d as NSString).lastPathComponent) && isDirectory(d) && !isLink(d) {
                found.append(d)
            }
        }
        found = found.filter { !isProtected($0) && !claimed.contains($0) }
        let sz = sizes(of: found)
        let bytes = sz.values.reduce(Int64(0)) { $0 + $1.bytes }
        guard bytes >= 50 * 1024 * 1024 else { continue }
        let owner = appItems.first { $0.paths.contains(prog) }
        out.append(CleanItem(id: "appcache:" + prog, title: name, subtitle: "Кэш внутри папки программы: " + tildePath(prog),
                             detail: "Программа создаст кэш заново. Лучше сначала закрыть ее.", paths: found.sorted(), size: bytes,
                             denied: sz.values.contains { $0.denied }, safety: .check, group: "Кэши внутри программ",
                             date: modDate(prog), dateLabel: "изменено", partOf: owner?.id))
    }
    return out
}

func prefixAppName(_ bundle: String) -> String? {
    var parts = bundle.split(separator: ".").map(String.init)
    while parts.count > 3 {
        parts.removeLast()
        if let n = appName(bundleID: parts.joined(separator: ".")) { return n }
    }
    return nil
}

// MARK: - Загрузки

func scanDownloads(apps: [AppInfo]) -> [CleanItem] {
    let root = H("Downloads")
    let paths = children(root).filter { !isProtected($0) }
    let sz = sizes(of: paths)
    let appNames = apps.map { norm($0.name) }.filter { $0.count >= 4 }
    var out: [CleanItem] = []
    for p in paths {
        let r = sz[p]!
        let name = (p as NSString).lastPathComponent
        let ext = (name as NSString).pathExtension.lowercased()
        let base = norm((name as NSString).deletingPathExtension.components(separatedBy: CharacterSet.decimalDigits).joined())
        let isInstaller = ["dmg", "pkg", "mpkg", "zip", "xip"].contains(ext)
        var safety = Safety.check, group = "Остальное", subtitle = "", detail = "Решите сами: это ваш файл."
        var badge = ""
        if isInstaller, base.count >= 3, let match = apps.first(where: { a in let n = norm(a.name); return n.count >= 4 && (base.hasPrefix(n) || (n.hasPrefix(base) && base.count >= 5)) }) {
            safety = .safe; group = "Установщики уже установленных программ"
            subtitle = "Установщик «\(match.name)» — программа уже установлена"
            detail = "Установщик больше не нужен; при необходимости скачаете заново с сайта."
            if protectionReason(match.path) != nil {
                safety = .check
                detail = "Программа VPN, паролей или доступа к серверам: проверьте, не нужен ли именно этот установщик."
            }
        } else if isInstaller && ext != "zip" {
            group = "Другие установщики"; subtitle = "Установщик; такой программы среди установленных не нашлось"
            detail = "Если программа не нужна — удаляйте."
        } else if r.bytes >= 500 * 1024 * 1024 {
            group = "Большие файлы (от 500 МБ)"; subtitle = isDirectory(p) ? "Папка" : "Файл"
            badge = "большой"
        } else {
            subtitle = isDirectory(p) ? "Папка" : (ext.isEmpty ? "Файл" : "Файл .\(ext)")
        }
        _ = appNames
        out.append(CleanItem(id: p, title: name, subtitle: subtitle, detail: detail, paths: [p], size: r.bytes, denied: r.denied,
                             safety: safety, group: group, badge: badge, date: modDate(p), dateLabel: "загружено"))
    }
    return out
}

// MARK: - Автозапуск

let LAUNCH_DIRS: [(String, String)] = [
    (H("Library/LaunchAgents"), "Для вас (~/Library/LaunchAgents)"),
    ("/Library/LaunchAgents", "Для всех пользователей (/Library/LaunchAgents)"),
    ("/Library/LaunchDaemons", "Системные службы (/Library/LaunchDaemons)"),
]

func launchFiles() -> [String] {
    LAUNCH_DIRS.flatMap { children($0.0) }.filter { $0.hasSuffix(".plist") }
}

func scanLaunch(previous: HistoryRun?) -> [CleanItem] {
    var out: [CleanItem] = []
    let prev = Set(previous?.launch ?? [])
    for (dir, group) in LAUNCH_DIRS {
        for p in children(dir) where p.hasSuffix(".plist") {
            let name = ((p as NSString).lastPathComponent as NSString).deletingPathExtension
            var label = name, program = "", args: [String] = []
            if let d = FileManager.default.contents(atPath: p),
               let pl = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] {
                label = pl["Label"] as? String ?? name
                args = pl["ProgramArguments"] as? [String] ?? []
                program = pl["Program"] as? String ?? args.first ?? ""
            }
            var missing = !program.isEmpty && program.hasPrefix("/") && !exists(program)
            if program == "/usr/bin/open" {
                // open -a Имя.app  или  open /путь/к/программе
                if let i = args.firstIndex(of: "-a"), i + 1 < args.count {
                    let app = args[i + 1]
                    let found = app.hasPrefix("/") ? exists(app) : NSWorkspace.shared.fullPath(forApplication: app).map(exists) ?? false
                    if !found { missing = true; program = app }
                } else if let t = args.dropFirst().first(where: { $0.hasPrefix("/") }) {
                    program = t
                    if !exists(t) { missing = true }
                }
            }
            var owner = appName(bundleID: label) ?? prefixAppName(label) ?? ""
            if owner.isEmpty, program.contains(".app/") {
                owner = ((program.components(separatedBy: ".app/").first ?? "") as NSString).lastPathComponent
            }
            var safety = Safety.check
            var detail = dir.hasSuffix("LaunchDaemons") ? "Запускается при старте Mac от имени системы." : "Запускается при входе в систему."
            detail += " После удаления перестанет запускаться (после перезагрузки); сама программа останется."
            if label.lowercased().hasPrefix("com.apple.") { safety = .never; detail = "Служба Apple — не трогать." }
            else if missing { safety = .safe; detail = "Программа уже удалена (\(tildePath(program)) не найден) — файл автозапуска остался зря." }
            var badge = ""
            if previous != nil && !prev.contains(p) { badge = "новый" }
            if missing { badge = badge.isEmpty ? "программы нет" : badge + " · программы нет" }
            var shown = program.isEmpty ? label : tildePath(program)
            if ["sh", "bash", "zsh", "/bin/sh", "/bin/bash", "/bin/zsh", "/usr/bin/python3"].contains(program) || program.hasSuffix("/python3") {
                let cmd = args.dropFirst().filter { $0 != "-c" && $0 != "-l" }.joined(separator: " ")
                shown = (program as NSString).lastPathComponent + " " + String(tildePath(cmd).prefix(140))
            }
            let sub = (owner.isEmpty ? "" : "\(owner) · ") + shown
            var paths = [p]
            // защищенное по имени файла или по программе, которую он запускает
            if let why = protectionReason(p) ?? ([label, program] + args).lazy.compactMap({ launchProtection($0) }).first {
                safety = .never; detail = why; paths = []
            } else if isProtected(p) {
                safety = .never; detail = "В запретном списке, не трогать."; paths = []
            }
            out.append(CleanItem(id: p, title: label, subtitle: sub, detail: detail, paths: paths,
                                 size: dirSize(p).bytes, safety: safety, group: group, badge: badge,
                                 date: modDate(p), dateLabel: "добавлен", needsAdmin: !p.hasPrefix(HOME)))
        }
    }
    return out
}

// MARK: - Большие и старые

func mdfind(_ query: String, onlyIn: String) -> [String] {
    let pr = Process()
    pr.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
    pr.arguments = ["-onlyin", onlyIn, query]
    let pipe = Pipe(); pr.standardOutput = pipe; pr.standardError = FileHandle.nullDevice
    do { try pr.run() } catch { return [] }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    pr.waitUntilExit()
    return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
}

func scanLarge(claimed: Set<String>) -> [CleanItem] {
    var out: [CleanItem] = []
    let found = mdfind("kMDItemFSSize > 104857600", onlyIn: HOME)
    let yearAgo = Date().addingTimeInterval(-365 * 86400)
    var candidates: [String] = []
    for p in found {
        if p.hasPrefix(H("Library/")) || p.hasPrefix(H(".Trash")) || p.contains(".app/") || p.hasSuffix(".app") { continue }
        if claimed.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) { continue }
        if isProtected(p) { continue }
        // не берем вложенные в уже найденный пакет
        candidates.append(p)
    }
    let sz = sizes(of: candidates)
    for p in candidates {
        let r = sz[p]!
        let mod = modDate(p)
        let used = lastUsedDate(p)
        let last = [mod, used].compactMap { $0 }.max()
        var group = ""
        if r.bytes >= 500 * 1024 * 1024 { group = "Большие (от 500 МБ)" }
        else if let l = last, l < yearAgo { group = "Старые (от 100 МБ, больше года не открывались)" }
        else { continue }
        let ext = (p as NSString).pathExtension.lowercased()
        out.append(CleanItem(id: p, title: (p as NSString).lastPathComponent, subtitle: tildePath((p as NSString).deletingLastPathComponent),
                             detail: "Ваш файл — решите сами. " + (["mov", "mp4", "mkv", "avi"].contains(ext) ? "Видео можно перенести на внешний диск." : ""),
                             paths: [p], size: r.bytes, denied: r.denied, safety: .check, group: group,
                             date: last, dateLabel: used != nil ? "открывали" : "изменено"))
    }
    // Резервные копии iPhone
    let backups = H("Library/Application Support/MobileSync/Backup")
    if exists(backups) {
        let list = children(backups)
        if list.isEmpty && !FileManager.default.isReadableFile(atPath: backups) {
            out.append(CleanItem(id: backups, title: "Резервные копии iPhone/iPad", subtitle: "Нет доступа — macOS закрывает эту папку",
                                 detail: "Посмотреть и удалить: Finder → ваш iPhone → «Управлять резервными копиями».",
                                 paths: [], size: 0, denied: true, safety: .never, group: "Резервные копии iPhone"))
        }
        for b in list {
            let r = dirSize(b)
            out.append(CleanItem(id: b, title: "Резервная копия устройства", subtitle: (b as NSString).lastPathComponent,
                                 detail: "Удалите, если копия старая или есть в iCloud. Надежнее через Finder → устройство → «Управлять резервными копиями».",
                                 paths: [b], size: r.bytes, denied: r.denied, safety: .check, group: "Резервные копии iPhone",
                                 date: modDate(b), dateLabel: "создана"))
        }
    }
    // Старые сборки Telegram (appstore/stable/beta), которые нынешняя версия не читает
    out += scanTelegramLeftovers()
    out += scanForgottenAppData().filter { !$0.paths.contains(where: isProtected) }   // забытые модели ИИ, обновления, профили
    // Контейнер AmorphousDiskMark (там прятались 67 ГБ)
    let adm = H("Library/Containers/com.katsurashareware.AmorphousDiskMark")
    if exists(adm), case let r = dirSize(adm), !r.denied, r.bytes >= 1_000_000_000 {
        out.append(CleanItem(id: adm, title: "AmorphousDiskMark — контейнер", subtitle: tildePath(adm),
                             detail: "Тест скорости диска оставил тут большой файл. Если тест закончен — удаляйте.",
                             paths: [adm], size: r.bytes, denied: r.denied, safety: .check, group: "Тесты диска"))
    }
    return out
}
