import SwiftUI
import SafariServices
import UniformTypeIdentifiers

private struct ApprovalPage: Identifiable {
    let url: URL
    let id = UUID()
}

private struct ApprovalBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url:url)
    }
    func updateUIViewController(_ controller:SFSafariViewController,context:Context) {}
}

extension Color {
    /// Follows the system appearance, including while the app is open.
    init(light:Color,dark:Color) {
        self.init(uiColor:UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    }
}

struct GlideHome: View {
    // Shared with CarPlay, which can start a session without this screen.
    private let session = SkydiveSession.shared
    private var model: ProbeModel { session.model }
    private var account: GlideAccount { session.account }
    private var live: GlideLive { session.live }
    @AppStorage("glide.connectedOnce") private var returning = false
    @AppStorage("glide.carPlay") private var carPlay = false
    // The CarPlay widget picks CarPlay for one session, not the saved choice.
    @AppStorage(ScreenRecording.key) private var smoothScreen = false
    @State private var carOnce = false
    private var canStart: Bool { returning || model.phoneReady }
    @State private var login: Task<Void,Never>?
    @State private var settings = false
    @State private var setup = false
    @State private var authorize = false
    @State private var page: ApprovalPage?
    @State private var usingCode = false
    @State private var copied = false
    @AppStorage("skydive.shareConsent.v2") private var shareConsent = false
    @State private var share = false
    private var problem: String {
        get { session.problem }
        nonmutating set { session.problem = newValue }
    }
    @State private var showReply = false
    @State private var inbox = ReplyInbox.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric private var orbSize = 164.0
    private let ink = Color(light:Color(red:0.09,green:0.16,blue:0.26),dark:Color(red:0.92,green:0.95,blue:1))
    // Fills behind white text stay deep. Links and icons brighten on dark backgrounds.
    private let blue = Color(red:0.14,green:0.35,blue:0.88)
    private let accent = Color(light:Color(red:0.14,green:0.35,blue:0.88),dark:Color(red:0.47,green:0.68,blue:1))
    private var title: String {
        if session.starting { return session.wait == nil ? String(localized:"Getting ready…") : String(localized:"Waiting for you") }
        if live.connected {
            if let issue = live.issue { return issue.title }
            if live.paused { return String(localized:"Paused") }
            if live.quietInput { return String(localized:"No sound detected") }
            if let note = live.note {
                switch note.kind {
                case .reply: return String(localized:"Reply")
                case .done: return String(localized:"Done")
                case .help: return String(localized:"Needs help")
                case .progress: return String(localized:"Working")
                }
            }
            return live.audioReady ? String(localized:"Listening") : String(localized:"Connecting…")
        }
        if live.active { return String(localized:"Connecting…") }
        if account.busy { return account.code.isEmpty ? String(localized:"Connecting…") : String(localized:"Approve on OpenAI") }
        if !account.signedIn { return String(localized:"Talk to your iPhone") }
        return canStart ? String(localized:"Ready to dive?") : String(localized:"Connect this iPhone")
    }
    private var subtitle: String {
        if session.starting { return session.wait?.title ?? String(localized:"Keep your iPhone upright while Skydive connects.") }
        if let issue = live.issue { return issue.hint }
        if live.active { return live.quietInput || live.paused ? live.message : live.note?.text ?? live.message }
        if account.busy {
            if account.code.isEmpty { return String(localized:"Finish signing in with OpenAI.") }
            return copied ? String(localized:"Paste the code on OpenAI’s page and approve. Tap Done to return.") : String(localized:"Copy the code and open OpenAI in one tap.")
        }
        if !account.signedIn { return String(localized:"Use your voice to navigate apps.") }
        return canStart ? String(localized:"Starting a session shares your screen and microphone with OpenAI.") : String(localized:"Set up screen sharing and touch control.")
    }
    private var actionTitle: String {
        if session.starting { return String(localized:"Cancel") }
        if live.active { return String(localized:"Stop session") }
        if account.busy { return String(localized:"Cancel sign-in") }
        if !account.signedIn { return String(localized:"Connect ChatGPT") }
        return canStart ? String(localized:"Start session") : String(localized:"Set up phone control")
    }

