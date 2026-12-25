<div align="center">
  <img src="docs/zh-Hans/logo.webp" alt="Ronin Mahjong" height="160">
  <h1>浪人麻将 iPhone / iPad / Mac 版</h1>
  <h3><em>公平、无服务器、点对点的日本立直麻将，原生应用</em></h3>
</div>

<p align="center">
  <i><a href="https://github.com/predatorray/ronin-mahjong">Ronin Mahjong</a> 的 App 版。它的房间与网页版互不相通，<br>同桌的每位玩家都需要安装 App。</i>
</p>

<p align="center">
  <img alt="iOS 17+" src="https://img.shields.io/badge/iOS%20%7C%20iPadOS-17%2B-f0407e">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-8a5cc2">
  <img alt="Xcode 16+" src="https://img.shields.io/badge/Xcode-16%2B-147efb">
  <a href="https://github.com/predatorray/ronin-mahjong"><img alt="网页版" src="https://img.shields.io/badge/web-version-c8242b"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue"></a>
</p>

<p align="center">
  <a href="README.md">English</a> | <b>简体中文</b> | <a href="README.zh-TW.md">繁體中文</a> | <a href="README.ja.md">日本語</a>
</p>

<h3 align="center"><a href="#在-mac-上运行">💻 在 Mac 上运行</a> · <a href="#在-iphone-上运行">📱 在 iPhone 上运行</a> · <a href="https://www.predatorray.me/ronin-mahjong/">▶ 玩网页版</a></h3>

---

<p align="center">
  <img src="docs/zh-Hans/home.webp" alt="主界面与所选角色">
</p>

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/zh-Hans/table.webp" alt="牌桌（可以立直）"><br><sub>牌桌（可以立直）</sub></td>
    <td width="50%" align="center"><img src="docs/zh-Hans/room.webp" alt="联机房间，空位显示二维码"><br><sub>联机房间，空位显示二维码</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/zh-Hans/characters.webp" alt="选择角色"><br><sub>选择角色</sub></td>
    <td width="50%" align="center"><img src="docs/zh-Hans/result.webp" alt="和牌结算"><br><sub>和牌结算</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/zh-Hans/home-ipad.webp" alt="iPad 主界面"><br><sub>iPad 主界面</sub></td>
    <td width="50%" align="center"><img src="docs/zh-Hans/table-ipad.webp" alt="iPad 牌桌"><br><sub>iPad 牌桌</sub></td>
  </tr>
</table>

<p align="center"><sub>预览图由应用代码在 iOS 之外渲染而成，字体和细节与真机略有不同。</sub></p>

## 特色

