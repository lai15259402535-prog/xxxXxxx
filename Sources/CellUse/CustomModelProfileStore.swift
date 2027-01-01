import Foundation

public struct CustomModelProfile: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var endpoint: String
    public var model: String

    public init(id: UUID = UUID(), name: String, endpoint: String, model: String) {
        self.id = id
        self.name = name
        self.endpoint = endpoint
        self.model = model
    }
}

public protocol ModelAPIKeyVault {
    func readKey(account: String) throws -> String?
    func writeKey(_ key: String, account: String) throws
    func deleteKey(account: String) throws
}

public struct CustomModelProfileStore {
    private let defaults: UserDefaults
    private let vault: any ModelAPIKeyVault
    private let profilesKey: String
    private let selectedProfileKey: String
    private let keyAccountPrefix: String

    public init(
        defaults: UserDefaults = .standard,
        vault: any ModelAPIKeyVault,
        profilesKey: String = "glide.model-provider.custom.profiles",
        selectedProfileKey: String = "glide.model-provider.custom.selected",
        keyAccountPrefix: String = "custom."
    ) {
        self.defaults = defaults
        self.vault = vault
        self.profilesKey = profilesKey
        self.selectedProfileKey = selectedProfileKey
        self.keyAccountPrefix = keyAccountPrefix
    }

    public var hasStoredProfiles: Bool {
        defaults.data(forKey: profilesKey) != nil
    }

    public func loadProfiles() throws -> [CustomModelProfile] {
        guard let data = defaults.data(forKey: profilesKey) else { return [] }
        return try JSONDecoder().decode([CustomModelProfile].self, from: data)
    }

    public func selectedProfileID() -> UUID? {
        defaults.string(forKey: selectedProfileKey).flatMap(UUID.init(uuidString:))
    }

    public func select(_ id: UUID?) {
        defaults.set(id?.uuidString, forKey: selectedProfileKey)
    }

    public func apiKey(for id: UUID) throws -> String? {
        try vault.readKey(account: keyAccountPrefix + id.uuidString)
    }

    @discardableResult
    public func migrateLegacy(profile: CustomModelProfile, apiKey: String) throws -> [CustomModelProfile] {
        guard !hasStoredProfiles else { return try loadProfiles() }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return [] }
        let data = try JSONEncoder().encode([profile])
        try vault.writeKey(key, account: keyAccountPrefix + profile.id.uuidString)
        defaults.set(data, forKey: profilesKey)
        select(profile.id)
        return [profile]
    }

    @discardableResult
    public func save(profile: CustomModelProfile, apiKey: String) throws -> UUID {
        let model = profile.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = profile.endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty, !endpoint.isEmpty, !key.isEmpty else {
            throw ProfileStoreError.incomplete
        }
        let name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = CustomModelProfile(
            id: profile.id,
            name: name.isEmpty ? model : name,
            endpoint: endpoint,
            model: model
        )
        var profiles = try loadProfiles()
        if let index = profiles.firstIndex(where: { $0.id == saved.id }) {
            profiles[index] = saved
        } else {
            profiles.append(saved)
        }
        let data = try JSONEncoder().encode(profiles)
        try vault.writeKey(key, account: keyAccountPrefix + saved.id.uuidString)
        defaults.set(data, forKey: profilesKey)
        select(saved.id)
        return saved.id
    }

    public func delete(id: UUID) throws {
        var profiles = try loadProfiles()
        profiles.removeAll { $0.id == id }
        let data = try JSONEncoder().encode(profiles)
        try vault.deleteKey(account: keyAccountPrefix + id.uuidString)
        defaults.set(data, forKey: profilesKey)
        if selectedProfileID() == id { select(profiles.first?.id) }
    }

    public enum ProfileStoreError: Error {
        case incomplete
    }
}
