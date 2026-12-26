import SwiftUI
import AppKit

// MARK: - Снимки для README: --demo-shots <папка>
// Диск не сканируется, история не пишется. Данные демонстрационные: личное в кадр попасть не может.

private let MB: Int64 = 1 << 20
private func gb(_ v: Double) -> Int64 { Int64(v * Double(1 << 30)) }
private func ago(_ days: Double) -> Date { Date().addingTimeInterval(-days * 86400) }

private func item(_ title: String, _ path: String, _ size: Int64, _ safety: Safety, _ group: String, _ detail: String,
                  subtitle: String = "", badge: String = "", days: Double = 2, label: String = "изменено", icon: String? = nil) -> CleanItem {
    let p = path.hasPrefix("~/") ? H(String(path.dropFirst(2))) : path
    return CleanItem(id: p, title: title, subtitle: subtitle, detail: detail, paths: safety == .never ? [] : [p], size: size,
                     safety: safety, group: group, badge: badge, date: ago(days), dateLabel: label, iconPath: icon)
}

private func node(_ path: String, _ title: String, _ size: Double, _ kids: [SpaceNode] = []) -> SpaceNode {
    SpaceNode(path: path, title: title, size: gb(size), children: kids)
}

@MainActor
func fillDemo(_ s: Store) {
    s.total = gb(460.4); s.free = gb(118.6)
    s.previous = HistoryRun(time: ago(3), free: gb(131.2), mysqlLog: nil, sbis: nil, launch: [], sections: [:], source: "v2")
    s.lastScan = Date(); s.lockedContainers = 0; s.isSelftest = true
    s.alerts = [Alert(level: .never, title: "Свободного стало меньше на \(human(gb(12.6)))",
                      text: "С проверки \(ruDateTime.string(from: ago(3))). Посмотрите, какие папки выросли.", section: .space)]

    func app(_ name: String, _ ver: String, _ prog: Double, _ data: Double, _ days: Double, _ what: String,
             badge: String = "", safety: Safety = .check, group: String = "Программы") -> CleanItem {
        let p = "/Applications/\(name).app"
        return item(name, p, gb(prog + data), safety, group, what,
                    subtitle: "v\(ver) · Universal · программа \(human(gb(prog))) + данные \(human(gb(data)))",
                    badge: badge, days: days, label: "запуск", icon: p)
    }
    let whole = "В Корзину уйдут программа и ее данные: настройки, кэш, контейнеры. Документы в вашей папке не трогаются."
    let vpn = "Настройки VPN или прокси: здесь список серверов и ключи доступа. После удаления все пришлось бы настраивать заново."
    s.items[.apps] = [
        app("Google Chrome", "159.0", 1.5, 9.8, 0, whole, badge: "запущена, лучше закрыть"),
        app("Xcode", "27.3", 4.0, 3.1, 6, whole),
        app("Telegram", "13.5", 0.3, 5.2, 0, whole, badge: "запущена, лучше закрыть"),
        app("Blender", "5.3.1", 0.9, 1.4, 34, whole),
        app("Figma", "125.10", 0.3, 1.1, 12, whole),
        app("Obsidian", "1.14", 0.5, 0.2, 1, whole),
        app("Firefox", "152.0", 0.5, 0.1, 210, whole),
        app("AmneziaVPN", "5.1", 0.3, 0.0, 0, vpn, safety: .never, group: "Под защитой"),
    ]
    s.remnants = []
    let again = "Создастся заново."
    s.items[.caches] = [
        item("Ollama", "~/Library/Caches/ollama", gb(8.4), .safe, "Программы", "Создастся заново. Лучше сначала закрыть Ollama."),
        item("Telegram", "~/Library/Caches/ru.keepcoder.Telegram", gb(1.2), .safe, "Программы", "Фото и видео из чатов скачаются заново при просмотре.",
             badge: "запущена, лучше закрыть"),
        item("Figma", "~/Library/Caches/com.figma.Desktop", 380 * MB, .safe, "Программы", again),
        item("Временные сборки Remotion (24 шт.)", "/private/var/folders/demo/T/tmp.demo", gb(4.9), .safe, "Временные файлы",
             "Рендер соберет заново. Старше суток, файлы никем не открыты."),
        item("Свежие сборки Remotion (3 шт.)", "/private/var/folders/demo/T/tmp.fresh", 640 * MB, .check, "Временные файлы",
             "Моложе суток или файлы открыты: возможно, рендер еще идет."),
        item("Google Chrome", "~/Library/Caches/Google", gb(2.1), .safe, "Браузеры", "Chrome создаст заново. Вкладки, пароли и вход на сайты не пострадают.",
             badge: "запущена, лучше закрыть"),
        item("AmneziaVPN", "~/Library/Caches/AmneziaVPN.ORG", MB, .never, "Под защитой", vpn),
    ]
    s.items[.downloads] = [
        item("Blender-5.3.1-macos-arm64.dmg", "~/Downloads/Blender-5.3.1-macos-arm64.dmg", 410 * MB, .safe, "Установщики уже установленных программ",
             "Установщик больше не нужен; при необходимости скачаете заново с сайта."),
        item("Видео", "~/Downloads/Видео", gb(3.6), .check, "Большие файлы (от 500 МБ)", "Решите сами: это ваш файл."),
    ]
    s.items[.dev] = [
        item("Симуляторы iPhone (CoreSimulator)", "~/Library/Developer/CoreSimulator/Devices", gb(9.7), .check, "Xcode и симуляторы", "Xcode создаст симуляторы заново, все внутри пропадет."),
        item("Xcode: DerivedData", "~/Library/Developer/Xcode/DerivedData", gb(6.3), .safe, "Xcode и симуляторы", "Xcode пересоберет проекты заново, первая сборка будет дольше."),
        item("Xcode: iOS DeviceSupport", "~/Library/Developer/Xcode/iOS DeviceSupport", gb(4.8), .safe, "Xcode и симуляторы", "Xcode скачает заново при следующем подключении устройства."),
        item("Gradle: кэш", "~/.gradle/caches", gb(2.7), .safe, "Менеджеры пакетов", "Скачаются заново при сборке, первая сборка будет дольше."),
        item("npm: кэш пакетов", "~/.npm/_cacache", gb(1.4), .safe, "Менеджеры пакетов", "npm скачает заново при установке."),
        item("Homebrew: кэш", "~/Library/Caches/Homebrew", 860 * MB, .safe, "Менеджеры пакетов", "Ничего не сломается: brew скачает заново, если понадобится."),
        item("Ollama: модели", "~/.ollama/models", gb(7.1), .check, "Модели ИИ", "Скачанная модель загрузится заново, своя пропадет. Удалять лучше командой ollama rm."),
    ]
    s.items[.large] = [item("Запись экрана.mov", "~/Movies/Запись экрана.mov", gb(2.2), .check, "Большие (от 500 МБ)", "Ваш файл, решите сами.")]
    s.items[.launch] = (1...12).map { item("Служба \($0)", "~/Library/LaunchAgents/demo.\($0).plist", 4096, .check, "Автозапуск", "") }
    s.selected = Set(Section.lists.flatMap { s.allItems($0) }.filter { $0.safeToSelect }.map { $0.id })

    var m = SpaceMap()
    let home = HOME, lib = H("Library")
    m.roots = [
        node(home, "Домашняя папка (без Library)", 148.3, [
            node(H("Movies"), "Movies", 62.4), node(H("Pictures"), "Pictures", 41.8), node(H("Documents"), "Documents", 23.5),
            node(H(".ollama"), ".ollama", 7.1), node(H("Downloads"), "Downloads", 4.0)]),
        node(lib, "~/Library", 74.6, [node(H("Library/Developer"), "Developer", 20.8)]),
        node("/Applications", "/Applications", 38.2, [node("/Applications/Xcode.app", "Xcode.app", 4.0)]),
        node("/private/var", "/private/var (служебные данные)", 17.9), node("/opt", "/opt", 9.4),
    ]
    m.balance = SpaceBalance(used: gb(341.8), folders: gb(301.2),
                             volumes: [VolumeUse(name: "macOS (системный том)", bytes: gb(12.7)), VolumeUse(name: "Preboot (загрузка)", bytes: gb(10.2)),
                                       VolumeUse(name: "VM (файл подкачки)", bytes: gb(4.0))], snapshots: 0, purgeable: gb(6.3))
    m.previousTime = ago(3)
    m.growth = [("Library/Caches/ollama", 5.8, 8.4), ("Movies", 3.6, 62.4), ("Library/Developer/Xcode/DerivedData", 2.1, 6.3)]
        .map { SpaceGrowth(path: H($0.0), growth: gb($0.1), size: gb($0.2), isNew: false) }
    s.spaceMap = m; s.spaceExpanded = [home]
}

func demoShotsDir() -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: "--demo-shots"), i + 1 < a.count else { return nil }
    return a[i + 1]
}

@MainActor
func runDemoShots(store: Store, outDir: String) async {
    try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
    NSApp.appearance = NSAppearance(named: .darkAqua)
    if let win = NSApp.windows.first { win.setContentSize(NSSize(width: 1280, height: 780)); win.center() }
    fillDemo(store)
    let shots: [(Section, String)] = [(.overview, "1-overview"), (.apps, "2-apps"), (.caches, "3-caches"), (.dev, "4-developer"), (.space, "5-space")]
    for (s, name) in shots {
        store.section = s
        await pause(1.5)
        snapshot(name, dir: outDir, frame: true)
    }
    exit(0)
}
