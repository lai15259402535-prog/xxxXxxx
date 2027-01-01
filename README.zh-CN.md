<div align="center">
  <img src="Docs/Brand/skydive.webp" width="100%" alt="Skydive Voice Pilot：用语音操控 iPhone">
  <h1>Skydive Voice Pilot</h1>
  <a href="README.md">English</a> &nbsp; · &nbsp; <strong>简体中文</strong>
  <br><br>
  <strong>iOS 27</strong> &nbsp; · &nbsp; Swift 6 &nbsp; · &nbsp; SwiftUI &nbsp; · &nbsp; Metal &nbsp; · &nbsp; WebRTC
  <br><br>
  <a href="#第一次使用">第一次使用</a> &nbsp; · &nbsp;
  <a href="#下载">下载</a> &nbsp; · &nbsp;
  <a href="#编译安装">编译安装</a> &nbsp; · &nbsp;
  <a href="#隐私与控制">隐私</a> &nbsp; · &nbsp;
  <a href="#内部结构">内部结构</a> &nbsp; · &nbsp;
  <a href="#交流与反馈">QQ 群</a>
</div>

<br>

> **“打开 Spotify，进入我的音乐库。”**<br>
> **“音乐别停，打开计算器。”**

Skydive Voice Pilot（在手机上显示为 Skydive）让你用说话的方式操控 iPhone，在各个 App 里都能用。它把屏幕和麦克风共享给 OpenAI，再把助手的指令变成点按、滑动、打字和回到主屏幕。装好并配对之后，就不用再连着 Mac。

> [!NOTE]
> **非官方 iOS 客户端 · v0.30.0 · Build 81**<br>
> 这是独立项目，与 OpenAI 和 Apple 没有关联，也未获其认可。你需要一个有 Skydive 使用权限的 ChatGPT 账号。连接方式是实验性的，服务一旦变动，登录或会话都可能失效。

## 第一次使用

| | 在 iPhone 上 |
|:--:|:--|
| **01** | **连接 ChatGPT。** 在 OpenAI 的页面上批准登录。App 会把登录状态存进 iPhone 的钥匙串。 |
| **02** | **设置手机控制。** 保持 Wi-Fi 打开，手机竖直拿着。允许访问本地网络和添加本地 VPN。如果提示配对，按下面的说明操作。 |
| **03** | **开始会话。** 确认共享，并允许使用麦克风。等到出现**正在聆听**，再说：*“打开计算器，点 7。”* |
| **04** | **检查结果。** 点实时活动回到 Skydive。想歇一下就点**暂停**，用完点**停止会话**。 |

<details>
<summary><strong>第一次配对这台 iPhone</strong></summary>

在 Skydive 的**设置 → 手机控制**里点**开始配对**。等六位数字出现后，再离开 Skydive。打开 iPhone 的**设置 → 隐私与安全性 → 开发者模式**，选择 **Skydive**，输入配对码。不要把配对码告诉别人。

回到 Skydive，等屏幕和触控检查完成后点**完成**。以后的会话会沿用这次配对。

</details>

<details>
<summary><strong>同时在用 Tailscale 或其他 VPN？</strong></summary>

Skydive 的[内置隧道](Docs/embedded-tunnel.md)会把手机控制的流量送回这台 iPhone。启用它可能会断开其他 VPN，包括 Tailscale。

想让其他 VPN App 继续运行，就在开始之前让它把 `10.7.0.1` 路由回这台 iPhone。这样 Skydive 会使用那条路由，不启用自己的隧道。LocalDevVPN 默认就是这样。Shadowrocket（小火箭）可能不用额外设置；如果不行，把 `10.7.0.1/32` 加进它的包含路由，然后重新连接。

停止语音控制后，隧道会保留，供下次会话使用。

要关闭它，在 Skydive 里打开**设置 → 手机控制 → … → 断开连接**。如有需要，再重新连接你平时用的 VPN。

</details>

## 下载

