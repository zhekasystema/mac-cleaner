import Foundation
import SwiftUI
import AppKit

@MainActor
final class Store: ObservableObject {
    @Published var section: Section = .overview
    @Published var appsTab: Int = 0                 // 0 — программы, 1 — остатки
    @Published var items: [Section: [CleanItem]] = [:]
    @Published var remnants: [CleanItem] = []
    @Published var selected: Set<String> = []
    @Published var alerts: [Alert] = []
    @Published var free: Int64 = 0
    @Published var total: Int64 = 0
    @Published var previous: HistoryRun?
    @Published var scanning = false
    @Published var progress: Double = 0
    @Published var progressText = ""
    @Published var lastScan: Date?
    @Published var lockedContainers = 0
    @Published var lastResults: [TrashOutcome] = []
    @Published var sortMode: Int = 0
    @Published var confirmOpen = false                // 0 размер, 1 дата, 2 имя

    // поиск, фильтр и раскрытые строки списка
    @Published var query = ""
    @Published var filter: Safety? = nil              // nil: все
    @Published var expanded: Set<String> = []

    // куда ушло место
    @Published var spaceMap: SpaceMap?
    @Published var spaceScanning = false
    @Published var spaceProgress = ""
    @Published var spaceExpanded: Set<String> = []

    var isSelftest = false

    func list(_ s: Section) -> [CleanItem] {
        if s == .apps { return appsTab == 0 ? (items[.apps] ?? []) : remnants }
        return items[s] ?? []
    }

    func allItems(_ s: Section) -> [CleanItem] {
        s == .apps ? (items[.apps] ?? []) + remnants : (items[s] ?? [])
    }

    func sectionTotal(_ s: Section) -> Int64 { totalSize(allItems(s)) }
    func sectionSafe(_ s: Section) -> Int64 { totalSize(allItems(s).filter { $0.safeToSelect }) }

    /// Подпись размера раздела; у автозапуска важно количество.
    func sectionValue(_ s: Section) -> String {
        s == .launch ? "\(allItems(s).count) шт." : human(sectionTotal(s))
    }

    var safeTotal: Int64 { Section.lists.reduce(0) { $0 + sectionSafe($1) } }
    var bestSection: Section? { Section.lists.filter { sectionSafe($0) > 0 }.max { sectionSafe($0) < sectionSafe($1) } }

    /// Полоса диска: занятое по разделам без двойного счета (кэши, входящие в данные программ, считаются кэшами).
    var diskSegments: [(String, Int64, Color)] {
        let used = max(total - free, 0)
        let appPaths = Set((items[.apps] ?? []).flatMap { $0.paths })
        func inApps(_ p: String) -> Bool {
            var cur = p
            while cur.count > 1 {
                if appPaths.contains(cur) { return true }
                cur = (cur as NSString).deletingLastPathComponent
            }
            return false
        }
        let overlap = (allItems(.caches) + allItems(.dev)).filter { !$0.paths.isEmpty && $0.paths.allSatisfy(inApps) }
        var left = used
        func take(_ v: Int64) -> Int64 { let x = max(min(v, left), 0); left -= x; return x }
        var out: [(String, Int64, Color)] = [
            ("Программы и их данные", take(sectionTotal(.apps) - totalSize(overlap)), .blue),
            ("Кэши", take(sectionTotal(.caches)), .orange),
            ("Разработка", take(sectionTotal(.dev)), .purple),
            ("Загрузки", take(sectionTotal(.downloads)), .teal),
        ]
        out.append(("Остальное", left, .gray))
        out.append(("Свободно", free, Color.secondary.opacity(0.2)))
        return out
    }

    /// Обход диска в фоне: не задерживает основное сканирование.
    func scanSpace() {
        guard !spaceScanning else { return }
        spaceScanning = true; spaceProgress = "Обхожу папки…"
        let save = !isSelftest
        Task.detached(priority: .utility) { [weak self] in
            let map = buildSpaceMap(save: save) { [weak self] done, total in
                guard done % 5 == 0 || done == total else { return }
                Task { @MainActor [weak self] in
                    if self?.spaceScanning == true { self?.spaceProgress = "Обхожу папки: \(done) из \(total)" }
                }
            }
            await self?.finishSpace(map)
        }
    }