    private func handleShortcut() {
        guard phase == .active, let target = SkydiveLaunch.shared.consume() else { return }
        guard !live.active, !session.starting, !account.busy, !setup, !authorize,
              !share, !inbox.presented, page == nil else { return }
        if settings {
            settings = false
            problem = String(localized:"Settings closed. Tap Start session when you’re ready.")
            return
        }
        account.restoreIfNeeded()
        beginSharing(car:target == .carPlay)
    }

    private func beginSharing(car: Bool = false) {
        carOnce = car
        if !account.signedIn { usingCode = false; authorize = true }
        else if !canStart { setup = true }
        else if shareConsent { startSession() }
        else { share = true }
    }

    private func startSession() { session.start(car:carPlay || carOnce) }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 690 || textSize >= .xxLarge
            let content = VStack(spacing:0) {
                HStack(spacing:7) { Image("SkydiveMark").resizable().frame(width:23,height:23); Text(verbatim:"Skydive Voice Pilot").lineLimit(1).minimumScaleFactor(0.6) }
                    .font(.title2.bold()).padding(.horizontal,52).padding(.top,compact ? 16 : 26)
                    .frame(maxWidth:.infinity)
                    .overlay(alignment:.topLeading) {
                        if account.signedIn {
                            Button { inbox.open() } label: {
                                Image(systemName:"bubble.left.and.text.bubble.right").font(.title3).padding(12)
                            }.accessibilityLabel("Replies").padding(.top,14).disabled(session.starting)
                        }
                    }
                    .overlay(alignment:.topTrailing) {
                        Button { settings = true } label: {
                            Image(systemName:"gearshape").font(.title3).padding(12)
                        }.accessibilityLabel("Settings")
                        .padding(.top,14).disabled(live.active || account.busy || session.starting)
                    }
                Spacer(minLength:compact ? 12 : 30)
                let d = min(orbSize,geo.size.width*0.46,geo.size.height*(compact ? 0.15 : 0.25))
                SkydiveBloom(size:d,listening:live.streaming,
                             visible:!setup && !settings && page == nil && !share && !authorize)
                    .scaleEffect(reduceMotion ? 1 : (live.streaming ? 1.055 : (live.active || session.starting ? 0.96 : 1)))
                    .animation(reduceMotion ? nil : .spring(duration:0.45,bounce:0.19),value:live.streaming)
                    .animation(reduceMotion ? nil : .easeInOut(duration:0.22),value:live.active || session.starting)
                Text(title).font(.system(size:30,weight:.bold)).tracking(-0.9).padding(.top,compact ? 16 : 40)
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration:0.2),value:title)
                Text(verbatim:subtitle)
                    .lineLimit(live.note == nil ? nil : 3)
                    .privacySensitive(live.note != nil)
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration:0.2),value:subtitle)
                    .font(.body).lineSpacing(3).foregroundStyle(ink.opacity(0.73))
                    .frame(maxWidth:320).fixedSize(horizontal:false,vertical:true).padding(.top,12)
                if live.note != nil && !live.quietInput {
                    Button("Read full message") {
                        if let saved = inbox.items.first, saved.note == live.note { inbox.open(saved.id) }
                        else { showReply = true }
                    }
                        .font(.subheadline.weight(.medium)).padding(.top,8)
                }
                if !account.code.isEmpty {
                    Text(account.code).font(.title2.monospaced().bold()).privacySensitive().padding(.vertical,14)
                    Button {
                        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier:account.code]],
                            options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(120)])
                        copied = true
                        page = ApprovalPage(url:URL(string:"https://auth.openai.com/codex/device")!)
                    } label: {
                        Label("Copy code & open OpenAI",systemImage:"doc.on.doc")
                    }.buttonStyle(.borderedProminent).tint(blue)
                } else if account.busy {
                    ProgressView().padding(.top,16)
                }
                if live.connected {
                    Button {
                        if live.paused { live.resumeFromButton(model) } else { live.pause() }
                    } label: {
                        Label(live.needsUnmute ? "Unmute and resume" : live.paused ? "Resume" : "Pause",systemImage:live.paused ? "play.fill" : "pause.fill")
                            .font(.subheadline.weight(.semibold)).padding(.horizontal,20).frame(minHeight:46)
                            .background(Color(light:.white.opacity(0.85),dark:.white.opacity(0.14)),in:Capsule())
                    }.buttonStyle(.plain).padding(.top,22)
                }
                if !live.active && !account.busy && !session.starting {
                    if !problem.isEmpty { Text(problem).foregroundStyle(.red).padding(.top,16) }
                    else if !live.message.isEmpty && account.signedIn {
                        Text(live.message).font(.subheadline).foregroundStyle(.secondary).padding(.top,14)
                    }
                }
                Spacer(minLength:compact ? 16 : 40)
                if !live.active && !account.busy && account.signedIn && canStart && !session.starting {
                    Picker("Screen to control",selection:$carPlay) {
                        Text("iPhone").tag(false)
                        Text("CarPlay").tag(true)
                    }.pickerStyle(.segmented).frame(maxWidth:240).padding(.bottom,18)
                }
                if ScreenRecording.shared.available && !carPlay && !live.active && !account.busy && account.signedIn && canStart && !session.starting {
                    Toggle(isOn:$smoothScreen) {
                        VStack(alignment:.leading,spacing:2) {
                            Text("Smooth screen").font(.subheadline.weight(.medium))
                            Text("iOS asks to record the screen each time.").font(.footnote).foregroundStyle(ink.opacity(0.67))
                        }.multilineTextAlignment(.leading)
                    }.frame(maxWidth:320).padding(.bottom,18)
                }
                if live.connected && !live.car && ScreenRecording.shared.available && !ScreenRecording.shared.on {
                    Button("Turn on smooth screen",systemImage:"record.circle") { live.recordScreen() }
                        .font(.subheadline.weight(.medium)).padding(.bottom,18)
                }
                Button {
                    if session.starting { session.cancelStart() }
                    else if live.active { live.stop() }
                    else if account.busy { login?.cancel() }
                    else { beginSharing() }
                } label: {
                    HStack(spacing:10) {
                        if live.active { Image(systemName:"stop.fill") }
                        else if !session.starting && !account.busy && account.signedIn && canStart {
                            Image(systemName:"waveform").font(.title3.weight(.semibold))
                        }
                        Text(actionTitle).font(.headline)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal,20).padding(.vertical,15)
                    .frame(maxWidth:.infinity,minHeight:60)
                    .background {
                        Capsule().fill(LinearGradient(colors:live.active
                            ? [Color(red:0.85,green:0.17,blue:0.23),Color(red:0.72,green:0.08,blue:0.17)]
                            : [Color(red:0.07,green:0.42,blue:0.92),blue,Color(red:0.18,green:0.23,blue:0.78)],
                            startPoint:.topLeading,endPoint:.bottomTrailing))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.24),lineWidth:1))
                            .shadow(color:(live.active ? Color.red : blue).opacity(0.20),radius:14,y:7)
                    }
                    .contentShape(Capsule())
                }.buttonStyle(.plain).frame(maxWidth:380)
                    .animation(reduceMotion ? nil : .easeInOut(duration:0.24),value:live.active)
                if !account.busy && !account.signedIn {
                    Button("Sign in with a code instead") { usingCode = true; authorize = true }
                        .font(.subheadline).padding(.top,16)
                }
                if live.streaming {
                    Label("Sharing screen and microphone with OpenAI",systemImage:"dot.radiowaves.left.and.right")
                        .font(.footnote).foregroundStyle(ink.opacity(0.75)).padding(.top,18)
                } else if !live.active && account.signedIn && canStart && !session.starting {
                    Text(carPlay ? "Use CarPlay control only when parked, or as a passenger." : "Pause or stop anytime").font(.footnote).foregroundStyle(ink.opacity(0.67))
                        .padding(.top,18)
                }
                Color.clear.frame(height:compact ? 12 : 30).accessibilityHidden(true)
            }.padding(.horizontal,24)
            if textSize.isAccessibilitySize {
                ScrollView { content.frame(minHeight:geo.size.height) }
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                content.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        .multilineTextAlignment(.center).foregroundStyle(ink).tint(accent)
        .background(LinearGradient(colors:[
            Color(light:Color(red:0.88,green:0.94,blue:1),dark:Color(red:0.06,green:0.11,blue:0.21)),
            Color(light:Color(red:0.98,green:0.99,blue:1),dark:Color(red:0.02,green:0.03,blue:0.07))
        ],startPoint:.top,endPoint:.bottom).ignoresSafeArea())
        .sensoryFeedback(.impact(weight:.light,intensity:0.75),trigger:live.connected) { was, now in !was && now }
        .sensoryFeedback(.impact(weight:.medium,intensity:0.85),trigger:live.connected) { was, now in was && !now }
        .onChange(of:live.note) { _, note in if note == nil { showReply = false } }
        .onChange(of:account.signedIn) { _, signedIn in
            if !signedIn { inbox.presented = false; inbox.clear() }
        }
        .sheet(isPresented:$inbox.presented) { ReplyHistory(live:live,inbox:inbox) }
        .sheet(isPresented:$showReply) {
            NavigationStack {
                ScrollView {
                    Text(verbatim:live.note?.text ?? "").privacySensitive()
                        .frame(maxWidth:.infinity,alignment:.leading).padding()
                }.navigationTitle("Skydive").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Done") { showReply = false } }
                    .safeAreaInset(edge:.bottom) {
                        Button("Stop session",role:.destructive) { live.stop() }.padding()
                    }
            }.presentationDetents([.medium,.large])
        }
        .sheet(isPresented:$settings) {
            SkydiveSettings(model:model,account:account,diagnostics:live.diagnostics)
                .onDisappear { if !account.signedIn { problem = "" } }
        }
        .sheet(isPresented:$setup) {
            NavigationStack {
                PhoneSetup(model:model)
            }
        }
        .onChange(of:session.needsSetup,initial:true) { _, needed in
            if needed { session.needsSetup = false; setup = true }
        }
        .onChange(of:account.browserURL) { _, url in
            page = url.map { ApprovalPage(url:$0) }
        }
        .onChange(of:account.busy) { _, busy in
            if !busy { page = nil }
        }
        .sheet(item:$page,onDismiss:{
            if account.browserURL != nil { login?.cancel() }
        }) { browser in
            ApprovalBrowser(url:browser.url).ignoresSafeArea()
        }
        .alert("Connect ChatGPT?",isPresented:$authorize) {
            Button("Continue") {
                problem = ""
                login = Task {
                    copied = false
                    do {
                        if usingCode { try await account.login() }
                        else { try await account.browserLogin() }
                    }
                    catch { if !Task.isCancelled { problem = error.localizedDescription } }
                }
            }
            Button("Cancel",role:.cancel) {}
        } message: {
            Text("Sign in on OpenAI’s page. You may see Codex access. This client is unofficial and saves your sign-in in this iPhone’s Keychain until you sign out. Your screen and microphone stay off during sign-in.")
        }
        .alert("Share screen and microphone?",isPresented:$share) {
            Button("Start listening") { shareConsent = true; startSession() }
            Button("Cancel",role:.cancel) {}
        } message: {
            Text("When you tap Start or run the Start Skydive shortcut, your screen and microphone, including visible notifications, will stream to OpenAI. Sharing continues when you return here until you tap Pause or Stop.")
        }
        .onChange(of:SkydiveLaunch.shared.pending,initial:true) { _,_ in handleShortcut() }
        .onChange(of:phase,initial:true) { _, phase in
            session.phoneChanged(phase)
            if phase == .active { handleShortcut() }
        }
    }
}

