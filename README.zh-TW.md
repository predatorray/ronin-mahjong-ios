<div align="center">
  <img src="docs/zh-Hant/logo.webp" alt="Ronin Mahjong" height="160">
  <h1>浪人麻將 iPhone / iPad / Mac 版</h1>
  <h3><em>公平、無伺服器、點對點的日本立直麻將，原生 App</em></h3>
</div>

<p align="center">
  <i><a href="https://github.com/predatorray/ronin-mahjong">Ronin Mahjong</a> 的 App 版。它的房間與網頁版互不相通，<br>同桌的每位玩家都需要安裝 App。</i>
</p>

<p align="center">
  <img alt="iOS 17+" src="https://img.shields.io/badge/iOS%20%7C%20iPadOS-17%2B-f0407e">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-8a5cc2">
  <img alt="Xcode 16+" src="https://img.shields.io/badge/Xcode-16%2B-147efb">
  <a href="https://github.com/predatorray/ronin-mahjong"><img alt="網頁版" src="https://img.shields.io/badge/web-version-c8242b"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue"></a>
</p>

<p align="center">
  <a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a> | <b>繁體中文</b> | <a href="README.ja.md">日本語</a>
</p>

<h3 align="center"><a href="#在-mac-上執行">💻 在 Mac 上執行</a> · <a href="#在-iphone-上執行">📱 在 iPhone 上執行</a> · <a href="https://www.predatorray.me/ronin-mahjong/">▶ 玩網頁版</a></h3>

---

<p align="center">
  <img src="docs/zh-Hant/home.webp" alt="主介面與所選角色">
</p>

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/zh-Hant/table.webp" alt="牌桌（可以立直）"><br><sub>牌桌（可以立直）</sub></td>
    <td width="50%" align="center"><img src="docs/zh-Hant/room.webp" alt="連線房間，空位顯示 QR Code"><br><sub>連線房間，空位顯示 QR Code</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/zh-Hant/characters.webp" alt="選擇角色"><br><sub>選擇角色</sub></td>
    <td width="50%" align="center"><img src="docs/zh-Hant/result.webp" alt="和牌結算"><br><sub>和牌結算</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/zh-Hant/home-ipad.webp" alt="iPad 主介面"><br><sub>iPad 主介面</sub></td>
    <td width="50%" align="center"><img src="docs/zh-Hant/table-ipad.webp" alt="iPad 牌桌"><br><sub>iPad 牌桌</sub></td>
  </tr>
</table>

<p align="center"><sub>預覽圖由 App 程式碼在 iOS 之外渲染而成，字型和細節與真機略有不同。</sub></p>

## 特色

