<div align="center">
  <img src="docs/ja/logo.webp" alt="Ronin Mahjong" height="160">
  <h1>浪人麻雀 iPhone / iPad / Mac 版</h1>
  <h3><em>公平・サーバーレス・P2P のリーチ麻雀を、ネイティブアプリで</em></h3>
</div>

<p align="center">
  <i><a href="https://github.com/predatorray/ronin-mahjong">Ronin Mahjong</a> のアプリ版です。ルームは Web 版とつながっていないため、<br>同じ卓で遊ぶには全員にアプリが必要です。</i>
</p>

<p align="center">
  <img alt="iOS 17+" src="https://img.shields.io/badge/iOS%20%7C%20iPadOS-17%2B-f0407e">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-8a5cc2">
  <img alt="Xcode 16+" src="https://img.shields.io/badge/Xcode-16%2B-147efb">
  <a href="https://github.com/predatorray/ronin-mahjong"><img alt="Web 版" src="https://img.shields.io/badge/web-version-c8242b"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue"></a>
</p>

<p align="center">
  <a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a> | <a href="README.zh-TW.md">繁體中文</a> | <b>日本語</b>
</p>

<h3 align="center"><a href="#mac-で動かす">💻 Mac で動かす</a> · <a href="#iphone-で動かす">📱 iPhone で動かす</a> · <a href="https://www.predatorray.me/ronin-mahjong/">▶ Web 版で遊ぶ</a></h3>

---

<p align="center">
  <img src="docs/ja/home.webp" alt="選んだキャラクターが迎えるホーム画面">
</p>

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/ja/table.webp" alt="卓（リーチできる場面）"><br><sub>卓（リーチできる場面）</sub></td>
    <td width="50%" align="center"><img src="docs/ja/room.webp" alt="オンラインルーム。空席には QR コードを表示"><br><sub>オンラインルーム。空席には QR コードを表示</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/ja/characters.webp" alt="キャラクター選択"><br><sub>キャラクター選択</sub></td>
    <td width="50%" align="center"><img src="docs/ja/result.webp" alt="和了の結果"><br><sub>和了の結果</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/ja/home-ipad.webp" alt="iPad のホーム画面"><br><sub>iPad のホーム画面</sub></td>
    <td width="50%" align="center"><img src="docs/ja/table-ipad.webp" alt="iPad の卓"><br><sub>iPad の卓</sub></td>
  </tr>
</table>

<p align="center"><sub>プレビュー画像は、アプリのコードを iOS 以外の環境で描画したものです。実機ではフォントや細部が異なります。</sub></p>

## 特長

