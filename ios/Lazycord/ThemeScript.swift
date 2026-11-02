import Foundation

// The iOS target shares only the CSS palette, not desktop UI or input handlers.
enum ThemeScript {
    static func source(themed: Bool) -> String {
        let css = Bundle.main.url(forResource: "theme", withExtension: "css")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        let literal = (try? JSONEncoder().encode(css)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        return """
        (() => {
          if (location.hostname !== 'discord.com' && location.protocol !== 'file:') return;
          const id = 'lazycord-ios-theme';
          let style = document.getElementById(id);
          if (!\(themed ? "true" : "false")) { if (style) style.remove(); return; }
          if (!style) { style = document.createElement('style'); style.id = id; (document.head || document.documentElement).appendChild(style); }
          style.textContent = \(literal);
        })();
        """
    }
}