    private func finishSpace(_ map: SpaceMap) {
        spaceMap = map
        if spaceExpanded.isEmpty, let first = map.roots.first { spaceExpanded = [first.path] }
        spaceScanning = false
    }

    /// Вернуть из Корзины то, что убрали последним действием.
    func undoLast() async {
        lastResults = Cleaner.restore(lastResults)
        refreshFree()
        await scan()
    }

    func selectedItems(_ s: Section) -> [CleanItem] { list(s).filter { selected.contains($0.id) && $0.selectable } }

    func scan() async {
        guard !scanning else { return }
        scanning = true; progress = 0; progressText = "Начинаю…"
        let runs = History.load()
        let prev = History.previous(runs)
        previous = prev
        let fs = freeSpace()
        free = fs.free; total = fs.total

        func step(_ p: Double, _ t: String) async { progress = p; progressText = t }

        await step(0.05, "Разработка: Xcode, npm, Gradle, ~/.cache…")
        let dev = await Task.detached { scanDev() }.value
        items[.dev] = dev
        var claimed = Set(dev.map { $0.id })

        await step(0.2, "Программы: список, архитектура, дата запуска…")
        let claimedCopy = claimed
        let appRes = await Task.detached { scanApps(claimed: claimedCopy) { _ in } }.value
        items[.apps] = appRes.appItems
        remnants = appRes.remnants

        await step(0.55, "Кэши: ~/Library/Caches…")
        let running = await Task.detached { RunningSet.current() }.value
        let c2 = claimed, rp = appRes.remnantPaths
        let names = appRes.apps.map { $0.name }
        let caches = await Task.detached { scanCaches(claimed: c2, remnantPaths: rp, running: running, appNames: names) }.value
        let appItems = appRes.appItems
        await step(0.6, "Кэши внутри программ и временные файлы…")
        let inner = await Task.detached { scanAppCaches(claimed: c2, remnantPaths: rp, appItems: appItems) }.value
        let temp = await Task.detached { scanTemp() }.value
        items[.caches] = caches + inner + temp
        claimed.formUnion(caches.map { $0.id })

        await step(0.7, "Загрузки…")
        let apps = appRes.apps
        let dls = await Task.detached { scanDownloads(apps: apps) }.value
        items[.downloads] = dls
        claimed.formUnion(dls.map { $0.id })

        await step(0.8, "Автозапуск…")
        let launch = await Task.detached { scanLaunch(previous: prev) }.value
        items[.launch] = launch

        await step(0.85, "Большие и старые файлы (Spotlight)…")
        let c3 = claimed
        let large = await Task.detached { scanLarge(claimed: c3) }.value
        items[.large] = large
        Task.detached(priority: .background) { writeDataMap() }   // карта больших папок для разбора

        await step(0.95, "Проверяю тревоги…")
        let al = await Task.detached { computeAlerts(previous: prev) }.value
        alerts = al.0
        lockedContainers = al.1

        // запущенное помечаем во всех разделах
        for k in items.keys { items[k] = items[k]?.map { markRunning($0, running) } }
        remnants = remnants.map { markRunning($0, running) }

        // по умолчанию отмечено только безопасное и не запущенное
        selected = Set(Section.lists.flatMap { allItems($0) }.filter { $0.safeToSelect }.map { $0.id })

        var secs: [String: Int64] = [:]
        for s in Section.lists { secs[s.rawValue] = sectionTotal(s) }
        let mysql = (try? FileManager.default.attributesOfItem(atPath: MYSQL_LOG))?[.size] as? Int64
        let sbis = exists(SBIS) ? dirSize(SBIS).bytes : nil
        History.append(HistoryRun(time: Date(), free: free, mysqlLog: mysql, sbis: sbis, launch: launchFiles(),
                                  sections: secs, source: isSelftest ? "selftest" : "v2"))
        lastScan = Date()
        progress = 1; progressText = "Готово"
        scanning = false
        scanSpace()
    }

    private func markRunning(_ it: CleanItem, _ running: RunningSet) -> CleanItem {
        guard it.selectable, !it.running, it.paths.contains(where: { running.has(path: $0) }) else { return it }
        var out = it
        out.badge = it.badge.isEmpty ? RUNNING_BADGE : it.badge + " · " + RUNNING_BADGE
        return out
    }

    func refreshFree() { let fs = freeSpace(); free = fs.free; total = fs.total }