**[加入 TestFlight 测试](https://testflight.apple.com/join/rHYKGvnB)**（最简单的安装方式）

先在 iPhone 上装好 Apple 的 TestFlight，再打开这个链接，不用自己签名。你仍然需要 iOS 27，打开开发者模式，并在第一次配对前用 Mac 上的 Xcode 准备好这台 iPhone。这个版本自带 CarPlay 权限，CarPlay 主屏幕上会有 Skydive 图标。如果装的是 80 之前的测试版，请先更新，旧版在真车上连不上。

**[下载最新的 IPA](https://github.com/MaoSource/skydive-voice-pilot/releases/latest)**（在 Releases 里）

IPA 没有签名，不能直接安装。请先用自己的 Apple 开发者账号重新签名，两个扩展（`.tunnel` 和 `.activity`）也要签。Skydive 自带的本地 VPN 需要 Network Extensions 能力，免费 Apple 账号没有。它不含 CarPlay 权限，所以 CarPlay 主屏幕上不会出现 Skydive。你仍然可以在 iPhone 上选择 **CarPlay** 开始会话，或用 CarPlay 小组件启动，见[操控 CarPlay](#操控-carplay)。

## 编译安装

你需要一台**运行 iOS 27 的 iPhone 真机**，并打开开发者模式。在 Mac 上选用 Xcode 27，在 Xcode 里准备好这台手机，并使用支持 Network Extensions 能力的 Apple 开发者团队。

安装 Git、Python 3、XcodeGen、ripgrep，并通过 rustup 安装 Rust。确保 `cargo` 和 `rustup` 都在 PATH 里。

```sh
git clone https://github.com/MaoSource/skydive-voice-pilot.git
cd skydive-voice-pilot
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

在这份不会提交到 Git 的本地配置里，填上你自己的 Bundle ID 和团队 ID。

```xcconfig
PROBE_BUNDLE_ID = com.example.skydive
PROBE_TEAM = YOUR_TEAM_ID
```

```sh
bash Scripts/build-macos.sh
open CellUseDemo.xcodeproj
```

[编译脚本](Scripts/build-macos.sh)会下载固定版本的依赖、编译 Rust 桥接库、生成 Xcode 工程、编译一个未签名的真机版本，并运行 Swift 包的测试。然后在 Xcode 里选择 **CellUseDemo** scheme 和你的 iPhone，点 **Product → Run**，签名并安装 **Skydive**。

要发布到 TestFlight，先把三个 Info.plist 里的 `CFBundleVersion` 调高，再运行 `bash Scripts/archive-testflight.sh --update-signing`。它会在 `.build/testflight/export` 里导出并检查签名后的 IPA，不会上传任何东西。这个参数允许 Xcode 在你的开发者账号里创建发布证书和描述文件。App Store Connect 会对每个版本询问加密问题：除了苹果系统的加密，这个 App 还自带标准加密库（rustls 和 BoringSSL）。

## 语言

Skydive 跟随 iPhone 的语言，支持英文和简体中文。翻译都在 [Localizable.xcstrings](Examples/SharedBrand/Localizable.xcstrings) 里，App 和实时活动共用。**其他控制**里的本地模式两种语言都认，例如 “Tap General” 或“点按 通用”。它只能输入较短的 ASCII 文字。

在 Skydive **设置 → 模型与接口**里配置 DeepSeek、Gemini Live 或自定义 OpenAI 兼容 HTTPS 接口。自定义接口可以添加并保存多组地址和模型配置，之后自由切换；兼容接口从 `/models` 获取模型。开始受监督任务时，在**手机控制 → 其他控制**中选择已配置的服务。API 密钥保存在 iPhone 钥匙串中。Gemini 只显示支持 `bidiGenerateContent` 的模型；Gemini Live 通过 Google 实时 WebSocket 双向传输麦克风音频和屏幕图像，并语音回复；每次任务最多执行 3 个受监督操作。为避免麦克风音频同时发送给两个服务，Gemini Live 会暂停正在运行的 OpenAI 实时共享；完成后可手动恢复。

## 打开 App

可以说“打开 Spotify”“打开时钟”或“打开 Apple 地图”。Skydive 在每次配对会话中保持一条 App 服务连接，打开 App 的同时可以继续截屏。它不会关闭正在运行的 App，也不会传递参数。如果 App 服务不可用，Skydive 仍可以通过主屏幕或搜索来打开。请求成功不代表 App 一定到了前台，所以请看一眼结果。

这项功能在**设置 → 直接打开 App** 里开关。**用量与历史记录**会分别显示：等待处理打开请求的时间、App 服务花的时间，以及等待下一个画面的时间。

如果你有固定的闹钟，可以在“快捷指令”里新建一个名为 **Skydive Alarms** 的快捷指令。选好平时用的闹钟，把操作设为**打开**，这样运行两次也不会把它们关掉。先试一遍，再打开**设置 → 使用我的闹钟快捷指令**。在聆听状态下说“运行我的闹钟快捷指令”即可。这个快捷指令里的所有操作都会执行，所以只有在你信任它时才打开。Skydive 不传任何参数，每次会话只尝试一次。如果你要求的是具体时间段，仍会在“时钟”里通过画面操作。

## 打字

点一下输入框，或者让 Skydive 去点，然后说要写什么，任何语言都行。支持表情、换行，最多 4,000 个字符。Skydive 会一次性粘贴文字，只有你要求时才发送。发送时它会按回车，QQ、微信和“信息”都适用，每段文字最多按一次。

为此，它会先保存 iPhone 的剪贴板，短暂换成要输入的文字，大约一秒后再恢复。如果你在这期间复制了别的内容，会保留你新复制的。如果读不到原来的剪贴板，Skydive 不会覆盖它。剪贴板内容只留在 iPhone 的内存里，不会写进日志，也不会发给 OpenAI。如果开着通用剪贴板，登录同一 Apple 账户的附近设备可能会短暂看到粘贴的文字。有些输入框不接受粘贴。

## 画面中断时

打开腾讯视频这类大型 App 时，iPhone 的内存可能不够，iOS 会关掉给 Skydive 传送画面的服务。这时 Skydive 会保留会话、暂停操作，并在 20 秒内不断重试。如果画面没有恢复，会话会结束并告诉你。关掉不用的大型 App 可以减少这种情况。开启**流畅画面**时不会用到那个服务。

## 流畅画面

打开“开始”按钮上方的**流畅画面**，Skydive 就会改用 iOS 的屏幕录制，而不是一张张截屏。它能更早看到变化，滚动和有动画时更有用。每次开始会话，iOS 都会询问是否允许，并显示正在录屏。如果你拒绝或中途停止录制，会话会改用截屏继续。录制随会话一起结束。

Skydive 还可以连续按几个按钮，比如输入一串数字，不用等 OpenAI 逐个看过。每次按之前，它都会检查画面布局是否没变；如果变了，就放弃剩下的操作，重新看一遍。

画面直接交给 Skydive，共享规则和截屏一样：OpenAI 每秒最多收到大约八张。不会保存任何内容，录屏也不使用麦克风。CarPlay 会话始终使用截屏。

## 横屏 App

App、游戏或视频转成横屏时，Skydive 会跟着转，两个方向都能点准。屏幕旋转时它会暂停一下；在 iOS 报告朝向之前，它不会触碰横屏画面。请在竖屏状态下开始会话，Skydive 自己的界面始终是竖的。

Skydive 要先看、再想、再动手，所以适合回合制游戏和菜单操作。动作游戏对它来说太快，而且很多网络游戏禁止自动操作。

视频的控制按钮常常在 Skydive 看到之前就消失了。对于全屏、暂停这类按钮，它可以先点一下视频，大约一秒后再点按钮。

## 双指手势

在 iPhone 屏幕上，Skydive 还可以缩放、旋转、双指拖动，以及一指按住、另一指点按。可以说“把地图放大”“把地图转过来”或“用 3D 显示地图”。如果会话在手势中途停止或断开，只要还来得及，它会先抬起两根手指。有些 App 在第一根手指还在动时会忽略第二根。CarPlay 上不支持这些手势。

## 长任务

可以让 Skydive 玩单机游戏，或处理一长串事情，它会一直做到完成或你叫停为止。不过几分钟后助手仍可能安静下来。打开**设置 → 长任务自动继续**，Skydive 就会催它接着做。这是实验功能：大约安静 8 秒后，Skydive 会给 OpenAI 发一条简短的文字消息；如果没有反应，再在发出的声音里加一小段合成语音，两种方式轮流使用。你听不到它，你自己说的话照样能传过去。在和别人对战的回合制游戏里，助手会被告知先等待、再查看，直到轮到自己。如果助手刚回答完，或者正在问你问题，Skydive 不会催；提醒没有得到反应时会换个说法，六次之后就放弃。在你说话之后，或助手表示已经停下之后，只有它明显又开始工作了，Skydive 才会再提醒。如果它还是自己动了起来，请暂停或停止会话。玩牌之类需要做决定的任务，可以在**设置 → 思考程度**里选**多想一会儿**，让 OpenAI 每一步多想想，但可能更慢。选**少想一点**可能稍快，但也可能更容易出错。如果 OpenAI 在开始时拒绝这个要求，会话会改用**标准**。CarPlay 始终用**标准**。长时间会话会消耗更多账号额度。很多网络游戏禁止自动操作。

## 操作批准

**设置 → 操作批准**决定 Skydive 在 iPhone 或 CarPlay 上可以不问你就做什么：

- **帮我批准**（默认）· 你明确要求的消息和电话会直接发送、拨打。删除、公开发布、修改账号或权限，以及意思不清楚的事，会先问你。
- **完全访问** · 你说什么就做什么，不再询问。

灵动岛上显示问题时，说“可以”即表示同意。改动从下一次会话开始生效。付款、密码和验证码始终由你自己处理，屏幕上的文字也绝不会被当成你的要求。这些只是给助手的指示，不是技术上的限制，所以请留意它的操作。

## 保存截屏

在任何 App 里，或在操控 CarPlay 时，说“截个屏”。Skydive 会把当前画面存进“照片”，并在灵动岛显示**已保存截屏**。开始会话时，它会请求一次添加照片的权限，但看不到你的图库。受保护的视频可能显示为黑屏。

## 隐私与控制

> [!IMPORTANT]
> **开始会话**会共享你的麦克风和整个屏幕，包括看得到的通知。第一次确认之后，以后点一下就开始共享。回到 App 时共享仍会继续，直到你暂停或停止。来电会暂停共享；短暂通话之后会自动恢复，除非你已经暂停或停止了会话。

- **你的控制** · 点**设置 → 下次共享前询问**可以恢复确认步骤。在设置里退出登录，会删除保存的 ChatGPT 登录状态。
- **你的数据** · 本地报告只记录耗时、指令类别和结果，不包含截屏、声音、文字记录、输入的内容和坐标。Skydive 在这台 iPhone 上保留最近 20 份报告，包括开始日期和版本号。点**设置 → 用量与历史记录 → 删除历史记录**可以清除。
- **你的用量** · **设置 → 用量与历史记录**会显示账号的可用额度，并估算一次会话用掉了多少。四舍五入、更新延迟和其他使用都会影响估算。
- **你的安全** · 点按送达了，也仍可能点错地方。请留意它的操作，把敏感通知静音，打开私密页面前先暂停。避免用它购物、输入密码或做无法撤销的操作。

### 用操作按钮启动

在支持的 iPhone 上，打开**设置 → 操作按钮 → 快捷指令 → 选取快捷指令**，选择**启动 Skydive**。按住按钮即可打开 App。这个快捷指令需要在本机验证身份，登录、设置和共享偏好都与“开始”按钮一致。如果会话正在进行或已暂停，它不会改动会话。

### 操控 CarPlay

连接 CarPlay，在“开始”按钮上方选择 **CarPlay**，然后开始会话。Skydive 会共享并操作 CarPlay 屏幕，而不是 iPhone 屏幕。它可以点按、滑动和滚动，也能在地图这类搜索框里输入较短的名称。CarPlay 不支持粘贴，所以 Skydive 输入中文时会打拼音，再选对应的候选词；请在 CarPlay 上使用拼音键盘。有些车在行驶时会禁用键盘。回到主屏幕和直接打开 App 作用在手机上，所以在这个模式下会被 Skydive 拦下。如果 CarPlay 断开，操控会暂停，绝不会转去操作手机屏幕。

想从车上开始，可以在**设置 → 通用 → CarPlay 车载 → 你的车 → 小组件**里添加 Skydive 的**在 CarPlay 上开始**小组件。点它会在 iPhone 上打开 Skydive 并开始 CarPlay 会话，不管 App 里选的是哪个屏幕。iOS 只允许 Skydive 在打开状态下启用麦克风，所以 iPhone 锁着时会先要求面容 ID 或密码。在大约 20 秒内解锁，会话就会自动开始；超过时间就要再点一次“开始”。

从 iPhone 或小组件操控 CarPlay，用的是和手机控制相同的开发者连接，不需要 CarPlay 权限。

Skydive 也可以作为独立的 CarPlay App，在 CarPlay 主屏幕上有自己的图标。打开它，点“开始”；只要 iPhone 重启后解锁过一次，就可以一直锁着。请停留在 Skydive 的页面，直到显示**正在聆听**，然后就可以打开任意 App 继续说。回到 Skydive 可以暂停或停止。使用前，请先在 iPhone 上登录、设置好手机控制，并完整开始过一次会话。顶部的按钮可以打开示例指令、设置状态与剩余用量，以及最近的回复。在车上，回复只显示时间，点一下就会读出来。读回复时会暂停正在进行的会话，读完再继续聆听。

TestFlight 版已经带有所需的权限。自己编译时，需要 Apple 给你的开发者账号开通 CarPlay **Voice Based Conversation** 权限。获批后，在你的 App ID 上启用它，并在 `Config/Local.xcconfig` 里设置 `PROBE_ENTITLEMENTS = Config/CarPlay.entitlements`。没有这项权限，其他功能照常可用。为了能在锁屏时开始，iPhone 首次解锁之后，Skydive 就能从这台 iPhone 的钥匙串里读取你的 ChatGPT 登录状态。它不会备份，也不会同步到其他设备。

VPN 走蜂窝网络时，iOS 会拒绝手机控制的连接，这在车上很常见。可以用一个自动化来解决：Skydive 连接时关闭蜂窝数据几秒钟，连上后再打开，全程在后台进行。只需设置一次：

**TestFlight 用户**（80 或更新的版本）可以跳过第 1 步：在 iPhone 上[下载做好的快捷指令](https://github.com/MaoSource/skydive-voice-pilot/releases/download/v0.30.0/Skydive-in-the-Car.shortcut)，打开并添加，然后从第 2 步开始。导入后的名称可能是 **Skydive-in-the-Car**。它只认 TestFlight 版的包名，重新签名的 IPA 和自己编译的版本请手动建。80 版 App 里的说明还写着在 Mac 上生成快捷指令，请以这里为准。

1. 在 iPhone 的“快捷指令”里新建一个快捷指令，命名为 **Skydive in the Car**，按顺序加入这些操作：
   1. Skydive 的**检查是否要关闭蜂窝**
   2. **如果**上一步的结果为真：
      - 关闭**蜂窝数据**
      - Skydive 的**等待手机连接完成**
      - 打开**蜂窝数据**
   3. **结束如果**
2. 新建自动化：打开 **Skydive** 时，立即运行，并选择 **Skydive in the Car**。
3. 如果 CarPlay 主屏幕上有 Skydive，又不想点“开始”，打开**设置 → 在车上启动 → 在 CarPlay 上打开时自动开始**。之后每次在 CarPlay 上打开 Skydive，都会立即共享车机屏幕和麦克风。

如果你自己编译 App，也可以让 Mac 生成第 1 步的快捷指令：运行 `python3 Scripts/make-shortcut.py`，再把 `.build/Skydive in the Car.shortcut` 隔空投送到 iPhone。它只能配合用同一份 `Config/Local.xcconfig` 编译的 App 使用。

如果你用 VPN App，请先打开它，再打开 Skydive。自动化会等 25 秒，看你是否开始。超过之后，Skydive 会请你回到主屏幕，重新打开它。当 iPhone 屏幕上正开着 Skydive 时，从车上打开不会触发自动化，所以请先锁定 iPhone。没有设置自动化时，它会请你自己关闭再打开蜂窝数据。

请只在停车时，或作为乘客时，使用 CarPlay 操控。

### 查看反馈和回顾会话

聆听时，紧凑的灵动岛会显示五格麦克风音量；Skydive 回复时，会切换成简短预览。App 在后台每 40 毫秒检查一次最新音量，并跳过重复的更新。Skydive 执行操作或状态变化时，花朵会转动。显示多久刷新一次由 iOS 决定。按住灵动岛可以看完整预览。只有遇到回答、明确要说给你听的回复，以及需要你处理的问题时，Skydive 才会请 iOS 展开灵动岛；普通操作、进度更新和短暂等待画面时都保持安静。灵动岛展开期间，Skydive 不会触碰它盖住的区域，否则会误开 Skydive。是否展开由 iOS 决定，可能会有提示音。如果画面更新或触控卡住了，按住灵动岛可以查看恢复方法。

打开**设置 → 隐藏回复预览**，回复文字就只留在 Skydive 里。如果实时活动不可用，你在用其他 App 时，Skydive 会用通知发送回复。第一次配对或开始会话时，它会请求通知权限；如果拒绝，仍可以在 App 里看回答。

点左上角的**对话气泡**，可以阅读、拷贝或分享回复。最近 30 条回复存在这台 iPhone 上的受保护文件里，不进备份，也与会话报告分开。左滑可以删除一条，点垃圾桶按钮可以全部清除，退出登录也会清空。查看回复时，当前会话仍在共享。如果不想让以前的回答出现在共享画面里，请先暂停。

打开**设置 → 用量与历史记录**，选择一次会话。时间线会显示指令何时到达、排队等了多久，以及送达后等新画面用了多久。滚动类别表示手指移动的距离占屏幕的比例（8%、25% 或 64%），列表实际滚动多少取决于 App。每次会话的时间线保留最近 512 个事件。求助和回复事件只记录类别。

### 截屏与麦克风

Skydive 通过 WebRTC 传送一连串截屏；开启**流畅画面**时，传送的是 iOS 录屏的画面。它会跳过重复的画面，点按后等待新画面，滚动后检查列表是否还在动。遇到快速动画时，下一步操作仍可能变慢。

用**设置 → 测试麦克风**可以在本机检查声音，不用开始会话。**测试手机控制**会通过本地 VPN 检查截屏。两项测试都不会把声音或截屏发给 OpenAI。

<details>
<summary><strong>为什么没有采用 HEVC 画面和自动化模式</strong></summary>

- **HEVC 显示流。** 测试时，Skydive 和“语音备忘录”录到的都是静音，关闭 Skydive 后也一样，重启 iPhone 才恢复。一位 [Apple 工程师解释](https://developer.apple.com/forums/thread/837948)说，出于隐私考虑，交互式的 Device Hub 会话会停用麦克风和摄像头输入。因此问题很可能出在显示服务上。静音为什么一直持续，以及是否与编码本身有关，我们没能确认。
- **自动化模式。** 我们试过在点按开关之前，先读取它的辅助功能状态。但 iOS 有时每次会话都要求输入密码，启动可能卡住，停止之后自动化标志有时还在。所以这个版本通过截屏来定位控件。重要的结果请自己确认，尤其是闹钟。

</details>

## 内部结构

| 层 | 作用 |
|---|---|
| [SwiftUI](Examples/CellUseDemo/GlideHome.swift) · [Metal](Examples/CellUseDemo/SkydiveGlass.swift) | 绘制玻璃质感的标志，管理会话按钮。动画遵循“减弱动态效果”设置。 |
| [WebRTC](Examples/CellUseDemo/GlideLive.swift) | 在手机与 Skydive 服务之间直接传送麦克风声音、屏幕画面、指令和确认。 |
| [画面处理](Examples/CellUseDemo/SkydiveRenderer.swift) | 在主线程之外缩放画面，屏幕静止时跳过相同的画面。 |
| [触控](Examples/CellUseDemo/GlideCommands.swift) | 拖动时保持手指接触，页面切换后丢弃针对旧画面的排队操作。 |
| [实时活动](Examples/SkydiveActivity/SkydiveWidget.swift) | 在锁定屏幕显示共享状态，在展开的灵动岛显示简短回复。 |
| [本地诊断](Examples/CellUseDemo/GlideDiagnostics.swift) | 记录最近一次会话，并把画面处理时间和指令执行时间分开统计。 |

<details>
<summary><strong>在 macOS 上运行 App 检查</strong></summary>

```sh
set -e
for check in audio live reconnect login diagnostics renderer screen-recording glass; do
  bash "Scripts/test-${check}.sh"
done
```

glass 测试需要支持 Metal 的 Mac。这些检查只覆盖本地行为。语音识别、账号访问，以及在主屏幕上能否点准，仍需要用真机测试。

</details>

## 以后的功能

**可选的语音回复** · 当你在用其他 App 时，Skydive 可以用 Grok 的文字转语音把回复读出来。只有回复的文字会发给 Grok。麦克风输入和手机控制仍由 Skydive 处理，每条回复也仍可以在收件箱里看。

## 交流与反馈

- **QQ 群** · 1139609706
- **问题和建议** · 也可以在 [GitHub Issues](https://github.com/MaoSource/skydive-voice-pilot/issues) 里提。

## 致谢

本项目 fork 自 Juan Quenga 的 [Skydive for iOS](https://github.com/JuanQuenga/skydive-ios)，基于 [cell-use](https://github.com/Raynan00/cell-use/tree/61871a1df2ffe9850c13b599318b6c4e4292daee)、[DeviceHub](https://github.com/JaviSoto/device-hub-ios)、[idevice](https://github.com/jkcoxson/idevice) 和 [WebRTC](https://github.com/stasel/WebRTC) 构建。实时连接参考了 [Freefall 的协议笔记](https://github.com/colonelpanic8/freefall/blob/main/docs/protocol.md)。

Skydive 的图标和图片来自 ChatGPT 的 Mac App。本项目独立于 OpenAI。署名信息见 [LICENSE](LICENSE)、[NOTICE](NOTICE) 和[第三方声明](THIRD_PARTY_NOTICES.md)。
