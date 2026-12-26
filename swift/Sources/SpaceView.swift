import SwiftUI
import AppKit

// MARK: - Куда ушло место (только просмотр)

private func showInFinder(_ p: String) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }

private struct FinderButton: View {
    let path: String
    var body: some View {
        Button { showInFinder(path) } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.borderless).help("Показать в Finder")
            .accessibilityLabel("Показать в Finder: \(tildePath(path))")
    }
}

struct SpaceView: View {
    @EnvironmentObject var store: Store

    struct Row: Identifiable { var id: String { node.path }; let node: SpaceNode; let depth: Int }

    func rows(_ m: SpaceMap) -> [Row] {
        var out: [Row] = []
        func add(_ n: SpaceNode, _ d: Int) {
            out.append(Row(node: n, depth: d))
            if store.spaceExpanded.contains(n.path) { n.children.forEach { add($0, d + 1) } }
        }
        m.roots.forEach { add($0, 0) }
        return out
    }

    var body: some View {
        if let m = store.spaceMap {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if store.spaceScanning { progressLine }
                    growthCard(m).card()
                    balanceCard(m.balance).card()
                    tree(m).card()
                }
                .padding(20)
            }
        } else {
            VStack(spacing: 10) {
                Spacer()
                if store.spaceScanning || store.scanning {
                    progressLine
                    Text("Обход диска идет после основной проверки и может занять несколько минут.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Карта появится после проверки").foregroundStyle(.secondary)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    var progressLine: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(store.spaceScanning ? store.spaceProgress : "Сначала идет основная проверка…").font(.callout).foregroundStyle(.secondary)
        }
    }

    func growthCard(_ m: SpaceMap) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Что выросло").font(.headline)
            if let t = m.previousTime {
                if m.growth.isEmpty {
                    Text("С проверки \(ruDateTime.string(from: t)) ни одна папка не выросла на 200 МБ и больше.").foregroundStyle(.secondary)
                } else {
                    Text("По сравнению с проверкой \(ruDateTime.string(from: t))").font(.caption).foregroundStyle(.secondary)
                    ForEach(m.growth.prefix(15)) { g in
                        HStack(spacing: 8) {
                            Text(tildePath(g.path)).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text((g.isNew ? "не меньше +" : "+") + human(g.growth)).bold().monospacedDigit()
                            Text("сейчас \(human(g.size))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                .frame(width: 110, alignment: .trailing)
                            FinderButton(path: g.path)
                        }
                    }
                }
            } else {
                Text("Сравнивать пока не с чем: сравнение появится после следующей проверки.").foregroundStyle(.secondary)
            }
        }
    }

    func line(_ title: String, _ value: String, _ note: String = "", bold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack {
                Text(title).fontWeight(bold ? .semibold : .regular)
                Spacer()
                Text(value).fontWeight(bold ? .semibold : .regular).monospacedDigit()
            }
            if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }

    func balanceCard(_ b: SpaceBalance) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Сверка").font(.headline)
            line("Занято на диске", human(b.used), bold: true)
            line("Найдено в папках", human(b.folders))
            line("Другие тома диска", human(b.otherVolumes), b.volumes.map { "\($0.name): \(human($0.bytes))" }.joined(separator: " · "))
            if b.overcount > 0 {
                line("Папки в сумме больше занятого", human(b.overcount),
                     "Из-за клонов APFS: копии файлов делят одно место на диске, а в папках посчитаны каждая.")
            } else {
                line("Не видно программе", human(b.unseen),
                     "Закрытые macOS папки, снимки Time Machine, служебные данные файловой системы. С «Полным доступом к диску» этот остаток меньше.")
            }
            Divider()
            line("Локальные снимки Time Machine", b.snapshots.map { "\($0) шт." } ?? "неизвестно")
            line("macOS освободит сама", human(b.purgeable), "Уже входит в занятое: эти файлы macOS удалит, когда понадобится место.")
        }
    }

    func tree(_ m: SpaceMap) -> some View {
        let whole = max(m.balance.used, 1)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Крупные папки и файлы (от 200 МБ)").font(.headline)
            Text("Только просмотр: здесь ничего не удаляется. «+» у размера: часть закрыта macOS.").font(.caption).foregroundStyle(.secondary)
            ForEach(rows(m)) { r in
                let open = store.spaceExpanded.contains(r.node.path)
                HStack(spacing: 8) {
                    Group {
                        if r.node.children.isEmpty {
                            Color.clear
                        } else {
                            Button {
                                if open { store.spaceExpanded.remove(r.node.path) } else { store.spaceExpanded.insert(r.node.path) }
                            } label: {
                                Image(systemName: open ? "chevron.down" : "chevron.right").frame(width: 14, height: 18).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel((open ? "Свернуть " : "Раскрыть ") + r.node.title)
                        }
                    }
                    .frame(width: 14, height: 18)
                    Image(systemName: r.node.isDir ? "folder" : "doc").foregroundStyle(.secondary).frame(width: 18)
                    Text(r.node.title).lineLimit(1).truncationMode(.middle).fontWeight(r.depth == 0 ? .semibold : .regular)
                        .help(tildePath(r.node.path))
                    Spacer(minLength: 8)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.15))
                        Capsule().fill(Color.accentColor).frame(width: max(120 * min(Double(r.node.size) / Double(whole), 1), 2))
                    }
                    .frame(width: 120, height: 6)
                    .accessibilityHidden(true)
                    Text(human(r.node.size) + (r.node.denied ? "+" : "")).monospacedDigit().frame(width: 90, alignment: .trailing)
                    FinderButton(path: r.node.path)
                }
                .padding(.leading, CGFloat(r.depth) * 18)
                .padding(.vertical, 2)
            }
        }
    }
}
