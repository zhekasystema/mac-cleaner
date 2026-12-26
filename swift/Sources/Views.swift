import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 0) {
            // свой список вместо List: стабильно рисуется и на снимках самопроверки
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(Section.allCases) { s in
                        Button { store.section = s } label: {
                            HStack {
                                Image(systemName: s.icon).frame(width: 20)
                                Text(s.title)
                                Spacer()
                                if Section.lists.contains(s) && !store.scanning && store.lastScan != nil {
                                    Text(store.sectionValue(s)).font(.caption).monospacedDigit()
                                        .foregroundStyle(store.section == s ? .white.opacity(0.85) : .secondary)
                                }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .foregroundStyle(store.section == s ? .white : .primary)
                            .background(RoundedRectangle(cornerRadius: 7).fill(store.section == s ? Color.accentColor : .clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
            }
            .frame(width: 230)
            .background(Color(nsColor: .underPageBackgroundColor).opacity(0.5))
            Divider()
            VStack(spacing: 0) {
                Header()
                Divider()
                Group {
                    switch store.section {
                    case .overview: OverviewView()
                    case .space: SpaceView()
                    default: ItemsView(section: store.section)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: store.section) { store.query = ""; store.filter = nil }
        .frame(minWidth: 980, minHeight: 640)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct Header: View {
    @EnvironmentObject var store: Store
    var subtitle: String {
        switch store.section {
        case .overview: return "Свободное место, рост с прошлого раза и тревоги"
        case .space: return "Крупные папки на диске и что выросло. Только просмотр"
        case .apps: return "Программы вместе с их данными, дата запуска, Intel / Apple Silicon"
        case .caches: return "Кэши программ: что это и что будет после удаления"
        case .downloads: return "Папка «Загрузки»: установщики и большие файлы"
        case .dev: return "Xcode, симуляторы, npm, Gradle, Homebrew, pip, ~/.cache, модели Ollama"
        case .large: return "Ваши файлы от 500 МБ и файлы от 100 МБ, не открывавшиеся больше года"
        case .launch: return "Что запускается само при входе и старте Mac"
        }
    }
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.section.title).font(.title2.bold())
                Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if store.scanning {
                VStack(alignment: .trailing, spacing: 4) {
                    ProgressView(value: store.progress).frame(width: 220)
                    Text(store.progressText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                if let d = store.lastScan {
                    Text("Проверено \(ruDateTime.string(from: d))").font(.caption).foregroundStyle(.secondary)
                }
                Button { Task { await store.scan() } } label: { Label("Проверить заново", systemImage: "arrow.clockwise") }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }
}

// MARK: - Обзор

/// Единая карточка: одна ширина и фон у всех блоков.
extension View {
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.07)))
    }
}

struct OverviewView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                diskCard.card()
                if !store.alerts.isEmpty || store.lastScan != nil { alertsCard.card() }
                sectionsGrid
                if store.lockedContainers > 0 { containersNote.card() }
                Text("Программа работает без интернета. Удаляет только по кнопке, после подтверждения и только в Корзину. Настройки VPN и прокси, менеджеры паролей, Termius и ключи доступа помечены «не трогать». Запретный список (криптокошельки, CryptoPro, виртуальные машины Claude и ваши пути из never-touch.txt) не предлагается и проверяется еще раз перед удалением.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    var diskCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Свободно").font(.headline).foregroundStyle(.secondary)
                    Text(human(store.free)).font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("из \(human(store.total))").font(.callout).foregroundStyle(.secondary)
                    if let p = store.previous {
                        let d = store.free - p.free
                        Text(abs(d) < 1024 * 1024 ? "без изменений с прошлой проверки" : (d >= 0 ? "на \(human(d)) больше, чем " : "на \(human(-d)) меньше, чем ") + ruDateTime.string(from: p.time))
                            .font(.caption).foregroundStyle(d < -(1024 * 1024 * 1024) ? .red : .secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if store.lastScan != nil {
                    Divider()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Можно безопасно освободить").font(.headline).foregroundStyle(.secondary)
                        Text(human(store.safeTotal)).font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit()
                        if let best = store.bestSection {
                            Text("больше всего в разделе «\(best.title)»: \(human(store.sectionSafe(best)))").font(.callout).foregroundStyle(.secondary)
                            Button("Перейти в «\(best.title)»") { store.section = best }.padding(.top, 2)
                        } else {
                            Text("остальное решаете сами").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            diskBar
        }
    }

    var diskBar: some View {
        let parts = store.lastScan == nil
            ? [("Занято", max(store.total - store.free, 0), Color.gray), ("Свободно", store.free, Color.secondary.opacity(0.2))]
            : store.diskSegments
        let whole = Double(max(parts.reduce(Int64(0)) { $0 + $1.1 }, 1))
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                HStack(spacing: 1) {
                    ForEach(parts.filter { $0.1 > 0 }, id: \.0) { p in
                        Rectangle().fill(p.2).frame(width: max(g.size.width * Double(p.1) / whole - 1, 1))
                    }
                }
            }
            .frame(height: 14).clipShape(RoundedRectangle(cornerRadius: 5))
            .accessibilityHidden(true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 4) {
                ForEach(parts, id: \.0) { p in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(p.2).frame(width: 10, height: 10)
                        Text(p.0).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Text(human(p.1)).font(.caption.bold()).monospacedDigit().lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    var alertsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Тревоги").font(.headline)
            if store.alerts.isEmpty {
                Label("Все спокойно: резкой потери места и тревожных находок нет.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
            }
            ForEach(store.alerts) { a in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: a.level == .never ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(a.level == .never ? .red : .orange).font(.title3)
                        .accessibilityLabel(a.level == .never ? "Важно" : "Внимание")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.title).bold()
                        Text(a.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if let s = a.section {
                        Button("Открыть «\(s.title)»") { store.section = s }
                    } else if let p = a.path, exists(p) {
                        Button("Показать") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
                    }
                }
            }
        }
    }

    var sectionsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
            ForEach(Section.allCases.filter { $0 != .overview }) { s in
                Button { store.section = s } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(s.title, systemImage: s.icon).font(.headline).lineLimit(1)
                        Text(tileValue(s)).font(.title2.bold()).monospacedDigit().lineLimit(1)
                        Text(tileNote(s)).font(.caption).foregroundStyle(store.sectionSafe(s) > 0 ? .green : .secondary).lineLimit(1)
                    }
                    .frame(height: 76, alignment: .topLeading)
                    .card()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    func tileValue(_ s: Section) -> String {
        guard s == .space else { return store.sectionValue(s) }
        if let m = store.spaceMap, !store.spaceScanning { return human(m.balance.folders) }
        return "считаю…"
    }

    func tileNote(_ s: Section) -> String {
        if s == .space { return "найдено в папках, только просмотр" }
        if s == .launch { return "запускаются сами" }
        let safe = store.sectionSafe(s)
        return safe > 0 ? "безопасно освободить: \(human(safe))" : "решаете сами"
    }

    var containersNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("macOS закрывает данные \(store.lockedContainers) контейнеров программ").bold()
                Text("Без «Полного доступа к диску» их размер не узнать, поэтому пишем «нет доступа». Посмотреть можно в Системные настройки → Основные → Хранилище или выдайте программе Mac Cleaner «Полный доступ к диску».")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Открыть «Хранилище»") { openURL("x-apple.systempreferences:com.apple.settings.Storage") }
                    Button("Открыть «Полный доступ к диску»") { openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") }
                }
            }
        }
    }
}

func openURL(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }

// MARK: - Список пунктов

struct ItemsView: View {
    @EnvironmentObject var store: Store
    let section: Section
    @State private var adminPaths: [String] = []
    @State private var showResults = false

    var list: [CleanItem] {
        let q = store.query.trimmingCharacters(in: .whitespaces)
        let l = store.list(section).filter { it in
            (store.filter == nil || it.safety == store.filter)
                && (q.isEmpty || ([it.title, it.subtitle, it.id] + it.paths).contains { $0.localizedCaseInsensitiveContains(q) })
        }
        switch store.sortMode {
        case 1: return l.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        case 2: return l.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        default:
            if section == .launch {  // у автозапуска размер ни о чем не говорит: новые сверху, потом по имени
                return l.sorted { ($0.badge.contains("новый") ? 0 : 1, $0.title.lowercased()) < ($1.badge.contains("новый") ? 0 : 1, $1.title.lowercased()) }
            }
            return l.sorted { $0.size > $1.size }
        }
    }

    var groups: [(String, [CleanItem])] {
        var order: [String] = []
        var d: [String: [CleanItem]] = [:]
        for it in list { if d[it.group] == nil { order.append(it.group) }; d[it.group, default: []].append(it) }
        // группы с «безопасно» сверху, «не трогать» в конце
        func rank(_ g: String) -> Int { d[g]!.allSatisfy { $0.safety == .never } ? 2 : d[g]!.contains { $0.safety == .safe } ? 0 : 1 }
        if section != .launch {
            let idx = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
            order.sort { (rank($0), idx[$0]!) < (rank($1), idx[$1]!) }
        }
        return order.map { ($0, d[$0]!) }
    }

    var body: some View {
        let shown = groups
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                if section == .apps {
                    Picker("Что показать", selection: $store.appsTab) {
                        Text("Установленные (\(store.items[.apps]?.count ?? 0))").tag(0)
                        Text("Остатки удаленных (\(store.remnants.count))").tag(1)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 380)
                }
                HStack(spacing: 12) {
                    TextField("Поиск по названию и пути", text: $store.query)
                        .textFieldStyle(.roundedBorder).frame(minWidth: 160, maxWidth: 280)
                    Picker("Метка", selection: $store.filter) {
                        Text("Все").tag(Safety?.none)
                        Text("Безопасно").tag(Safety?.some(.safe))
                        Text("Проверьте").tag(Safety?.some(.check))
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 250)
                    Spacer(minLength: 0)
                    Picker("Сортировка", selection: $store.sortMode) {
                        Text(section == .launch ? "новые сверху" : "по размеру").tag(0); Text(section == .apps ? "по дате запуска" : "по дате").tag(1); Text("по имени").tag(2)
                    }.frame(width: 230)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            Divider()
            if store.scanning && shown.isEmpty {
                Spacer(); ProgressView("Сканирую…"); Spacer()
            } else if shown.isEmpty {
                Spacer()
                Text(store.lastScan == nil ? "Еще не проверено" : store.query.isEmpty && store.filter == nil ? "Здесь ничего не нашлось" : "Ничего не подходит под поиск или фильтр")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                        ForEach(shown, id: \.0) { g in
                            GroupHeader(section: section, title: g.0, items: g.1)
                            ForEach(g.1) { it in
                                ItemRow(section: section, item: it)
                                Divider().padding(.leading, 52)
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
            }
            Divider()
            footer
        }
        .sheet(isPresented: $store.confirmOpen) { ConfirmSheet(section: section, adminPaths: $adminPaths, showResults: $showResults) }
        .sheet(isPresented: $showResults) { ResultsSheet() }
    }

    var footer: some View {
        let sel = store.selectedItems(section)
        let visible = Set(list.map { $0.id })
        let hidden = sel.filter { !visible.contains($0.id) }.count
        let amount = section == .launch ? "" : " на \(human(totalSize(sel)))"
        return HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(sel.isEmpty ? "Ничего не выбрано" : "Выбрано: \(sel.count) шт.\(amount)").font(.callout.bold())
                Text(hidden > 0 ? "Из них скрыто поиском или фильтром: \(hidden)" : "По умолчанию отмечено только «безопасно».")
                    .font(.caption).foregroundStyle(hidden > 0 ? .orange : .secondary)
            }
            Spacer()
            Button("Снять все") { store.selected.subtract(store.allItems(section).map { $0.id }) }.disabled(sel.isEmpty)
            Button { store.confirmOpen = true } label: { Label("Переместить в Корзину…", systemImage: "trash") }
                .buttonStyle(.borderedProminent).disabled(sel.isEmpty)
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
    }
}

struct GroupHeader: View {
    @EnvironmentObject var store: Store
    let section: Section
    let title: String
    let items: [CleanItem]
    var body: some View {
        HStack {
            Text(title).font(.headline)
            Text(section == .launch ? "\(items.count) шт." : human(totalSize(items))).foregroundStyle(.secondary).monospacedDigit()
            Spacer()
            let safe = items.filter { $0.safeToSelect }
            if !safe.isEmpty {
                let all = safe.allSatisfy { store.selected.contains($0.id) }
                Button(all ? "снять все" : "отметить безопасные") {
                    if all { store.selected.subtract(items.map { $0.id }) } else { store.selected.formUnion(safe.map { $0.id }) }
                }.buttonStyle(.link).font(.caption)
            }
        }
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 6)
        .background(Color.secondary.opacity(0.06))
    }
}

struct SafetyTag: View {
    let safety: Safety
    var body: some View {
        Label(safety.title, systemImage: safety.icon).labelStyle(.titleAndIcon).font(.caption2.bold())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(safety.color.opacity(0.18)))
            .foregroundStyle(safety.color)
            .fixedSize()
    }
}

struct ItemRow: View {
    @EnvironmentObject var store: Store
    let section: Section
    let item: CleanItem

    var body: some View {
        let open = store.expanded.contains(item.id)
        return HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(get: { store.selected.contains(item.id) },
                                     set: { if $0 { store.selected.insert(item.id) } else { store.selected.remove(item.id) } }))
                .toggleStyle(.checkbox).labelsHidden().disabled(!item.selectable).padding(.top, 2)
                .accessibilityLabel("Отметить: \(item.title)")
            Button {
                if open { store.expanded.remove(item.id) } else { store.expanded.insert(item.id) }
            } label: {
                Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                    .frame(width: 14, height: 18).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel((open ? "Свернуть подробности: " : "Подробности: ") + item.title)
            if let ip = item.iconPath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: ip)).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title).font(.body.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    SafetyTag(safety: item.safety)
                    if !item.badge.isEmpty {
                        Text(item.badge).font(.caption2.bold()).lineLimit(1).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.blue.opacity(0.15))).foregroundStyle(.blue)
                    }
                    if item.needsAdmin && item.selectable {
                        Image(systemName: "lock").font(.caption).foregroundStyle(.secondary).help("Понадобится пароль администратора")
                            .accessibilityLabel("Понадобится пароль администратора")
                    }
                }
                if !item.detail.isEmpty {
                    Text(item.detail).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(open ? nil : item.safety == .never ? 2 : 1).fixedSize(horizontal: false, vertical: true)
                }
                if open {
                    if !item.subtitle.isEmpty { Text(item.subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                    if !item.dateLabel.isEmpty {
                        Text("\(item.dateLabel): \(item.date.map { ageText($0) } ?? "неизвестно")").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(item.paths.isEmpty && item.id.hasPrefix("/") ? [item.id] : item.paths, id: \.self) { p in
                        Text(tildePath(p)).font(.caption.monospaced()).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                }
            }
            Spacer(minLength: 12)
            if section != .launch {
                Text(item.denied && item.size == 0 ? "нет доступа" : human(item.size) + (item.denied ? "+" : ""))
                    .font(.body.weight(.semibold)).monospacedDigit().fixedSize()
                    .help(item.denied ? "Часть закрыта macOS: реальный размер больше" : "")
            }
            Group {
                if let p = item.paths.first ?? (exists(item.id) ? item.id : nil) {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) } label: {
                        Image(systemName: "magnifyingglass")
                    }.buttonStyle(.borderless).help("Показать в Finder").accessibilityLabel("Показать в Finder: \(item.title)")
                } else {
                    Color.clear
                }
            }
            .frame(width: 20, height: 18)
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .opacity(item.safety == .never ? 0.7 : 1)
    }
}

