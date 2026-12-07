import Foundation
import SwiftUI

enum Safety: Int, Codable, Comparable {
    case safe = 0, check = 1, never = 2
    static func < (a: Safety, b: Safety) -> Bool { a.rawValue < b.rawValue }
    var title: String {
        switch self {
        case .safe: return "безопасно"
        case .check: return "проверьте"
        case .never: return "не трогать"
        }
    }
    var color: Color {
        switch self {
        case .safe: return .green
        case .check: return .orange
        case .never: return .red
        }
    }
}

enum Section: String, CaseIterable, Identifiable {
    case overview, apps, caches, downloads, dev, large, launch
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return "Обзор"
        case .apps: return "Программы"
        case .caches: return "Кэши"
        case .downloads: return "Загрузки"
        case .dev: return "Разработка"
        case .large: return "Большие и старые"
        case .launch: return "Автозапуск"
        }
    }
    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.33percent"
        case .apps: return "square.grid.2x2"
        case .caches: return "archivebox"
        case .downloads: return "arrow.down.circle"
        case .dev: return "hammer"
        case .large: return "doc.on.doc"
        case .launch: return "power"
        }
    }
}

/// Один пункт, который можно перенести в Корзину (папка, файл или программа с данными).
struct CleanItem: Identifiable, Hashable {
    let id: String               // обычно путь
    var title: String
    var subtitle: String = ""    // чьё / что это
    var detail: String = ""      // что будет после удаления
    var paths: [String]          // что именно уйдёт в Корзину
    var size: Int64
    var denied: Bool = false     // часть не прочитать (TCC)
    var safety: Safety
    var group: String = ""
    var badge: String = ""       // «новый», «Intel», «запущена» и т. п.
    var date: Date? = nil
    var dateLabel: String = ""
    var needsAdmin: Bool = false
    var iconPath: String? = nil
    var partOf: String? = nil    // id пункта, который уже включает эти файлы (не считать дважды)

    var selectable: Bool { safety != .never && !paths.isEmpty }
}

/// Сумма размеров без двойного счёта: вложенный пункт не считается, если его родитель тоже в списке.
func totalSize(_ items: [CleanItem]) -> Int64 {
    let ids = Set(items.map { $0.id })
    return items.filter { $0.partOf.map { !ids.contains($0) } ?? true }.reduce(Int64(0)) { $0 + $1.size }
}

struct Alert: Identifiable {
    let id = UUID()
    var level: Safety            // .never = красная тревога, .check = жёлтая, .safe = всё хорошо
    var title: String
    var text: String
    var path: String? = nil
}

struct AppInfo: Identifiable, Hashable {
    var id: String { path }
    var path: String
    var name: String
    var bundleID: String
    var version: String
    var arch: String             // Apple Silicon / Intel / Universal / —
    var lastUsed: Date?
    var appSize: Int64
    var dataSize: Int64
    var dataDenied: Bool
    var dataPaths: [String]
    var isAppleSystem: Bool
    var running: Bool
    var teamID: String?
}
