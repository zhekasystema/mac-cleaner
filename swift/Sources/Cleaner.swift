import Foundation

struct TrashOutcome: Identifiable {
    let id = UUID()
    var path: String
    var ok: Bool
    var message: String
    var resultURL: URL? = nil
    var size: Int64 = 0
}

/// Убирает вложенные и повторяющиеся пути (если выбрана папка и что-то внутри нее — берем только папку).
func uniqueTopPaths(_ paths: [String]) -> [String] {
    let sorted = Array(Set(paths)).sorted { $0.count < $1.count }
    var out: [String] = []
    for p in sorted where !out.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) { out.append(p) }
    return out
}

enum Cleaner {
    /// Единственный путь удаления — и для кнопки, и для самопроверки.
    /// Только в Корзину. Запретный список проверяется еще раз прямо здесь.
    static func moveToTrash(_ paths: [String], sizes: [String: Int64] = [:]) -> (done: [TrashOutcome], needAdmin: [String]) {
        var done: [TrashOutcome] = []
        var needAdmin: [String] = []
        for p in uniqueTopPaths(paths) {
            if isProtected(p) {
                done.append(TrashOutcome(path: p, ok: false, message: "под защитой (запретный список) — не тронуто")); continue
            }
            guard FileManager.default.fileExists(atPath: p) || (try? FileManager.default.destinationOfSymbolicLink(atPath: p)) != nil else {
                done.append(TrashOutcome(path: p, ok: false, message: "уже нет на диске")); continue
            }
            do {
                var result: NSURL?
                try FileManager.default.trashItem(at: URL(fileURLWithPath: p), resultingItemURL: &result)
                done.append(TrashOutcome(path: p, ok: true, message: "в Корзине", resultURL: result as URL?, size: sizes[p] ?? 0))
            } catch {
                let ns = error as NSError
                let perm = ns.code == NSFileWriteNoPermissionError || ns.code == NSFileReadNoPermissionError
                    || (ns.userInfo[NSUnderlyingErrorKey] as? NSError).map { $0.domain == NSPOSIXErrorDomain && ($0.code == Int(EACCES) || $0.code == Int(EPERM)) } == true
                if perm { needAdmin.append(p) }
                else { done.append(TrashOutcome(path: p, ok: false, message: ns.localizedDescription)) }
            }
        }
        return (done, needAdmin)
    }

    /// Возврат из Корзины на прежнее место. Только если там ничего нет: чужое не перезаписываем.
    static func restore(_ outcomes: [TrashOutcome]) -> [TrashOutcome] {
        let fm = FileManager.default
        func present(_ p: String) -> Bool { fm.fileExists(atPath: p) || (try? fm.destinationOfSymbolicLink(atPath: p)) != nil }
        return outcomes.filter { $0.ok }.map { o in
            var r = o
            r.resultURL = nil
            guard let from = o.resultURL else { r.ok = false; r.message = "не вернуть: перенесено с паролем администратора, достаньте из Корзины"; return r }
            if present(o.path) { r.ok = false; r.message = "на прежнем месте уже есть файл, оставлено в Корзине"; return r }
            do { try fm.moveItem(at: from, to: URL(fileURLWithPath: o.path)); r.message = "возвращено" }
            catch { r.ok = false; r.message = error.localizedDescription }
            return r
        }
    }

    /// Пути, принадлежащие системе: перенос в Корзину через штатное окно пароля macOS.
    /// Пароль вводит владелец сам; программа его не видит.
    static func appleScriptForAdminTrash(_ paths: [String]) -> String {
        func lit(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let stamp = Int(Date().timeIntervalSince1970)
        var lines = ["set cmd to \"\""]
        for (i, p) in paths.enumerated() {
            let name = (p as NSString).lastPathComponent
            let dest = H(".Trash/\(name) (Mac Cleaner \(stamp)-\(i))")
            lines.append("set cmd to cmd & \"/bin/mv -n \" & quoted form of \(lit(p)) & \" \" & quoted form of \(lit(dest)) & \" ; \"")
        }
        lines.append("do shell script cmd with administrator privileges")
        return lines.joined(separator: "\n")
    }

    static func moveToTrashAsAdmin(_ paths: [String], sizes: [String: Int64] = [:]) -> [TrashOutcome] {
        let safe = paths.filter { !isProtected($0) }
        guard !safe.isEmpty else { return [] }
        var err: NSDictionary?
        let script = NSAppleScript(source: appleScriptForAdminTrash(safe))
        _ = script?.executeAndReturnError(&err)
        return safe.map { p in
            let gone = !FileManager.default.fileExists(atPath: p)
            return TrashOutcome(path: p, ok: gone, message: gone ? "в Корзине (с паролем администратора)"
                                : (err?[NSAppleScript.errorMessage] as? String ?? "не удалось"), size: gone ? sizes[p] ?? 0 : 0)
        }
    }
}
