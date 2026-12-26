import Foundation
import AppKit

/// Папки Library, где программы оставляют данные (по мотивам Pearcleaner, строгий режим).
let USER_LIB_DIRS = ["Application Support", "Application Scripts", "Caches", "Containers", "Group Containers",
                     "Preferences", "Saved Application State", "HTTPStorages", "WebKit", "Logs", "LaunchAgents", "Cookies"]
let SYSTEM_LIB_DIRS = ["/Library/Application Support", "/Library/Caches", "/Library/LaunchAgents", "/Library/LaunchDaemons",
                       "/Library/PrivilegedHelperTools", "/Library/Preferences", "/Library/Logs"]
/// Где остатки удаленных программ считаем «безопасно»: только кэши и логи.
/// В настройках, cookies и состоянии окон бывают серверы, ключи и входы на сайты.
let REMNANT_SAFE_DIRS: Set<String> = ["Caches", "Logs"]
/// Слова из bundle id, по которым программу не опознать.
let GENERIC_ID_WORDS: Set<String> = ["desktop", "helper", "player", "client", "launcher", "app", "mac", "macos", "osx", "agent",
                                     "updater", "installer", "service", "browser", "editor", "viewer", "global", "shipit"]

struct LibEntry { let path: String; let dir: String; let key: String; let isSystem: Bool }

func entryKey(_ name: String, dir: String) -> String {
    var n = name.lowercased()
    for suf in [".plist", ".savedstate", ".binarycookies", ".helper"] where n.hasSuffix(suf) { n = String(n.dropLast(suf.count)) }
    if n.hasPrefix("group.") { n = String(n.dropFirst(6)) }
    // префикс Team ID разработчика: «6n38vws5bx.ru.keepcoder.telegram» → «ru.keepcoder.telegram»
    let parts = n.split(separator: ".", omittingEmptySubsequences: false)
    if parts.count >= 3, parts[0].count == 10, parts[0].allSatisfy({ $0.isLetter || $0.isNumber }), parts[0].contains(where: { $0.isNumber }) {
        n = parts.dropFirst().joined(separator: ".")
        if n.hasPrefix("group.") { n = String(n.dropFirst(6)) }
    }
    return n
}

func libraryEntries() -> [LibEntry] {
    var out: [LibEntry] = []
    for d in USER_LIB_DIRS {
        for p in children(H("Library/" + d)) {
            out.append(LibEntry(path: p, dir: d, key: entryKey((p as NSString).lastPathComponent, dir: d), isSystem: false))
        }
    }
    for d in SYSTEM_LIB_DIRS {
        for p in children(d) {
            out.append(LibEntry(path: p, dir: d, key: entryKey((p as NSString).lastPathComponent, dir: d), isSystem: true))
        }
    }
    return out
}

func findApps() -> [String] {
    var out: [String] = []
    func scan(_ dir: String, depth: Int) {
        for p in children(dir) {
            if p.hasSuffix(".app") { out.append(p) }
            else if depth > 0 && isDirectory(p) && !p.hasSuffix(".bundle") && !p.hasSuffix(".framework") { scan(p, depth: depth - 1) }
        }
    }
    scan("/Applications", depth: 2)
    scan(H("Applications"), depth: 1)
    return out
}

struct AppScanResult { var apps: [AppInfo]; var appItems: [CleanItem]; var remnants: [CleanItem]; var remnantPaths: Set<String> }