    /// Перенос выбранного в Корзину. Возвращает пути, которым нужен пароль администратора.
    func trash(_ list: [CleanItem]) -> [String] {
        var sizes: [String: Int64] = [:]
        for it in list where it.paths.count == 1 { sizes[it.paths[0]] = it.size }
        let paths = list.flatMap { $0.paths }
        let r = Cleaner.moveToTrash(paths, sizes: sizes)
        lastResults = r.done
        removeDone(r.done)
        refreshFree()
        return r.needAdmin
    }

    func trashAsAdmin(_ paths: [String]) {
        let r = Cleaner.moveToTrashAsAdmin(paths)
        lastResults += r
        removeDone(r)
        refreshFree()
    }

    private func removeDone(_ done: [TrashOutcome]) {
        let gone = Set(done.filter { $0.ok }.map { $0.path })
        guard !gone.isEmpty else { return }
        func keep(_ it: CleanItem) -> Bool { !it.paths.allSatisfy { p in gone.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) } }
        for k in items.keys { items[k] = items[k]?.filter(keep) }
        remnants = remnants.filter(keep)
    }
}

let MYSQL_LOG = "/usr/local/mysql/data/mysqld.local.err"
let SBIS = "/Library/Sbis3Plugin"

func computeAlerts(previous: HistoryRun?) -> ([Alert], Int) {
    var out: [Alert] = []
    let fs = freeSpace()
    if fs.free < 30 * 1024 * 1024 * 1024 {
        out.append(Alert(level: .never, title: "Мало места: свободно \(human(fs.free))", text: "Ниже 30 ГБ macOS начинает тормозить. Начните с отмеченного «безопасно»."))
    }
    if let prev = previous, prev.free - fs.free >= 10 * 1024 * 1024 * 1024 {
        out.append(Alert(level: .never, title: "Свободного стало меньше на \(human(prev.free - fs.free))",
                         text: "С проверки \(ruDateTime.string(from: prev.time)). Посмотрите, какие папки выросли.", section: .space))
    }
    if let attrs = try? FileManager.default.attributesOfItem(atPath: MYSQL_LOG), let sz = attrs[.size] as? Int64 {
        if let prev = previous?.mysqlLog, sz - prev > 10 * 1024 * 1024 {
            out.append(Alert(level: .never, title: "Лог MySQL снова растет: \(humanDelta(sz - prev))",
                             text: "Сейчас \(human(sz)). Значит, mysqld опять запущен и пишет ошибки. Остановить: Системные настройки → MySQL → Stop, затем выключить автозапуск.", path: MYSQL_LOG))
        } else if sz > 100 * 1024 * 1024 {
            out.append(Alert(level: .check, title: "Лог MySQL большой: \(human(sz))", text: "С прошлого раза не вырос, но место занимает.", path: MYSQL_LOG))
        }
    }
    if exists(SBIS) {
        let r = dirSize(SBIS)
        out.append(Alert(level: .never, title: "Вернулся плагин СБИС: \(human(r.bytes))",
                         text: "/Library/Sbis3Plugin копит все старые версии. Если СБИС в браузере не нужен — удалите плагин (нужен пароль администратора).", path: SBIS))
    }
    let adm = H("Library/Containers/com.katsurashareware.AmorphousDiskMark")
    // Тревога только если размер удалось измерить и он большой (зависший тест оставил 67 ГБ).
    // Сам факт наличия контейнера — норма, без полного доступа к диску размер неизвестен.
    if exists(adm), case let r = dirSize(adm), !r.denied, r.bytes >= 1_000_000_000 {
        out.append(Alert(level: .check, title: "Забытый тест диска: \(human(r.bytes))",
                         text: "Тест скорости AmorphousDiskMark оставил большой файл. Удалите его в разделе «Большие и старые».", path: adm))
    }
    if let prev = previous {
        let now = Set(launchFiles())
        let new = now.subtracting(prev.launch).sorted()
        if !new.isEmpty {
            out.append(Alert(level: .check, title: "Новые файлы автозапуска: \(new.count)",
                             text: new.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ") + ". Проверьте в разделе «Автозапуск».", path: nil))
        }
    }
    // закрытые контейнеры
    var locked = 0
    for c in children(H("Library/Containers")) where exists(c + "/Data") && !canList(c + "/Data") { locked += 1 }
    return (out, locked)
}
