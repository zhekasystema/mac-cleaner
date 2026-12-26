import Foundation

// MARK: - Защищенные программы: VPN, прокси, менеджеры паролей, доступ к серверам

/// Группа программ, чьи файлы не удаляются: по куску имени папки или файла и с понятной причиной.
struct ProtectedGroup {
    let names: [String]              // куски имен в нижнем регистре
    let reason: String
    var allowCaches = false          // кэш в ~/Library/Caches чистить можно
}

let PROTECTED_GROUPS: [ProtectedGroup] = [
    // раньше общего «vpn»: у Termius своя причина
    ProtectedGroup(names: ["termius"],
                   reason: "Termius: здесь хосты, SSH-ключи и пароли к серверам. Чистить можно только кэш.",
                   allowCaches: true),
    ProtectedGroup(names: ["amnezia", "rubilnik", "wireguard", "openvpn", "org.openvpn.client.app", "tunnelblick", "viscosity", "getoutline",
                           "outline-manager", "v2ray", "v2box", "hiddify", "su.ffg.happ", "streisand", "foxray", "nekoray",
                           "nekobox", "karing", "sing-box", "clash", "shadowsocks", "mullvad", "protonvpn", "nordvpn", "windscribe",
                           "tailscale", "zerotier", "speedify", "com.apple.networkextension", "vpn"],
                   reason: "Настройки VPN или прокси: здесь список серверов и ключи доступа. После удаления все пришлось бы настраивать заново."),
    ProtectedGroup(names: ["agilebits", "onepassword", "1password", "bitwarden", "keepass", "dashlane", "lastpass", "enpass"],
                   reason: "Менеджер паролей: здесь может лежать база паролей или ключ входа в нее."),
]

/// Папки с ключами: не трогаются целиком.
let KEY_DIRS: [(String, String)] = [
    (H(".ssh"), "SSH-ключи доступа к серверам."),
    (H(".gnupg"), "Ключи GnuPG для шифрования и подписи."),
    (H(".aws"), "Ключи доступа к Amazon Web Services."),
    (H(".kube"), "Доступ к кластерам Kubernetes."),
    (H("Library/Keychains"), "Связка ключей macOS: пароли и сертификаты."),
]

/// Где имена проверяются. Вне этих мест (например, установщик в «Загрузках») защита по имени не действует.
private let PROTECTION_ROOTS: [String] = [H("Library"), "/Library", "/Applications", H("Applications"), H(".config")]

/// Защищен сам путь или папка, внутри которой он лежит.
func ownProtectionReason(_ path: String) -> String? {
    let low = (path as NSString).standardizingPath.lowercased()
    for (d, why) in KEY_DIRS {
        let k = d.lowercased()
        if low == k || low.hasPrefix(k + "/") { return why }
    }
    let cachesRoot = H("Library/Caches").lowercased() + "/"
    for root in PROTECTION_ROOTS {
        let r = root.lowercased() + "/"
        guard low.hasPrefix(r) else { continue }
        let parts = low.dropFirst(r.count).split(separator: "/")
        for g in PROTECTED_GROUPS {
            if g.allowCaches && low.hasPrefix(cachesRoot) { continue }
            if parts.contains(where: { part in g.names.contains { part.contains($0) } }) { return g.reason }
        }
    }
    return nil
}

/// Папки, внутрь которых заглядываем (на 2 уровня): удалить их целиком значит удалить и защищенное внутри.
/// Контейнеры не открываем: их владелец виден по имени, а лишнее чтение вызывает запросы macOS.
private let LOOK_INSIDE: [String] = ["Application Support", "Caches", "Logs"].flatMap { [H("Library/" + $0), "/Library/" + $0] }
    + [H(".config"), "/Applications", H("Applications")]

private func containedReason(_ path: String, depth: Int) -> String? {
    guard depth > 0, !path.hasSuffix(".app") else { return nil }
    // symlink не открываем: в Корзину уходит сама ссылка
    if (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil { return nil }
    for c in children(path) {
        if let r = ownProtectionReason(c) ?? containedReason(c, depth: depth - 1) { return r }
    }
    return nil
}

/// Причина, по которой путь нельзя удалять (nil: ограничений по группам нет).
func protectionReason(_ path: String) -> String? {
    if let r = ownProtectionReason(path) { return r }
    let std = (path as NSString).standardizingPath
    guard LOOK_INSIDE.contains(where: { std == $0 || std.hasPrefix($0 + "/") }), isDirectory(std),
          let r = containedReason(std, depth: 2) else { return nil }
    return "Внутри есть защищенное. " + r
}

/// Защищен ли то, что запускает файл автозапуска: путь к программе или метка.
func launchProtection(_ s: String) -> String? {
    if s.hasPrefix("/") { return ownProtectionReason(s) }
    let low = s.lowercased()
    return PROTECTED_GROUPS.first { g in g.names.contains { low.contains($0) } }?.reason
}