func scanApps(claimed: Set<String>, progress: (String) -> Void) -> AppScanResult {
    let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
    progress("Программы: читаю список…")
    var apps: [AppInfo] = []
    for p in findApps() {
        let plistPath = p + "/Contents/Info.plist"
        guard let d = FileManager.default.contents(atPath: plistPath),
              let pl = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] else { continue }
        let bid = pl["CFBundleIdentifier"] as? String ?? ""
        let exe = pl["CFBundleExecutable"] as? String ?? ""
        let name = FileManager.default.displayName(atPath: p).replacingOccurrences(of: ".app", with: "")
        // системные программы Apple и все из запретного списка (CryptoPro, Ethereum) — «не трогать»
        let isApple = (bid.hasPrefix("com.apple.") && !exists(p + "/Contents/_MASReceipt")) || isProtected(p)
        apps.append(AppInfo(path: p, name: name, bundleID: bid, version: pl["CFBundleShortVersionString"] as? String ?? "",
                            arch: exe.isEmpty ? "—" : machOArch(p + "/Contents/MacOS/" + exe),
                            lastUsed: lastUsedDate(p), appSize: 0, dataSize: 0, dataDenied: false, dataPaths: [],
                            isAppleSystem: isApple, running: running.contains(bid.lowercased()), teamID: nil))
    }
    progress("Программы: ищу их данные в Library…")
    let entries = libraryEntries().filter { !claimed.contains($0.path) }
    // для каждого entry — программа с самым длинным подходящим bundle id (или точным именем)
    var assigned: [Int: [LibEntry]] = [:]
    var unmatched: [LibEntry] = []
    let bids = apps.map { $0.bundleID.lowercased() }
    let names = apps.map { norm($0.name) }
    for e in entries {
        var best = -1, bestLen = 0
        for (i, b) in bids.enumerated() where !b.isEmpty {
            if (e.key == b || e.key.hasPrefix(b + ".")) && b.count > bestLen { best = i; bestLen = b.count }
        }
        if best < 0 && !looksLikeBundleID(e.key) {
            let nk = norm(e.key)
            if nk.count >= 3, let i = names.firstIndex(of: nk) { best = i }
        }
        if best >= 0 { assigned[best, default: []].append(e) } else { unmatched.append(e) }
    }
    progress("Программы: считаю размеры (Xcode и большие программы — подольше)…")
    var allPaths = apps.map { $0.path }
    var dataMap: [Int: [String]] = [:]
    for (i, es) in assigned {
        // Системные программы Apple: их данные не предлагаем
        if apps[i].isAppleSystem { continue }
        let ps = es.flatMap { expandAroundProtected($0.path) }
        dataMap[i] = ps
        allPaths += ps
    }
    let sz = sizes(of: Array(Set(allPaths)))
    var items: [CleanItem] = []
    for i in apps.indices {
        let a = sz[apps[i].path] ?? SizeResult(bytes: 0, denied: false)
        apps[i].appSize = a.bytes
        let dps = dataMap[i] ?? []
        apps[i].dataPaths = dps
        apps[i].dataSize = dps.reduce(0) { $0 + (sz[$1]?.bytes ?? 0) }
        apps[i].dataDenied = dps.contains { sz[$0]?.denied == true }
        let app = apps[i]
        var badge: [String] = []
        if app.arch == "Intel" { badge.append("Intel") }
        if app.running { badge.append("запущена") }
        let sub = [app.version.isEmpty ? nil : "v\(app.version)", app.arch,
                   "программа \(human(app.appSize))" + (dps.isEmpty ? "" : " + данные \(human(app.dataSize))\(app.dataDenied ? " (часть закрыта macOS)" : "")")]
            .compactMap { $0 }.joined(separator: " · ")
        var detail = protectionReason(app.path) ?? (isNeverTouch(app.path) ? "В запретном списке, не трогать." : nil)
            ?? (app.isAppleSystem ? "Системная программа Apple — не трогать."
            : "В Корзину уйдут программа и ее данные (\(dps.count) шт.): настройки, кэш, контейнеры. Документы в вашей папке не трогаются.")
        if let g = appGuide(for: app.bundleID) {
            detail += "\nЧто в данных: \(g.what)\nКак почистить, не удаляя программу: \(g.how)"
        }
        let needsAdmin = ownerIsRoot(app.path) || dps.contains { !$0.hasPrefix(HOME) }
        items.append(CleanItem(id: app.path, title: app.name, subtitle: sub, detail: detail,
                               paths: app.isAppleSystem ? [] : [app.path] + dps,
                               size: app.appSize + app.dataSize, denied: app.dataDenied,
                               safety: app.isAppleSystem ? .never : .check,
                               group: isProtected(app.path) ? PROTECTED_GROUP : app.isAppleSystem ? "Системные программы Apple" : "Программы",
                               badge: badge.joined(separator: " · "), date: app.lastUsed, dateLabel: "запуск",
                               needsAdmin: needsAdmin, iconPath: app.path))
    }
    progress("Программы: ищу остатки удаленных…")
    let rem = findRemnants(unmatched, apps: apps)
    return AppScanResult(apps: apps, appItems: items, remnants: rem.0, remnantPaths: rem.1)
}

