import CellUse
import Foundation
import Security
import SwiftUI

enum GlideModelProvider: String, CaseIterable, Identifiable, Sendable {
    case deepSeek
    case custom

    var id: String { rawValue }
    var defaultEndpoint: String { self == .deepSeek ? "https://api.deepseek.com" : "" }
    var title: String { self == .deepSeek ? "DeepSeek" : "Custom API" }
}

struct GlideModelProfile: Sendable {
    let provider: GlideModelProvider
    let endpoint: CompatibleModelEndpoint
    let model: String
    let apiKey: String
    var providerName: String { provider.title + " · " + model }
}

struct GlideSavedCustomProfile: Codable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var endpoint: String
    var model: String
}

enum GlideModelConnections {
    private static let service = (Bundle.main.bundleIdentifier ?? "Skydive") + ".model-providers"
    private static let customProfilesKey = "glide.model-provider.custom.profiles"
    private static let selectedCustomProfileKey = "glide.model-provider.custom.selected"

    static func savedEndpoint(for provider: GlideModelProvider) -> String {
        UserDefaults.standard.string(forKey: endpointKey(provider)) ?? provider.defaultEndpoint
    }

    static func savedModel(for provider: GlideModelProvider) -> String {
        UserDefaults.standard.string(forKey: modelKey(provider)) ?? ""
    }

    static func savedAPIKey(for provider: GlideModelProvider) throws -> String {
        try readKey(for: provider) ?? ""
    }

    static func profile(for provider: GlideModelProvider) throws -> GlideModelProfile? {
        let endpointValue = savedEndpoint(for: provider)
        let model = savedModel(for: provider)
        guard let key = try readKey(for: provider), !model.isEmpty else { return nil }
        let endpoint = try CompatibleModelEndpoint(endpointValue)
        return GlideModelProfile(provider: provider, endpoint: endpoint, model: model, apiKey: key)
    }

    static func save(_ provider: GlideModelProvider, endpoint: String, model: String, apiKey: String) throws {
        let parsed = try CompatibleModelEndpoint(endpoint)
        let selected = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selected.isEmpty, !secret.isEmpty else { throw ConnectionError.incomplete }
        try writeKey(secret, provider: provider)
        UserDefaults.standard.set(parsed.baseURL.absoluteString, forKey: endpointKey(provider))
        UserDefaults.standard.set(selected, forKey: modelKey(provider))
    }

    static func savedCustomProfiles() throws -> [GlideSavedCustomProfile] {
        if let data = UserDefaults.standard.data(forKey: customProfilesKey) {
            return try JSONDecoder().decode([GlideSavedCustomProfile].self, from: data)
        }
        let legacyModel = savedModel(for: .custom).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !legacyModel.isEmpty, let legacyKey = try readKey(for: .custom), !legacyKey.isEmpty else { return [] }
        let migrated = GlideSavedCustomProfile(
            id: UUID(),
            name: legacyModel,
            endpoint: savedEndpoint(for: .custom),
            model: legacyModel
        )
        try writeKey(legacyKey, account: customAccount(migrated.id))
        try storeCustomProfiles([migrated])
        UserDefaults.standard.set(migrated.id.uuidString, forKey: selectedCustomProfileKey)
        return [migrated]
    }

    static func selectedCustomProfileID() -> UUID? {
        UserDefaults.standard.string(forKey: selectedCustomProfileKey).flatMap(UUID.init(uuidString:))
    }

    static func selectCustomProfile(_ id: UUID?) {
        UserDefaults.standard.set(id?.uuidString, forKey: selectedCustomProfileKey)
    }

    static func customProfile(id: UUID) throws -> GlideModelProfile? {
        guard let saved = try savedCustomProfiles().first(where: { $0.id == id }),
              let key = try readKey(account: customAccount(id)), !key.isEmpty else { return nil }
        return GlideModelProfile(
            provider: .custom,
            endpoint: try CompatibleModelEndpoint(saved.endpoint),
            model: saved.model,
            apiKey: key
        )
    }

