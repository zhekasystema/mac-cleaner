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
                    if let dir = selftestDir() {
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
func snapshot(_ name: String, dir: String, sheet: Bool = false) {
    guard let main = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil && $0.sheetParent == nil }) else { return }
    let win = sheet ? (main.attachedSheet ?? main) : main
    guard let view = win.contentView else { return }
    view.layoutSubtreeIfNeeded()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: rep)
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: (dir as NSString).appendingPathComponent(name + ".png")))
    }
}

@MainActor
func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

@MainActor
func runSelftest(store: Store, outDir: String) async {
    try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
    // снимок через cacheDisplay не рисует фон окна — в тёмной теме белый текст на белом; для снимков светлая тема
    if CommandLine.arguments.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    if let win = NSApp.windows.first { win.setContentSize(NSSize(width: 1280, height: 860)); win.center() }
    let t0 = Date()
    await store.scan()
    let scanSeconds = Date().timeIntervalSince(t0)

    var report: [String: Any] = [
        "scanSeconds": scanSeconds,
        "free": store.free, "total": store.total, "freeHuman": human(store.free),
        "previousFree": store.previous?.free as Any, "previousSource": store.previous?.source as Any,
        "alerts": store.alerts.map { ["title": $0.title, "text": $0.text] },
        "lockedContainers": store.lockedContainers,
    ]
    var secs: [String: Any] = [:]
    for s in Section.allCases where s != .overview {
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

    // Снимки всех разделов
    for s in Section.allCases {
        store.section = s
        if s == .apps { store.appsTab = 0 }
        await pause(1.5)
        snapshot("\(Section.allCases.firstIndex(of: s)!)-\(s.rawValue)", dir: outDir)
        if s == .apps {
            store.appsTab = 1
            await pause(1.2)
            snapshot("2b-remnants", dir: outDir)
            store.appsTab = 0
        }
    }

    // Проверка удаления на безвредной тестовой папке тем же путём кода, что и кнопка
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
    let admin = store.trash(store.selectedItems(.caches).filter { $0.id == testDir })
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
    // Запретный путь должен быть отвергнут в момент удаления (сам путь не трогаем: проверка до trashItem)
    let guardCheck = Cleaner.moveToTrash([H("Library/Ethereum"), "/Library/Application Support/CryptoPro"])
    trashTest["protectedRejected"] = guardCheck.done.map { "\($0.path): \($0.ok ? "УДАЛЕНО?!" : $0.message)" }
    trashTest["adminScriptSample"] = Cleaner.appleScriptForAdminTrash(["/Library/Sbis3Plugin", "/tmp/it's \"quoted\""])
    report["trashTest"] = trashTest

    if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: URL(fileURLWithPath: (outDir as NSString).appendingPathComponent("selftest.json")))
    }
    exit(0)
}