// MARK: - Подтверждение и результат

struct ConfirmSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let section: Section
    @Binding var adminPaths: [String]
    @Binding var showResults: Bool
    @State private var holders: [String] = []

    func rows(_ list: [CleanItem]) -> some View {
        ForEach(list) { it in
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(it.title).bold()
                    ForEach(it.paths.filter { !isProtected($0) }, id: \.self) { p in
                        Text(tildePath(p)).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer()
                if section != .launch { Text(human(it.size)).monospacedDigit() }
            }
            Divider()
        }
    }

    var body: some View {
        let sel = store.selectedItems(section)
        let paths = uniqueTopPaths(sel.flatMap { $0.paths }).filter { !isProtected($0) }
        let amount = section == .launch ? "" : " на \(human(totalSize(sel)))"
        let running = sel.filter { $0.running }
        let check = sel.filter { $0.safety != .safe }
        let safe = sel.filter { $0.safety == .safe }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Переместить в Корзину \(sel.count) шт.\(amount)?").font(.title3.bold())
            Text("Файлы не стираются: они окажутся в Корзине, оттуда их можно вернуть. Место освободится, когда очистите Корзину.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !running.isEmpty {
                Label("Сейчас запущены: \(running.map { $0.title }.joined(separator: ", ")). Лучше сначала их закрыть.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            if !holders.isEmpty {
                Label("Эти файлы сейчас открыты программами: \(holders.prefix(6).joined(separator: ", ")). Лучше сначала закрыть их.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if !check.isEmpty {
                        Label("Проверьте перед удалением: \(check.count) шт.", systemImage: Safety.check.icon).font(.headline).foregroundStyle(.orange)
                        rows(check)
                    }
                    if !safe.isEmpty {
                        Label("Безопасно: \(safe.count) шт.", systemImage: Safety.safe.icon).font(.headline).foregroundStyle(.green)
                        rows(safe)
                    }
                }
            }
            .frame(minHeight: 160, maxHeight: 360)
            if sel.contains(where: { $0.needsAdmin }) {
                Text("Часть путей принадлежит системе: для них macOS сама покажет окно пароля администратора. Пароль вводите вы, программа его не видит.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text("Всего путей: \(paths.count)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Переместить в Корзину") {
                    let admin = store.trash(sel)
                    if !admin.isEmpty { store.trashAsAdmin(admin) }
                    store.selected.subtract(sel.map { $0.id })
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showResults = true }
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(20).frame(width: 640)
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            let paths = sel.flatMap { $0.paths }
            holders = await Task.detached { programsHolding(paths) }.value
        }
    }
}

