import Foundation
import Darwin

let HOME = FileManager.default.homeDirectoryForCurrentUser.path
func H(_ p: String) -> String { (HOME as NSString).appendingPathComponent(p) }

// MARK: - Запретный список (не показывать к удалению и проверять в момент удаления)

let NEVER_TOUCH: [String] = [
    // Криптокошельки: ключи, потеря необратима
    H("Library/Ethereum"), H("Library/Application Support/Bitcoin"), H(".electrum"),
    H("Library/Application Support/Exodus"), H("Library/Application Support/Ledger Live"),
    // CryptoPro (электронная подпись)
    "/Library/Application Support/CryptoPro",
    "/opt/cprocsp", "/etc/opt/cprocsp", "/var/opt/cprocsp",
    H("Library/Containers/ru.cryptopro"),
    // Виртуальные машины Claude (скачиваются заново долго)
    H("Library/Application Support/Claude/vm_bundles"),
    H("Library/Application Support/AgentHarness/vm"),
    // Poetry держит тут живые окружения проектов
    H("Library/Caches/pypoetry/virtualenvs"),
] + KEY_DIRS.map { $0.0 } + userNeverTouch()
let NEVER_TOUCH_SUBSTR = ["cryptopro", "cprocsp", "ethereum", "keystore", "electrum", "wallet"]

/// Свои пути, которые нельзя трогать: по одному в строке, можно с «~/», строки с «#» — комментарии.
/// ~/Library/Application Support/Mac Cleaner/never-touch.txt
func userNeverTouch() -> [String] {
    let f = H("Library/Application Support/Mac Cleaner/never-touch.txt")
    guard let text = try? String(contentsOfFile: f, encoding: .utf8) else { return [] }
    return text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        .map { $0.hasPrefix("~/") ? H(String($0.dropFirst(2))) : $0 }
}

func realPath(_ p: String) -> String {
    var buf = [CChar](repeating: 0, count: Int(PATH_MAX))
    if realpath(p, &buf) != nil { return String(cString: buf) }
    return (p as NSString).standardizingPath
}

/// true: путь нельзя удалять (запретный список или защищенная программа, см. Protection.swift).
func isProtected(_ path: String) -> Bool {
    isNeverTouch(path) || protectionReason(path) != nil
}

/// true — путь сам запретный, лежит внутри запретного или содержит запретное внутри себя.
func isNeverTouch(_ path: String) -> Bool {
    let candidates = Set([path, realPath(path), (path as NSString).standardizingPath])
    for p in candidates {
        if TEMP_ROOTS.contains(p) { return true }
        for n0 in NEVER_TOUCH {
            for n in Set([n0, realPath(n0)]) {
                if p == n || p.hasPrefix(n + "/") || n.hasPrefix(p + "/") { return true }
            }
        }
        let low = p.lowercased()
        if NEVER_TOUCH_SUBSTR.contains(where: { low.contains($0) }) { return true }
    }
    if path == "/" || path == HOME || path == H("Library") { return true }
    return false
}

// MARK: - Размеры

/// Как в v1 и du: 1 ГБ = 1024³ байт.
func human(_ n: Int64?) -> String {
    guard let n0 = n else { return "—" }
    let neg = n0 < 0
    var v = Double(abs(n0))
    let units = ["Б", "КБ", "МБ", "ГБ", "ТБ"]
    var i = 0
    while v >= 999.95 && i < units.count - 1 { v /= 1024; i += 1 }
    var s = i <= 1 ? String(format: "%.0f %@", v, units[i]) : String(format: "%.1f %@", v, units[i])
    s = s.replacingOccurrences(of: ".", with: ",")
    return (neg ? "−" : "") + s
}

func humanDelta(_ d: Int64?) -> String {
    guard let d = d else { return "новое" }
    if abs(d) < 1024 * 1024 { return "без изменений" }
    return (d > 0 ? "+" : "") + human(d)
}

struct SizeResult { var bytes: Int64; var denied: Bool }

