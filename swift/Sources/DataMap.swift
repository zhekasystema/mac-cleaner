import Foundation

/// Карта больших папок в данных программ: размер и дата самого свежего файла внутри.
/// Нужна, чтобы найти «забытые» куски (старые сборки, аккаунты, кэши), которые
/// нынешняя версия программы уже не трогает. Пишется локально в
/// ~/Library/Application Support/Mac Cleaner/data-map.json, никуда не отправляется.
func writeDataMap() {
    let roots = ["Library/Containers", "Library/Group Containers", "Library/Application Support"].map { H($0) }
    let minEntry: Int64 = 300 * 1024 * 1024
    let minChild: Int64 = 100 * 1024 * 1024
    let iso = ISO8601DateFormatter()
    var out: [[String: Any]] = []
    let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .contentModificationDateKey, .isRegularFileKey]
    for root in roots {
        for entry in children(root) where isDirectory(entry) && canList(entry) {
            var agg: [String: (Int64, Date)] = [:]   // относительный путь (1–2 уровня) → размер, свежайшая дата
            var total: Int64 = 0
            var newest = Date.distantPast
            let base = URL(fileURLWithPath: entry)
            guard let en = FileManager.default.enumerator(at: base, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else { continue }
            let baseCount = base.standardizedFileURL.pathComponents.count
            for case let u as URL in en {
                guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
                let sz = Int64(v.totalFileAllocatedSize ?? 0)
                let d = v.contentModificationDate ?? .distantPast
                total += sz; if d > newest { newest = d }
                let comps = Array(u.standardizedFileURL.pathComponents.dropFirst(baseCount))
                for depth in 1...2 where comps.count > depth {
                    let k = comps.prefix(depth).joined(separator: "/")
                    let cur = agg[k] ?? (0, .distantPast)
                    agg[k] = (cur.0 + sz, max(cur.1, d))
                }
            }
            guard total >= minEntry else { continue }
            let kids = agg.filter { $0.value.0 >= minChild }.sorted { $0.value.0 > $1.value.0 }.prefix(25).map {
                ["path": $0.key, "bytes": $0.value.0, "newest": iso.string(from: $0.value.1)] as [String: Any]
            }
            out.append(["entry": tildePath(entry), "bytes": total, "newest": iso.string(from: newest), "children": Array(kids)])
        }
    }
    out.sort { ($0["bytes"] as? Int64 ?? 0) > ($1["bytes"] as? Int64 ?? 0) }
    let dir = H("Library/Application Support/Mac Cleaner")
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let report: [String: Any] = ["written": iso.string(from: Date()), "entries": out]
    if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: URL(fileURLWithPath: (dir as NSString).appendingPathComponent("data-map.json")))
    }
}
