import Foundation

/// Provider keys and addresses, kept in a private file in Eva's data folder.
///
/// The file is readable only by your user (mode 0600, folder 0700) and is excluded from
/// Time Machine backups. Eva deliberately does not use the Keychain, so it never asks for
/// Keychain access.
public final class SecretStore: @unchecked Sendable {
    public static let shared = SecretStore(url: EvaPaths.root.appendingPathComponent("secrets.json"))

    private let url: URL
    private let lock = NSLock()

    public init(url: URL) {
        self.url = url
    }

    public func apiKey(for provider: ProviderKind) -> String? {
        value(provider.rawValue)
    }

    public func hasKey(for provider: ProviderKind) -> Bool {
        apiKey(for: provider) != nil
    }

    /// Stores the token, or removes it when `key` is empty.
    public func setAPIKey(_ key: String, for provider: ProviderKind) throws {
        try setValue(key, for: provider.rawValue)
    }

    /// The address set in Settings for Ollama or Other, or the provider's own.
    public func endpoint(for provider: ProviderKind) -> URL? {
        guard provider.hasEditableEndpoint, let text = value("\(provider.rawValue).url") else { return provider.upstream }
        guard let url = Self.endpointURL(text) else { return nil }
        // Ollama's address is its server; its OpenAI-compatible API is found under it.
        if provider == .ollama, url.path.hasSuffix(provider.apiPath) {
            return Self.endpointURL(String(url.absoluteString.dropLast(provider.apiPath.count)))
        }
        return url
    }

    /// Stores the address, or goes back to the default when `url` is empty.
    public func setEndpoint(_ url: String, for provider: ProviderKind) throws {
        try setValue(url, for: "\(provider.rawValue).url")
    }

    /// An http(s) address without a trailing slash, or nil.
    public static func endpointURL(_ text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https", url.host?.isEmpty == false
        else { return nil }
        return url
    }

    private func value(_ name: String) -> String? {
        lock.withLock { load()[name] }.flatMap { $0.isEmpty ? nil : $0 }
    }

    private func setValue(_ value: String, for name: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        try lock.withLock {
            var all = load()
            if trimmed.isEmpty {
                all.removeValue(forKey: name)
            } else {
                all[name] = trimmed
            }
            try save(all)
        }
    }

    private func load() -> [String: String] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private func save(_ secrets: [String: String]) throws {
        let folder = url.deletingLastPathComponent()
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let data = try JSONEncoder().encode(secrets)
        // Write to a private temporary file first so the token is never world-readable.
        let temporary = folder.appendingPathComponent(".secrets-\(UUID().uuidString).tmp")
        guard manager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        // rename(2) replaces the old file atomically.
        guard rename(temporary.path, url.path) == 0 else {
            try? manager.removeItem(at: temporary)
            throw CocoaError(.fileWriteUnknown)
        }
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var fileURL = url
        try? fileURL.setResourceValues(values)
    }
}
