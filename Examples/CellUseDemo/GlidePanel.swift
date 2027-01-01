import SwiftUI
import CellUse

private enum GlidePanelMode: String, CaseIterable, Identifiable {
    case local, openAI, deepSeek, custom, geminiLive
    var id: String { rawValue }
    var provider: GlideModelProvider? {
        switch self {
        case .deepSeek: .deepSeek
        case .custom: .custom
        case .local, .openAI, .geminiLive: nil
        }
    }
}

struct GlidePanel: View {
    let model: ProbeModel
    @State private var mode: GlidePanelMode = .local
    @State private var command = String(localized: "Scroll down")
    @State private var key = ""
    @State private var providerConfigured = false
    @State private var selectedCustomProfileID = GlideModelConnections.selectedCustomProfileID()
    @State private var geminiConfigured = false
    @State private var showConnectionError = false
    @State private var connectionError = ""
    @State private var localVoice = GlideLocalVoice()
    @State private var confirm = false
    @FocusState private var editing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Control mode", selection: $mode) {
                Text("Local").tag(GlidePanelMode.local)
                Text("OpenAI Vision").tag(GlidePanelMode.openAI)
                Text("DeepSeek").tag(GlidePanelMode.deepSeek)
                Text("Custom API").tag(GlidePanelMode.custom)
                Text("Gemini Live").tag(GlidePanelMode.geminiLive)
            }.pickerStyle(.menu)
            Text("What should I do?").font(.title2.bold())
            HStack(alignment: .bottom) {
                TextField(mode == .geminiLive ? "Type a task, then speak to Gemini Live" : "Type or dictate a command",
                          text: $command, axis: .vertical)
                    .lineLimit(1...4).focused($editing).textFieldStyle(.roundedBorder)
                if mode == .geminiLive {
                    Image(systemName: "waveform").font(.title).foregroundStyle(.secondary)
                        .accessibilityLabel("Gemini Live voice starts with the task")
                } else {
                    Button {
                        if localVoice.listening { localVoice.stop() }
                        else { Task { await localVoice.start() } }
                    } label: {
                        Image(systemName: localVoice.listening ? "stop.circle.fill" : "mic.circle")
                            .font(.title)
                    }
                    .accessibilityLabel(localVoice.listening ? "Stop dictation" : "Dictate command")
                    .disabled(mode == .local && model.agentRun != nil)
                }
            }
            if !localVoice.error.isEmpty {
                Text(localVoice.error).font(.caption).foregroundStyle(.red)
            } else if localVoice.listening {
                Text("Listening on this iPhone…").font(.caption).foregroundStyle(.secondary)
            }
            if mode == .openAI {
                SecureField("OpenAI API key", text: $key)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .textFieldStyle(.roundedBorder).privacySensitive().focused($editing)
                Text("Up to 3 actions. Each step sends your command and a full screenshot to OpenAI. API charges apply. Use only non-sensitive test screens. Taps can miss.")
            } else if mode == .geminiLive {
                GeminiLiveSettingsEditor(configured: $geminiConfigured)
                    .id("gemini-live")
                Text("If OpenAI live sharing is running, Gemini Live pauses it to keep microphone audio with one provider. Tap Resume afterward.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let provider = mode.provider {
                GlideModelEndpointEditor(
                    provider: provider,
                    configured: $providerConfigured,
                    selectedCustomProfileID: $selectedCustomProfileID
                )
                    .id(provider.id)
            } else {
                HStack {
                    ForEach([String(localized: "Scroll down"), String(localized: "Tap General"), String(localized: "Type Hello")], id: \.self) { sample in
                        Button(sample) { command = sample }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
                Text("Dictate Scroll up or down, Tap followed by a unique visible label, or Type followed by text. Type accepts up to 32 printable ASCII characters. Skydive keeps screen images on this phone in Local mode.")
            }
            Text("Prepare the target app first. After starting, switch to it within 4 seconds. Return here to stop.")
                .font(.callout.bold())
            if let run = model.agentRun {
                Text("\(ReportLabel.text("runner",run.report.runner.status.rawValue)) · \(run.report.runner.acceptedInputCount) inputs accepted").bold()
                if let reason = run.report.runner.stopReason { Text(reason) }
                Text(model.glideStatus)
                Text("Close this sheet and reconnect to run another task.")
            } else {
                Button {
                    editing = false
                    confirm = true
                } label: {
                    Label("Start task", systemImage: "play.fill").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(!model.canArmControlDemo || !canStart)
                if !model.canArmControlDemo { Text("Return to phone setup to connect.").foregroundStyle(.secondary) }
            }
        }
        .font(.subheadline)
        .padding().background(.indigo.opacity(0.07), in: RoundedRectangle(cornerRadius: 22))
        .confirmationDialog(confirmationText, isPresented: $confirm, titleVisibility: .visible) {
            Button("Start and switch apps") {
                startTask()
            }
        }
        .alert("Model settings", isPresented: $showConnectionError) {
            Button("OK", role: .cancel) {}
        } message: { Text(connectionError) }
        .onChange(of: mode) { _, _ in
            providerConfigured = false
            geminiConfigured = false
            localVoice.stop()
        }
        .onChange(of: localVoice.transcript) { _, transcript in
            if !transcript.isEmpty { command = transcript }
        }
        .onDisappear { localVoice.stop() }
    }

    private var canStart: Bool {
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        switch mode {
        case .local: return GlideCommand.local(command) != nil || LabelAgent.label(command) != nil
        case .openAI: return !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .deepSeek, .custom: return providerConfigured
        case .geminiLive: return geminiConfigured
        }
    }

    private var confirmationText: String {
        switch mode {
        case .openAI: "Send screenshots to OpenAI and allow up to 3 actions?"
        case .deepSeek: "Send screenshots to DeepSeek and allow up to 3 actions?"
        case .custom: "Send screenshots to the configured model service and allow up to 3 actions?"
        case .geminiLive: "Stream microphone audio and screenshots to Gemini Live and allow up to 3 actions?"
        case .local: "Allow one action in the next app?"
        }
    }

    private func startTask() {
        localVoice.stop()
        switch mode {
        case .local:
            model.armGlide(goal: command, key: nil)
        case .openAI:
            model.armGlide(goal: command, key: key.trimmingCharacters(in: .whitespacesAndNewlines))
            key = ""
        case .deepSeek:
            do {
                guard let profile = try GlideModelConnections.profile(for: .deepSeek) else {
                    throw GlideModelConnections.ConnectionError.incomplete
                }
                model.armGlide(goal: command, key: nil, profile: profile)
            } catch {
                connectionError = error.localizedDescription
                showConnectionError = true
            }
        case .custom:
            do {
                guard let selectedCustomProfileID,
                      let profile = try GlideModelConnections.customProfile(id: selectedCustomProfileID) else {
                    throw GlideModelConnections.ConnectionError.incomplete
                }
                model.armGlide(goal: command, key: nil, profile: profile)
            } catch {
                connectionError = error.localizedDescription
                showConnectionError = true
            }
        case .geminiLive:
            do {
                guard let profile = try GeminiLiveConnections.profile() else {
                    throw GeminiLiveConnections.ConnectionError.incomplete
                }
                model.armGlide(goal: command, key: nil, geminiProfile: profile)
                guard model.agentRun != nil else {
                    connectionError = String(localized: "The phone session is no longer ready for Gemini Live.")
                    showConnectionError = true
                    return
                }
                if SkydiveSession.shared.live.streaming {
                    SkydiveSession.shared.live.pause()
                }
            } catch {
                connectionError = error.localizedDescription
                showConnectionError = true
            }
        }
    }
}
