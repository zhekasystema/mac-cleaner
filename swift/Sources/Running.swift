import Foundation
import AppKit
import Darwin

/// Что сейчас запущено: программы с окнами и фоновые процессы.
struct RunningSet {
    var bundleIDs: Set<String> = []
    var tokens: Set<String> = []      // имена процессов, программ и части bundle id после norm()
    var names: [String] = []          // имена программ после norm()

    /// Части bundle id и имена, по которым программу не опознать.
    static let generic: Set<String> = ["com", "org", "net", "ru", "io", "de", "co", "ai", "app", "me", "us", "apple", "desktop",
                                       "helper", "mac", "macos", "agent", "client", "electron", "launcher", "service", "updater"]
    /// Имя папки кэша не совпадает с именем программы.
    static let aliases: [String: String] = ["mozilla": "firefox", "claude-cli-nodejs": "claude", "claude-hostloop-plugins": "claude",
                                            "codex-runtimes": "codex", "ms-playwright": "playwright"]

    func has(bundleID: String) -> Bool {
        let b = bundleID.lowercased()
        return bundleIDs.contains { b == $0 || b.hasPrefix($0 + ".") }
    }

    /// Имя папки: bundle id или просто google, yandex, firefox, ollama, codex, termius-updater.
    func has(folder: String) -> Bool {
        var low = folder.lowercased()
        if looksLikeBundleID(low) { return has(bundleID: low) }
        low = RunningSet.aliases[low] ?? low
        if low.hasSuffix("-updater") {
            let n = norm(String(low.dropLast("-updater".count)))
            return tokens.contains(n) || tokens.contains { $0.count >= 4 && n.contains($0) }
        }
        let n = norm(low)
        guard n.count >= 3, !RunningSet.generic.contains(n) else { return false }
        return tokens.contains(n) || (n.count >= 5 && names.contains { $0.hasPrefix(n) })
    }

    /// По пути внутри Library/Caches, ~/.cache, Application Support, ~/.ollama или папок Xcode.
    func has(path: String) -> Bool {
        if path.hasPrefix(H("Library/Developer/")) { return tokens.contains("xcode") || tokens.contains("simulator") }
        if path.hasPrefix(H(".ollama")) { return tokens.contains("ollama") }
        for root in [H("Library/Caches"), H(".cache"), H("Library/Application Support")] where path.hasPrefix(root + "/") {
            let first = path.dropFirst(root.count + 1).split(separator: "/").first.map(String.init) ?? ""
            return has(folder: first)
        }
        return false
    }

    static func current() -> RunningSet {
        var r = RunningSet()
        func add(_ s: String) {
            let n = norm(s)
            if n.count >= 3 && !generic.contains(n) { r.tokens.insert(n) }
        }
        for a in NSWorkspace.shared.runningApplications {
            // системные службы Apple не считаем: они запущены всегда
            if a.bundleURL?.path.hasPrefix("/System/") == true { continue }
            if let b = a.bundleIdentifier {
                r.bundleIDs.insert(b.lowercased())
                if !b.lowercased().hasPrefix("com.apple.") { b.split(separator: ".").forEach { add(String($0)) } }
            }
            if let n = a.localizedName { add(n); r.names.append(norm(n)) }
        }
        // фоновые процессы без окна (ollama serve, codex в терминале)
        var pids = [pid_t](repeating: 0, count: 8192)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var buf = [CChar](repeating: 0, count: 4096)
        for pid in pids.prefix(Int(max(count, 0))) where pid > 0 {
            guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { continue }
            let path = String(cString: buf)
            if path.hasPrefix("/System/") || path.hasPrefix("/usr/libexec/") || path.hasPrefix("/usr/sbin/") { continue }
            add((path as NSString).lastPathComponent)
        }
        return r
    }
}

// MARK: - Открытые файлы

struct OpenFile { let command: String; let path: String }

/// Открытые сейчас файлы (один запуск lsof). nil: lsof не ответил вовремя.
func openFiles(timeout: Double = 20) -> [OpenFile]? {
    let pr = Process()
    pr.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
    pr.arguments = ["-nP", "-b", "-w", "-Fcn"]   // без поиска имен в сети: иначе десятки секунд
    let pipe = Pipe(); pr.standardOutput = pipe; pr.standardError = FileHandle.nullDevice
    do { try pr.run() } catch { return nil }
    var data = Data()
    let finished = DispatchSemaphore(value: 0)
    DispatchQueue.global().async {
        data = pipe.fileHandleForReading.readDataToEndOfFile()
        finished.signal()
    }
    if finished.wait(timeout: .now() + timeout) == .timedOut { pr.terminate(); return nil }
    pr.waitUntilExit()
    var out: [OpenFile] = []
    var command = ""
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
        if line.hasPrefix("c") { command = String(line.dropFirst()) }
        else if line.hasPrefix("n/") { out.append(OpenFile(command: command, path: String(line.dropFirst()))) }
    }
    return out.isEmpty ? nil : out
}

/// Программы, у которых открыты файлы внутри этих путей.
func programsHolding(_ paths: [String]) -> [String] {
    guard let open = openFiles(timeout: 8) else { return [] }
    let roots = paths.map { realPath($0) }
    var names = Set<String>()
    for f in open where !names.contains(f.command) {
        if roots.contains(where: { f.path == $0 || f.path.hasPrefix($0 + "/") }) { names.insert(f.command) }
    }
    return names.sorted()
}
