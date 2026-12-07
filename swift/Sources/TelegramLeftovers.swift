import Foundation

/// Telegram для мака хранит данные в одной группе, но по папкам на каждую сборку:
/// «appstore» — версия из App Store, «stable» — версия с сайта, «beta» — бета.
/// Когда сборку меняют (например, ставят версию с сайта вместо App Store), новая
/// не подхватывает старую папку: там остаются аккаунты и кэш на гигабайты.
func scanTelegramLeftovers() -> [CleanItem] {
    let group = H("Library/Group Containers/6N38VWS5BX.ru.keepcoder.Telegram")
    guard canList(group) else { return [] }
    let app = "/Applications/Telegram.app"
    let installed = exists(app)
    let fromAppStore = exists(app + "/Contents/_MASReceipt")
    let active: String? = !installed ? nil : (fromAppStore ? "appstore" : "stable")
    let names = ["appstore": "версии из App Store", "stable": "версии с сайта telegram.org", "beta": "бета-версии"]
    var out: [CleanItem] = []
    for variant in ["appstore", "stable", "beta"] where variant != active {
        let p = (group as NSString).appendingPathComponent(variant)
        guard isDirectory(p) else { continue }
        let accounts = children(p).filter { ($0 as NSString).lastPathComponent.hasPrefix("account-") }
        let r = dirSize(p)
        guard r.bytes >= 50 * 1024 * 1024 else { continue }
        let last = accounts.compactMap { modDate($0) }.max() ?? modDate(p)
        let now = installed ? "Сейчас установлена \(fromAppStore ? "версия из App Store" : "версия с сайта"), она эту папку не читает. " : "Telegram не установлен. "
        // Мягкий вариант: только скачанные фото/видео/файлы (postbox/media). Базы и ключи входа остаются,
        // так что аккаунты не надо добавлять заново, а старая сборка при возврате откроется залогиненной.
        let media = accounts.map { ($0 as NSString).appendingPathComponent("postbox/media") }.filter { isDirectory($0) }
        let ms = media.map { dirSize($0) }
        let mBytes = ms.reduce(Int64(0)) { $0 + $1.bytes }
        if mBytes >= 50 * 1024 * 1024 {
            out.append(CleanItem(
                id: p + "#media", title: "Telegram: медиа старых аккаунтов (\(names[variant] ?? variant))",
                subtitle: "\(media.count) акк. · только postbox/media",
                detail: now + "Удаляются только скачанные фото, видео, голосовые и файлы. Входы в аккаунты и база чатов остаются: добавлять аккаунты заново не нужно. Если когда-нибудь вернётесь к этой сборке, медиа заново скачаются из облака.",
                paths: media, size: mBytes, denied: ms.contains { $0.denied }, safety: .check,
                group: "Забытые данные мессенджеров", date: last, dateLabel: "аккаунты менялись", partOf: p))
        }
        out.append(CleanItem(
            id: p, title: "Telegram: данные \(names[variant] ?? variant)",
            subtitle: "\(accounts.count) акк. · \(tildePath(p))",
            detail: now + "Внутри сессии и кэш аккаунтов, которые в нынешнем Telegram не видны. Перед удалением добавьте нужные аккаунты заново (аватарка → «Добавить аккаунт») — переписка вернётся из облака. Пропадут только секретные чаты этих аккаунтов. Не хотите добавлять аккаунты — удалите только медиа (пункт выше).",
            paths: [p], size: r.bytes, denied: r.denied, safety: .check,
            group: "Забытые данные мессенджеров", date: last, dateLabel: "аккаунты менялись"))
    }
    return out
}
