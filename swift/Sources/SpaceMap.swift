import Foundation
import Darwin

// MARK: - Куда ушло место: обход тома Data по занятым блокам. Только просмотр, ничего не удаляется.

struct SpaceNode: Identifiable {
    var id: String { path }
    var path: String
    var title: String
    var size: Int64
    var denied = false
    var isDir = true
    var children: [SpaceNode] = []
}

struct VolumeUse { var name: String; var bytes: Int64 }

/// Сверка: занято на диске = найденные папки + другие тома контейнера APFS + не видно программе.
struct SpaceBalance {
    var used: Int64 = 0              // занято в контейнере APFS
    var folders: Int64 = 0           // найдено обходом
    var volumes: [VolumeUse] = []    // другие тома того же контейнера
    var snapshots: Int? = nil        // локальные снимки Time Machine
    var purgeable: Int64 = 0         // macOS освободит сама
    var otherVolumes: Int64 { volumes.reduce(0) { $0 + $1.bytes } }
    var unseen: Int64 { max(used - folders - otherVolumes, 0) }
    var overcount: Int64 { max(folders + otherVolumes - used, 0) }   // клоны APFS посчитаны несколько раз
}

struct SpaceSnapshot: Codable {
    var time: Date
    var used: Int64
    var free: Int64
    var nodes: [String: Int64]
}

struct SpaceGrowth: Identifiable {
    var id: String { path }
    var path: String
    var growth: Int64
    var size: Int64
    var isNew: Bool                  // в прошлый раз была меньше порога: рост указан не меньше чем
}

struct SpaceMap {
    var time = Date()
    var roots: [SpaceNode] = []
    var balance = SpaceBalance()
    var seconds: Double = 0
    var previousTime: Date? = nil
    var growth: [SpaceGrowth] = []
}

let SPACE_MIN_NODE: Int64 = 200 * 1024 * 1024
private let SPACE_MAX_DEPTH = 5

/// Учет жестких ссылок: один файл считается один раз на весь обход.
private final class Seen {
    private var set = Set<UInt64>()
    private let lock = NSLock()
    func first(_ ino: UInt64) -> Bool { lock.lock(); defer { lock.unlock() }; return set.insert(ino).inserted }
}

private let SF_DATALESS_FLAG: UInt32 = 0x40000000   // файл или папка только в облаке: не открываем, чтобы не скачивать

/// Обходит один путь. depth: уровень этого пути от корня обхода. Symlink и другие тома не открываются.
private func walk(_ start: String, depth: Int, device: dev_t, seen: Seen) -> SpaceNode {
    struct Frame { var size: Int64 = 0; var denied = false; var children: [SpaceNode] = [] }
    var stack: [Frame] = [Frame()]
    var result = SpaceNode(path: start, title: (start as NSString).lastPathComponent, size: 0)
    guard let cs = strdup(start) else { return result }
    defer { free(cs) }
    var argv: [UnsafeMutablePointer<CChar>?] = [cs, nil]
    guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR, nil) else { result.denied = true; return result }
    defer { fts_close(fts) }
    while let e = fts_read(fts) {
        let info = Int32(e.pointee.fts_info)
        let level = depth + Int(e.pointee.fts_level)
        let st = e.pointee.fts_statp
        switch info {
        case FTS_D:
            var f = Frame()
            if let st = st {
                if st.pointee.st_dev != device || st.pointee.st_flags & SF_DATALESS_FLAG != 0 {
                    fts_set(fts, e, FTS_SKIP)          // FTS_DP все равно придет
                } else {
                    f.size = Int64(st.pointee.st_blocks) * 512
                }
            }
            stack.append(f)
        case FTS_DP, FTS_DNR:
            var f = stack.count > 1 ? stack.removeLast() : Frame()
            if info == FTS_DNR { f.denied = true }
            let keep = level <= SPACE_MAX_DEPTH && f.size >= SPACE_MIN_NODE
            stack[stack.count - 1].size += f.size
            stack[stack.count - 1].denied = stack[stack.count - 1].denied || f.denied
            if keep || e.pointee.fts_level == 0 {
                let p = String(cString: e.pointee.fts_path)
                let node = SpaceNode(path: p, title: (p as NSString).lastPathComponent, size: f.size, denied: f.denied,
                                     children: f.children.sorted { $0.size > $1.size })
                if e.pointee.fts_level == 0 { result = node } else { stack[stack.count - 1].children.append(node) }
            }
        case FTS_ERR, FTS_NS:
            stack[stack.count - 1].denied = true
            if e.pointee.fts_level == 0 { result.denied = true }
        default:
            guard let st = st, st.pointee.st_dev == device else { continue }
            if st.pointee.st_nlink > 1 && !seen.first(UInt64(st.pointee.st_ino)) { continue }
            let size = Int64(st.pointee.st_blocks) * 512
            stack[stack.count - 1].size += size
            if e.pointee.fts_level == 0 {
                result.size = size; result.isDir = false
            } else if level <= SPACE_MAX_DEPTH && size >= SPACE_MIN_NODE {
                let p = String(cString: e.pointee.fts_path)
                stack[stack.count - 1].children.append(SpaceNode(path: p, title: (p as NSString).lastPathComponent, size: size, isDir: false))
            }
        }
    }
    return result
}