private struct SkydiveSettings: View {
    let model: ProbeModel
    let account: GlideAccount
    let diagnostics: GlideDiagnostics
    @Environment(\.dismiss) private var dismiss
    @AppStorage("skydive.shareConsent.v2") private var consent = false
    @AppStorage("launch.disabled") private var launchDisabled = false
    @AppStorage(KeepGoing.key) private var keepGoing = false
    @AppStorage(Thinking.key) private var thinking = Thinking.current
    @AppStorage(ActionApproval.key) private var approval = ActionApproval.risky.rawValue
    @State private var confirmFullAccess = false
    @AppStorage("launch.alarmRoutine") private var alarmRoutine = false
    @State private var checkingPhone = false
    @State private var screenCheck = ""
    @State private var confirmSignOut = false

    private func runPhoneCheck() async {
        defer { checkingPhone = false }
        screenCheck = String(localized:"Checking screen capture…")
        do {
            try await model.restorePhone()
            try Task.checkCancellation()
            screenCheck = String(localized:"Screen capture is working.")
        } catch {
            screenCheck = String(localized:"Couldn’t connect. Check Phone control and try again.")
        }
        if !model.closing && (model.hasSession || model.connecting) { await model.stop() }
    }
    @State private var logoutError = false
    @State private var destination: Destination?
    private enum Destination: String, Identifiable {
        case phone, models, usage
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { destination = .phone } label: {
                        Label("Phone control",systemImage:"iphone")
                    }
                    Button { destination = .models } label: {
                        Label("Models & APIs",systemImage:"cpu")
                    }
                    NavigationLink {
                        Form {
                            Section("Set up the Action Button") {
                                Text("1. Open iPhone Settings and choose Action Button.")
                                Text("2. Swipe to Shortcut, then tap Choose a Shortcut.")
                                Text("3. Search for Start Skydive and select it.")
                            }
                            Section {
                                Text("Press and hold the Action Button to open Skydive. Unlock your iPhone if asked.")
                                Text("Once set up, this starts sharing your screen and microphone with OpenAI. Your sharing confirmation setting still applies.")
                            }
                        }.navigationTitle("Action Button")
                    } label: {
                        Label("Action Button",systemImage:"button.vertical.left.press")
                    }
                    NavigationLink { CarGuide() } label: {
                        Label("Start in the car",systemImage:"car")
                    }
                    NavigationLink { MicrophoneCheck() } label: {
                        Label("Test microphone",systemImage:"mic")
                    }
                    Button { destination = .usage } label: {
                        Label("Usage & history",systemImage:"chart.bar")
                    }
                }
                Section {
                    ForEach(ActionApproval.allCases,id:\.self) { mode in
                        let chosen = ActionApproval(stored:approval) == mode
                        Button {
                            if mode == .full && !chosen { confirmFullAccess = true } else { approval = mode.rawValue }
                        } label: {
                            HStack {
                                VStack(alignment:.leading,spacing:2) {
                                    Text(mode.title).foregroundStyle(mode == .full ? Color.orange : .primary)
                                    Text(mode.summary).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if chosen { Image(systemName:"checkmark").foregroundStyle(.tint) }
                            }.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                } header: {
                    Text("Approving actions")
                } footer: {
                    Text("Applies to iPhone and CarPlay from the next session. Payments, passwords and verification codes always stay with you. The assistant follows these rules but can make mistakes, so keep an eye on it.")
                }
                .confirmationDialog("Allow full access?",isPresented:$confirmFullAccess,titleVisibility:.visible) {
                    Button("Allow full access",role:.destructive) { approval = ActionApproval.full.rawValue }
                } message: {
                    Text("Skydive will send, call, post, delete and change settings without asking you first. A misheard request may not be reversible.")
                }
                Section {
                    Toggle("Keep going on long tasks",isOn:$keepGoing)
                } footer: {
                    Text("If the assistant goes quiet in the middle of a long task, such as a game, Skydive asks it to go on. This uses more of your account limits. Changes apply from the next session. iPhone screen only.")
                }
                Section {
                    Picker("Thinking",selection:$thinking) {
                        ForEach(Thinking.allCases,id:\.self) { Text($0.title).tag($0) }
                    }
                } footer: {
                    Text("Think longer suits games and other tasks that need more thought. Every step may take longer and use more of your account limits. Think less may be slightly faster but could make more mistakes. Changes apply from the next session. iPhone screen only.")
                }
                Section {
                    Toggle("Open apps directly",isOn:Binding(get:{ !launchDisabled },set:{ launchDisabled = !$0 }))
                    if !launchDisabled { Toggle("Use my alarm shortcut",isOn:$alarmRoutine) }
                } footer: {
                    if alarmRoutine && !launchDisabled {
                        Text("Say “Run my alarm shortcut” to run your saved Skydive Alarms shortcut once per session. Only enable this if you trust its actions.")
                    } else if !launchDisabled {
                        Text("Clock, Spotify and Maps can open without Search. The optional alarm routine requires a trusted shortcut named Skydive Alarms.")
                    }
                }
                ReplyPreferences()
                Section {
                    Button { checkingPhone = true } label: {
                        HStack {
                            Label("Test phone control",systemImage:"checkmark.circle")
                            Spacer()
                            if checkingPhone { ProgressView() }
                        }
                    }
                    if !screenCheck.isEmpty {
                        Label(screenCheck,systemImage:"iphone").font(.subheadline)
                    }
                } footer: {
                    Text("Tests screen capture on this iPhone using the local VPN. No ChatGPT session starts.")
                }
                if account.signedIn {
                    if consent {
                        Section {
                            Button("Ask before sharing next time") { consent = false }
                        } footer: {
                            Text("Start session shares your screen and microphone with OpenAI until you pause or stop.")
                        }
                    }
                    Section {
                        Button("Sign out",role:.destructive) { confirmSignOut = true }
                    }
                }
                Section {
                    let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"
                    let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"
                    LabeledContent(String("Skydive Voice Pilot"),value:String(localized:"\(version) (build \(build))"))
                } footer: {
                    Text("An independent, unofficial client. Not affiliated with OpenAI or Apple.")
                }
            }
            .disabled(checkingPhone)
            .interactiveDismissDisabled(checkingPhone)
            .task(id:checkingPhone) { if checkingPhone { await runPhoneCheck() } }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() }.disabled(checkingPhone) }
            .sheet(item:$destination) { item in
                switch item {
                case .phone: NavigationStack { PhoneSetup(model:model) }
                case .models: NavigationStack { GlideProviderSettingsView() }
                case .usage: RunDetails(diagnostics:diagnostics,account:account)
                }
            }
            .confirmationDialog("Sign out of Skydive?",isPresented:$confirmSignOut,titleVisibility:.visible) {
                Button("Sign out",role:.destructive) {
                    do { try account.logout(); consent = false; dismiss() }
                    catch { logoutError = true }
                }
            }
            .alert("Couldn’t sign out",isPresented:$logoutError) {
                Button("OK",role:.cancel) {}
            } message: { Text("Unlock your iPhone and try again.") }
        }
        .multilineTextAlignment(.leading)
    }
}

