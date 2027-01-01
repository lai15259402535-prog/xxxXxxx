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

enum GlideModelConnections {
    private static let service = (Bundle.main.bundleIdentifier ?? "Skydive") + ".model-providers"

    static func savedEndpoint(for provider: GlideModelProvider) -> String {
        UserDefaults.standard.string(forKey: endpointKey(provider)) ?? provider.defaultEndpoint
    }

    static func savedModel(for provider: GlideModelProvider) -> String {
        UserDefaults.standard.string(forKey: modelKey(provider)) ?? ""
    }

    static func savedAPIKey(for provider: GlideModelProvider) throws -> String {
        try readKey(provider) ?? ""
    }

    static func profile(for provider: GlideModelProvider) throws -> GlideModelProfile? {
        let endpointValue = savedEndpoint(for: provider)
        let model = savedModel(for: provider)
        guard let key = try readKey(provider), !model.isEmpty else { return nil }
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

    private static func query(_ provider: GlideModelProvider) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account(provider)]
    }

    private static func readKey(_ provider: GlideModelProvider) throws -> String? {
        var attributes = query(provider)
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
        let values: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(query(provider) as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(provider).merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ConnectionError.keychain(status) }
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
    @State private var endpoint: String
    @State private var apiKey: String
    @State private var model: String
    @State private var models = [String]()
    @State private var loading = false
    @State private var message = ""
    @State private var showingError = false

    init(provider: GlideModelProvider, configured: Binding<Bool>) {
        self.provider = provider
        _configured = configured
        _endpoint = State(initialValue: GlideModelConnections.savedEndpoint(for: provider))
        _model = State(initialValue: GlideModelConnections.savedModel(for: provider))
        _apiKey = State(initialValue: "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if provider == .custom {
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
            Button("Save and use") { save() }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .onAppear {
            do {
                apiKey = try GlideModelConnections.savedAPIKey(for: provider)
                configured = !model.isEmpty && !apiKey.isEmpty
            } catch {
                configured = false
                message = error.localizedDescription
                showingError = true
            }
        }
        .onChange(of: endpoint) { _, _ in
            models = []
            model = ""
            configured = false
            message = ""
            showingError = false
        }
        .onChange(of: apiKey) { _, _ in
            configured = false
            message = ""
            showingError = false
        }
        .onChange(of: model) { _, _ in configured = false }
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
            try GlideModelConnections.save(provider, endpoint: endpoint, model: model, apiKey: apiKey)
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