* **誰とでも遊べる**：4人での対戦はもちろん、人間とルールベースのボット（初級／中級／上級）を自由に組み合わせられます。
* **サーバーもインターネットも不要**：近くの端末同士が、同じネットワークか Wi-Fi の直接接続で見つけ合い、端末の間だけで通信します。
* **配る人がいない**：牌山のシャッフルと配牌は、全員が参加する暗号処理で行います。各局の終了時には監査も行います。
* **一般的なオンラインルール**（天鳳／雀魂準拠）：Web 版と同じルールです。詳しくは Web 版の [RULES.md](https://github.com/predatorray/ronin-mahjong/blob/main/docs/RULES.md)（英語）をご覧ください。
* **オリジナルのアニメ調キャラクター8人**：選んだキャラクターがホーム画面で迎えてくれ、タップすると応えます。それぞれに変わる表情と専用の日本語ボイスがあり、大きな発声ではカットインも入ります。
* **点数計算**：実際の卓で遊ぶときは、ホーム画面の点数計算に和了した手牌を入力すると、役、翻、符と各自の支払い点数が分かります。
* **アプリ内のルール説明**：ホーム画面の情報ボタンから、遊び方、すべての役の翻数と手牌の例、点数表を見られます。
* **タッチ操作に対応**：牌を2回タップするか、上にスワイプして打牌します。iPhone では振動も付きます。Mac では2回クリックするか、上にドラッグします。
* **対局中に流れる和風 BGM**：**設定 → サウンド** で5曲から選べ、オフにもできます。
* **全画面横向き**：iPhone SE から 13 インチ iPad まで対応します。Mac ではウインドウの大きさを自由に変えられます。
* **English・简体中文・繁體中文・日本語に対応**：システムの言語に合わせて表示され、ホーム画面や設定で変更できます。
* **AI エージェント**：Apple Intelligence を使い、デバイス上で動きます。[詳しくはこちら](#ai-エージェント)。

API キーが必要な AI エージェントは省いています。

## Mac で動かす

macOS 14 以降が必要です。Apple シリコンと Intel のどちらでも動きます。Xcode や Apple ID は不要です。

1. [最新リリース](https://github.com/predatorray/ronin-mahjong-ios/releases/latest)から `RoninMahjong-mac-….zip` をダウンロードします。
2. 展開して、**RoninMahjong** を **アプリケーション** フォルダに移します。
3. アプリを開きます。Apple の公証を受けていないため、macOS にブロックされます。メッセージは閉じてください。
4. **システム設定 → プライバシーとセキュリティ** を開き、下の **セキュリティ** にある **このまま開く** をクリックします。このボタンが表示されるのは、アプリを開こうとしてから約1時間です。

次からは、ほかのアプリと同じように開けます。自分でビルドする場合は、下の手順で Xcode のプロジェクトを開き、実行先に **My Mac (Mac Catalyst)** を選びます。

## iPhone で動かす

App Store では公開していません。Xcode 16 以降（お使いの iPhone の iOS に対応したもの）を入れた Mac と Apple ID が必要です。Apple ID は無料のもので十分で、ほかの人との対局もできます。

1. `RoninMahjong.xcodeproj` を開きます。
2. プロジェクト、**RoninMahjong** ターゲット、**Signing & Capabilities** の順に選び、自分の **Team** を設定します。Bundle Identifier が使用済みと表示されたら、独自のものに変更してください。
3. iPhone を接続し、スキームの横で実行先に選びます。
4. iPhone で **設定 → プライバシーとセキュリティ → デベロッパモード** をオンにします。このスイッチは、一度 Xcode に接続すると表示されます。
5. **Run**（⌘R）を押します。アプリがまだ信頼されていない場合は、**設定 → 一般 → VPN とデバイス管理** で許可してください。

無料の Apple ID では、7日たつとアプリが開かなくなります。Xcode からもう一度実行すると、また使えるようになります。

## 遊び方

* **ボットと対局**：3人のボットと同じ卓につきます。対局の長さとボットの強さを選んで開始します。
* **ルームを作成**：近くにいる人全員に見えるルームを作ります。空席には QR コードも表示され、タップすると大きくなります。ホストは空席をボットで埋められます。
* **ルームに参加**：近くのルームをタップします。iPhone のカメラまたはアプリでホストの QR コードをスキャンする、招待リンクを開く、ルームコードを入力する、のいずれでも参加できます。

名前やキャラクターは、ホーム画面の名札をタップすると変更できます。ルームでは、ホストが席をタップして友だち、ボット、AI エージェントを割り当てます。

### AI エージェント

AI エージェントは、デバイス上の Apple の言語モデルが打牌を決めるキャラクターです。ホストとして席をタップし、**AI エージェント** を選びます。**ボットと対局** でも使えます。

* iOS、iPadOS、macOS 26 以降と、Apple Intelligence に対応したデバイスと地域が必要です。それ以外の環境では、この選択肢は表示されません。
* Apple Intelligence がオフのときは、席の画面でお知らせします。システムの設定でオンにしてください。先にモデルのダウンロードが必要なことがあります。
* オンラインのルームでは、ホストのデバイスでモデルが動きます。ゲストに Apple Intelligence は必要ありません。
* モデルが答えないときや時間がかかりすぎるときは、上級のボットが代わりに打ちます。

### オンライン対局について

* 全員が近くにいて、Wi-Fi をオンにしている必要があります。同じネットワークにつなぐのがおすすめです。ネットワークがないときや、端末同士の通信を許さないゲスト用ネットワークでは、Apple のデバイス同士が Wi-Fi で直接つながることもできます。
* ローカルネットワークへのアクセスを求められたら、許可してください。許可しないと誰も見つかりません。あとからシステムの設定の **プライバシーとセキュリティ → ローカルネットワーク** で変更できます。
* 近くでこのアプリを持っている人は、開いているルームを見つけて参加できます。対局が始まるまでは、ホストが席を取り消せます。
* 招待リンクと QR コード（`roninmahjong://room/…`）を開くと、アプリが起動してそのままルームに入ります。チャットアプリでリンクをタップできないときは、メッセージをコピーして **ルームに参加** の **ペースト** を使います。
* ボットはホストの端末で動くため、ホストはアプリを開いたままにしてください。ホストが数秒以上ほかのアプリに切り替えると対局は止まり、戻ると再開します。ゲストも同じように離れて戻れます。
* プレイヤーが戻ってこないときは、ホストがその人のアイコンの下の **切断中** をタップしてボットに交代できます。その人の鍵がないと続けられないため、進行中の局は中止になります。
* アプリを終了すると、オンライン対局は再開できません。ボットとの対局は再開できます。

## しくみ

アプリは、SwiftUI の画面と、`Engine` にあるエンジンの2つでできています。エンジンは Swift パッケージで、ルール、ボット、オンラインのルームを受け持ちます。画面はエンジンにコマンドを送り、返ってきた卓のスナップショットを表示します（`Engine.swift`、`Snapshot.swift`）。

信頼できる配り手がいないため、配牌は全員で行います。各席が順番に牌山を暗号化してシャッフルし、牌は4人全員の鍵がそろわないと読めません。ツモのとき、ほかのプレイヤーはその牌の鍵を出しますが、最後の鍵は引いた本人だけが持っています。局が終わると全員が鍵を公開し、各端末がその局を最初から確認し直します。牌の差し替えや複製、誤った鍵があれば、誰がしたのかをすべての端末が突き止め、そのプレイヤーが罰符を支払います。暗号は [Curve25519](https://en.wikipedia.org/wiki/Curve25519) に基づいています（`TileCipher.swift`）。

審判もいません。各端末が対局の状態をすべて持ち、すべての手をルールに照らして確認します。そのためには、全員が同じイベントを同じ順番で受け取る必要があります。プレイヤーは Raft アルゴリズムで順番を決め、人によって違うことを伝える人がいれば気づきます。これは [swift-dandelion-mesh](https://github.com/predatorray/swift-dandelion-mesh) の役目です。端末同士の接続も、Bonjour と Apple の Network フレームワークを使ってここで行います。

これで1人の不正からは対局を守れますが、限界もあります。

* 2人が組めば、実際の卓と同じように手牌を教え合えます。
* ボットと AI エージェントはホストの端末で動くため、改造したアプリを使うホストにはその牌が見える可能性があります。
* 改造したアプリに対局の続行を強制することはできません。鍵を出さずに対局を止めることはできてしまいます。

AI エージェントの番になると、エンジンが意味のある手だけを選び、番号付きのリストにしてモデルに説明します（`AgentPrompt.swift`）。`AgentModel.swift` は Apple の [Foundation Models](https://developer.apple.com/documentation/foundationmodels) フレームワークに質問を渡し、モデルはその番号のどれかでしか答えられません。この部分のビルドには Xcode 26 以降が必要で、Xcode 16 では省かれます。

## 開発

プロジェクトを開くと、Xcode が必要なパッケージを自動で取得します。エンジンにはテストがあり、シミュレートしたネットワーク上のオンライン対局も含めて、対局を最後まで行います。シミュレータは不要で、Linux でも動きます。

```bash
swift test --package-path Engine
```

### ディレクトリ構成

| パス | 内容 |
|------|------|
| `RoninMahjong/UI` | SwiftUI の画面。卓上の牌は Core Animation のレイヤーで描画 |
| `RoninMahjong/App` | アプリの状態、設定、キャラクター、サウンド、振動 |
| `RoninMahjong/Localization` | すべてのテキスト。言語ごとに1ファイル |
| `RoninMahjong/Resources` | 画像、ボイス、効果音、BGM |
| `Engine` | ゲームエンジン（Swift パッケージ）。ルール、ボット、AI エージェント、暗号化した配牌、オンラインのルーム |
| `tools/assets` | 画像、効果音、BGM を作成したスクリプト |

## クレジット

牌の画像は [FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles)（パブリックドメイン、CC0）のものです。キャラクターとボイスは Web 版のもので、AI で生成しました。

BGM もすべてパブリックドメイン（CC0）です。

* [Hot Springs Town](https://opengameart.org/content/hot-springs-town)（Kistol）
* [Asianoriental1](https://opengameart.org/content/asianoriental1)（Tozan）
* [Oriental flute](https://freesound.org/s/553217/)（t-man95）
* [Self Discipline](https://opengameart.org/content/self-discipline)（Tsorthan Grove）
* [Tokyo - Festival Drums and Flute](https://freesound.org/s/315888/)（manuke）

## ライセンス

[MIT](LICENSE)