/// Skydive can't create an automation or switch cellular data, so the user sets this up once.
private struct CarGuide: View {
    @Environment(\.scenePhase) private var phase
    @State private var ready = CellularAutomation.ready
    @AppStorage(SkydiveSession.startOnOpenKey) private var startOnOpen = false
    var body: some View {
        List {
            Section {
                Toggle("Start when opened on CarPlay",isOn:$startOnOpen)
            } footer: {
                Text("Opening Skydive on CarPlay then shares the car’s screen and microphone with OpenAI right away.")
            }
            Section {
                Text("1. In Shortcuts, create a shortcut called “Skydive in the Car”.")
                VStack(alignment:.leading,spacing:8) {
                    Text("2. Add these actions in this order:")
                    VStack(alignment:.leading,spacing:6) {
                        // The titles that Shortcuts shows for Skydive's own actions.
                        Text(NeedsCellularOffIntent.title).bold()
                        Text("If the result is true")
                        VStack(alignment:.leading,spacing:6) {
                            Text("Turn Cellular Data off")
                            Text(WaitForPhoneIntent.title).bold()
                            Text("Turn Cellular Data on")
                        }.padding(.leading,16)
                        Text("End If")
                    }.font(.subheadline).padding(.leading,16)
                }
                Text("3. Add an automation for when Skydive is opened, set to run immediately.")
                Text("4. Choose “Skydive in the Car” as the shortcut to run.")
                Button("Open Shortcuts") { UIApplication.shared.open(URL(string:"shortcuts://")!) }
            } header: { Text("Set up once") }
            footer: { Text("iOS blocks phone control while the VPN uses cellular, as it often does in a car. The automation turns cellular data off while Skydive connects, then back on. It runs in the background. The actions in bold are under Skydive in Shortcuts.") }
            if ready {
                Section { Label("The automation is working.",systemImage:"checkmark.circle.fill").foregroundStyle(.green) }
            }
        }
        .navigationTitle("Start in the car")
        .onChange(of:phase) { _,_ in ready = CellularAutomation.ready }
    }
}