/// Остатки: папки домашней Library с bundle id, которого нет ни у одной установленной программы.
func findRemnants(_ entries: [LibEntry], apps: [AppInfo]) -> ([CleanItem], Set<String>) {
    let vendors = Set(apps.compactMap { a -> String? in
        let p = a.bundleID.lowercased().split(separator: ".")
        return p.count >= 2 ? p[0...1].joined(separator: ".") : nil
    })
    let vendorWords = Set(apps.compactMap { a -> String? in
        let p = a.bundleID.lowercased().split(separator: ".")
        return p.count >= 2 ? norm(String(p[1])) : nil
    } + apps.map { norm($0.name) })
    var groups: [String: [LibEntry]] = [:]
    var protected: [(String, String)] = []
    let appNames = Set(apps.map { norm($0.name) })
    /// Последнее содержательное слово bundle id совпало с именем установленной программы.
    func namedLikeApp(_ key: String) -> Bool {
        guard let w = key.split(separator: ".").map({ norm(String($0)) }).last(where: { !GENERIC_ID_WORDS.contains($0) }) else { return false }
        return w.count >= 5 && appNames.contains(w)
    }
    var lsCache: [String: Bool] = [:]
    func installed(_ bid: String) -> Bool {
        var parts = bid.split(separator: ".").map(String.init)
        while parts.count >= 3 {
            let b = parts.joined(separator: ".")
            if let v = lsCache[b] { if v { return true } } else {
                let v = installedAppURL(bundleID: b) != nil
                lsCache[b] = v
                if v { return true }
            }
            parts.removeLast()
        }
        return false
    }
    for e in entries where !e.isSystem && e.dir != "LaunchAgents" {   // автозапуск — в своем разделе
        if isProtected(e.path) {
            // кэши покажет раздел «Кэши»
            // пустые служебные папки расширений macOS не показываем: защита на них все равно действует
            let system = e.key.hasPrefix("com.apple.") && e.dir != "Preferences"
            if e.dir != "Caches", !system, let why = protectionReason(e.path) { protected.append((e.path, why)) }
            continue
        }
        let key = e.key
        if looksLikeBundleID(key) {
            if key.contains("apple") || key.hasPrefix("org.cups.") { continue }
            let parts = key.split(separator: ".")
            if vendors.contains(parts[0...1].joined(separator: ".")) { continue }
            if installed(key) || namedLikeApp(key) { continue }
            let g = parts.prefix(3).joined(separator: ".")
            groups[g, default: []].append(e)
        } else if e.dir == "Caches" {
            let low = key.lowercased()
            if SYSTEM_CACHE_NAMES.contains(low) || knownInfo(for: low) != nil { continue }
            let nl = norm(low)
            if nl.isEmpty || low.contains("icloud") || low.contains("apple") { continue }
            if vendorWords.contains(where: { $0.count >= 4 && (nl.hasPrefix($0) || $0.hasPrefix(nl)) }) { continue }
            if let ws = NSWorkspace.shared.fullPath(forApplication: (e.path as NSString).lastPathComponent), exists(ws) { continue }
            groups["name:" + low, default: []].append(e)
        }
    }
    let allPaths = groups.values.flatMap { $0.map { $0.path } }
    let sz = sizes(of: allPaths)
    var out: [CleanItem] = []
    for (g, es) in groups {
        let total = es.reduce(Int64(0)) { $0 + (sz[$1.path]?.bytes ?? 0) }
        let denied = es.contains { sz[$0.path]?.denied == true }
        let isName = g.hasPrefix("name:")
        let title: String
        if isName { title = (es[0].path as NSString).lastPathComponent }
        else {
            // исходный регистр из имени первой папки
            var orig = ((es[0].path as NSString).lastPathComponent as NSString).deletingPathExtension
            if orig.lowercased().hasPrefix("group.") { orig = String(orig.dropFirst(6)) }
            if let dot = orig.firstIndex(of: "."), orig.distance(from: orig.startIndex, to: dot) == 10,
               orig[..<dot].contains(where: { $0.isNumber }) {
                orig = String(orig[orig.index(after: dot)...])
                if orig.lowercased().hasPrefix("group.") { orig = String(orig.dropFirst(6)) }
            }
            let p0 = orig.split(separator: ".").map(String.init)
            let p = p0.count >= 3 ? p0 : g.split(separator: ".").map(String.init)
            title = p.count >= 3 && p[2].lowercased() != p[1].lowercased() && !["global", "mac", "app", "desktop"].contains(p[2].lowercased())
                ? "\(p[1]) \(p[2])" : p[1].capitalizedFirst
        }
        let allSafe = !isName && es.allSatisfy { REMNANT_SAFE_DIRS.contains($0.dir) }
        let where_ = Array(Set(es.map { $0.dir })).sorted().joined(separator: ", ")
        out.append(CleanItem(id: "remnant:" + g, title: title,
                             subtitle: (isName ? "Папка в Caches; такой программы не найдено" : "bundle id \(g) — программы нет") + " · " + where_,
                             detail: allSafe ? "Программа удалена, остались только кэш и логи: можно удалять."
                                             : "Программа, похоже, удалена, но тут могут быть ее данные (базы, бэкапы). Проверьте, прежде чем удалять.",
                             paths: es.map { $0.path }, size: total, denied: denied,
                             safety: allSafe ? .safe : .check, group: "Остатки удаленных программ",
                             date: es.compactMap { modDate($0.path) }.max(), dateLabel: "изменено"))
    }
    return (out + protectedItems(protected), Set(allPaths))
}
