import SwiftUI
import AppKit

@main
struct MacCleanerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup("Mac Cleaner") {
            ContentView()
                .environmentObject(store)
                .task {
                    if let dir = demoShotsDir() {
                        await runDemoShots(store: store, outDir: dir)
                    } else if let dir = selftestDir() {
                        store.isSelftest = true
                        await runSelftest(store: store, outDir: dir)
                    } else if store.lastScan == nil {
                        await store.scan()
                    }
                }
        }
        .defaultSize(width: 1200, height: 800)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

func selftestDir() -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: "--selftest"), i + 1 < a.count else { return nil }
    return a[i + 1]
}

// MARK: - Самопроверка: проходит все разделы, сохраняет PNG окна и цифры, проверяет удаление на тестовой папке

@MainActor
func snapshot(_ name: String, dir: String, sheet: Bool = false, frame: Bool = false) {
    guard let main = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil && $0.sheetParent == nil }) else { return }
    let win = sheet ? (main.attachedSheet ?? main) : main
    // frame: вместе с заголовком окна
    guard let view = frame ? (win.contentView?.superview ?? win.contentView) : win.contentView else { return }
    view.layoutSubtreeIfNeeded()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: rep)
    // cacheDisplay не рисует фон окна: кладем снимок на цвет фона текущей темы
    var shot = rep
    if let base = view.bitmapImageRepForCachingDisplay(in: view.bounds), let cg = rep.cgImage,
       let ctx = NSGraphicsContext(bitmapImageRep: base) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            NSColor.windowBackgroundColor.setFill()
            NSRect(origin: .zero, size: base.size).fill()
        }
        NSImage(cgImage: cg, size: base.size).draw(in: NSRect(origin: .zero, size: base.size), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        shot = base
    }
    if let png = shot.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: (dir as NSString).appendingPathComponent(name + ".png")))
    }
}

/// Ожидание (true: защищено) против факта. Пути вымышленные и настоящие, файлы не трогаются.
func protectionTests() -> [[String: Any]] {
    let cases: [(String, Bool)] = [
        (H("Library/Preferences/org.amneziavpn.AmneziaVPN.plist"), true),
        (H("Library/Preferences/org.amneziavpn.mac-cleaner-selftest.plist"), true),
        (H("Library/Caches/AmneziaVPN.ORG"), true),
        (H("Library/Containers/com.wireguard.macos"), true),
        (H("Library/Group Containers/2BUA8C4S2C.com.1password"), true),
        (H("Library/Application Support/Termius"), true),
        (H("Library/Preferences/com.apple.networkextension.plist"), true),
        ("/Library/Preferences/com.apple.networkextension.necp.plist", true),
        (H("Library/Application Support/org.openvpn.client.app"), true),
        (H("Library/Application Support/Bitwarden"), true),
        ("/Applications/AmneziaVPN.app", true),
        (H(".ssh/id_mac-cleaner-selftest"), true),
        (H(".gnupg"), true),
        (H(".aws/credentials"), true),
        (H(".kube/config"), true),
        (H("Library/Keychains"), true),
        (H("Library/Caches/pypoetry"), true),
        (H("Library/Caches/pypoetry/virtualenvs/x"), true),
        (H(".ssh").replacingOccurrences(of: HOME, with: HOME + "/Library/.."), true),
        (USER_TEMP, true),
        ("/private/tmp", true),
        (CLAUDE_TEMP, true),
        (USER_TEMP + "/tmp.mac-cleaner-selftest", false),
        (CLAUDE_TEMP + "/s/mac-cleaner-selftest", false),
        (H("Library/Caches/pypoetry/cache"), false),
        (H("Library/Caches/termius-updater"), false),
        (H("Library/Caches/com.termius-dmg.mac"), false),
        (H("Library/Caches/ollama"), false),
        (H("Downloads/AmneziaVPN.dmg"), false),
    ]
    return cases.map { path, want in
        let got = isProtected(path)
        return ["path": tildePath(path), "expected": want, "actual": got, "ok": got == want, "reason": protectionReason(path) ?? ""]
    }
}

