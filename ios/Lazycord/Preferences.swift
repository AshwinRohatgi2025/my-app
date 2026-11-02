import Foundation
import Combine

struct SavedChannel: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var address: String
    var url: URL? { BrowserPolicy.channelURL(address) }
}

@MainActor
final class Preferences: ObservableObject {
    private let defaults: UserDefaults
    @Published var themed: Bool { didSet { defaults.set(themed, forKey: "appearance.themed") } }
    @Published var textScale: Double { didSet { defaults.set(textScale, forKey: "appearance.scale") } }
    @Published private(set) var channels: [SavedChannel]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        themed = defaults.object(forKey: "appearance.themed") as? Bool ?? true
        let scale = defaults.object(forKey: "appearance.scale") as? Double ?? 1
        textScale = scale.isFinite ? min(1.3, max(0.8, scale)) : 1
        channels = (defaults.data(forKey: "channels.saved").flatMap { try? JSONDecoder().decode([SavedChannel].self, from: $0) } ?? [])
            .filter { $0.url != nil }
    }

    @discardableResult
    func save(title: String, address: String) -> Bool {
        guard let url = BrowserPolicy.channelURL(address) else { return false }
        let label = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !label.isEmpty else { return false }
        if let index = channels.firstIndex(where: { $0.url == url }) {
            channels[index].title = label
        } else {
            guard channels.count < 100 else { return false }
            channels.append(SavedChannel(title: label, address: url.absoluteString))
        }
        persist()
        return true
    }

    func delete(at indices: IndexSet) {
        for index in indices.sorted(by: >) where channels.indices.contains(index) { channels.remove(at: index) }
        persist()
    }

    func move(from indices: IndexSet, to destination: Int) {
        let moving = indices.sorted().compactMap { channels.indices.contains($0) ? channels[$0] : nil }
        let remaining = channels.enumerated().filter { !indices.contains($0.offset) }.map(\.element)
        let insertion = min(remaining.count, max(0, destination - indices.filter { $0 < destination }.count))
        channels = Array(remaining.prefix(insertion)) + moving + Array(remaining.dropFirst(insertion))
        persist()
    }

    private func persist() { if let data = try? JSONEncoder().encode(channels) { defaults.set(data, forKey: "channels.saved") } }
}
