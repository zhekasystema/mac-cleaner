import Foundation
import Darwin

// MARK: - Временные файлы: только прямые дети временной папки и папки сессий Claude

/// $TMPDIR пользователя (/private/var/folders/…/T). Саму папку не предлагаем никогда.
let USER_TEMP: String = {
    var buf = [CChar](repeating: 0, count: Int(PATH_MAX))
    let n = confstr(_CS_DARWIN_USER_TEMP_DIR, &buf, buf.count)
    return realPath(n > 0 ? String(cString: buf) : NSTemporaryDirectory())
}()

let CLAUDE_TEMP = "/private/tmp/claude-\(getuid())"

/// Корни, которые нельзя удалить целиком.
let TEMP_ROOTS: Set<String> = [USER_TEMP, "/private/tmp", CLAUDE_TEMP, CLAUDE_TEMP + "/s"]

/// Черновики сессий Claude показываем, только если их не трогали 7 дней и файлы никем не открыты.
let CLAUDE_DRAFT_DAYS = 7.0
func claudeDraftIsOld(newest: Date?, isOpen: Bool, now: Date) -> Bool {
    guard let d = newest, !isOpen else { return false }
    return now.timeIntervalSince(d) > CLAUDE_DRAFT_DAYS * 86400
}

private let TEMP_GROUP = "Временные файлы"

private struct TempEntry {
    var path: String
    var size: Int64 = 0
    var newest = Date.distantPast
    var bundleDirs: [String] = []
    var files: [String] = []          // пути относительно папки
}

private func inspect(_ path: String) -> TempEntry {
    var e = TempEntry(path: path, newest: modDate(path) ?? .distantPast)
    let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .contentModificationDateKey, .isDirectoryKey]
    if !isDirectory(path) {
        e.size = dirSize(path).bytes
        return e
    }
    guard let en = FileManager.default.enumerator(at: URL(fileURLWithPath: path), includingPropertiesForKeys: keys, options: [],
                                                  errorHandler: { _, _ in true }) else { return e }
    var bundles = Set<String>()
    for case let u as URL in en {
        guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
        if let d = v.contentModificationDate, d > e.newest { e.newest = d }
        if v.isDirectory == true { continue }
        e.size += Int64(v.totalFileAllocatedSize ?? 0)
        let rel = String(u.path.dropFirst(path.count + 1))
        e.files.append(rel)
        // bundle лежит в корне папки или в прямом ребенке (b/)
        if rel.hasSuffix(".bundle.js") && rel.split(separator: "/").count <= 2 {
            bundles.insert((rel as NSString).deletingLastPathComponent)
        }
    }
    e.bundleDirs = Array(bundles)
    return e
}

/// Что Remotion кладет в сборку.
private let BUILD_EXT: Set<String> = ["js", "map", "html", "ico", "css", "wasm", "txt", "woff", "woff2", "ttf"]

/// Первый файл, который не относится к сборке (nil: внутри только сборка).
private func foreignFile(_ e: TempEntry) -> String? {
    e.files.first { rel in
        e.bundleDirs.allSatisfy { dir in
            if dir.isEmpty {   // сборка прямо в корне: свои расширения и копия public/
                return !rel.hasPrefix("public/") && (rel.contains("/") || !BUILD_EXT.contains((rel as NSString).pathExtension.lowercased()))
            }
            return !rel.hasPrefix(dir + "/")
        }
    }
}

private func tempRow(_ id: String, _ title: String, _ list: [TempEntry], safety: Safety, detail: String, badge: String = "") -> CleanItem {
    CleanItem(id: id, title: "\(title) (\(list.count) шт.)", subtitle: "Временная папка macOS: " + USER_TEMP, detail: detail,
              paths: list.map { $0.path }.sorted(), size: list.reduce(0) { $0 + $1.size }, safety: safety, group: TEMP_GROUP,
              badge: badge, date: list.map { $0.newest }.max(), dateLabel: "изменено")
}

func scanTemp() -> [CleanItem] {
    let now = Date()
    let open = openFiles()
    func isOpen(_ p: String) -> Bool { open?.contains { $0.path == p || $0.path.hasPrefix(p + "/") } ?? false }

    let kids = children(USER_TEMP).filter { p in
        let n = (p as NSString).lastPathComponent
        // служебное macOS и программ не показываем
        return !n.hasPrefix(".") && !n.hasPrefix("com.apple.") && n != "TemporaryItems" && !looksLikeBundleID(n) && !isProtected(p)
    }
    var entries = [TempEntry?](repeating: nil, count: kids.count)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: kids.count) { i in
        let e = inspect(kids[i])
        lock.lock(); entries[i] = e; lock.unlock()
    }

    var ready: [TempEntry] = [], withData: [TempEntry] = [], fresh: [TempEntry] = [], other: [TempEntry] = []
    var example = ""
    for e in entries.compactMap({ $0 }) {
        let n = (e.path as NSString).lastPathComponent
        let assets = n.hasPrefix("remotion-v") && n.contains("-assets")
        if assets || (n.hasPrefix("tmp.") && !e.bundleDirs.isEmpty) {
            if now.timeIntervalSince(e.newest) < 24 * 3600 || isOpen(e.path) { fresh.append(e) }
            else if !assets, let f = foreignFile(e) { withData.append(e); example = f }
            else { ready.append(e) }
        } else if e.size >= 20 * 1024 * 1024 && now.timeIntervalSince(e.newest) > 3 * 86400 && !isOpen(e.path) {
            other.append(e)
        }
    }

    var out: [CleanItem] = []
    if !ready.isEmpty {
        out.append(tempRow("temp:remotion", "Временные сборки Remotion", ready, safety: open == nil ? .check : .safe,
                           detail: open == nil ? "Рендер соберет заново. Не удалось проверить, открыты ли файлы: убедитесь, что рендер не идет."
                                               : "Рендер соберет заново. Старше суток, файлы никем не открыты."))
    }
    if !withData.isEmpty {
        out.append(tempRow("temp:remotion-data", "Сборки Remotion с другими файлами внутри", withData, safety: .check,
                           detail: "Рядом со сборкой лежат другие данные (например \(example)). Проверьте, прежде чем удалять."))
    }
    if !fresh.isEmpty {
        out.append(tempRow("temp:remotion-fresh", "Свежие сборки Remotion", fresh, safety: .check,
                           detail: "Моложе суток или файлы открыты: возможно, рендер еще идет."))
    }
    for e in other {
        out.append(CleanItem(id: e.path, title: (e.path as NSString).lastPathComponent, subtitle: "Временная папка macOS",
                             detail: "Временные файлы старше 3 дней, сейчас никем не открыты. Проверьте, что внутри.",
                             paths: [e.path], size: e.size, safety: .check, group: TEMP_GROUP, date: e.newest, dateLabel: "изменено"))
    }
    let sessions = children(CLAUDE_TEMP + "/s").filter { isDirectory($0) && !isProtected($0) }
    let sz = sizes(of: sessions)
    for p in sessions {
        let r = sz[p]!
        guard r.bytes >= 100 * 1024 * 1024, claudeDraftIsOld(newest: newestFileDate(p), isOpen: isOpen(p), now: now) else { continue }
        out.append(CleanItem(id: p, title: "Черновики сессии Claude \((p as NSString).lastPathComponent)", subtitle: p,
                             detail: "Файлы не менялись больше 7 дней. Если сессия больше не нужна, черновики можно удалить.",
                             paths: [p], size: r.bytes, denied: r.denied, safety: .check, group: TEMP_GROUP,
                             date: newestFileDate(p), dateLabel: "изменено"))
    }
    return out
}