struct ResultsSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let ok = store.lastResults.filter { $0.ok }
        let bad = store.lastResults.filter { !$0.ok }
        let restored = ok.contains { $0.message == "возвращено" }
        let canUndo = ok.contains { $0.resultURL != nil }
        VStack(alignment: .leading, spacing: 10) {
            Text(restored ? "Возвращено на место: \(ok.count) шт." + (bad.isEmpty ? "" : ", не получилось \(bad.count)")
                 : bad.isEmpty ? "Готово: в Корзине \(ok.count) шт." : "В Корзине \(ok.count), не получилось \(bad.count)").font(.title3.bold())
            Text(restored ? "Идет повторная проверка." : "Свободно сейчас: \(human(store.free)). Чтобы место освободилось, очистите Корзину (Finder → Очистить Корзину).")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(store.lastResults) { r in
                        HStack(alignment: .top) {
                            Image(systemName: r.ok ? "checkmark.circle.fill" : "xmark.octagon.fill").foregroundStyle(r.ok ? .green : .red)
                                .accessibilityLabel(r.ok ? "Получилось" : "Не получилось")
                            Text(tildePath(r.path)).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(r.message).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }.frame(maxHeight: 300)
            HStack {
                Button("Открыть Корзину") { NSWorkspace.shared.open(URL(fileURLWithPath: H(".Trash"))) }
                if canUndo { Button("Вернуть последнее удаление") { Task { await store.undoLast() } } }
                Spacer()
                Button("Закрыть") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