* **想和谁玩都行**：可以四人联机，也可以让真人和规则机器人（简单／普通／困难）任意混搭。
* **没有游戏服务器**：玩家通过 Game Center 找到彼此，之后设备之间直接通信。没有任何服务器知道牌面或负责记分。
* **没有发牌人**：洗牌和发牌都经过加密，由所有玩家共同完成，每局结束后还会进行审计。
* **主流线上规则**（天凤／雀魂风格）：与网页版完全一致，详见网页版的 [RULES.md](https://github.com/predatorray/ronin-mahjong/blob/main/docs/RULES.md)（英文）。
* **八位原创动漫风格角色**：你选择的角色会在主界面迎接你，点一下还会回应。每位角色都有会变换的表情和专属日语语音，重要的宣言会播放特写动画。
* **为触屏设计**：连点两次或向上滑动即可出牌，在 iPhone 上还有振动反馈。在 Mac 上则是点按两次或向上拖动。
* **日式背景音乐**：对局中播放，可在 **设置 → 声音** 中从五首曲子里选择，也可以关闭。
* **全程横屏**：从 iPhone SE 到 13 英寸 iPad 都能适配，在 Mac 上窗口大小可以随意调整。
* **支持 English、简体中文、繁體中文和日本語**：默认跟随系统语言，可在主界面或设置中切换。
* **AI 代理**：借助 Apple 智能，直接在设备上运行。[详见下文](#ai-代理)。

本版本去掉了需要 API 密钥的 AI 代理。

## 在 Mac 上运行

需要 macOS 14 或更高版本，Apple 芯片和 Intel 机型均可，不需要 Xcode 或 Apple ID。

1. 从[最新版本](https://github.com/predatorray/ronin-mahjong-ios/releases/latest)下载 `RoninMahjong-mac-….zip`。
2. 解压后，把 **RoninMahjong** 移到 **应用程序** 文件夹。
3. 打开应用。由于应用没有经过 Apple 公证，macOS 会阻止它打开，关闭提示即可。
4. 前往 **系统设置 → 隐私与安全性**，向下滚动到 **安全性**，点击 **仍要打开**。这个按钮只在尝试打开应用后的约一小时内显示。

之后就可以像其他应用一样直接打开。下载版可以与机器人和 AI 代理对局，但不能联机：Apple 只允许用付费开发者账号签名的应用使用 Game Center。如果想自己构建，请按下文用 Xcode 打开项目，并选择 **My Mac (Mac Catalyst)** 作为运行目标。

## 在 iPhone 上运行

应用没有上架 App Store。你需要一台装有 Xcode 16 或更高版本的 Mac（该版本必须支持手机上的 iOS 版本）和一个 Apple ID。联机还需要[付费开发者账号](#联机需要开发者账号)。

1. 打开 `RoninMahjong.xcodeproj`。
2. 依次选择项目、**RoninMahjong** 目标、**Signing & Capabilities**，然后选择你的 **Team**。如果 Xcode 提示 Bundle Identifier 已被占用，请改成你自己的。如果使用免费 Apple ID，还要从功能列表中删除 **Game Center**，否则 Xcode 无法为应用签名。
3. 连接 iPhone，并在 scheme 旁边把它选为运行目标。
4. 在手机上打开 **设置 → 隐私与安全性 → 开发者模式**。手机连接过 Xcode 之后才会出现这个开关。
5. 点击 **Run**（⌘R）。如果手机尚未信任该应用，请在 **设置 → 通用 → VPN 与设备管理** 中允许。

使用免费 Apple ID 时，应用在 7 天后将无法打开，用 Xcode 重新运行一次即可续期。

### 联机需要开发者账号

Game Center 只为它认识的应用服务：

1. 加入 [Apple Developer Program](https://developer.apple.com/programs/)，并在 Xcode 中选择对应的 Team。
2. 在 [App Store Connect](https://appstoreconnect.apple.com) 中用与 Xcode 相同的 Bundle Identifier 创建应用，并为它开启 Game Center。

只有 Bundle Identifier 相同的应用才能进入同一个房间，所以请把你构建的应用分发给好友，例如通过 TestFlight。

## 怎么玩

* **与机器人对局**：和三位机器人同桌。选好对局长度和机器人强度即可开始。
* **创建房间**：身边的好友扫描空位上的二维码即可加入，点一下二维码可以放大。远处的好友可以用邀请链接或房间号加入。房主可以用机器人补满空位。
* **加入房间**：打开邀请链接，用 iPhone 相机或在应用内扫描房主的二维码，或输入房间号。

点击主界面上的名牌，可以更换名字或角色。在房间里，房主点击座位即可安排好友、机器人或 AI 代理入座。

### AI 代理

AI 代理是由设备上的 Apple 语言模型决定出牌的角色。房主点击座位，选择 **AI 代理** 即可，**与机器人对局** 中也能使用。

* 需要 iOS、iPadOS 或 macOS 26 及以上版本，并且设备和所在地区支持 Apple 智能。不满足条件时，应用不会显示这个选项。
* 如果 Apple 智能已关闭，座位面板会提示你在系统设置中开启。模型可能需要先下载。
* 联机时，模型在房主的设备上运行，其他玩家不需要 Apple 智能。
* 如果模型没有回答或回答太慢，会由困难机器人代为出牌。

### 联机须知

* 每位玩家都需要登录 Game Center。创建或加入房间时，应用会提示登录。
* 邀请链接和二维码（`roninmahjong://room/…`）会打开应用并直接进入房间。如果聊天软件里的链接无法点击，可以复制整条消息，再到 **加入房间** 中点 **粘贴**。
* 如果系统请求访问本地网络，请选择允许，这样同一 Wi-Fi 下的玩家可以直接互相连接。
* 机器人在房主的手机上运行，因此房主需要停留在应用内。如果房主切换到其他应用超过几秒，对局会暂停，等房主回来后继续。其他玩家也可以这样离开再回来。
* 如果有玩家没有回来，房主可以点击对方头像下的 **已断线**，让机器人接手。当前这一局会中止，因为缺少该玩家的密钥就无法继续。
* 应用关闭后，联机对局无法继续。与机器人的对局可以继续。

## 工作原理

应用由两部分组成：SwiftUI 界面，以及 `Engine` 中的引擎。引擎是一个 Swift 包，包含规则、机器人和在线房间。界面向引擎发送命令，并显示引擎返回的牌桌快照（`Engine.swift`、`Snapshot.swift`）。

没有可以信任的发牌人，所以由所有玩家一起发牌。每个座位依次加密并洗牌，只有凑齐四家的密钥才能看到一张牌。你摸牌时，其他玩家只会把这张牌的密钥发给你。每局结束后，所有人公开自己的密钥，每台设备都会检查是否有人换过牌。加密部分来自 [swift-mental-poker-toolkit](https://github.com/predatorray/swift-mental-poker-toolkit)。

也没有裁判。每台设备都保存完整的对局状态，并按规则检查每一步。为此，所有设备必须以相同的顺序看到相同的事件。玩家之间通过 Game Center 建立的连接，用 Raft 算法就顺序达成一致，这由 [swift-dandelion-mesh](https://github.com/predatorray/swift-dandelion-mesh) 完成。

轮到 AI 代理时，引擎会先挑出合理的选择，再以编号列表的形式向模型说明（`AgentPrompt.swift`）。`AgentModel.swift` 把问题交给 Apple 的 [Foundation Models](https://developer.apple.com/documentation/foundationmodels) 框架，模型只能用其中一个编号作答。编译这部分需要 Xcode 26 或更高版本，用 Xcode 16 编译时会自动略去。

## 开发

打开项目后，Xcode 会自动下载所需的包。引擎带有测试，会打完整场对局，包括在模拟网络上的联机对局。测试不需要模拟器或 Game Center，在 Linux 上也能运行：

```bash
swift test --package-path Engine
```

### 项目结构

| 路径 | 内容 |
|------|------|
| `RoninMahjong/UI` | SwiftUI 界面，牌桌上的牌由 Core Animation 图层绘制 |
| `RoninMahjong/App` | 应用状态、设置、角色、Game Center 登录、声音和振动 |
| `RoninMahjong/Localization` | 全部文本，每种语言一个文件 |
| `RoninMahjong/Resources` | 图片、语音、音效和音乐 |
| `Engine` | 游戏引擎（Swift 包）：规则、机器人、AI 代理、加密发牌和在线房间 |
| `tools/assets` | 生成图片、音效和音乐的脚本 |

## 致谢

牌面素材来自 [FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles)（公有领域，CC0）。角色和语音来自网页版，由 AI 生成。

背景音乐同样属于公有领域（CC0）：

* [Hot Springs Town](https://opengameart.org/content/hot-springs-town)（Kistol）
* [Asianoriental1](https://opengameart.org/content/asianoriental1)（Tozan）
* [Oriental flute](https://freesound.org/s/553217/)（t-man95）
* [Self Discipline](https://opengameart.org/content/self-discipline)（Tsorthan Grove）
* [Tokyo - Festival Drums and Flute](https://freesound.org/s/315888/)（manuke）

## 许可证

[MIT](LICENSE)
