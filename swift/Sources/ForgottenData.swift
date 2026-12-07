import Foundation

/// Забытые куски внутри данных установленных программ: то, что программа один раз скачала
/// и больше не трогает (модели ИИ браузеров, скачанные обновления, давно заброшенные профили).
/// Правила точечные, по известным путям: общий «всё старое — в Корзину» был бы опасен.
private let GROUP = "Забытые данные программ"
private let MIN: Int64 = 100 * 1024 * 1024

/// Дата самого свежего файла внутри папки (сколько программа её не трогала).
func newestFileDate(_ p: String) -> Date? {
    let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
    guard let en = FileManager.default.enumerator(at: URL(fileURLWithPath: p), includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else { return modDate(p) }
    var best: Date? = nil
    for case let u as URL in en {
        guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, let d = v.contentModificationDate else { continue }
        if best == nil || d > best! { best = d }
    }
    return best ?? modDate(p)
}

private func daysAgo(_ d: Date?) -> Int? { d.map { Int(Date().timeIntervalSince($0) / 86400) } }

/// Chromium-браузеры: папка профилей (там, где лежит «Local State») → название для людей.
private let CHROMIUM: [(String, String)] = [
    ("Google/Chrome", "Chrome"), ("Yandex/YandexBrowser", "Яндекс Браузер"),
    ("BraveSoftware/Brave-Browser", "Brave"), ("Microsoft Edge", "Edge"),
    ("Perplexity/Comet", "Comet"), ("com.operasoftware.Opera", "Opera"),
    ("Vivaldi", "Vivaldi"), ("Arc/User Data", "Arc"),
]

func scanForgottenAppData() -> [CleanItem] {
    var out: [CleanItem] = []
    let AS = H("Library/Application Support")

    for (rel, name) in CHROMIUM {
        let base = (AS as NSString).appendingPathComponent(rel)
        guard canList(base) else { continue }

        // 1) Встроенная модель ИИ (Gemini Nano и классификаторы) — браузер качает её сам.
        for (folder, what) in [("OptGuideOnDeviceModel", "модель ИИ на устройстве"), ("OptGuideOnDeviceClassifierModel", "классификатор ИИ на устройстве")] {
            let p = (base as NSString).appendingPathComponent(folder)
            guard isDirectory(p) else { continue }
            let r = dirSize(p); guard r.bytes >= MIN else { continue }
            let last = newestFileDate(p)
            out.append(CleanItem(
                id: p, title: "\(name): \(what)",
                subtitle: tildePath(p),
                detail: "Браузер сам скачал локальную модель для функций ИИ (подсказки, «помочь написать», обнаружение мошенничества). На вкладки, пароли и закладки не влияет. Если удалить, браузер может скачать её снова; чтобы не качал — в \(name) выключите функции ИИ на устройстве (Настройки → Система / chrome://flags → Optimization Guide On Device Model → Disabled).",
                paths: [p], size: r.bytes, denied: r.denied, safety: .check,
                group: GROUP, date: last, dateLabel: "обновлялась"))
        }

        // 2) Заброшенные профили: только подсказка, удалять надо из самого браузера.
        let ls = (base as NSString).appendingPathComponent("Local State")
        if let data = FileManager.default.contents(atPath: ls),
           let js = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let cache = (js["profile"] as? [String: Any])?["info_cache"] as? [String: Any] {
            for (dir, v) in cache {
                guard let info = v as? [String: Any] else { continue }
                let t = (info["active_time"] as? Double) ?? 0
                let active = t > 0 ? Date(timeIntervalSince1970: t) : nil
                guard let days = daysAgo(active), days >= 120 else { continue }
                let p = (base as NSString).appendingPathComponent(dir)
                let r = dirSize(p); guard r.bytes >= MIN else { continue }
                let pname = (info["name"] as? String) ?? dir
                out.append(CleanItem(
                    id: p, title: "\(name): профиль «\(pname)» не открывался \(days) дн.",
                    subtitle: tildePath(p),
                    detail: "Внутри закладки, история, пароли и кэш этого профиля. Удалять лучше из самого браузера: значок профиля → «Управление профилями» → ⋯ → «Удалить». Если профиль синхронизирован с аккаунтом Google/Яндекса, данные останутся в облаке.",
                    paths: [], size: r.bytes, denied: r.denied, safety: .check,
                    group: GROUP, date: active, dateLabel: "открывался"))
            }
        }
    }

    // 3) Скачанные обновления и прочие одноразовые загрузки.
    struct Rule { let rel: String; let title: String; let detail: String; let safety: Safety }
    let rules: [Rule] = [
        Rule(rel: "Xmind/Electron v3/vana/auto-updater", title: "Xmind: скачанные обновления",
             detail: "Установщики обновлений, которые Xmind скачал про запас. Ваши карты не здесь. При следующем обновлении Xmind скачает нужное заново.", safety: .safe),
        Rule(rel: "Subtitle Edit/TextToSpeech", title: "Subtitle Edit: модели озвучки",
             detail: "Голосовые модели для озвучки субтитров. Если озвучкой не пользуетесь — можно удалить; понадобится — программа скачает снова.", safety: .check),
        Rule(rel: "Yandex/YandexBrowser/AsrSubtitles", title: "Яндекс Браузер: модель субтитров к видео",
             detail: "Распознавание речи для автосубтитров. Понадобится — браузер скачает снова.", safety: .check),
    ]
    for r in rules {
        let p = (AS as NSString).appendingPathComponent(r.rel)
        guard isDirectory(p) else { continue }
        let s = dirSize(p); guard s.bytes >= MIN else { continue }
        out.append(CleanItem(id: p, title: r.title, subtitle: tildePath(p), detail: r.detail,
                             paths: [p], size: s.bytes, denied: s.denied, safety: r.safety,
                             group: GROUP, date: newestFileDate(p), dateLabel: "менялось"))
    }

    // 4) Недокачанные/неустановленные обновления: Application Support/Caches/*-updater/pending.
    let upd = (AS as NSString).appendingPathComponent("Caches")
    for d in children(upd) where (d as NSString).lastPathComponent.hasSuffix("-updater") {
        let p = (d as NSString).appendingPathComponent("pending")
        guard isDirectory(p) else { continue }
        let s = dirSize(p); guard s.bytes >= 50 * 1024 * 1024 else { continue }
        let app = (d as NSString).lastPathComponent.replacingOccurrences(of: "-updater", with: "")
        out.append(CleanItem(id: p, title: "Обновление \(app), скачанное и не установленное",
                             subtitle: tildePath(p),
                             detail: "Установщик, который программа скачала, но так и не поставила. Если программа уже удалена или обновлена — это мусор.",
                             paths: [p], size: s.bytes, denied: s.denied, safety: .safe,
                             group: GROUP, date: newestFileDate(p), dateLabel: "скачано"))
    }

    // 5) Dolphin Anty: локальные копии профилей, не открывавшихся больше года.
    let dol = H("Library/Application Support/dolphin_anty/browser_profiles")
    var old: [String] = []; var oldBytes: Int64 = 0; var oldest: Date? = nil
    for p in children(dol) where isDirectory(p) {
        let d = newestFileDate(p)
        guard let days = daysAgo(d), days >= 365 else { continue }
        let s = dirSize(p); old.append(p); oldBytes += s.bytes
        if let d = d, oldest == nil || d < oldest! { oldest = d }
    }
    if oldBytes >= MIN {
        out.append(CleanItem(id: dol + "#old", title: "Dolphin Anty: \(old.count) профилей не открывались больше года",
                             subtitle: tildePath(dol),
                             detail: "Локальные копии профилей (куки, кэш). Сами профили хранятся в облаке Dolphin; при открытии он скачает их заново. Если профиль без синхронизации — его куки пропадут.",
                             paths: old, size: oldBytes, safety: .check,
                             group: GROUP, date: oldest, dateLabel: "открывались"))
    }
    return out
}