/// Размер файла/папки по занятым блокам (как du). Внутрь symlink не заходит.
/// Папки Data чужих контейнеров не открываем (TCC может спросить разрешение).
func dirSize(_ path: String) -> SizeResult {
    let fm = FileManager.default
    var isDir: ObjCBool = false
    guard fm.fileExists(atPath: path, isDirectory: &isDir) else {
        // битая ссылка или нет доступа к родителю
        return SizeResult(bytes: 0, denied: !fm.fileExists(atPath: (path as NSString).deletingLastPathComponent))
    }
    let url = URL(fileURLWithPath: path)
    let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isDirectoryKey, .isSymbolicLinkKey]
    if !isDir.boolValue {
        let v = try? url.resourceValues(forKeys: Set(keys))
        return SizeResult(bytes: Int64(v?.totalFileAllocatedSize ?? 0), denied: false)
    }
    var total: Int64 = 0
    var denied = false
    if !fm.isReadableFile(atPath: path) { return SizeResult(bytes: 0, denied: true) }
    guard let en = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in
        denied = true; return true
    }) else { return SizeResult(bytes: 0, denied: true) }
    let containersRoot = H("Library/Containers") + "/"
    let groupRoot = H("Library/Group Containers") + "/"
    for case let u as URL in en {
        let p = u.path
        if (p.hasPrefix(containersRoot) || p.hasPrefix(groupRoot)) {
            // не заходим внутрь закрытых macOS частей контейнеров
            if !canList(p) { en.skipDescendants(); denied = true; continue }
        }
        guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
        if v.isDirectory == true && v.isSymbolicLink != true {
            continue
        }
        total += Int64(v.totalFileAllocatedSize ?? 0)
    }
    return SizeResult(bytes: total, denied: denied)
}

/// Параллельно считает размеры нескольких путей.
func sizes(of paths: [String]) -> [String: SizeResult] {
    var out = [String: SizeResult]()
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: paths.count) { i in
        let r = dirSize(paths[i])
        lock.lock(); out[paths[i]] = r; lock.unlock()
    }
    return out
}

func children(_ dir: String) -> [String] {
    guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return [] }
    return names.filter { $0 != ".DS_Store" && $0 != ".localized" }.sorted().map { (dir as NSString).appendingPathComponent($0) }
}

/// Можно ли прочитать содержимое папки (TCC закрывает чужие контейнеры, хотя access() говорит «можно»).
func canList(_ p: String) -> Bool {
    var d: ObjCBool = false
    guard FileManager.default.fileExists(atPath: p, isDirectory: &d) else { return false }
    if !d.boolValue { return true }
    guard let dir = opendir(p) else { return false }
    closedir(dir); return true
}

func exists(_ p: String) -> Bool { FileManager.default.fileExists(atPath: p) }

func isDirectory(_ p: String) -> Bool {
    var d: ObjCBool = false
    return FileManager.default.fileExists(atPath: p, isDirectory: &d) && d.boolValue
}

func modDate(_ p: String) -> Date? {
    (try? FileManager.default.attributesOfItem(atPath: p))?[.modificationDate] as? Date
}

func ownerIsRoot(_ p: String) -> Bool {
    ((try? FileManager.default.attributesOfItem(atPath: p))?[.ownerAccountID] as? NSNumber)?.intValue == 0
}

/// Свободное место как в df (`f_bavail * f_frsize`).
func freeSpace(_ volume: String = "/System/Volumes/Data") -> (free: Int64, total: Int64) {
    var s = statfs()
    guard statfs(volume, &s) == 0 else { return (0, 0) }
    let bs = Int64(s.f_bsize)
    return (Int64(s.f_bavail) * bs, Int64(s.f_blocks) * bs)
}

func tildePath(_ p: String) -> String {
    p.hasPrefix(HOME + "/") ? "~" + p.dropFirst(HOME.count) : p
}

let ruDate: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "ru_RU")
    f.dateFormat = "d MMM yyyy"
    return f
}()

let ruDateTime: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "ru_RU")
    f.dateFormat = "d MMM yyyy, HH:mm"
    return f
}()

func ageText(_ d: Date?) -> String {
    guard let d = d else { return "неизвестно" }
    let days = Int(Date().timeIntervalSince(d) / 86400)
    if days < 1 { return "сегодня" }
    if days < 2 { return "вчера" }
    if days < 60 { return "\(days) дн. назад" }
    if days < 730 { return "\(days / 30) мес. назад" }
    return "\(days / 365) г. назад"
}
