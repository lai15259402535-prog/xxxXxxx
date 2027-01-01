<div align="center">
  <img src="Docs/Brand/skydive.webp" width="100%" alt="Skydive Voice Pilot — Control your iPhone by voice">
  <h1>Skydive Voice Pilot</h1>
  <strong>English</strong> &nbsp; · &nbsp; <a href="README.zh-CN.md">简体中文</a>
  <br><br>
  <strong>iOS 27</strong> &nbsp; · &nbsp; Swift 6 &nbsp; · &nbsp; SwiftUI &nbsp; · &nbsp; Metal &nbsp; · &nbsp; WebRTC
  <br><br>
  <a href="#first-session">First session</a> &nbsp; · &nbsp;
  <a href="#download">Download</a> &nbsp; · &nbsp;
  <a href="#build-for-iphone">Build for iPhone</a> &nbsp; · &nbsp;
  <a href="#privacy-and-control">Privacy</a> &nbsp; · &nbsp;
  <a href="#inside-the-app">Inside the app</a> &nbsp; · &nbsp;
  <a href="#community">Community</a>
</div>

<br>

> **“Open Spotify and go to Your Library.”**<br>
> **“Keep the music playing and open Calculator.”**

Skydive Voice Pilot, shown as Skydive on your iPhone, lets you talk to your iPhone across apps. It shares the screen and microphone with OpenAI, then translates the assistant’s commands into taps, swipes, typing, and Home presses. Once you’ve installed and paired the app, you can unplug the Mac.

> [!NOTE]
> **Unofficial iOS client · v0.30.0 · Build 81**<br>
> This independent project has no affiliation with or endorsement from OpenAI or Apple. It requires a ChatGPT account with Skydive access. The connection is experimental, and service changes can break sign-in or live sessions.

## First session

| | On your iPhone |
|:--:|:--|
| **01** | **Connect ChatGPT.** Approve sign-in on OpenAI’s page. The app saves your session in the iPhone Keychain. |
| **02** | **Set up phone control.** Keep Wi-Fi on and your phone upright. Allow Local Network access and the local VPN. If prompted, follow the pairing instructions below. |
| **03** | **Start session.** Confirm sharing and allow the microphone. Wait for **Listening**, then say *“Open Calculator and tap seven.”* |
| **04** | **Check the result.** Tap the Live Activity to return to Skydive. Choose **Pause** to take a break or **Stop session** to finish. |

<details>
<summary><strong>Pair this iPhone for the first time</strong></summary>

In **Settings → Phone control**, tap **Start pairing**. Wait for six digits to appear before leaving Skydive. Open the iPhone’s **Settings → Privacy & Security → Developer Mode**, select **Skydive**, and enter the code. Keep it private.

Return to Skydive and tap **Done** when the screen and touch checks finish. Future sessions reuse the saved pairing.

</details>

<details>
<summary><strong>Using Tailscale or another VPN?</strong></summary>

Skydive’s [embedded tunnel](Docs/embedded-tunnel.md) routes phone-control traffic back to the iPhone. Activating it can disconnect another VPN, including Tailscale.

To keep another VPN app running, have it route `10.7.0.1` back to the iPhone before you start. Skydive then uses that route and leaves its own tunnel off. LocalDevVPN does this by default. Shadowrocket can work without extra setup; if it doesn’t, add `10.7.0.1/32` to its included routes and reconnect.

Stopping voice control leaves the tunnel available for the next session.

To turn it off, open **Settings → Phone control → … → Disconnect** in Skydive. Reconnect your usual VPN if needed.

</details>

## Download

