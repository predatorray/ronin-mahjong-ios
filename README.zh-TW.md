<div align="center">
  <img src="docs/zh-Hant/logo.webp" alt="Ronin Mahjong" height="160">
  <h1>浪人麻將 iPhone / iPad / Mac 版</h1>
  <h3><em>公平、無伺服器、點對點的日本立直麻將，原生 App</em></h3>
</div>

<p align="center">
  <i><a href="https://github.com/predatorray/ronin-mahjong">Ronin Mahjong</a> 的 App 版，與網頁版使用相同的協定，<br>用 App 的朋友和用瀏覽器的朋友可以坐在同一桌。</i>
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

* **想和誰玩都行**：可以四人連線，也可以讓真人和規則機器人（簡單／普通／困難）任意混搭。好友用 App 或任意瀏覽器都能加入。
* **沒有遊戲伺服器**：玩家之間直接通訊，只需要一個 PeerJS 訊號伺服器，以及可選的 TURN 伺服器。
* **沒有發牌人**：洗牌和發牌都經過加密，由所有玩家共同完成，每局結束後還會進行審計。
* **主流線上規則**（天鳳／雀魂風格）：與網頁版完全一致，詳見網頁版的 [RULES.md](https://github.com/predatorray/ronin-mahjong/blob/main/docs/RULES.md)（英文）。
* **八位原創動漫風格角色**：你選擇的角色會在主介面迎接你，點一下還會回應。每位角色都有會變換的表情和專屬日語語音，重要的宣言會播放特寫動畫。
* **為觸控設計**：連點兩次或向上滑動即可出牌，在 iPhone 上還有震動反饋。在 Mac 上則是點按兩次或向上拖移。
* **日式背景音樂**：對局中播放，可在 **設定 → 聲音** 中從五首曲子裡選擇，也可以關閉。
* **全程橫向畫面**：從 iPhone SE 到 13 吋 iPad 都能適配，在 Mac 上視窗大小可以隨意調整。
* **支援 English、简体中文、繁體中文和日本語**：預設跟隨系統語言，可在主介面或設定中切換。
* **AI 代理**：借助 Apple Intelligence，直接在裝置上執行。[詳見下文](#ai-代理)。

本版本去掉了需要 API 金鑰的 AI 代理。如果瀏覽器房主安排了 AI 代理入座，它仍可照常參與對局。

## 在 Mac 上執行

需要 macOS 14 或更高版本，Apple 晶片和 Intel 機型均可，不需要 Xcode 或 Apple ID。

1. 從[最新版本](https://github.com/predatorray/ronin-mahjong-ios/releases/latest)下載 `RoninMahjong-mac-….zip`。
2. 解壓縮後，把 **RoninMahjong** 移到 **應用程式** 檔案夾。
3. 打開 App。由於 App 沒有經過 Apple 公證，macOS 會阻止它打開，關閉提示即可。
4. 前往 **系統設定 → 隱私權與安全性**，向下捲動到 **安全性**，點一下 **強制打開**。這個按鈕只在嘗試打開 App 後的約一小時內顯示。

之後就可以像其他 App 一樣直接打開。如果想自己建置，請按下文用 Xcode 開啟專案，並選擇 **My Mac (Mac Catalyst)** 作為執行目標。

## 在 iPhone 上執行

本 App 沒有上架 App Store。你需要一台裝有 Xcode 16 或更高版本的 Mac（該版本必須支援手機上的 iOS 版本）和一個 Apple ID，不需要付費開發者帳號。

1. 開啟 `RoninMahjong.xcodeproj`。
2. 依次選擇專案、**RoninMahjong** 目標、**Signing & Capabilities**，然後選擇你的 **Team**。如果 Xcode 提示 Bundle Identifier 已被佔用，請改成你自己的。
3. 連接 iPhone，並在 scheme 旁邊把它選為執行目標。
4. 在手機上開啟 **設定 → 隱私權與安全性 → 開發者模式**。手機連接過 Xcode 之後才會出現這個開關。
5. 點一下 **Run**（⌘R）。如果手機尚未信任該 App，請在 **設定 → 一般 → VPN 與裝置管理** 中允許。

使用免費 Apple ID 時，App 在 7 天後將無法開啟，用 Xcode 重新執行一次即可續期。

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

* 邀請連結和 QR Code（`roninmahjong://room/…`）會開啟 App 並直接進入房間，因此好友需要先安裝 App。使用瀏覽器的好友請輸入房號。如果聊天軟體裡的連結無法點擊，可以複製整則訊息，再到 **加入房間** 中點 **貼上**。
* 首次連線時，系統會請求取用區域網路，請選擇允許，否則同一 Wi-Fi 下的玩家可能無法互相連線。
* 機器人在房主的手機上執行，因此房主需要停留在 App 內。如果房主切換到其他 App 超過幾秒，對局會暫停，等房主回來後繼續。其他玩家也可以這樣離開再回來。
* 與網頁版一樣，玩家預設透過免費的 PeerJS 雲服務互相發現。你也可以在 **設定 → 網路** 中填寫自己的 PeerJS 和 TURN 伺服器。同一房間的所有人必須使用相同的訊號伺服器，且該伺服器需支援 TLS。

## 工作原理

規則、機器人和網路程式碼都原樣取自網頁版，位於 `core/vendor`。對局中的每位玩家都會重放同一份加密事件日誌，並且必須得到完全相同的牌桌狀態；如果用 Swift 重寫一遍，就可能出現偏差。App 在一個隱藏的網頁元件中執行這些程式碼，WebRTC 也由它提供。你看到的所有介面都是原生 SwiftUI。

輪到 AI 代理時，引擎會先挑出合理的選擇，再以編號列表的形式向模型說明（`core/src/agentPrompt.ts`）。`AgentModel.swift` 把問題交給 Apple 的 [Foundation Models](https://developer.apple.com/documentation/foundationmodels) 框架，模型只能用其中一個編號作答。編譯這部分需要 Xcode 26 以上版本，用 Xcode 16 編譯時會自動略去。

Swift 傳送命令（`core/src/bridge.ts`、`EngineMessages.swift`），並收到牌桌快照（`core/src/snapshot.ts`、`Snapshot.swift`）。修改其中一側時，另一側也要同步修改。協定細節和已知限制見網頁版的 [PROTOCOL.md](https://github.com/predatorray/ronin-mahjong/blob/main/docs/PROTOCOL.md)（英文）。

## 開發

儲存庫中已包含建置好的引擎，只要不修改 `core`，有 Xcode 就夠了。

```bash
cd core
npm install
npm test
npm run build
```

從旁邊的網頁版儲存庫同步改動：

```bash
npm run sync -- ../../ronin-mahjong
```

在 Chromium 中讓建置好的引擎與網頁版對局。這需要 Playwright，以及執行過 `npm ci && npx vite build` 的網頁版儲存庫：

```bash
node e2e/interop.mjs ../../ronin-mahjong
```

### 專案結構

| 路徑 | 內容 |
|------|------|
| `RoninMahjong/UI` | SwiftUI 介面，牌桌上的牌由 Core Animation 圖層繪製 |
| `RoninMahjong/App` | App 狀態、設定、角色、聲音和震動 |
| `RoninMahjong/Engine` | 執行遊戲引擎並轉換訊息 |
| `RoninMahjong/Localization` | 全部文字，每種語言一個檔案 |
| `RoninMahjong/Resources` | 圖片、語音、音效、音樂和建置好的引擎 |
| `core` | 引擎：TypeScript，建置為 `Resources/Engine/ronin-core.html` |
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