    @discardableResult
    static func saveCustomProfile(id: UUID?, name: String, endpoint: String, model: String, apiKey: String) throws -> UUID {
        let parsed = try CompatibleModelEndpoint(endpoint)
        let selectedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let selectedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selectedModel.isEmpty, !selectedKey.isEmpty else { throw ConnectionError.incomplete }
        let profileID = id ?? UUID()
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = GlideSavedCustomProfile(
            id: profileID,
            name: title.isEmpty ? selectedModel : title,
            endpoint: parsed.baseURL.absoluteString,
            model: selectedModel
        )
        var profiles = try savedCustomProfiles()
        if let index = profiles.firstIndex(where: { $0.id == profileID }) {
            profiles[index] = saved
        } else {
            profiles.append(saved)
        }
        try writeKey(selectedKey, account: customAccount(profileID))
        try storeCustomProfiles(profiles)
        selectCustomProfile(profileID)
        return profileID
    }

    static func deleteCustomProfile(id: UUID) throws {
        var profiles = try savedCustomProfiles()
        profiles.removeAll { $0.id == id }
        try storeCustomProfiles(profiles)
        let status = SecItemDelete(query(account: customAccount(id)) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ConnectionError.keychain(status)
        }
        if selectedCustomProfileID() == id { selectCustomProfile(profiles.first?.id) }
    }

