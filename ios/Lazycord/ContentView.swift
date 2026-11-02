import SwiftUI
import WebKit

private enum Palette {
    static let background = Color(red: 26/255, green: 27/255, blue: 38/255)
    static let panel = Color(red: 22/255, green: 22/255, blue: 30/255)
    static let accent = Color(red: 122/255, green: 162/255, blue: 247/255)
    static let foreground = Color(red: 192/255, green: 202/255, blue: 245/255)
}

struct WebContent: UIViewRepresentable {
    let model: BrowserModel
    func makeUIView(context: Context) -> WKWebView {
        model.webView.scrollView.keyboardDismissMode = .interactive
        return model.webView
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

struct ContentView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var preferences: Preferences
    @Environment(\.dismiss) private var dismiss
    var dismissible = false
    @State private var showSettings = false
    @State private var showChannels = false
    @State private var showDownloads = false
    @State private var showPreview = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if model.isLoading { ProgressView(value: model.progress).tint(Palette.accent).accessibilityLabel("Loading page") }
                ZStack {
                    WebContent(model: model).id(ObjectIdentifier(model.webView)).accessibilityIdentifier("DiscordContent")
                    if let error = model.errorMessage {
                        ContentUnavailableView {
                            Label("Connection interrupted", systemImage: "wifi.exclamationmark")
                        } description: { Text(error) } actions: {
                            Button("Reload") { model.reload() }.frame(minHeight: 44)
                        }.background(Palette.background)
                    }
                }
            }
            .background(Palette.background)
            .toolbarBackground(Palette.panel, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text("›_ lazycord").font(.system(.headline, design: .monospaced)).foregroundStyle(Palette.foreground)
                        Text(model.purpose == .preview ? "Offline preview" : (model.currentURL?.host ?? "Connecting"))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                if dismissible {
                    ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() }.frame(minHeight: 44) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Appearance", systemImage: "paintpalette") { showSettings = true }
                        Button("Downloads", systemImage: "arrow.down.circle") { showDownloads = true }
                        Button("Preview sample workspace", systemImage: "rectangle.on.rectangle") { showPreview = true }
                        if let url = model.currentURL.flatMap({ BrowserPolicy.channelURL($0.absoluteString) }) {
                            ShareLink(item: url) { Label("Share channel link", systemImage: "square.and.arrow.up") }
                        }
                    } label: { Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("More").accessibilityIdentifier("More")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 0) {
                    touchButton("Back", icon: "chevron.left", id: "Back", enabled: model.canGoBack) { model.webView.goBack() }
                    touchButton("Forward", icon: "chevron.right", id: "Forward", enabled: model.canGoForward) { model.webView.goForward() }
                    touchButton("Direct messages", icon: "bubble.left.and.bubble.right", id: "Home") {
                        if model.purpose == .preview { model.reload() } else { model.load(BrowserPolicy.home) }
                    }
                    touchButton("Saved channels", icon: "bookmark", id: "Saved") { showChannels = true }
                    touchButton("Reload", icon: "arrow.clockwise", id: "Reload") { model.reload() }
                }.padding(.horizontal, 8).padding(.vertical, 4).background(Palette.panel)
            }
            .sheet(isPresented: $showSettings) { SettingsView(preferences: preferences, model: model) }
            .sheet(isPresented: $showChannels) {
                SavedChannelsView(preferences: preferences, currentURL: model.currentURL, currentTitle: model.pageTitle) { url in
                    if model.purpose == .preview { model.notice = "Close the preview to open a live channel." }
                    else { model.load(url) }
                }
            }
            .sheet(isPresented: $showDownloads) { DownloadsView(model: model) }
            .sheet(isPresented: $showPreview) { PreviewScreen(preferences: preferences) }
            .sheet(item: $model.authentication) { child in AuthenticationView(model: child) }
            .alert("Lazycord", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
                Button("OK") { model.notice = nil }
            } message: { Text(model.notice ?? "") }
            .onAppear { if model.webView.url == nil { model.start() } }
            .onChange(of: preferences.themed) { _, value in model.appearance(themed: value, scale: preferences.textScale) }
            .onChange(of: preferences.textScale) { _, value in model.appearance(themed: preferences.themed, scale: value) }
        }.tint(Palette.accent)
    }

    private func touchButton(_ title: String, icon: String, id: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(maxWidth: .infinity, minHeight: 44) }
            .disabled(!enabled).accessibilityLabel(title).accessibilityIdentifier(id)
    }
}

