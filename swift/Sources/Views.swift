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
                                if s != .overview && !store.scanning && store.lastScan != nil {
                                    Text(human(store.sectionTotal(s))).font(.caption).monospacedDigit()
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
                    default: ItemsView(section: store.section)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 980, minHeight: 640)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct Header: View {
    @EnvironmentObject var store: Store
    var subtitle: String {
        switch store.section {
        case .overview: return "Свободное место, рост с прошлого раза и тревоги"
        case .apps: return "Программы вместе с их данными, дата запуска, Intel / Apple Silicon"
        case .caches: return "Кэши программ: что это и что будет после удаления"
        case .downloads: return "Папка «Загрузки»: установщики и большие файлы"
        case .dev: return "Xcode, симуляторы, npm, Gradle, Homebrew, pip, ~/.cache"
        case .large: return "Ваши файлы от 500 МБ и файлы от 100 МБ, не открывавшиеся больше года"
        case .launch: return "Что запускается само при входе и старте Mac"
        }
    }
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.section.title).font(.title2.bold())
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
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

struct OverviewView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                diskCard
                if !store.alerts.isEmpty || store.lastScan != nil { alertsCard }
                sectionsGrid
                if store.lockedContainers > 0 { containersNote }
                Text("Программа работает без интернета. Удаляет только по кнопке, после подтверждения и только в Корзину. Запретный список (криптокошельки, CryptoPro, виртуальные машины Claude и ваши пути из never-touch.txt) не показывается и проверяется ещё раз перед удалением.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
    }

    var diskCard: some View {
        let used = max(store.total - store.free, 0)
        let frac = store.total > 0 ? Double(used) / Double(store.total) : 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Свободно").font(.headline).foregroundStyle(.secondary)
                Text(human(store.free)).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                Text("из \(human(store.total))").foregroundStyle(.secondary)
                Spacer()
                if let p = store.previous {
                    VStack(alignment: .trailing) {
                        let d = store.free - p.free
                        Text(abs(d) < 1024 * 1024 ? "без изменений" : (d >= 0 ? "свободного места больше на \(human(d))" : "свободного места меньше на \(human(-d))"))
                            .font(.callout.bold()).foregroundStyle(d < -(1024 * 1024 * 1024) ? .red : .primary)
                        Text("с прошлой проверки \(ruDateTime.string(from: p.time))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.15))
                    RoundedRectangle(cornerRadius: 6).fill(frac > 0.9 ? Color.red : Color.accentColor).frame(width: g.size.width * frac)
                }
            }.frame(height: 14)
            Text("Занято \(human(used)) · диск /System/Volumes/Data").font(.caption).foregroundStyle(.secondary)
        }
        .padding(16).background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.07)))
    }

    var alertsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Тревоги").font(.headline)
            if store.alerts.isEmpty {
                Label("Всё спокойно: лог MySQL не растёт, плагин СБИС не вернулся, новых файлов автозапуска нет.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
            }
            ForEach(store.alerts) { a in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: a.level == .never ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(a.level == .never ? .red : .orange).font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.title).bold()
                        Text(a.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if let p = a.path, exists(p) {
                        Button("Показать") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
                    }
                }
            }
        }
        .padding(16).background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.07)))
    }

    var sectionsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
            ForEach(Section.allCases.filter { $0 != .overview }) { s in
                Button { store.section = s } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(s.title, systemImage: s.icon).font(.headline)
                        Text(human(store.sectionTotal(s))).font(.title2.bold()).monospacedDigit()
                        let safe = store.sectionSafe(s)
                        Text(safe > 0 ? "безопасно освободить: \(human(safe))" : "решаете сами")
                            .font(.caption).foregroundStyle(safe > 0 ? .green : .secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14).background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.07)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    var containersNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                Text("macOS закрывает данные \(store.lockedContainers) контейнеров программ").bold()
                Text("Без «Полного доступа к диску» их размер не узнать — честно пишем «нет доступа». Посмотреть можно в Системные настройки → Основные → Хранилище; или выдайте программе Mac Cleaner «Полный доступ к диску».")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Открыть «Хранилище»") { openURL("x-apple.systempreferences:com.apple.settings.Storage") }
                    Button("Открыть «Полный доступ к диску»") { openURL("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") }
                }
            }
        }
        .padding(16).background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.07)))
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
        let l = store.list(section)
        switch store.sortMode {
        case 1: return l.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        case 2: return l.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        default:
            if section == .launch {  // у автозапуска размер ни о чём не говорит: новые сверху, потом по имени
                return l.sorted { ($0.badge.contains("новый") ? 0 : 1, $0.title.lowercased()) < ($1.badge.contains("новый") ? 0 : 1, $1.title.lowercased()) }
            }
            return l.sorted { $0.size > $1.size }
        }
    }

    var groups: [(String, [CleanItem])] {
        var order: [String] = []
        var d: [String: [CleanItem]] = [:]
        for it in list { if d[it.group] == nil { order.append(it.group) }; d[it.group, default: []].append(it) }
        // группа «не трогать» — в конец
        // группы с «безопасно» — сверху, «не трогать» — в конец
        func rank(_ g: String) -> Int { d[g]!.allSatisfy { $0.safety == .never } ? 2 : d[g]!.contains { $0.safety == .safe } ? 0 : 1 }
        if section != .launch {
            let idx = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
            order.sort { (rank($0), idx[$0]!) < (rank($1), idx[$1]!) }
        }
        return order.map { ($0, d[$0]!) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if section == .apps {
                    Picker("", selection: $store.appsTab) {
                        Text("Установленные (\(store.items[.apps]?.count ?? 0))").tag(0)
                        Text("Остатки удалённых (\(store.remnants.count))").tag(1)
                    }.pickerStyle(.segmented).frame(width: 380)
                }
                Spacer()
                Picker("Сортировка", selection: $store.sortMode) {
                    Text(section == .launch ? "новые сверху" : "по размеру").tag(0); Text(section == .apps ? "по дате запуска" : "по дате").tag(1); Text("по имени").tag(2)
                }.frame(width: 240)
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            Divider()
            if store.scanning && list.isEmpty {
                Spacer(); ProgressView("Сканирую…"); Spacer()
            } else if list.isEmpty {
                Spacer()
                Text(store.lastScan == nil ? "Ещё не проверено" : "Здесь ничего не нашлось").foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                        ForEach(groups, id: \.0) { g in
                            GroupHeader(title: g.0, items: g.1)
                            ForEach(g.1) { it in
                                ItemRow(item: it)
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
        let sum = totalSize(Array(sel))
        return HStack {
            Text(sel.isEmpty ? "Ничего не выбрано" : "Выбрано: \(sel.count) на \(human(sum))").font(.callout.bold())
            Text("По умолчанию отмечено только «безопасно».").font(.caption).foregroundStyle(.secondary)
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
    let title: String
    let items: [CleanItem]
    var body: some View {
        HStack {
            Text(title).font(.headline)
            Text(human(totalSize(items))).foregroundStyle(.secondary).monospacedDigit()
            Spacer()
            let selectable = items.filter { $0.selectable }
            if !selectable.isEmpty {
                let all = selectable.allSatisfy { store.selected.contains($0.id) }
                Button(all ? "снять все" : "отметить все") {
                    if all { store.selected.subtract(selectable.map { $0.id }) } else { store.selected.formUnion(selectable.map { $0.id }) }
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
        Text(safety.title).font(.caption2.bold())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(safety.color.opacity(0.18)))
            .foregroundStyle(safety.color)
    }
}

struct ItemRow: View {
    @EnvironmentObject var store: Store
    let item: CleanItem
    @State private var expanded = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(get: { store.selected.contains(item.id) },
                                     set: { if $0 { store.selected.insert(item.id) } else { store.selected.remove(item.id) } }))
                .toggleStyle(.checkbox).labelsHidden().disabled(!item.selectable).padding(.top, 2)
            if let ip = item.iconPath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: ip)).resizable().frame(width: 28, height: 28)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title).font(.body.weight(.semibold)).lineLimit(1)
                    SafetyTag(safety: item.safety)
                    if !item.badge.isEmpty {
                        Text(item.badge).font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.blue.opacity(0.15))).foregroundStyle(.blue)
                    }
                    if item.needsAdmin && item.selectable {
                        Image(systemName: "lock").font(.caption).foregroundStyle(.secondary).help("Понадобится пароль администратора")
                    }
                }
                if !item.subtitle.isEmpty { Text(item.subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
                if !item.detail.isEmpty { Text(item.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                if item.paths.count == 1 {
                    Text(tildePath(item.paths[0])).font(.caption.monospaced()).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                } else if item.paths.count > 1 {
                    Button(expanded ? "скрыть пути" : "что уйдёт в Корзину (\(item.paths.count))") { expanded.toggle() }
                        .buttonStyle(.link).font(.caption)
                    if expanded {
                        ForEach(item.paths, id: \.self) { p in
                            Text(tildePath(p)).font(.caption.monospaced()).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 3) {
                Text(item.denied && item.size == 0 ? "нет доступа" : human(item.size) + (item.denied ? "+" : ""))
                    .font(.body.weight(.semibold)).monospacedDigit()
                    .help(item.denied ? "Часть закрыта macOS — реальный размер больше" : "")
                if !item.dateLabel.isEmpty {
                    Text("\(item.dateLabel): \(item.date.map { ageText($0) } ?? "неизвестно")").font(.caption).foregroundStyle(.secondary)
                }
                if let p = item.paths.first ?? (exists(item.id) ? item.id : nil) {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) } label: {
                        Image(systemName: "magnifyingglass")
                    }.buttonStyle(.borderless).help("Показать в Finder")
                }
            }
            .frame(minWidth: 130, alignment: .trailing)
        }
        .padding(.horizontal, 20).padding(.vertical, 9)
        .opacity(item.safety == .never ? 0.6 : 1)
    }
}

// MARK: - Подтверждение и результат

struct ConfirmSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let section: Section
    @Binding var adminPaths: [String]
    @Binding var showResults: Bool

    var body: some View {
        let sel = store.selectedItems(section)
        let paths = uniqueTopPaths(sel.flatMap { $0.paths }).filter { !isProtected($0) }
        let sum = totalSize(Array(sel))
        let running = sel.filter { $0.badge.contains("запущена") }
        VStack(alignment: .leading, spacing: 12) {
            Text("Переместить в Корзину \(sel.count) шт. на \(human(sum))?").font(.title3.bold())
            Text("Файлы не стираются: они окажутся в Корзине, оттуда их можно вернуть. Место освободится, когда очистите Корзину.")
                .font(.callout).foregroundStyle(.secondary)
            if !running.isEmpty {
                Label("Сейчас запущены: \(running.map { $0.title }.joined(separator: ", ")). Лучше сначала их закрыть.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.callout)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(sel) { it in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(it.title).bold()
                                ForEach(it.paths.filter { !isProtected($0) }, id: \.self) { p in
                                    Text(tildePath(p)).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                }
                            }
                            Spacer()
                            Text(human(it.size)).monospacedDigit()
                        }
                        Divider()
                    }
                }
            }
            .frame(minHeight: 160, maxHeight: 360)
            if sel.contains(where: { $0.needsAdmin }) {
                Text("Часть путей принадлежит системе: для них macOS сама покажет окно пароля администратора. Пароль вводите вы, программа его не видит.")
                    .font(.caption).foregroundStyle(.secondary)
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
    }
}

struct ResultsSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let ok = store.lastResults.filter { $0.ok }
        let bad = store.lastResults.filter { !$0.ok }
        VStack(alignment: .leading, spacing: 10) {
            Text(bad.isEmpty ? "Готово: в Корзине \(ok.count) шт." : "В Корзине \(ok.count), не получилось \(bad.count)").font(.title3.bold())
            Text("Свободно сейчас: \(human(store.free)). Чтобы место освободилось, очистите Корзину (Finder → Очистить Корзину).")
                .font(.callout).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(store.lastResults) { r in
                        HStack(alignment: .top) {
                            Image(systemName: r.ok ? "checkmark.circle.fill" : "xmark.octagon.fill").foregroundStyle(r.ok ? .green : .red)
                            Text(tildePath(r.path)).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(r.message).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }.frame(maxHeight: 300)
            HStack { Spacer(); Button("Закрыть") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20).frame(width: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