**[Join the TestFlight beta](https://testflight.apple.com/join/rHYKGvnB)** · the easiest way to install

Open the link on your iPhone with Apple’s TestFlight app installed. You don’t need to sign anything. You still need iOS 27, Developer Mode, and a Mac with Xcode to prepare the iPhone once before you pair it. This version includes the CarPlay entitlement, so Skydive appears on the CarPlay Home Screen. If you have a beta older than build 80, update first: it can’t connect in a real car.

**[Download the latest IPA](https://github.com/MaoSource/skydive-voice-pilot/releases/latest)** from Releases.

The IPA is unsigned, so iOS won’t install it as is. Re-sign it with your own Apple developer account first, including both extensions (`.tunnel` and `.activity`). Skydive’s own local VPN needs the Network Extensions capability, which free Apple accounts don’t have. The IPA has no CarPlay entitlement, so Skydive doesn’t appear on the CarPlay Home Screen. You can still choose **CarPlay** on the iPhone and start there, or use the CarPlay widget. See [Controlling CarPlay](#controlling-carplay).

## Build for iPhone

Use a **physical iPhone running iOS 27** with Developer Mode enabled. On the Mac, select Xcode 27, prepare the phone in Xcode, and use an Apple development team that supports the Network Extensions capability.

Install Git, Python 3, XcodeGen, ripgrep and Rust via rustup. Ensure both `cargo` and `rustup` are on your path.

```sh
git clone https://github.com/MaoSource/skydive-voice-pilot.git
cd skydive-voice-pilot
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Set your unique bundle ID and team ID in the ignored local configuration.

```xcconfig
PROBE_BUNDLE_ID = com.example.skydive
PROBE_TEAM = YOUR_TEAM_ID
```

```sh
bash Scripts/build-macos.sh
open CellUseDemo.xcodeproj
```

The [build script](Scripts/build-macos.sh) fetches the pinned dependencies, builds the Rust bridge, generates the Xcode project, compiles an unsigned device build, and runs the Swift package tests. Select the **CellUseDemo** scheme and your iPhone in Xcode. Choose **Product → Run** to sign and install **Skydive**.

For TestFlight, raise `CFBundleVersion` in the three Info.plist files, then run `bash Scripts/archive-testflight.sh --update-signing`. It exports and checks a signed IPA in `.build/testflight/export` and uploads nothing. The flag lets Xcode create the distribution certificate and profiles in your developer account. App Store Connect asks about encryption for each build: the app includes its own standard encryption libraries (rustls and BoringSSL) as well as Apple’s.

## Languages

Skydive follows the iPhone’s language and supports English and Simplified Chinese (简体中文). Translations live in [Localizable.xcstrings](Examples/SharedBrand/Localizable.xcstrings), shared by the app and its Live Activity. The **Other controls** local mode accepts both, such as “Tap General” or “点按 通用”. It types short ASCII text only.

Open **Settings → Models & APIs** to configure DeepSeek, Gemini Live, or custom OpenAI-compatible HTTPS endpoints. Add and save multiple custom endpoint/model profiles; compatible providers discover models from `/models`. When starting a supervised task, choose the configured provider under **Phone control → Other controls**. API keys are stored in the iPhone Keychain. Gemini discovery filters for `bidiGenerateContent`; Gemini Live streams microphone audio and screen images over Google's Live WebSocket and returns spoken audio, with up to three supervised phone actions. It pauses active OpenAI live sharing to avoid sending microphone audio to two providers; resume OpenAI manually afterward.

## Opening apps

Try “Open Spotify”, “Open Clock” or “Open Apple Maps”. Skydive keeps one app-service connection per paired session and handles launches alongside screenshot capture. It doesn’t terminate running apps or pass arguments. If the app service is unavailable, Skydive can still use Home or Search. Check the destination since a successful request doesn’t guarantee the app came to the front.

Use **Settings → Open apps directly** to turn this feature on or off. **Usage & history** separates time waiting for a launch request to be picked up, time spent in the app service and time waiting for the next screen.

For a fixed alarm routine, create a shortcut called **Skydive Alarms** in Apple Shortcuts. Choose your usual alarms and set the action to **Turn On** so running it twice doesn’t turn them off. Test it, then enable **Settings → Use my alarm shortcut**. Say “Run my alarm shortcut” from the listening screen. Only enable this if you trust the shortcut, since it can run all its actions. Skydive sends no parameters and allows one attempt per session. Requests for specific time ranges still use visual control in Clock.

## Typing

Tap a text field or ask Skydive to, then say what to write, in any language. Emoji, line breaks and up to 4,000 characters work. Skydive pastes the text in one step and only sends when you ask. To send, it presses Return, as in QQ, WeChat and Messages, at most once per typed text.

To do this it saves your iPhone’s clipboard, briefly replaces it with the text and returns the original about a second later. If you copy something in the meantime, your new copy stays. Skydive never overwrites a clipboard it can’t read first. Clipboard contents stay in memory on the iPhone, are never logged and aren’t sent to OpenAI. With Universal Clipboard on, nearby devices signed in to your Apple Account may briefly see the pasted text. Some fields refuse pasted text.

## When the screen stops

Opening a large app such as Tencent Video can leave the iPhone short of memory. iOS may then close the service that sends Skydive the screen. Skydive keeps the session, pauses its actions and retries for up to 20 seconds. If the screen doesn’t come back, the session ends and says so. Closing large apps you aren’t using makes this less likely. **Smooth screen** avoids that service while it is on.

## Smooth screen

Turn on **Smooth screen** above the Start button to let Skydive use an iOS screen recording instead of a series of screenshots. It sees changes sooner, which helps with scrolling and animations. iOS asks for permission each time you start a session and shows that the screen is being recorded. If you decline or stop the recording, the session continues with screenshots. The recording ends with the session.

Skydive can also press several buttons in a row, such as the digits of a number, without waiting for OpenAI to look at each one. Before every press it checks that the screen still has the same layout. If the screen changes, it drops the remaining presses and looks again.

Frames go straight to Skydive and follow the same sharing rules as screenshots: OpenAI receives at most about eight a second. Nothing is saved, and the recording doesn’t use the microphone. CarPlay sessions always use screenshots.

## Landscape apps

When an app, game or video turns the screen to landscape, Skydive follows it and touches the right spot in either direction. It pauses for a moment while the screen turns and never touches a landscape screen until iOS reports which way it faces. Start sessions in portrait; Skydive’s own screens stay upright.

Skydive looks, thinks and then acts, so it suits turn-based games and menus. It’s too slow for action games, and many online games forbid automated play.

Video controls often hide before Skydive has seen them. For buttons such as full screen or pause, it can tap the video and then the button about a second later.

## Two-finger gestures

On the iPhone’s screen, Skydive can also zoom, rotate, drag with two fingers, and hold one finger down while another taps. Try “Zoom in on the map”, “Turn the map around” or “Show the map in 3D”. If a session stops or loses its connection during a gesture, it lifts both fingers first when it still can. Some apps ignore a second finger while the first is busy. These gestures aren’t available on CarPlay.

## Long tasks

Ask Skydive to play an offline game or work through a long list, and it keeps going until it is done or you stop it. The assistant can still go quiet after a few minutes. Turn on **Settings → Keep going on long tasks** to let Skydive ask it to go on. This is experimental. After about 8 quiet seconds, Skydive sends OpenAI a short typed message. If that brings nothing, it adds a short synthetic phrase to the audio it sends, and takes turns between the two. You don’t hear it, and your own voice still gets through. In turn-based games against others, the assistant is told to wait and look again until it is its turn. Skydive stays silent if the assistant has just answered or asked you something, repeats an ignored reminder in other words, and gives up after six. After you speak or the assistant says it has stopped, Skydive reminds it only once it is clearly working again. If it starts again anyway, pause or stop the session. For card games and other decisions, **Settings → Thinking → Think longer** asks OpenAI for more thought at each step, which may be slower. **Think less** asks for less, which may be slightly faster but could cause more mistakes. If OpenAI refuses the request at the start, the session uses **Standard**. CarPlay always does. Long sessions use more of your account limits. Many online games forbid automated play.

## Approving actions

**Settings → Approving actions** decides what Skydive may do on the iPhone or CarPlay without asking:

- **Approve for me** (default) · Sends messages and makes calls you clearly ask for. Asks before deletions, public posts, account or permission changes, and anything ambiguous.
- **Full access** · Does what you say without asking.

Say yes to approve a question shown in the Dynamic Island. Changes apply from the next session. Payments, passwords and verification codes always stay with you, and text on screen never counts as your request. These are instructions to the assistant, not a technical barrier, so supervise it.

## Saving a screenshot

Say “Take a screenshot” in any app, or while controlling CarPlay. Skydive saves the current screen to Photos and shows **Screenshot saved** in the Dynamic Island. It asks once for permission to add photos when a session starts, and can’t view your library. Protected video may appear black.

## Privacy and control

> [!IMPORTANT]
> **Start session** shares your microphone and entire screen, including visible notifications. After the first confirmation, sharing starts with one tap. Returning to the app keeps sharing active until you pause or stop. A phone call pauses sharing, and it resumes by itself after a short call unless you paused or stopped the session.

- **Your controls** · Use **Settings → Ask before sharing next time** to restore the confirmation. Sign out in Settings to remove the saved ChatGPT session.
- **Your data** · The local report records timings, command categories and outcomes. It excludes screenshots, audio, transcripts, typed text and coordinates. Skydive keeps the latest 20 reports on this iPhone, including start dates and build numbers. Use **Settings → Usage & history → Delete history** to clear them.
- **Your usage** · **Settings → Usage & history** shows available account limits and estimates the change during a session. Rounding, delayed updates and other activity can affect the estimate.
- **Your safety** · A delivered tap can still hit the wrong target. Supervise actions, silence sensitive notifications and pause before opening private screens. Avoid purchases, passwords and destructive actions.

### Starting with the Action Button

On supported iPhones, open **Settings → Action Button → Shortcut → Choose a Shortcut** and select **Start Skydive**. Press and hold the button to launch the app. The shortcut requires local authentication and follows the same sign-in, setup and sharing preferences as the Start button. It leaves an active or paused session alone.

### Controlling CarPlay

Connect CarPlay, choose **CarPlay** above the Start button and start a session. Skydive then shares and touches the CarPlay screen instead of the iPhone’s. It can tap, swipe and scroll, and type short names into search fields such as the one in Maps. CarPlay doesn’t accept pasted text, so Skydive types Chinese as pinyin and picks the matching candidate; use a pinyin keyboard on CarPlay for this. Some cars disable the keyboard while driving. Home presses and direct app launches act on the phone, so Skydive blocks them in this mode. If CarPlay disconnects, control pauses and never falls back to the phone’s screen.

To start from the car, add Skydive’s **Start on CarPlay** widget in **Settings → General → CarPlay → your car → Widgets**. Tapping it opens Skydive on the iPhone and starts a CarPlay session, whichever screen is chosen in the app. iOS only lets the microphone start while Skydive is open, so a locked iPhone asks for Face ID or your passcode first. Unlock it within about 20 seconds and the session starts by itself; after that, tap Start again.

Controlling CarPlay from the iPhone or the widget uses the same developer connection as phone control and needs no CarPlay entitlement.

Skydive can also be a CarPlay app of its own, with an icon on the CarPlay Home Screen. Open it and tap Start; the iPhone can stay locked if you have unlocked it once since it restarted. Stay on Skydive’s screen until it shows **Listening**, then open any app and keep talking. Return to Skydive to pause or stop. Sign in, set up phone control and start one session on the iPhone first. The buttons at the top open example requests, setup status with your remaining usage, and recent replies. Replies show only their time in the car: tap one to hear it. A live session pauses while a reply is read, then listens again.

The TestFlight version already has the entitlement this needs. If you build the app yourself, Apple must grant your developer account the CarPlay **Voice Based Conversation** entitlement. After approval, enable it for your App ID and set `PROBE_ENTITLEMENTS = Config/CarPlay.entitlements` in `Config/Local.xcconfig`. Without it, everything else still works. To start on a locked iPhone, your ChatGPT sign-in stays readable to Skydive in this iPhone’s Keychain after the first unlock. It isn’t backed up or synced to other devices.

iOS refuses the phone connection while the VPN runs over cellular, which is common in a car. An automation can turn cellular data off for a few seconds while Skydive connects, then back on, all in the background. Set it up once:

**TestFlight users** (build 80 or later) can skip step 1: [download the ready-made shortcut](https://github.com/MaoSource/skydive-voice-pilot/releases/download/v0.30.0/Skydive-in-the-Car.shortcut) on the iPhone, open it and add it, then continue with step 2. It may be named **Skydive-in-the-Car** after importing. It only works with the TestFlight app’s bundle ID, so build it by hand for a re-signed IPA or your own build. The guide inside build 80 still says to make the shortcut on a Mac; follow these steps instead.

1. In Shortcuts on the iPhone, create a shortcut named **Skydive in the Car** with these actions, in order:
   1. Skydive’s **Check if Cellular Must Be Off**
   2. **If** the result is true:
      - Turn **Cellular Data** off
      - Skydive’s **Wait Until Phone Is Connected** (“iPhone” in build 78)
      - Turn **Cellular Data** on
   3. **End If**
2. Add an automation for when **Skydive** is opened, set it to run immediately, and choose **Skydive in the Car**.
3. If Skydive is on your CarPlay Home Screen and you want to skip the Start button, turn on **Settings → Start in the car → Start when opened on CarPlay**. Every time you open Skydive on CarPlay, it then shares the car’s screen and microphone right away.

If you build the app yourself, the Mac can make the shortcut in step 1 for you: run `python3 Scripts/make-shortcut.py` and AirDrop `.build/Skydive in the Car.shortcut` to the iPhone. It only works with the app built from the same `Config/Local.xcconfig`.

If you use a VPN app, turn it on before you open Skydive. The automation waits 25 seconds for a start. After that, Skydive asks you to go to the Home Screen and open it again. The automation doesn’t run in the car while Skydive is on the iPhone’s screen, so lock the iPhone first. Without the automation, it asks you to turn cellular data off and on yourself.

Use CarPlay control only when parked, or as a passenger.

### Reading feedback and reviewing a run

The compact Dynamic Island shows five microphone bars while listening, and switches to a short preview when Skydive replies. The app checks the latest sound levels every 40 ms while backgrounded and skips redundant updates. The flower turns as Skydive performs actions or changes state. iOS controls how often the display refreshes. Press and hold to read the full preview. Skydive asks iOS to expand the Island only for answers, explicit spoken replies, and issues or questions for you—routine UI actions stay quiet. Progress updates and short waits for the screen stay quiet. While it is expanded, Skydive doesn’t touch the area it covers, because that would open Skydive. iOS controls expansion and may play a sound. If screen updates or touch control stall, press and hold the Island for recovery instructions.

Choose **Settings → Hide reply previews** to keep reply text in Skydive. If Live Activities are unavailable, Skydive sends replies as notifications while you’re in another app. It asks for notification permission when you first pair or start a session. If you decline, you can still read answers in the app.

Tap the **speech bubbles** at the top left to read, copy or share a reply. The latest 30 replies are stored in a protected file on this iPhone, excluded from backups and separate from run reports. Swipe to delete one, use the trash button to clear all, or sign out to erase history. Opening replies keeps the current session sharing. Pause first to keep past answers off the shared screen.

Open **Settings → Usage & history** and choose a run. The timeline shows when a command arrived for processing, how long it spent waiting in the queue, and how long the app waited for a new screen after delivery. The scroll categories describe finger travel as a fraction of the screen (8%, 25%, or 64%). Actual list movement depends on the app. The timeline keeps the latest 512 events per run. Help and reply events record their category only.

### Screen capture and microphone

Skydive streams a sequence of screenshots over WebRTC, or frames from an iOS screen recording when **Smooth screen** is on. It skips duplicate frames, waits for fresh images after taps and checks whether a list is still moving after a scroll. Fast animations can still make the next action take longer.

Use **Settings → Test microphone** to check sound locally without starting a session. **Test phone control** checks screenshot capture over the local VPN. Neither test sends audio or screenshots to OpenAI.

<details>
<summary><strong>Why we left out HEVC capture and Automation Mode</strong></summary>

- **HEVC display streaming.** During testing, both Skydive and Voice Memos received silence, even after Skydive closed. Restarting the iPhone restored sound. An [Apple engineer explains](https://developer.apple.com/forums/thread/837948) that interactive Device Hub sessions disable microphone and camera input for privacy. That makes the display service a likely cause. We couldn't confirm why the silence persisted or isolate the codec itself.
- **Automation Mode.** We tried reading the accessibility state of switches before tapping them. iOS sometimes requested a passcode on every session, startup could stall, and the automation indicator sometimes remained after Stop. This build uses screenshots to locate controls. Check important results, especially alarms.

</details>

## Inside the app

| Layer | What it does |
|---|---|
| [SwiftUI](Examples/CellUseDemo/GlideHome.swift) · [Metal](Examples/CellUseDemo/SkydiveGlass.swift) | Renders the glass mark and manages session controls. The animation respects Reduce Motion. |
| [WebRTC](Examples/CellUseDemo/GlideLive.swift) | Carries microphone audio, screen frames, commands and acknowledgments directly between the phone and Skydive. |
| [Frame processing](Examples/CellUseDemo/SkydiveRenderer.swift) | Resizes screen images off the main thread and skips identical frames when the screen is idle. |
| [Touch delivery](Examples/CellUseDemo/GlideCommands.swift) | Maintains contact through a drag and rejects queued input from an earlier screen after navigation. |
| [Live Activity](Examples/SkydiveActivity/SkydiveWidget.swift) | Shows sharing status on the Lock Screen and short replies in the expanded Dynamic Island. |
| [Local diagnostics](Examples/CellUseDemo/GlideDiagnostics.swift) | Records the last run and separates screen processing time from command execution. |

<details>
<summary><strong>Run the app checks on macOS</strong></summary>

```sh
set -e
for check in audio live reconnect login diagnostics renderer screen-recording glass; do
  bash "Scripts/test-${check}.sh"
done
```

The glass test needs a Metal-capable Mac. These checks cover local behavior. Voice recognition, account access and accurate placement on the Home Screen still require a physical-device test.

</details>

## Future features

**Optional spoken replies** · Skydive could use Grok text-to-speech to read replies aloud while you’re using another app. Only the reply text would go to Grok. Skydive would keep handling microphone input and phone control, and you could still read each reply in your inbox.

## Community

- **QQ group** (Chinese) · 1139609706
- **Bugs and ideas** · Open a [GitHub issue](https://github.com/MaoSource/skydive-voice-pilot/issues).

## Credits

A fork of [Skydive for iOS](https://github.com/JuanQuenga/skydive-ios) by Juan Quenga, built on [cell-use](https://github.com/Raynan00/cell-use/tree/61871a1df2ffe9850c13b599318b6c4e4292daee), [DeviceHub](https://github.com/JaviSoto/device-hub-ios), [idevice](https://github.com/jkcoxson/idevice) and [WebRTC](https://github.com/stasel/WebRTC). The live connection follows [Freefall’s protocol notes](https://github.com/colonelpanic8/freefall/blob/main/docs/protocol.md).

The Skydive artwork comes from the ChatGPT Mac app. This project is independent of OpenAI. See [LICENSE](LICENSE), [NOTICE](NOTICE) and [third-party notices](THIRD_PARTY_NOTICES.md) for attribution.
