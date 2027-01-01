import Foundation
import Security
import SwiftUI

struct GeminiLiveProfile: Sendable {
    let model: String
    let apiKey: String
    var providerName: String { "Gemini Live · " + model }
}

enum GeminiLiveConnections {
    private static let service = (Bundle.main.bundleIdentifier ?? "Skydive") + ".gemini-live"
    private static let modelKey = "glide.gemini-live.model"

    static func savedModel() -> String {
        UserDefaults.standard.string(forKey: modelKey) ?? ""
    }

    static func savedAPIKey() throws -> String {
        try readKey() ?? ""
    }

    static func profile() throws -> GeminiLiveProfile? {
        let model = savedModel().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty, let key = try readKey(), !key.isEmpty else { return nil }
        return GeminiLiveProfile(model: model, apiKey: key)
    }

    static func save(model: String, apiKey: String) throws {
        let selected = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selected.isEmpty, !secret.isEmpty else { throw ConnectionError.incomplete }
        try writeKey(secret)
        UserDefaults.standard.set(selected, forKey: modelKey)
    }

    static func fetchModels(apiKey: String) async throws -> [String] {
        var request = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models")!,
                                 timeoutInterval: 18)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw ConnectionError.requestFailed
        }
        try Task.checkCancellation()
        guard let status = (response as? HTTPURLResponse)?.statusCode else {
            throw ConnectionError.invalidResponse
        }
        guard (200..<300).contains(status) else { throw ConnectionError.http(status) }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["models"] as? [[String: Any]] else {
            throw ConnectionError.invalidResponse
        }
        return Array(Set(rows.compactMap { row -> String? in
            guard let methods = row["supportedGenerationMethods"] as? [String],
                  methods.contains("bidiGenerateContent"),
                  let name = row["name"] as? String else { return nil }
            return name.hasPrefix("models/") ? String(name.dropFirst("models/".count)) : name
        })).sorted()
    }

    private static func query() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "api-key"]
    }

    private static func readKey() throws -> String? {
        var attributes = query()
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

    private static func writeKey(_ key: String) throws {
        let values: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(query() as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query().merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ConnectionError.keychain(status) }
    }

    enum ConnectionError: LocalizedError {
        case incomplete
        case invalidResponse
        case requestFailed
        case http(Int)
        case keychain(OSStatus)

        var errorDescription: String? {
            switch self {
            case .incomplete: String(localized: "Enter a Gemini API key and Live model.")
            case .invalidResponse: String(localized: "Gemini returned an invalid model list.")
            case .requestFailed: String(localized: "Couldn’t reach Gemini to fetch Live models.")
            case .http(let code): String(localized: "Gemini model discovery failed (HTTP \(code)).")
            case .keychain: String(localized: "Couldn’t securely save or read the Gemini API key.")
            }
        }
    }
}

struct GeminiLiveSettingsEditor: View {
    @Binding var configured: Bool
    @State private var apiKey = ""
    @State private var model = ""
    @State private var models = [String]()
    @State private var loading = false
    @State private var message = ""
    @State private var showingError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SecureField("Gemini API key", text: $apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .privacySensitive()
            HStack {
                Button("Fetch Gemini Live models") { Task { await refreshModels() } }
                    .disabled(loading || apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if loading { ProgressView() }
            }
            if !models.isEmpty {
                Picker("Available Gemini Live models", selection: $model) {
                    ForEach(Array(Set(models + (model.isEmpty ? [] : [model]))).sorted(), id: \.self) {
                        Text($0).tag($0)
                    }
                }
            }
            TextField("Gemini Live model ID", text: $model)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Text("Gemini Live streams microphone audio and screenshots to Google and can speak back. It can perform up to 3 supervised actions.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !message.isEmpty {
                Text(message).font(.caption).foregroundStyle(showingError ? .red : .secondary)
            }
            Button("Save Gemini Live") { save() }
                .buttonStyle(.borderedProminent)
                .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .onAppear {
            do {
                apiKey = try GeminiLiveConnections.savedAPIKey()
                model = GeminiLiveConnections.savedModel()
                configured = !model.isEmpty && !apiKey.isEmpty
            } catch {
                configured = false
                message = error.localizedDescription
                showingError = true
            }
        }
        .onChange(of: apiKey) { _, _ in
            configured = false
            message = ""
            showingError = false
        }
        .onChange(of: model) { _, _ in configured = false }
        .task(id: apiKey) {
            guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            await refreshModels()
        }
    }

    @MainActor private func refreshModels() async {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        loading = true
        defer { loading = false }
        do {
            let found = try await GeminiLiveConnections.fetchModels(apiKey: apiKey)
            try Task.checkCancellation()
            models = found
            message = found.isEmpty
                ? String(localized: "No Gemini Live models returned. Enter a model ID manually.")
                : String(localized: "Gemini Live models loaded.")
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
            try GeminiLiveConnections.save(model: model, apiKey: apiKey)
            configured = true
            message = String(localized: "Gemini Live settings saved.")
            showingError = false
        } catch {
            configured = false
            message = error.localizedDescription
            showingError = true
        }
    }
}
