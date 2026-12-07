import Foundation

/// Запись истории запусков. Хранится отдельно от v1: ~/Library/Application Support/Mac Cleaner/history.json
struct HistoryRun: Codable {
    var time: Date
    var free: Int64
    var mysqlLog: Int64?
    var sbis: Int64?
    var launch: [String]          // полные пути plist-файлов автозапуска
    var sections: [String: Int64] // размеры по разделам
    var source: String            // "v2", "v1-import", "selftest"
}

enum History {
    static let dir = H("Library/Application Support/Mac Cleaner")
    static let file = (dir as NSString).appendingPathComponent("history.json")
    static let v1File = (dir as NSString).appendingPathComponent("history-v1.json")  // история старой версии-скрипта, если есть

    static func load() -> [HistoryRun] {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        if let data = FileManager.default.contents(atPath: file),
           let runs = try? dec.decode([HistoryRun].self, from: data), !runs.isEmpty {
            return runs
        }
        // Первый запуск v2: точка отсчёта — последняя запись v1 (mac_cleaner.py).
        if let r = importV1() { return [r] }
        return []
    }

    /// Последний «настоящий» запуск (selftest не считается точкой отсчёта).
    static func previous(_ runs: [HistoryRun]) -> HistoryRun? {
        runs.last(where: { $0.source != "selftest" })
    }

    static func append(_ run: HistoryRun) {
        var runs = load()
        runs.append(run)
        if runs.count > 200 { runs.removeFirst(runs.count - 200) }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(runs) { try? data.write(to: URL(fileURLWithPath: file), options: .atomic) }
    }

    static func importV1() -> HistoryRun? {
        guard let data = FileManager.default.contents(atPath: v1File),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let runs = obj["runs"] as? [[String: Any]], let r = runs.last else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        let time = f.date(from: r["time"] as? String ?? "") ?? Date(timeIntervalSince1970: 0)
        let sizes = r["sizes"] as? [String: Any] ?? [:]
        var launch: [String] = []
        if let l = r["launch"] as? [String: [String]] {
            for (dir, names) in l { launch += names.map { (dir as NSString).appendingPathComponent($0) } }
        }
        return HistoryRun(time: time, free: (r["free"] as? NSNumber)?.int64Value ?? 0,
                          mysqlLog: (sizes["mysql_log"] as? NSNumber)?.int64Value,
                          sbis: (sizes["sbis"] as? NSNumber)?.int64Value,
                          launch: launch, sections: [:], source: "v1-import")
    }
}