    static func fetchModels(endpoint: CompatibleModelEndpoint, apiKey: String) async throws -> [String] {
        var request = URLRequest(url: endpoint.modelsURL, timeoutInterval: 18)
        request.setValue("Bearer " + apiKey, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()
        guard let status = (response as? HTTPURLResponse)?.statusCode else {
            throw ConnectionError.invalidResponse
        }
        guard (200..<300).contains(status) else { throw ConnectionError.http(status) }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["data"] as? [[String: Any]] else {
            throw ConnectionError.invalidResponse
        }
        return Array(Set(rows.compactMap { $0["id"] as? String }.filter { !$0.isEmpty })).sorted()
    }

    private static func endpointKey(_ provider: GlideModelProvider) -> String {
        "glide.model-provider.\(provider.rawValue).endpoint"
    }

    private static func modelKey(_ provider: GlideModelProvider) -> String {
        "glide.model-provider.\(provider.rawValue).model"
    }

    private static func account(_ provider: GlideModelProvider) -> String { provider.rawValue }

    private static func customAccount(_ id: UUID) -> String { "custom.\(id.uuidString)" }

    private static func query(account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func query(_ provider: GlideModelProvider) -> [String: Any] {
        query(account: account(provider))
    }

    private static func readKey(for provider: GlideModelProvider) throws -> String? {
        try readKey(account: account(provider))
    }

    private static func readKey(account: String) throws -> String? {
        var attributes = query(account: account)
        attributes[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(attributes as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else {
            throw ConnectionError.keychain(status)
        }
        return key
    }

    private static func writeKey(_ key: String, provider: GlideModelProvider) throws {
        try writeKey(key, account: account(provider))
    }

    private static func writeKey(_ key: String, account: String) throws {
        let values: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(query(account: account) as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(account: account).merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ConnectionError.keychain(status) }
    }

    private static func storeCustomProfiles(_ profiles: [GlideSavedCustomProfile]) throws {
        UserDefaults.standard.set(try JSONEncoder().encode(profiles), forKey: customProfilesKey)
    }

    enum ConnectionError: LocalizedError {
        case incomplete
        case invalidResponse
        case http(Int)
        case keychain(OSStatus)

        var errorDescription: String? {
            switch self {
            case .incomplete: String(localized: "Enter an API key and model.")
            case .invalidResponse: String(localized: "The model service returned an invalid response.")
            case .http(let code): String(localized: "Model service request failed (HTTP \(code)).")
            case .keychain: String(localized: "Couldn’t securely save or read the API key.")
            }
        }
    }
}

extension CompatibleModelEndpoint.EndpointError: LocalizedError {
    public var errorDescription: String? { String(localized: "Enter a valid HTTPS API address without query parameters.") }
}

struct GlideModelEndpointEditor: View {
    let provider: GlideModelProvider
    @Binding var configured: Bool
    @Binding private var selectedCustomProfileID: UUID?
    @State private var endpoint: String
    @State private var apiKey: String
    @State private var model: String
    @State private var profileName = ""
    @State private var savedProfiles = [GlideSavedCustomProfile]()
    @State private var models = [String]()
    @State private var loading = false
    @State private var loadingSavedProfile = false
    @State private var message = ""
    @State private var showingError = false
    @State private var confirmDeleteProfile = false

    init(provider: GlideModelProvider, configured: Binding<Bool>, selectedCustomProfileID: Binding<UUID?>) {
        self.provider = provider
        _configured = configured
        _selectedCustomProfileID = selectedCustomProfileID
        _endpoint = State(initialValue: provider == .custom ? "" : GlideModelConnections.savedEndpoint(for: provider))
        _model = State(initialValue: provider == .custom ? "" : GlideModelConnections.savedModel(for: provider))
        _apiKey = State(initialValue: "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if provider == .custom {
                HStack {
                    if !savedProfiles.isEmpty {
                        Picker("Saved model profiles", selection: $selectedCustomProfileID) {
                            ForEach(savedProfiles) { profile in
                                Text(profile.name).tag(Optional(profile.id))
                            }
                        }

                        private enum GlideProviderSettingsMode: String, CaseIterable, Identifiable {
                            case deepSeek, custom, geminiLive

                            var id: String { rawValue }
                            var title: LocalizedStringKey {
                                switch self {
                                case .deepSeek: "DeepSeek"
                                case .custom: "Custom API"
                                case .geminiLive: "Gemini Live"
                                }
                            }
                        }

                        struct GlideProviderSettingsView: View {
                            @State private var provider = GlideProviderSettingsMode.deepSeek
                            @State private var configured = false
                            @State private var selectedCustomProfileID = GlideModelConnections.selectedCustomProfileID()

                            var body: some View {
                                Form {
                                    Section {
                                        Picker("Provider", selection: $provider) {
                                            ForEach(GlideProviderSettingsMode.allCases) { mode in
                                                Text(mode.title).tag(mode)
                                            }
                                        }
                                    }
                                    Section("Model connection") {
                                        providerEditor
                                            .id(provider.id)
                                    } footer: {
                                        Text("Configure models here. When starting a task, choose the provider in Phone control → Other controls.")
                                    }
                                }
                                .navigationTitle("Models & APIs")
                                .navigationBarTitleDisplayMode(.inline)
                            }

                            @ViewBuilder private var providerEditor: some View {
                                switch provider {
                                case .deepSeek:
                                    GlideModelEndpointEditor(
                                        provider: .deepSeek,
                                        configured: $configured,
                                        selectedCustomProfileID: $selectedCustomProfileID
                                    )
                                case .custom:
                                    GlideModelEndpointEditor(
                                        provider: .custom,
                                        configured: $configured,
                                        selectedCustomProfileID: $selectedCustomProfileID
                                    )
                                case .geminiLive:
                                    GeminiLiveSettingsEditor(configured: $configured)
                                }
                            }
                        }
                    }
                    Button {
                        beginNewProfile()
                    } label: {
                        Label("Add model", systemImage: "plus")
                    }
                    if selectedCustomProfileID != nil {
                        Button(role: .destructive) {
                            confirmDeleteProfile = true
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("Delete model profile")
                    }
                }
                TextField("Profile name", text: $profileName)
                    .textInputAutocapitalization(.words)
                TextField("HTTPS API base address", text: $endpoint)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            SecureField("API key", text: $apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .privacySensitive()
            HStack {
                Button("Fetch models") { Task { await refreshModels() } }
                    .disabled(loading || !canFetch)
                if loading { ProgressView() }
            }
            if !models.isEmpty {
                Picker("Available models", selection: $model) {
                    ForEach(Array(Set(models + (model.isEmpty ? [] : [model]))).sorted(), id: \.self) {
                        Text($0).tag($0)
                    }
                }
            }
            TextField("Model ID", text: $model)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Text("Choose a vision-capable model. Commands and screenshots are sent to this HTTPS service; brief action narration is spoken aloud.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !message.isEmpty {
                Text(message).font(.caption).foregroundStyle(showingError ? .red : .secondary)
            }
            Button(saveButtonTitle) { save() }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .onAppear {
            if provider == .custom {
                loadSavedProfiles()
            } else {
                do {
                    apiKey = try GlideModelConnections.savedAPIKey(for: provider)
                    configured = !model.isEmpty && !apiKey.isEmpty
                } catch {
                    configured = false
                    message = error.localizedDescription
                    showingError = true
                }
            }
        }
        .onChange(of: selectedCustomProfileID) { _, profileID in
            guard provider == .custom, let profileID else { return }
            loadProfile(profileID)
        }
        .onChange(of: endpoint) { _, _ in
            guard !loadingSavedProfile else { return }
            models = []
            model = ""
            configured = false
            message = ""
            showingError = false
        }
        .onChange(of: apiKey) { _, _ in
            guard !loadingSavedProfile else { return }
            configured = false
            message = ""
            showingError = false
        }
        .onChange(of: model) { _, _ in
            if !loadingSavedProfile { configured = false }
        }
        .confirmationDialog("Delete this model profile?", isPresented: $confirmDeleteProfile, titleVisibility: .visible) {
            Button("Delete model profile", role: .destructive) { deleteSelectedProfile() }
        }
        .task(id: endpoint + "\n" + apiKey) {
            guard canFetch else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            await refreshModels()
        }
    }

    private var canFetch: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (try? CompatibleModelEndpoint(endpoint)) != nil
    }

    private var canSave: Bool {
        canFetch && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var saveButtonTitle: LocalizedStringKey {
        guard provider == .custom else { return "Save and use" }
        return selectedCustomProfileID == nil ? "Add model profile" : "Update model profile"
    }

    @MainActor private func loadSavedProfiles() {
        do {
            savedProfiles = try GlideModelConnections.savedCustomProfiles()
            let selectedID = selectedCustomProfileID ?? GlideModelConnections.selectedCustomProfileID()
            if let selectedID, savedProfiles.contains(where: { $0.id == selectedID }) {
                selectedCustomProfileID = selectedID
                loadProfile(selectedID)
            } else {
                selectedCustomProfileID = nil
                beginNewProfile()
            }
        } catch {
            configured = false
            message = error.localizedDescription
            showingError = true
        }
    }

    @MainActor private func loadProfile(_ id: UUID) {
        do {
            guard let saved = try GlideModelConnections.savedCustomProfiles().first(where: { $0.id == id }) else {
                throw GlideModelConnections.ConnectionError.incomplete
            }
            loadingSavedProfile = true
            profileName = saved.name
            endpoint = saved.endpoint
            model = saved.model
            apiKey = try GlideModelConnections.customProfile(id: id)?.apiKey ?? ""
            models = []
            configured = !apiKey.isEmpty && !model.isEmpty && (try? CompatibleModelEndpoint(endpoint)) != nil
            message = ""
            showingError = false
            GlideModelConnections.selectCustomProfile(id)
            Task { @MainActor in
                await Task.yield()
                loadingSavedProfile = false
            }
        } catch {
            loadingSavedProfile = false
            configured = false
            message = error.localizedDescription
            showingError = true
        }
    }

    @MainActor private func beginNewProfile() {
        loadingSavedProfile = true
        selectedCustomProfileID = nil
        GlideModelConnections.selectCustomProfile(nil)
        profileName = ""
        endpoint = ""
        model = ""
        apiKey = ""
        models = []
        configured = false
        message = ""
        showingError = false
        Task { @MainActor in
            await Task.yield()
            loadingSavedProfile = false
        }
    }

    @MainActor private func deleteSelectedProfile() {
        guard let id = selectedCustomProfileID else { return }
        do {
            try GlideModelConnections.deleteCustomProfile(id: id)
            savedProfiles = try GlideModelConnections.savedCustomProfiles()
            if let next = savedProfiles.first {
                selectedCustomProfileID = next.id
                loadProfile(next.id)
            } else {
                beginNewProfile()
            }
        } catch {
            message = error.localizedDescription
            showingError = true
        }
    }

    @MainActor private func refreshModels() async {
        guard canFetch else { return }
        loading = true
        defer { loading = false }
        do {
            let parsed = try CompatibleModelEndpoint(endpoint)
            let found = try await GlideModelConnections.fetchModels(endpoint: parsed, apiKey: apiKey)
            try Task.checkCancellation()
            models = found
            message = found.isEmpty
                ? String(localized: "No models returned. Enter a model ID manually.")
                : String(localized: "Models loaded.")
            showingError = false
            if model.isEmpty, let first = found.first { model = first }
        } catch is CancellationError {
            return
        } catch {
            message = error.localizedDescription
            showingError = true
        }
    }

    private func save() {
        do {
            if provider == .custom {
                let id = try GlideModelConnections.saveCustomProfile(
                    id: selectedCustomProfileID,
                    name: profileName,
                    endpoint: endpoint,
                    model: model,
                    apiKey: apiKey
                )
                savedProfiles = try GlideModelConnections.savedCustomProfiles()
                selectedCustomProfileID = id
            } else {
                try GlideModelConnections.save(provider, endpoint: endpoint, model: model, apiKey: apiKey)
            }
            configured = true
            message = String(localized: "Model connection saved.")
            showingError = false
        } catch {
            configured = false
            message = error.localizedDescription
            showingError = true
        }
    }
}