private struct PreviewScreen: View {
    @ObservedObject var preferences: Preferences
    @StateObject private var model: BrowserModel
    init(preferences: Preferences) {
        self.preferences = preferences
        _model = StateObject(wrappedValue: BrowserModel(purpose: .preview, themed: preferences.themed, scale: preferences.textScale))
    }
    var body: some View { ContentView(model: model, preferences: preferences, dismissible: true) }
}

private struct AuthenticationView: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(model.currentURL?.host ?? "Connecting").font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity).padding(10).background(Palette.panel)
                if model.isLoading { ProgressView(value: model.progress) }
                WebContent(model: model).id(ObjectIdentifier(model.webView))
                if let error = model.errorMessage { Text(error).foregroundStyle(.orange).padding() }
            }.navigationTitle("Account connection").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.frame(minHeight: 44) } }
                .sheet(item: $model.authentication) { child in AuthenticationView(model: child) }
        }.tint(Palette.accent)
    }
}

private struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Toggle("LazyVim-inspired theme", isOn: $preferences.themed).accessibilityIdentifier("ThemeToggle")
                    VStack(alignment: .leading) {
                        Text("Page size: \(Int(preferences.textScale * 100))%")
                        Slider(value: $preferences.textScale, in: 0.8...1.3, step: 0.05).accessibilityLabel("Page size")
                    }
                }
                Section("Privacy and account") {
                    Text("Your sign-in, messages and service data are handled by Discord. Appearance preferences and saved channel links are stored on this device.")
                    Link("Discord privacy policy", destination: URL(string: "https://discord.com/privacy")!)
                    Button("Clear website data", role: .destructive) { confirmReset = true }
                }
                Section("About") {
                    Text("Lazycord is an unofficial client and is not affiliated with Discord.")
                }
            }.navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.frame(minHeight: 44) } }
                .confirmationDialog("Clear sign-in and website data?", isPresented: $confirmReset, titleVisibility: .visible) {
                    Button("Clear website data", role: .destructive) { Task { await model.clearSession() } }
                } message: { Text("This signs you out of this client. Your Discord account and messages are not deleted.") }
        }
    }
}

private struct SavedChannelsView: View {
    @ObservedObject var preferences: Preferences
    let currentURL: URL?
    let currentTitle: String
    let open: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var address = ""
    @State private var invalid = false
    var body: some View {
        NavigationStack {
            List {
                Section("Saved channels") {
                    if preferences.channels.isEmpty { Text("Save a channel for quick access.").foregroundStyle(.secondary) }
                    ForEach(preferences.channels) { channel in
                        Button(channel.title) { if let url = channel.url { open(url); dismiss() } }.frame(minHeight: 44)
                    }.onDelete(perform: preferences.delete).onMove(perform: preferences.move)
                }
                Section("Add a channel") {
                    TextField("Channel name", text: $title).accessibilityIdentifier("ChannelName")
                    TextField("Discord channel link", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.URL).accessibilityIdentifier("ChannelLink")
                    Button("Save channel") {
                        if preferences.save(title: title, address: address) { title = ""; address = ""; invalid = false }
                        else { invalid = true }
                    }.frame(minHeight: 44).accessibilityIdentifier("SaveChannel")
                    if invalid { Text("Enter a name and a valid Discord channel link. Up to 100 channels can be saved.").foregroundStyle(.orange) }
                }
            }.scrollDismissesKeyboard(.interactively)
                .navigationTitle("Saved channels").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { EditButton().frame(minHeight: 44) }
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.frame(minHeight: 44) }
                }
                .onAppear {
                    if let url = currentURL, BrowserPolicy.channelURL(url.absoluteString) != nil {
                        address = url.absoluteString; title = currentTitle
                    }
                }
        }
    }
}

private struct DownloadsView: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if model.activeDownloads > 0 { ProgressView("Downloading \(model.activeDownloads) attachment(s)…") }
                if model.downloads.isEmpty { Text("Downloaded attachments appear here. Use Share to save them in Files.").foregroundStyle(.secondary) }
                ForEach(model.downloads) { file in
                    ShareLink(item: file.url) { Label(file.name, systemImage: "square.and.arrow.up").frame(minHeight: 44) }
                }
                if !model.downloads.isEmpty { Button("Clear temporary downloads", role: .destructive) { model.clearDownloads() }.frame(minHeight: 44) }
            }.navigationTitle("Downloads").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.frame(minHeight: 44) } }
        }
    }
}