/// Все прямые дети, включая скрытые.
private func allEntries(_ dir: String) -> (paths: [String], denied: Bool) {
    guard let n = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return ([], exists(dir)) }
    return (n.sorted().map { (dir as NSString).appendingPathComponent($0) }, false)
}

func walkSpace(progress: @escaping @Sendable (Int, Int) -> Void) -> [SpaceNode] {
    var dst = stat()
    guard stat("/System/Volumes/Data", &dst) == 0 else { return [] }
    let device = dst.st_dev
    let roots: [(String, String)] = [
        (HOME, "Домашняя папка (без Library)"), (H("Library"), "~/Library"), ("/Applications", "/Applications"),
        ("/Library", "/Library (общая)"), ("/private/var", "/private/var (служебные данные)"), ("/opt", "/opt"),
        ("/usr/local", "/usr/local"), ("/Users/Shared", "/Users/Shared"), ("/private/tmp", "/private/tmp (временные файлы)"),
        ("/System/Volumes/Data/System", "Ресурсы macOS на томе данных (модели ИИ, словари)"),
    ]
    struct Unit { let root: Int; let path: String }
    var units: [Unit] = []
    var nodes: [SpaceNode] = []
    for (i, r) in roots.enumerated() {
        let e = allEntries(r.0)
        nodes.append(SpaceNode(path: r.0, title: r.1, size: 0, denied: e.denied))
        for p in e.paths where !(r.0 == HOME && p == H("Library")) { units.append(Unit(root: i, path: p)) }
    }
    let seen = Seen()
    let lock = NSLock()
    var done = 0
    var results = [SpaceNode?](repeating: nil, count: units.count)
    DispatchQueue.concurrentPerform(iterations: units.count) { i in
        let n = walk(units[i].path, depth: 1, device: device, seen: seen)
        lock.lock(); results[i] = n; done += 1; let d = done; lock.unlock()
        progress(d, units.count)
    }
    for (i, u) in units.enumerated() {
        guard let n = results[i] else { continue }
        nodes[u.root].size += n.size
        nodes[u.root].denied = nodes[u.root].denied || n.denied
        if n.size >= SPACE_MIN_NODE { nodes[u.root].children.append(n) }
    }
    for i in nodes.indices { nodes[i].children.sort { $0.size > $1.size } }
    return nodes.filter { $0.size > 0 }.sorted { $0.size > $1.size }
}

// MARK: - Сверка

/// Занято на томе (getattrlist, ATTR_VOL_SPACEUSED).
func volumeSpaceUsed(_ mount: String) -> Int64? {
    var list = attrlist()
    list.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
    list.volattr = attrgroup_t(ATTR_VOL_INFO) | attrgroup_t(ATTR_VOL_SPACEUSED)
    var buf = [UInt8](repeating: 0, count: 16)          // uint32 длина + off_t
    let rc = buf.withUnsafeMutableBytes { getattrlist(mount, &list, $0.baseAddress, $0.count, 0) }
    guard rc == 0 else { return nil }
    return buf.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: Int64.self) }
}

private func mounts() -> [(dev: String, path: String)] {
    var p: UnsafeMutablePointer<statfs>? = nil
    let n = getmntinfo(&p, MNT_NOWAIT)
    guard n > 0, let list = p else { return [] }
    return (0..<Int(n)).map { i in
        var s = list[i]
        let dev = withUnsafeBytes(of: &s.f_mntfromname) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        let path = withUnsafeBytes(of: &s.f_mntonname) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        return (dev, path)
    }
}

/// «/dev/disk3s1s1» → «/dev/disk3»
private func container(_ dev: String) -> String {
    guard let r = dev.range(of: "disk[0-9]+", options: .regularExpression) else { return dev }
    return String(dev[..<r.upperBound])
}

