import XCTest
@testable import Lazycord

final class BrowserPolicyTests: XCTestCase {
    func testDiscordOriginCannotBeSpoofed() {
        XCTAssertTrue(BrowserPolicy.isDiscord(URL(string: "https://discord.com/app")!))
        for address in ["http://discord.com/app", "https://discord.com.evil.test/app", "https://evil@discord.com/app", "https://discord.com:444/app", "file:///tmp/app"] {
            XCTAssertFalse(BrowserPolicy.isDiscord(URL(string: address)!), address)
        }
    }
    func testChannelRoutesAreRestricted() {
        let expected = "https://discord.com/channels/123/456/789"
        XCTAssertEqual(BrowserPolicy.channelURL("lazycord://channels/123/456/789")?.absoluteString, expected)
        XCTAssertEqual(BrowserPolicy.channelURL("discord://-/channels/123/456/789")?.absoluteString, expected)
        XCTAssertEqual(BrowserPolicy.channelURL(expected)?.absoluteString, expected)
        for address in ["https://discord.com/login", "https://discord.com.evil.test/channels/123", "lazycord://user@channels/123", "lazycord://channels/123?token=example", "lazycord://channels/123#fragment", "file:///etc/passwd"] {
            XCTAssertNil(BrowserPolicy.channelURL(address), address)
        }
    }
    func testProviderPopupUsesHTTPS() {
        XCTAssertTrue(BrowserPolicy.isAuthPopup(URL(string: "https://accounts.example.test/oauth2/authorize")))
        XCTAssertTrue(BrowserPolicy.isAuthPopup(URL(string: "about:blank")))
        XCTAssertFalse(BrowserPolicy.isAuthPopup(URL(string: "http://accounts.example.test/login")))
        XCTAssertFalse(BrowserPolicy.isAuthPopup(URL(string: "https://user@accounts.example.test/login")))
        XCTAssertFalse(BrowserPolicy.isAuthPopup(URL(string: "https://example.test/article")))
    }
    func testAttachmentNamesStayWithinTheirDownloadFolder() {
        XCTAssertEqual(BrowserPolicy.attachmentName("../../attachment.txt"), "attachment.txt")
        XCTAssertEqual(BrowserPolicy.attachmentName(".."), "attachment")
        XCTAssertEqual(BrowserPolicy.attachmentName("a\nb.txt"), "ab.txt")
        XCTAssertLessThanOrEqual(BrowserPolicy.attachmentName(String(repeating: "a", count: 200)).count, 160)
    }
    @MainActor
    func testSavedChannelsPersistAndRejectAccountURLs() {
        let suite = "LazycordTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        XCTAssertTrue(preferences.save(title: "General", address: "https://discord.com/channels/123/456"))
        XCTAssertFalse(preferences.save(title: "Login", address: "https://discord.com/login?code=example"))
        XCTAssertTrue(preferences.save(title: "Renamed", address: "lazycord://channels/123/456"))
        XCTAssertEqual(preferences.channels.count, 1)
        XCTAssertEqual(Preferences(defaults: defaults).channels.first?.title, "Renamed")
        preferences.delete(at: IndexSet(integer: 0))
        XCTAssertTrue(Preferences(defaults: defaults).channels.isEmpty)
    }
}
