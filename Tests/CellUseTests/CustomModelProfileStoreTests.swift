import Foundation
import Testing
@testable import CellUse

private final class InMemoryModelAPIKeyVault: ModelAPIKeyVault {
    private(set) var keys = [String: String]()

    func readKey(account: String) throws -> String? {
        keys[account]
    }

    func writeKey(_ key: String, account: String) throws {
        keys[account] = key
    }

    func deleteKey(account: String) throws {
        keys.removeValue(forKey: account)
    }
}

private func makeProfileStore() -> (CustomModelProfileStore, UserDefaults, InMemoryModelAPIKeyVault) {
    let suiteName = "CustomModelProfileStoreTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    let vault = InMemoryModelAPIKeyVault()
    let store = CustomModelProfileStore(defaults: defaults, vault: vault)
    return (store, defaults, vault)
}

@Test func customProfilesCanBeAddedSelectedAndEditedWithoutReplacingOthers() throws {
    let (store, defaults, vault) = makeProfileStore()
    let firstID = UUID()
    let secondID = UUID()
    let first = CustomModelProfile(id: firstID, name: "First", endpoint: "https://one.example/v1", model: "vision-one")
    let second = CustomModelProfile(id: secondID, name: "Second", endpoint: "https://two.example/v1", model: "vision-two")

    try store.save(profile: first, apiKey: "key-one")
    try store.save(profile: second, apiKey: "key-two")
    #expect(try store.loadProfiles() == [first, second])
    #expect(store.selectedProfileID() == secondID)
    #expect(try store.apiKey(for: firstID) == "key-one")
    #expect(try store.apiKey(for: secondID) == "key-two")
    let storedProfiles = String(data: defaults.data(forKey: "glide.model-provider.custom.profiles")!, encoding: .utf8)!
    #expect(!storedProfiles.contains("key-one"))
    #expect(!storedProfiles.contains("key-two"))

    let reloaded = CustomModelProfileStore(defaults: defaults, vault: vault)
    reloaded.select(firstID)
    #expect(reloaded.selectedProfileID() == firstID)
    reloaded.select(secondID)
    #expect(reloaded.selectedProfileID() == secondID)
    reloaded.select(firstID)
    let edited = CustomModelProfile(id: firstID, name: "First edited", endpoint: "https://one.example/v2", model: "vision-updated")
    try reloaded.save(profile: edited, apiKey: "key-updated")

    #expect(try reloaded.loadProfiles() == [edited, second])
    #expect(reloaded.selectedProfileID() == firstID)
    #expect(try reloaded.apiKey(for: firstID) == "key-updated")
    #expect(try reloaded.apiKey(for: secondID) == "key-two")
}

@Test func deletingProfileRemovesItsKeyAndSelectsAnotherSavedProfile() throws {
    let (store, _, vault) = makeProfileStore()
    let first = CustomModelProfile(name: "First", endpoint: "https://one.example/v1", model: "vision-one")
    let second = CustomModelProfile(name: "Second", endpoint: "https://two.example/v1", model: "vision-two")
    try store.save(profile: first, apiKey: "key-one")
    try store.save(profile: second, apiKey: "key-two")

    try store.delete(id: second.id)

    #expect(try store.loadProfiles() == [first])
    #expect(store.selectedProfileID() == first.id)
    #expect(try store.apiKey(for: second.id) == nil)
    #expect(vault.keys["custom.\(second.id.uuidString)"] == nil)
}

@Test func legacyCustomConfigurationMigratesOnceAndKeepsExistingLegacyKey() throws {
    let (store, _, vault) = makeProfileStore()
    try vault.writeKey("legacy-secret", account: "custom")
    let legacy = CustomModelProfile(
        name: "legacy-model",
        endpoint: "https://legacy.example/v1",
        model: "legacy-model"
    )

    let migrated = try store.migrateLegacy(profile: legacy, apiKey: "legacy-secret")
    #expect(migrated == [legacy])
    #expect(try store.loadProfiles() == [legacy])
    #expect(store.selectedProfileID() == legacy.id)
    #expect(try store.apiKey(for: legacy.id) == "legacy-secret")
    #expect(try vault.readKey(account: "custom") == "legacy-secret")

    try store.delete(id: legacy.id)
    #expect(try store.migrateLegacy(profile: legacy, apiKey: "legacy-secret").isEmpty)
    #expect(try store.loadProfiles().isEmpty)
}