private func otherVolumes() -> [VolumeUse] {
    let all = mounts()
    guard let data = all.first(where: { $0.path == "/System/Volumes/Data" }) else { return [] }
    let names = ["/": "macOS (системный том)", "/System/Volumes/Preboot": "Preboot (загрузка)",
                 "/System/Volumes/VM": "VM (файл подкачки)", "/System/Volumes/Update": "Update (обновления macOS)"]
    var seenDev = Set<String>()
    return all.filter { container($0.dev) == container(data.dev) && $0.path != data.path }.compactMap { m in
        guard seenDev.insert(m.dev).inserted, let b = volumeSpaceUsed(m.path), b > 0 else { return nil }
        return VolumeUse(name: names[m.path] ?? m.path, bytes: b)
    }.sorted { $0.bytes > $1.bytes }
}

private func localSnapshotCount() -> Int? {
    let pr = Process()
    pr.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
    pr.arguments = ["listlocalsnapshots", "/"]
    let pipe = Pipe(); pr.standardOutput = pipe; pr.standardError = FileHandle.nullDevice
    do { try pr.run() } catch { return nil }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    pr.waitUntilExit()
    guard pr.terminationStatus == 0 else { return nil }
    return String(decoding: data, as: UTF8.self).split(separator: "\n").filter { $0.hasPrefix("com.apple.") }.count
}

func spaceBalance(folders: Int64) -> SpaceBalance {
    let fs = freeSpace()
    var b = SpaceBalance(used: max(fs.total - fs.free, 0), folders: folders, volumes: otherVolumes(), snapshots: localSnapshotCount())
    let v = try? URL(fileURLWithPath: HOME).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
    if let important = v?.volumeAvailableCapacityForImportantUsage { b.purgeable = max(important - fs.free, 0) }
    return b
}

// MARK: - Снимки и «что выросло»

enum SpaceHistory {
    static let file = (History.dir as NSString).appendingPathComponent("space-map.json")

    static func load() -> [SpaceSnapshot] {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        guard let d = FileManager.default.contents(atPath: file),
              let s = try? dec.decode([SpaceSnapshot].self, from: d) else { return [] }
        return s
    }

    static func append(_ snap: SpaceSnapshot) {
        var all = load()
        all.append(snap)
        if all.count > 12 { all.removeFirst(all.count - 12) }
        try? FileManager.default.createDirectory(atPath: History.dir, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = [.sortedKeys]
        if let d = try? enc.encode(all) { try? d.write(to: URL(fileURLWithPath: file), options: .atomic) }
    }
}

func flatten(_ nodes: [SpaceNode]) -> [SpaceNode] { nodes.flatMap { [$0] + flatten($0.children) } }

/// Рост от 200 МБ. Показываются самые глубокие узлы; если они объясняют меньше половины роста родителя,
/// показывается родитель (место набралось мелкими файлами). Родитель и ребенок вместе не попадают.
func spaceGrowth(_ roots: [SpaceNode], previous: [String: Int64]) -> [SpaceGrowth] {
    func visit(_ n: SpaceNode, isRoot: Bool) -> [SpaceGrowth] {
        let below = n.children.flatMap { visit($0, isRoot: false) }
        let old = previous[n.path]
        // корни обхода сохраняются всегда; папки нет в прошлом снимке: была меньше порога или появилась
        let g = n.size - (old ?? (isRoot ? n.size : SPACE_MIN_NODE))
        guard g >= SPACE_MIN_NODE else { return below }
        if below.reduce(Int64(0), { $0 + $1.growth }) * 2 >= g { return below }
        return [SpaceGrowth(path: n.path, growth: g, size: n.size, isNew: old == nil)]
    }
    return roots.flatMap { visit($0, isRoot: true) }.sorted { $0.growth > $1.growth }
}

/// Полная проверка. save == false (самопроверка): снимок не пишется и ни с чем не сравнивается.
func buildSpaceMap(save: Bool, progress: @escaping @Sendable (Int, Int) -> Void) -> SpaceMap {
    let t0 = Date()
    var m = SpaceMap()
    m.roots = walkSpace(progress: progress)
    m.balance = spaceBalance(folders: m.roots.reduce(0) { $0 + $1.size })
    m.seconds = Date().timeIntervalSince(t0)
    guard save else { return m }
    if let prev = SpaceHistory.load().last {
        m.previousTime = prev.time
        m.growth = spaceGrowth(m.roots, previous: prev.nodes)
    }
    var nodes: [String: Int64] = [:]
    for n in flatten(m.roots) { nodes[n.path] = n.size }
    SpaceHistory.append(SpaceSnapshot(time: m.time, used: m.balance.used, free: freeSpace().free, nodes: nodes))
    return m
}
