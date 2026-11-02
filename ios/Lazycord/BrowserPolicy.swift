import Foundation

enum BrowserPolicy {
    static let home = URL(string: "https://discord.com/channels/@me")!

    static func isDiscord(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return parts.scheme?.lowercased() == "https" && parts.host?.lowercased() == "discord.com"
            && parts.user == nil && parts.password == nil && (parts.port == nil || parts.port == 443)
    }

    static func isHTTPS(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return parts.scheme?.lowercased() == "https" && parts.host?.isEmpty == false
            && parts.user == nil && parts.password == nil && (parts.port == nil || parts.port == 443)
    }

    static func channelURL(_ input: String) -> URL? {
        var normalized = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.hasPrefix("discord://-/") {
            normalized = "discord:///" + normalized.dropFirst("discord://-/".count)
        }
        guard let parts = URLComponents(string: normalized), parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil else { return nil }
        let path: String
        switch parts.scheme?.lowercased() {
        case "https":
            guard let url = parts.url, isDiscord(url) else { return nil }
            path = parts.path
        case "lazycord":
            guard parts.host == "channels", parts.port == nil else { return nil }
            path = "/channels" + parts.path
        case "discord":
            guard (parts.host ?? "").isEmpty, parts.port == nil else { return nil }
            path = parts.path
        default: return nil
        }
        guard path.range(of: #"^/channels/(@me|[0-9]{1,20})(/[0-9]{1,20}){0,2}/?$"#, options: .regularExpression) != nil else { return nil }
        var result = URLComponents(string: "https://discord.com")!
        result.path = path
        return result.url
    }

    static func isAuthPopup(_ url: URL?) -> Bool {
        guard let url else { return true }
        if url.absoluteString == "about:blank" { return true }
        guard isHTTPS(url) else { return false }
        return isDiscord(url) || url.path.range(of: #"/(oauth2?|authorize|login|signin|callback)(/|$)"#,
                                                 options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func isExternal(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil else { return false }
        switch parts.scheme?.lowercased() {
        case "https", "http": return parts.host?.isEmpty == false
        case "mailto", "tel": return !parts.path.isEmpty
        default: return false
        }
    }

    static func attachmentName(_ name: String) -> String {
        let leaf = (name as NSString).lastPathComponent
        let clean = leaf.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.map(String.init).joined()
        return clean.isEmpty || clean == "." || clean == ".." || clean == "/" ? "attachment" : String(clean.prefix(160))
    }
}