func spaceGrowthTest() -> [String: Any] {
    let g: Int64 = 1 << 30
    func node(_ p: String, _ s: Int64, _ c: [SpaceNode] = []) -> SpaceNode { SpaceNode(path: p, title: p, size: s, children: c) }
    // /a: вырос один ребенок; /b: вырос на мелких файлах (показываем родителя)
    let roots = [node("/a", 10 * g, [node("/a/x", 8 * g)]), node("/b", 20 * g, [node("/b/y", 2 * g)])]
    let got = spaceGrowth(roots, previous: ["/a": 5 * g, "/a/x": 3 * g, "/b": 10 * g, "/b/y": g]).map { $0.path }
    return ["expected": ["/b", "/a/x"], "actual": got, "ok": got == ["/b", "/a/x"]]
}

/// Перенос и возврат на своей папке в $TMPDIR (проверка путей /var → /private/var).
func tempTrashTest() -> [String: Any] {
    let name = "mac-cleaner-selftest-\(UUID().uuidString)"
    let dir = USER_TEMP + "/" + name
    let short = dir.replacingOccurrences(of: "/private/var/", with: "/var/")
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: false)
    FileManager.default.createFile(atPath: dir + "/x.bin", contents: Data(repeating: 1, count: 4096))
    var out: [String: Any] = ["dir": short, "realPath": realPath(short), "protected": isProtected(short)]
    let first = Cleaner.moveToTrash([short])
    out["moved"] = first.done.first?.ok == true && !exists(dir)
    out["restored"] = Cleaner.restore(first.done).first?.ok == true && exists(dir + "/x.bin")
    let second = Cleaner.moveToTrash([dir])
    out["movedAgain"] = second.done.first?.ok == true
    if let u = second.done.first?.resultURL, u.lastPathComponent.hasPrefix("mac-cleaner-selftest-") {
        try? FileManager.default.removeItem(at: u)
        out["cleaned"] = !exists(u.path)
    }
    return out
}

@MainActor
func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

