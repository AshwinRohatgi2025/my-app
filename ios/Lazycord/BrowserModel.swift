import Foundation
import Combine
import WebKit
import UIKit

struct DownloadedFile: Identifiable {
    let id: UUID
    let name: String
    let url: URL
}

@MainActor
final class BrowserModel: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    enum Purpose: Equatable { case live, preview, authentication }
    let id = UUID()
    @Published private(set) var webView: WKWebView
    let purpose: Purpose
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var isLoading = false
    @Published private(set) var progress = 0.0
    @Published private(set) var currentURL: URL?
    @Published private(set) var pageTitle = "Lazycord"
    @Published var errorMessage: String?
    @Published var notice: String?
    @Published var authentication: BrowserModel?
    @Published private(set) var downloads: [DownloadedFile] = []
    @Published private(set) var activeDownloads = 0
    var onClose: (() -> Void)?
    var onChannel: ((URL) -> Void)?
    private var themeEnabled = true
    private var textScale = 1.0
    private var observations: [NSKeyValueObservation] = []
    private var destinations: [ObjectIdentifier: DownloadedFile] = [:]
    private var retainedDownloads: [ObjectIdentifier: WKDownload] = [:]
    private let previewURL = Bundle.main.url(forResource: "Preview", withExtension: "html")

    init(purpose: Purpose, themed: Bool, scale: Double, configuration: WKWebViewConfiguration? = nil) {
        self.purpose = purpose
        self.themeEnabled = themed
        self.textScale = scale
        let config = configuration ?? WKWebViewConfiguration()
        if configuration == nil {
            config.websiteDataStore = purpose == .preview ? .nonPersistent() : .default()
            config.preferences.javaScriptCanOpenWindowsAutomatically = false
            config.allowsInlineMediaPlayback = true
            config.mediaTypesRequiringUserActionForPlayback = []
            config.defaultWebpagePreferences.preferredContentMode = .desktop
        }
        config.userContentController.addUserScript(WKUserScript(source: ThemeScript.source(themed: themed), injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        bindWebView(scale: scale)
    }

    private func bindWebView(scale: Double) {
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 26/255, green: 27/255, blue: 38/255, alpha: 1)
        webView.scrollView.backgroundColor = webView.backgroundColor
        webView.allowsBackForwardNavigationGestures = true
        webView.pageZoom = CGFloat(scale)
        observations = [
            webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] view, _ in self?.canGoBack = view.canGoBack },
            webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] view, _ in self?.canGoForward = view.canGoForward },
            webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] view, _ in self?.isLoading = view.isLoading },
            webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] view, _ in self?.progress = view.estimatedProgress },
            webView.observe(\.url, options: [.initial, .new]) { [weak self] view, _ in self?.currentURL = view.url },
            webView.observe(\.title, options: [.initial, .new]) { [weak self] view, _ in self?.pageTitle = view.title ?? "Lazycord" }
        ]
    }

    func start() {
        if purpose == .preview, let previewURL {
            webView.loadFileURL(previewURL, allowingReadAccessTo: previewURL.deletingLastPathComponent())
        } else if purpose == .live { load(BrowserPolicy.home) }
    }

    func load(_ url: URL) {
        guard purpose != .preview, BrowserPolicy.isDiscord(url) else { return }
        errorMessage = nil
        webView.load(URLRequest(url: url))
    }

    func reload() {
        errorMessage = nil
        if purpose == .preview { start() } else { webView.reload() }
    }

    func appearance(themed: Bool, scale: Double) {
        themeEnabled = themed
        textScale = scale
        webView.pageZoom = CGFloat(min(1.3, max(0.8, scale)))
        webView.configuration.userContentController.removeAllUserScripts()
        webView.configuration.userContentController.addUserScript(WKUserScript(source: ThemeScript.source(themed: themed), injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        webView.evaluateJavaScript(ThemeScript.source(themed: themed), completionHandler: nil)
        authentication?.appearance(themed: themed, scale: scale)
    }

    func openExternal(_ url: URL) {
        guard BrowserPolicy.isExternal(url) else { notice = "This address cannot be opened."; return }
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            if !opened { self?.notice = "The link could not be opened." }
        }
    }

    func clearSession() async {
        authentication = nil
        let store = webView.configuration.websiteDataStore
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.loadHTMLString("", baseURL: nil)
        webView.removeFromSuperview()
        observations.removeAll()
        // Replacing the view also removes old page contexts and back/forward
        // history; clearing cookies alone would leave stale pages reachable.
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.preferredContentMode = .desktop
        config.userContentController.addUserScript(WKUserScript(source: ThemeScript.source(themed: themeEnabled), injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        webView = WKWebView(frame: .zero, configuration: config)
        bindWebView(scale: textScale)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
        start()
    }

    func clearDownloads() {
        for item in downloads { try? FileManager.default.removeItem(at: item.url.deletingLastPathComponent()) }
        downloads = []
    }

    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        if action.shouldPerformDownload && (BrowserPolicy.isHTTPS(url) || (url.scheme == "blob" && view.url.map(BrowserPolicy.isDiscord) == true)) {
            decisionHandler(.download); return
        }
        if action.targetFrame == nil { decisionHandler(.allow); return }
        if action.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        if purpose == .authentication, let channel = BrowserPolicy.channelURL(url.absoluteString) {
            decisionHandler(.cancel); onChannel?(channel); onClose?(); return
        }
        let allowed = BrowserPolicy.isDiscord(url)
            || (purpose == .authentication && (BrowserPolicy.isHTTPS(url) || url.absoluteString == "about:blank"))
            || (purpose == .preview && url.isFileURL && url.standardizedFileURL == previewURL?.standardizedFileURL)
        if allowed { decisionHandler(.allow) }
        else {
            decisionHandler(.cancel)
            if let channel = BrowserPolicy.channelURL(url.absoluteString) { load(channel) }
            else if action.navigationType == .linkActivated { openExternal(url) }
            else { notice = "This page needs to open outside Discord. Try its link again." }
        }
    }

    func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if !response.canShowMIMEType { decisionHandler(.download) } else { decisionHandler(.allow) }
    }

    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { navigationFailed(error) }
    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { navigationFailed(error) }
    private func navigationFailed(_ error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { errorMessage = error.localizedDescription }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { errorMessage = "The page stopped responding. Tap Reload to reconnect." }

    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard BrowserPolicy.isAuthPopup(action.request.url) else {
            if let url = action.request.url { openExternal(url) }; return nil
        }
        guard authentication == nil else { notice = "Finish the current account connection first."; return nil }
        let child = BrowserModel(purpose: .authentication, themed: themeEnabled, scale: Double(webView.pageZoom), configuration: configuration)
        child.onClose = { [weak self] in self?.authentication = nil }
        child.onChannel = { [weak self] url in
            guard let self else { return }
            if self.purpose == .authentication { self.onChannel?(url) } else { self.load(url) }
        }
        authentication = child
        return child.webView
    }
    func webViewDidClose(_ webView: WKWebView) { if purpose == .authentication { onClose?() } }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(purpose == .live && origin.protocol == "https" && origin.host == "discord.com" && (origin.port == 0 || origin.port == 443) ? .prompt : .deny)
    }

    private func present(_ alert: UIAlertController, fallback: () -> Void) {
        guard var controller = webView.window?.rootViewController else { fallback(); return }
        while let next = controller.presentedViewController { controller = next }
        controller.present(alert, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: webView.url?.host ?? "Lazycord", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(alert, fallback: completionHandler)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: webView.url?.host ?? "Lazycord", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Continue", style: .default) { _ in completionHandler(true) })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        present(alert) { completionHandler(false) }
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: webView.url?.host ?? "Lazycord", message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Continue", style: .default) { [weak alert] _ in completionHandler(alert?.textFields?.first?.text) })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        present(alert) { completionHandler(nil) }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { attach(download) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { attach(download) }
    private func attach(_ download: WKDownload) {
        retainedDownloads[ObjectIdentifier(download)] = download
        activeDownloads = retainedDownloads.count
        download.delegate = self
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let key = ObjectIdentifier(download)
        let id = UUID()
        let name = BrowserPolicy.attachmentName(suggestedFilename)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("LazycordDownloads", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            destinations[key] = DownloadedFile(id: id, name: name, url: url)
            completionHandler(url)
        } catch { notice = "The attachment could not be saved."; completionHandler(nil) }
    }
    func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        if let file = destinations.removeValue(forKey: key) { downloads.append(file); notice = "Attachment ready in Downloads. Share it to save it in Files." }
        retainedDownloads.removeValue(forKey: key); activeDownloads = retainedDownloads.count
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let key = ObjectIdentifier(download)
        if let file = destinations.removeValue(forKey: key) { try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent()) }
        retainedDownloads.removeValue(forKey: key); activeDownloads = retainedDownloads.count
        notice = "Download stopped: \(error.localizedDescription)"
    }
}
