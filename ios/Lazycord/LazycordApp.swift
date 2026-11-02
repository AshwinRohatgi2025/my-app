import SwiftUI

@main
@MainActor
struct LazycordApp: App {
    @StateObject private var preferences: Preferences
    @StateObject private var browser: BrowserModel

    init() {
        let testing = ProcessInfo.processInfo.arguments.contains("--ui-testing")
        let defaults: UserDefaults
        if testing {
            defaults = UserDefaults(suiteName: "app.lazycord.ios.ui-tests")!
            defaults.removePersistentDomain(forName: "app.lazycord.ios.ui-tests")
        } else { defaults = .standard }
        let preferences = Preferences(defaults: defaults)
        _preferences = StateObject(wrappedValue: preferences)
        _browser = StateObject(wrappedValue: BrowserModel(
            purpose: ProcessInfo.processInfo.arguments.contains("--demo") ? .preview : .live,
            themed: preferences.themed, scale: preferences.textScale))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(model: browser, preferences: preferences)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    if let channel = BrowserPolicy.channelURL(url.absoluteString) { browser.load(channel) }
                }
        }
    }
}