@MainActor
func runSelftest(store: Store, outDir: String) async {
    try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
    // основные снимки в светлой теме, затем те же разделы в темной (файлы с «-dark»)
    if CommandLine.arguments.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    if let win = NSApp.windows.first { win.setContentSize(NSSize(width: 1280, height: 860)); win.center() }
    let t0 = Date()
    await store.scan()
    let scanSeconds = Date().timeIntervalSince(t0)
    while store.spaceScanning { await pause(0.5) }   // карта места считается в фоне

    var report: [String: Any] = [
        "scanSeconds": scanSeconds,
        "free": store.free, "total": store.total, "freeHuman": human(store.free),
        "previousFree": store.previous?.free as Any, "previousSource": store.previous?.source as Any,
        "alerts": store.alerts.map { ["title": $0.title, "text": $0.text] },
        "lockedContainers": store.lockedContainers,
    ]
    var secs: [String: Any] = [:]
    for s in Section.lists {
        let all = store.allItems(s).sorted { $0.size > $1.size }
        secs[s.rawValue] = [
            "count": all.count, "total": store.sectionTotal(s), "safe": store.sectionSafe(s),
            "selectedByDefault": all.filter { store.selected.contains($0.id) }.count,
            "top": all.prefix(15).map { ["title": $0.title, "paths": $0.paths, "size": $0.size, "human": human($0.size),
                                         "denied": $0.denied, "safety": $0.safety.title, "group": $0.group, "badge": $0.badge,
                                         "subtitle": $0.subtitle] },
        ]
    }
    secs["remnantsAll"] = store.remnants.map { ["title": $0.title, "paths": $0.paths, "size": $0.size, "safety": $0.safety.title] }
    secs["appsArch"] = (store.items[.apps] ?? []).map { "\($0.title) | \($0.subtitle) | \($0.badge) | \($0.date.map { ruDate.string(from: $0) } ?? "неизвестно")" }
    // проверка запретного списка: ни один показанный путь не под защитой
    let shown = Section.allCases.flatMap { store.allItems($0) }.flatMap { $0.paths }
    report["protectedShown"] = shown.filter { isProtected($0) }
    report["sections"] = secs

    // Что отмечено по умолчанию и нет ли там защищенного
    let allItems = Section.lists.flatMap { store.allItems($0) }
    let defaults = allItems.filter { store.selected.contains($0.id) }
    let defaultPaths = defaults.flatMap { $0.paths }.sorted()
    report["selectedByDefaultPaths"] = defaultPaths
    report["selectedByDefaultProtected"] = defaultPaths.filter { isProtected($0) }
    report["selectedByDefaultHasNoProtected"] = !defaultPaths.contains { isProtected($0) }
    report["amneziaItems"] = allItems.filter { ($0.title + $0.id + $0.paths.joined()).lowercased().contains("amnezia") }
        .map { ["title": $0.title, "id": $0.id, "safety": $0.safety.title, "selected": store.selected.contains($0.id)] as [String: Any] }
    let temp = store.allItems(.caches).filter { $0.group == "Временные файлы" }
    report["tempGroup"] = ["total": totalSize(temp), "totalHuman": human(totalSize(temp)), "tempDir": USER_TEMP,
                           "items": temp.map { ["title": $0.title, "size": $0.size, "human": human($0.size), "safety": $0.safety.title,
                                                "paths": $0.paths.count, "badge": $0.badge] as [String: Any] }] as [String: Any]
    let inner = store.allItems(.caches).filter { $0.group == "Кэши внутри программ" }
    report["appCaches"] = inner.map { ["title": $0.title, "human": human($0.size), "paths": $0.paths, "badge": $0.badge] as [String: Any] }
    report["safeTotalHuman"] = human(store.safeTotal)
    // все, что защищено по группам: видно ложные срабатывания
    report["protectedRows"] = allItems.filter { $0.safety == .never }.compactMap { it in
        protectionReason(it.id).map { "\(tildePath(it.id)) | \($0.prefix(20))" }
    }.sorted()
    report["appDataPathCounts"] = (store.items[.apps] ?? []).filter { $0.paths.count > 20 }.map { "\($0.title): \($0.paths.count)" }

    // Карта места
    if let m = store.spaceMap {
        let b = m.balance
        report["spaceMap"] = [
            "seconds": m.seconds, "previousTime": m.previousTime.map { ruDateTime.string(from: $0) } as Any,
            "top": flatten(m.roots).sorted { $0.size > $1.size }.prefix(30).map { ["path": tildePath($0.path), "human": human($0.size), "denied": $0.denied] as [String: Any] },
            "balance": ["used": human(b.used), "folders": human(b.folders), "otherVolumes": human(b.otherVolumes),
                        "volumes": b.volumes.map { "\($0.name): \(human($0.bytes))" }, "unseen": human(b.unseen), "overcount": human(b.overcount),
                        "snapshots": b.snapshots as Any, "purgeable": human(b.purgeable)] as [String: Any],
        ] as [String: Any]
    }

    report["protectionTests"] = protectionTests()
    let draftNow = Date()
    report["claudeDraftTests"] = [
        "8 дней: показать": claudeDraftIsOld(newest: draftNow.addingTimeInterval(-8 * 86400), isOpen: false, now: draftNow),
        "6 дней: скрыть": !claudeDraftIsOld(newest: draftNow.addingTimeInterval(-6 * 86400), isOpen: false, now: draftNow),
        "8 дней, открыт: скрыть": !claudeDraftIsOld(newest: draftNow.addingTimeInterval(-8 * 86400), isOpen: true, now: draftNow),
        "дата неизвестна: скрыть": !claudeDraftIsOld(newest: nil, isOpen: false, now: draftNow),
    ]
    report["spaceGrowthTest"] = spaceGrowthTest()
    report["unitsTest"] = [human(1007 * 1024 * 1024 + 900 * 1024), human(999 * 1024 * 1024), human(1023 * 1024)]

    // Снимки всех разделов в светлой и темной теме
    for (suffix, look) in [("", NSAppearance.Name.aqua), ("-dark", NSAppearance.Name.darkAqua)] {
        NSApp.appearance = NSAppearance(named: look)
        for s in Section.allCases {
            store.section = s
            if s == .apps { store.appsTab = 0 }
            await pause(1.2)
            let n = Section.allCases.firstIndex(of: s)!
            snapshot("\(n)-\(s.rawValue)\(suffix)", dir: outDir)
            if s == .apps {
                store.appsTab = 1
                await pause(1.0)
                snapshot("\(n)b-remnants\(suffix)", dir: outDir)
                store.appsTab = 0
            }
        }
    }
    NSApp.appearance = NSAppearance(named: .aqua)

    // Раскрытая строка и строки «под защитой»
    store.section = .caches
    await pause(0.8)
    if let first = store.allItems(.caches).max(by: { $0.size < $1.size }) { store.expanded = [first.id] }
    await pause(1.0)
    snapshot("x-caches-expanded", dir: outDir)
    store.expanded = []
    store.query = "amnezia"
    await pause(1.0)
    snapshot("x-caches-search-amnezia", dir: outDir)
    store.query = ""
    store.section = .apps
    store.appsTab = 1
    await pause(0.8)
    store.query = "amnezia"
    await pause(1.0)
    snapshot("x-remnants-search-amnezia", dir: outDir)
    store.query = ""
    store.appsTab = 0
    // «Что выросло»: выдуманный прошлый снимок только в памяти, на диск не пишется
    if var m = store.spaceMap {
        let real = m
        var prev: [String: Int64] = [:]
        for node in flatten(m.roots) { prev[node.path] = node.size }
        for node in flatten(m.roots).filter({ $0.children.isEmpty }).sorted(by: { $0.size > $1.size }).prefix(4) { prev[node.path] = node.size / 2 }
        m.previousTime = Date().addingTimeInterval(-86400)
        m.growth = spaceGrowth(m.roots, previous: prev)
        store.spaceMap = m
        store.section = .space
        await pause(1.0)
        snapshot("x-space-growth-demo", dir: outDir)
        store.spaceMap = real
    }

    // Проверка удаления на безвредной тестовой папке тем же путем кода, что и кнопка
    let testDir = H("Library/Caches/mac-cleaner-test")
    try? FileManager.default.createDirectory(atPath: testDir, withIntermediateDirectories: true)
    let blob = Data(repeating: 0x42, count: 5 * 1024 * 1024)
    FileManager.default.createFile(atPath: testDir + "/test-5mb.bin", contents: blob)
    let size = dirSize(testDir).bytes
    let item = CleanItem(id: testDir, title: "mac-cleaner-test", subtitle: "тест", paths: [testDir], size: size, safety: .safe, group: "тест")
    store.items[.caches, default: []].append(item)
    store.selected.insert(item.id)
    store.section = .caches
    // окно подтверждения: только тестовая папка
    let keepSel = store.selected
    store.selected = [testDir]
    store.confirmOpen = true
    await pause(1.5)
    snapshot("7-confirm", dir: outDir, sheet: true)
    store.confirmOpen = false
    await pause(0.8)
    var admin = store.trash(store.selectedItems(.caches).filter { $0.id == testDir })
    // возврат из Корзины и повторное удаление
    let restored = Cleaner.restore(store.lastResults)
    let restoreOK = restored.allSatisfy { $0.ok } && exists(testDir + "/test-5mb.bin")
    let occupied = Cleaner.restore(store.lastResults)          // второй возврат обязан отказаться
    let second = Cleaner.moveToTrash([testDir])
    admin += second.needAdmin
    store.lastResults = second.done
    store.selected = keepSel
    let res = store.lastResults.first { $0.path == testDir }
    var trashTest: [String: Any] = ["sizeBefore": size, "existsBefore": true, "needAdmin": admin,
                                    "existsAfter": exists(testDir), "ok": res?.ok as Any, "message": res?.message as Any,
                                    "resultURL": res?.resultURL?.path as Any]
    if let u = res?.resultURL {
        trashTest["inTrash"] = FileManager.default.fileExists(atPath: u.path)
        if u.lastPathComponent.hasPrefix("mac-cleaner-test") {
            do { try FileManager.default.removeItem(at: u); trashTest["removedFromTrash"] = true }
            catch { trashTest["removedFromTrash"] = false; trashTest["removeError"] = error.localizedDescription }
            trashTest["inTrashAfterRemove"] = FileManager.default.fileExists(atPath: u.path)
        }
    }
    trashTest["restored"] = restoreOK
    trashTest["restoreRefusedWhenNothingInTrash"] = occupied.allSatisfy { !$0.ok }
    store.confirmOpen = false
    report["tempTrashTest"] = tempTrashTest()
    // Защищенное отвергается в момент удаления. Только несуществующие пути: настоящие файлы не участвуют.
    let fake = [H("Library/Preferences/org.amneziavpn.mac-cleaner-selftest.plist"),
                H("Library/Ethereum/mac-cleaner-selftest-nonexistent"),
                "/Library/Application Support/CryptoPro/mac-cleaner-selftest-nonexistent"].filter { !exists($0) }
    let guardCheck = Cleaner.moveToTrash(fake)
    trashTest["protectedRejected"] = guardCheck.done.map { "\($0.path): \($0.ok ? "УДАЛЕНО?!" : $0.message)" }
    trashTest["adminScriptSample"] = Cleaner.appleScriptForAdminTrash(["/Library/Sbis3Plugin", "/tmp/it's \"quoted\""])
    report["trashTest"] = trashTest

    if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: URL(fileURLWithPath: (outDir as NSString).appendingPathComponent("selftest.json")))
    }
    exit(0)
}