private extension ActionApproval {
    var title: LocalizedStringKey {
        switch self {
        case .risky: "Approve for me"
        case .full: "Full access"
        }
    }
    var summary: LocalizedStringKey {
        switch self {
        case .risky: "Sends messages and calls you ask for. Asks before riskier actions"
        case .full: "Does what you say without asking"
        }
    }
}

private struct RunDetails: View {
    let diagnostics: GlideDiagnostics
    let account: GlideAccount
    @State private var usage: AccountUsage?
    @State private var loading = true
    @State private var measuring = true
    @State private var history: [GlideReport] = []
    @State private var selected = 0
    @State private var confirmDelete = false

    private func label(_ index: Int) -> String {
        let stamp = history[index].startedAt?.formatted(date:.abbreviated,time:.standard) ?? String(localized:"Earlier run")
        return index == 0 ? String(localized:"Latest · \(stamp)") : stamp
    }
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if account.signedIn {
                    Section("Account usage") {
                        if let usage {
                            if usage.reached { Label("Limit reached",systemImage:"exclamationmark.triangle").foregroundStyle(.orange) }
                            ForEach(usage.windows.indices,id:\.self) { i in
                                let window = usage.windows[i]
                                VStack(alignment:.leading,spacing:5) {
                                    LabeledContent(window.label,value:String(localized:"\(window.remaining) left"))
                                    ProgressView(value:100-window.used_percent,total:100)
                                    Text("Resets \(Date(timeIntervalSince1970:Double(window.reset_at)).formatted(date:.abbreviated,time:.shortened))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } else if loading { ProgressView() }
                        else { Text("Account limits unavailable. Pull down to retry.") }
                    }
                }
                if history.indices.contains(selected) {
                    let run = history[selected]
                    Section("Session history") {
                        Picker("Run",selection:$selected) {
                            ForEach(history.indices,id:\.self) { i in Text(label(i)).tag(i) }
                        }.pickerStyle(.navigationLink)
                        if let build = run.build { LabeledContent("Build",value:build) }
                        LabeledContent("Actions delivered",value:String(run.accepted))
                        LabeledContent("Commands declined",value:String(run.declined))
                        let helps = run.actions.filter { $0.notice == .help }
                        if let last = helps.last {
                            let resumed = run.actions.contains { $0.atMs > last.atMs && $0.result == .accepted }
                            LabeledContent("Help shown",value:String(helps.count))
                            LabeledContent("Input after last Help",value:resumed ? String(localized:"Yes") : String(localized:"None"))
                        }
                        if let last = run.performance?.lastInputMs {
                            LabeledContent("Time after last input",value:String(format:"%.1f s",Double(max(0,run.durationMs-last))/1000))
                        }
                        if let timeouts = run.performance?.navigationTimeouts {
                            LabeledContent("Screen update timeouts",value:String(timeouts))
                        }
                    }

                    Section {
                        LabeledContent("Time sharing",value:"\(run.sharingMs/1000) s")
                        if let changes = run.usageChange, !changes.isEmpty {
                            ForEach(changes.indices,id:\.self) { i in
                                let change = changes[i]
                                let label = change.seconds == 604800 ? String(localized:"Weekly") : String(localized:"\(change.seconds/3600) hour")
                                LabeledContent(label,value:change.points == 0 ? String(localized:"No visible change") : String(localized:"\(String(format:"%.2f",change.points))% used"))
                            }
                        } else if measuring && selected == 0 { Text("Checking account change…").foregroundStyle(.secondary) }
                        else { Text("No comparable usage readings yet.").foregroundStyle(.secondary) }
                    } header: { Text("Estimated usage") }
                    footer: { Text("Based on account changes during the run. Other sessions, rounding and delayed updates can affect this estimate.") }

                    if let perf = run.performance {
                        Section {
                            if let span = perf.inputSpanMs {
                                LabeledContent("First to last input",value:String(format:"%.2f s",Double(span)/1000))
                            }
                            if let frames = perf.navigationFrames, frames > 0 {
                                LabeledContent("Screen update after navigation",value:String(localized:"\((perf.navigationDelayMs ?? 0)/frames) ms avg"))
                            }
                            if let packets = perf.audioPackets {
                                LabeledContent("Audio packets sent",value:String(packets))
                                LabeledContent("Video packets sent",value:String(perf.videoPackets ?? 0))
                                if let signal = perf.signalDetected {
                                    LabeledContent("WebRTC signal",value:signal ? String(localized:"Detected") : String(localized:"Silent"))
                                }
                                if let signal = perf.microphoneSignal {
                                    LabeledContent("Microphone signal",value:signal ? String(localized:"Detected") : String(localized:"Silent"))
                                }
                                if let count = perf.audioRestarts {
                                    LabeledContent("Microphone retries",value:String(count))
                                }
                            }
                            if let taps = perf.tapFrames, taps > 0 {
                                LabeledContent("Screen update after tap",value:String(localized:"\((perf.tapDelayMs ?? 0)/taps) ms avg"))
                            }
                            if let moving = perf.movingFrames {
                                LabeledContent("Moving frames held back",value:String(moving))
                            }
                            if let hits = perf.settleLimitHits {
                                LabeledContent("Scroll waits reaching 2 seconds",value:String(hits))
                            }
                            LabeledContent("Stale commands blocked",value:String(run.actions.filter { $0.result == .oldView }.count))
                            LabeledContent("Command batches",value:String(perf.batches))
                            LabeledContent("Waiting for frames",value:"\(perf.frameWaitMs) ms")
                            LabeledContent("Wait commands",value:String(format:"%.2f s",Double(perf.sleepMs)/1000))
                            LabeledContent("Average frame processing",value:"\(perf.renderMs/max(1,perf.rendered)) ms")
                            LabeledContent("Duplicate frames skipped",value:String(perf.skipped))
                        } header: { Text("Performance") }
                        footer: { Text("Frame processing includes resizing and duplicate checks. Input timing excludes startup and the final voice reply.") }
                    }
                    Section("Session") {
                        LabeledContent("End reason",value:run.end?.label ?? String(localized:"Incomplete report"))
                        if let code = run.serviceCode {
                            LabeledContent("Service error",value:code)
                            if let matched = run.errorReferencesLastReply {
                                LabeledContent("Error references last reply",value:matched ? String(localized:"Yes") : String(localized:"No"))
                            }
                            if let ms = run.errorAfterReplyMs {
                                LabeledContent(ms < 0 ? "Error before reply" : "Error after reply",value:"\(abs(ms)) ms")
                            }
                            if let ms = run.errorQueueMs { LabeledContent("Error queued",value:"\(ms) ms") }
                        }
                        LabeledContent("Duration",value:"\(run.durationMs/1000) s")
                        if let ms = run.phoneSetupMs { LabeledContent("Phone setup",value:"\(ms) ms") }
                        if let ms = run.firstSoundMs { LabeledContent("Start to first sound",value:"\(ms) ms") }
                        if let ms = run.connectionMs { LabeledContent("Live connection",value:"\(ms) ms") }
                        LabeledContent("Audio interruptions",value:String(run.interruptions))
                        LabeledContent("Screen frames per second",value:String(format:"%.1f",run.fps))
                        if let recorded = run.performance?.recordedFrames {
                            LabeledContent("Frames from screen recording",value:"\(recorded*100/max(1,run.frames))%")
                        }
                        LabeledContent("Average frame age",value:"\(run.meanFrameAgeMs) ms")
                        LabeledContent("Control stalls",value:String(run.stalls))
                    }
                    Section("Timeline · newest first") {
                        if run.omitted > 0 { Text("\(run.omitted) earlier events omitted") }
                        ForEach(run.actions.indices.reversed(),id:\.self) { i in
                            let action = run.actions[i]
                            RunEventRow(action:action)
                        }
                    }
                    Section {
                        Button("Delete history",role:.destructive) { confirmDelete = true }
                            .confirmationDialog("Delete all local session reports?",isPresented:$confirmDelete,titleVisibility:.visible) {
                                Button("Delete all reports",role:.destructive) {
                                    do { try diagnostics.delete(); try StartLog.shared.delete(); dismiss() } catch { failed = true }
                                }
                            }
                        if failed { Text("Couldn’t delete the report.") }
                    } footer: {
                        Text("The last 20 runs stay on this iPhone. Reports contain timing and action categories, never screenshots, audio, typed text or replies.")
                    }
                } else {
                    Text("No report yet. Your next live session will save a report here.")
                }
            }
            .navigationTitle("Usage & history")
            .task {
                history = diagnostics.history()
                usage = await account.usage()
                loading = false
                await diagnostics.waitForUsage()
                history = diagnostics.history()
                measuring = false
            }
            .refreshable { usage = await account.usage() }
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

private struct RunEventRow: View {
    let action: GlideReport.Action
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text(action.notice?.label ?? action.kind.label)
                    .font(.subheadline.weight(.medium))
                if let scroll = action.scroll { Text(scroll.label).font(.caption) }
                Spacer()
                Text(String(format:"%.2f s",Double(action.atMs)/1000)).monospacedDigit()
            }
            if action.notice == nil {
                Text(verbatim:"\(action.result.label) · \(action.durationMs) ms")
                if let link = action.link { Text(link.label) }
                if let pickup = action.pickupMs, let service = action.serviceMs {
                    Text("Pickup \(pickup) ms · App service \(service) ms")
                }
                if let ms = action.screenMs { Text("Screen updated in \(ms) ms") }
                if action.timedOut == true { Text("Screen update timed out").foregroundStyle(.orange) }
                if let delay = action.queueMs, delay > 0 { Text("Queued for \(delay) ms") }
            }
        }.font(.caption).foregroundStyle(.secondary)
    }
}