* **想和誰玩都行**：可以四人連線，也可以讓真人和規則機器人（簡單／普通／困難）任意混搭。
* **沒有遊戲伺服器**：玩家透過 Game Center 找到彼此，之後裝置之間直接通訊。沒有任何伺服器知道牌面或負責計分。
* **沒有發牌人**：洗牌和發牌都經過加密，由所有玩家共同完成，每局結束後還會進行審計。
* **主流線上規則**（天鳳／雀魂風格）：與網頁版完全一致，詳見網頁版的 [RULES.md](https://github.com/predatorray/ronin-mahjong/blob/main/docs/RULES.md)（英文）。
* **八位原創動漫風格角色**：你選擇的角色會在主介面迎接你，點一下還會回應。每位角色都有會變換的表情和專屬日語語音，重要的宣言會播放特寫動畫。
* **為觸控設計**：連點兩次或向上滑動即可出牌，在 iPhone 上還有震動反饋。在 Mac 上則是點按兩次或向上拖移。
* **日式背景音樂**：對局中播放，可在 **設定 → 聲音** 中從五首曲子裡選擇，也可以關閉。
* **全程橫向畫面**：從 iPhone SE 到 13 吋 iPad 都能適配，在 Mac 上視窗大小可以隨意調整。
* **支援 English、简体中文、繁體中文和日本語**：預設跟隨系統語言，可在主介面或設定中切換。
* **AI 代理**：借助 Apple Intelligence，直接在裝置上執行。[詳見下文](#ai-代理)。

本版本去掉了需要 API 金鑰的 AI 代理。

## 在 Mac 上執行

需要 macOS 14 或更高版本，Apple 晶片和 Intel 機型均可，不需要 Xcode 或 Apple ID。

1. 從[最新版本](https://github.com/predatorray/ronin-mahjong-ios/releases/latest)下載 `RoninMahjong-mac-….zip`。
2. 解壓縮後，把 **RoninMahjong** 移到 **應用程式** 檔案夾。
3. 打開 App。由於 App 沒有經過 Apple 公證，macOS 會阻止它打開，關閉提示即可。
4. 前往 **系統設定 → 隱私權與安全性**，向下捲動到 **安全性**，點一下 **強制打開**。這個按鈕只在嘗試打開 App 後的約一小時內顯示。

之後就可以像其他 App 一樣直接打開。下載版可以與機器人和 AI 代理對局，但不能連線對局：Apple 只允許用付費開發者帳號簽署的 App 使用 Game Center。如果想自己建置，請按下文用 Xcode 開啟專案，並選擇 **My Mac (Mac Catalyst)** 作為執行目標。

## 在 iPhone 上執行

本 App 沒有上架 App Store。你需要一台裝有 Xcode 16 或更高版本的 Mac（該版本必須支援手機上的 iOS 版本）和一個 Apple ID。連線對局還需要[付費開發者帳號](#連線對局需要開發者帳號)。

1. 開啟 `RoninMahjong.xcodeproj`。
2. 依次選擇專案、**RoninMahjong** 目標、**Signing & Capabilities**，然後選擇你的 **Team**。如果 Xcode 提示 Bundle Identifier 已被佔用，請改成你自己的。如果使用免費 Apple ID，還要從功能列表中刪除 **Game Center**，否則 Xcode 無法為 App 簽署。
3. 連接 iPhone，並在 scheme 旁邊把它選為執行目標。
4. 在手機上開啟 **設定 → 隱私權與安全性 → 開發者模式**。手機連接過 Xcode 之後才會出現這個開關。
5. 點一下 **Run**（⌘R）。如果手機尚未信任該 App，請在 **設定 → 一般 → VPN 與裝置管理** 中允許。

使用免費 Apple ID 時，App 在 7 天後將無法開啟，用 Xcode 重新執行一次即可續期。

### 連線對局需要開發者帳號

Game Center 只為它認識的 App 服務：

1. 加入 [Apple Developer Program](https://developer.apple.com/programs/)，並在 Xcode 中選擇對應的 Team。
2. 在 [App Store Connect](https://appstoreconnect.apple.com) 中用與 Xcode 相同的 Bundle Identifier 建立 App，並為它開啟 Game Center。

只有 Bundle Identifier 相同的 App 才能進入同一個房間，所以請把你建置的 App 分發給好友，例如透過 TestFlight。

## 怎麼玩

* **與機器人對局**：和三位機器人同桌。選好對局長度和機器人強度即可開始。
* **建立房間**：身邊的好友掃描空位上的 QR Code 即可加入，點一下 QR Code 可以放大。遠處的好友可以用邀請連結或房號加入。房主可以用機器人補滿空位。
* **加入房間**：開啟邀請連結，用 iPhone 相機或在 App 內掃描房主的 QR Code，或輸入房號。

點一下主介面上的名牌，可以更換名字或角色。在房間裡，房主點一下座位即可安排好友、機器人或 AI 代理入座。

### AI 代理

AI 代理是由裝置上的 Apple 語言模型決定出牌的角色。房主點一下座位，選擇 **AI 代理** 即可，**與機器人對局** 中也能使用。

* 需要 iOS、iPadOS 或 macOS 26 以上版本，並且裝置和所在地區支援 Apple Intelligence。不符合條件時，App 不會顯示這個選項。
* 如果 Apple Intelligence 已關閉，座位面板會提示你在系統設定中開啟。模型可能需要先下載。
* 連線對局時，模型在房主的裝置上執行，其他玩家不需要 Apple Intelligence。
* 如果模型沒有回答或回答太慢，會由困難機器人代為出牌。

### 連線須知

* 每位玩家都需要登入 Game Center。建立或加入房間時，App 會提示登入。
* 邀請連結和 QR Code（`roninmahjong://room/…`）會開啟 App 並直接進入房間。如果聊天軟體裡的連結無法點擊，可以複製整則訊息，再到 **加入房間** 中點 **貼上**。
* 如果系統請求取用區域網路，請選擇允許，這樣同一 Wi-Fi 下的玩家可以直接互相連線。
* 機器人在房主的手機上執行，因此房主需要停留在 App 內。如果房主切換到其他 App 超過幾秒，對局會暫停，等房主回來後繼續。其他玩家也可以這樣離開再回來。
* 如果有玩家沒有回來，房主可以點一下對方頭像下的 **已斷線**，讓機器人接手。目前這一局會中止，因為缺少該玩家的金鑰就無法繼續。
* App 關閉後，連線對局無法繼續。與機器人的對局可以繼續。

## 工作原理

App 由兩部分組成：SwiftUI 介面，以及 `Engine` 中的引擎。引擎是一個 Swift 套件，包含規則、機器人和線上房間。介面向引擎傳送命令，並顯示引擎傳回的牌桌快照（`Engine.swift`、`Snapshot.swift`）。

沒有可以信任的發牌人，所以由所有玩家一起發牌。每個座位依次加密並洗牌，只有湊齊四家的金鑰才能看到一張牌。你摸牌時，其他玩家只會把這張牌的金鑰傳給你。每局結束後，所有人公開自己的金鑰，每台裝置都會檢查是否有人換過牌。加密部分來自 [swift-mental-poker-toolkit](https://github.com/predatorray/swift-mental-poker-toolkit)。

也沒有裁判。每台裝置都保存完整的對局狀態，並按規則檢查每一步。為此，所有裝置必須以相同的順序看到相同的事件。玩家之間透過 Game Center 建立的連線，用 Raft 演算法就順序達成一致，這由 [swift-dandelion-mesh](https://github.com/predatorray/swift-dandelion-mesh) 完成。

輪到 AI 代理時，引擎會先挑出合理的選擇，再以編號列表的形式向模型說明（`AgentPrompt.swift`）。`AgentModel.swift` 把問題交給 Apple 的 [Foundation Models](https://developer.apple.com/documentation/foundationmodels) 框架，模型只能用其中一個編號作答。編譯這部分需要 Xcode 26 以上版本，用 Xcode 16 編譯時會自動略去。

## 開發

開啟專案後，Xcode 會自動下載所需的套件。引擎帶有測試，會打完整場對局，包括在模擬網路上的連線對局。測試不需要模擬器或 Game Center，在 Linux 上也能執行：

```bash
swift test --package-path Engine
```

### 專案結構

| 路徑 | 內容 |
|------|------|
| `RoninMahjong/UI` | SwiftUI 介面，牌桌上的牌由 Core Animation 圖層繪製 |
| `RoninMahjong/App` | App 狀態、設定、角色、Game Center 登入、聲音和震動 |
| `RoninMahjong/Localization` | 全部文字，每種語言一個檔案 |
| `RoninMahjong/Resources` | 圖片、語音、音效和音樂 |
| `Engine` | 遊戲引擎（Swift 套件）：規則、機器人、AI 代理、加密發牌和線上房間 |
| `tools/assets` | 生成圖片、音效和音樂的腳本 |

## 致謝

牌面素材來自 [FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles)（公有領域，CC0）。角色和語音來自網頁版，由 AI 生成。

背景音樂同樣屬於公有領域（CC0）：

* [Hot Springs Town](https://opengameart.org/content/hot-springs-town)（Kistol）
* [Asianoriental1](https://opengameart.org/content/asianoriental1)（Tozan）
* [Oriental flute](https://freesound.org/s/553217/)（t-man95）
* [Self Discipline](https://opengameart.org/content/self-discipline)（Tsorthan Grove）
* [Tokyo - Festival Drums and Flute](https://freesound.org/s/315888/)（manuke）

## 許可證

[MIT](LICENSE)
