<div align="center">
  <img src="https://github.com/predatorray/ronin-mahjong/raw/main/docs/logo.webp" alt="Ronin Mahjong" height="100">
  <br>
  <img src="docs/en/logo.webp" alt="Ronin Mahjong" height="160">
  <h1>Ronin Mahjong for iPhone, iPad and Mac</h1>
  <h3><em>Fair, serverless, peer-to-peer Japanese Riichi Mahjong, as a native app</em></h3>
</div>

<p align="center">
  <i>The app version of <a href="https://github.com/predatorray/ronin-mahjong">Ronin Mahjong</a>. Its rooms are separate from those of the web version:<br>everybody at the table needs the app.</i>
</p>

<p align="center">
  <img alt="iOS 17+" src="https://img.shields.io/badge/iOS%20%7C%20iPadOS-17%2B-f0407e">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-8a5cc2">
  <img alt="Xcode 16+" src="https://img.shields.io/badge/Xcode-16%2B-147efb">
  <a href="https://github.com/predatorray/ronin-mahjong"><img alt="Web version" src="https://img.shields.io/badge/web-version-c8242b"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue"></a>
</p>

<p align="center">
  <b>English</b> | <a href="README.zh-CN.md">简体中文</a> | <a href="README.zh-TW.md">繁體中文</a> | <a href="README.ja.md">日本語</a>
</p>

<h3 align="center"><a href="#run-it-on-your-mac">💻 Run it on your Mac</a> · <a href="#run-it-on-your-iphone">📱 Run it on your iPhone</a> · <a href="https://www.predatorray.me/ronin-mahjong/">▶ Play the web version</a></h3>

---

<p align="center">
  <img src="docs/en/home.webp" alt="Home page with the selected character">
</p>

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/en/table.webp" alt="The table, with riichi on offer"><br><sub>The table, with riichi on offer</sub></td>
    <td width="50%" align="center"><img src="docs/en/room.webp" alt="Room with a QR code for the open seat"><br><sub>Room with a QR code for the open seat</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/en/characters.webp" alt="Choosing a character"><br><sub>Choosing a character</sub></td>
    <td width="50%" align="center"><img src="docs/en/result.webp" alt="A winning hand"><br><sub>A winning hand</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/en/home-ipad.webp" alt="Home page on iPad"><br><sub>Home page on iPad</sub></td>
    <td width="50%" align="center"><img src="docs/en/table-ipad.webp" alt="The table on iPad"><br><sub>The table on iPad</sub></td>
  </tr>
</table>

<p align="center"><sub>Previews rendered from the app's code outside iOS. Fonts and small details differ on a device.</sub></p>

## Features

* **Play with anyone:** four humans, or any mix of humans and rule-based bots (easy / normal / hard).
* **No server and no internet.** The devices find each other nearby, in the same network or by direct
  Wi-Fi, and talk only to each other.
* **Nobody deals.** The wall is shuffled and dealt with encryption that every player takes part in, and
  each hand is audited when it ends.
* **Common online rules** (Tenhou / Mahjong Soul style), the same as in the web version. See its
  [RULES.md](https://github.com/predatorray/ronin-mahjong/blob/main/docs/RULES.md).
* **Eight original anime-style characters.** The one you choose welcomes you on the home page and
  answers a tap. Each has changing expressions and her own Japanese voice, and big calls get a cut-in.
* **A score calculator** for games at a real table: tap in the winning hand on the home page and see its
  yaku, han, fu and who pays how much.
* **The rules in the app:** the info button on the home page explains how to play, lists every yaku with its han
  and an example hand, and has a table of the points.
* **Made for touch:** tap a tile twice or swipe it up to discard, with vibration on iPhone. On a Mac,
  click twice or drag.
* **Japanese background music** during a game: five pieces to choose from in **Settings → Sound**, where
  it can also be turned off.
* **Landscape on every screen,** from iPhone SE to the 13-inch iPad, and in a window of any size on a Mac.
* **English, 简体中文, 繁體中文 and 日本語.** The language follows the system and can be changed on the home
  page or in Settings.
* **AI agents** that run on the device itself, with Apple Intelligence. See [below](#ai-agents).

AI agents that need an API key are left out.

## Run it on your Mac

You need macOS 14 or later, on Apple silicon or Intel. Xcode and an Apple ID are not needed.

1. Download `RoninMahjong-mac-….zip` from the [latest release](https://github.com/predatorray/ronin-mahjong-ios/releases/latest).
2. Unpack it and move **RoninMahjong** to your **Applications** folder.
3. Open the app. macOS blocks it, because it is not notarized by Apple. Close the message.
4. Go to **System Settings → Privacy & Security**, scroll down to **Security** and click **Open
   Anyway**. The button is there for about an hour after you tried to open the app.

After that it opens like any other app. To build the app yourself, open the project in Xcode as
described below and choose **My Mac (Mac Catalyst)** as the destination.

## Run it on your iPhone

The app is not on the App Store. You need a Mac with Xcode 16 or later (it has to support the iOS
version on your phone) and an Apple ID. A free one is enough, also for playing with others.

1. Open `RoninMahjong.xcodeproj`.
2. Select the project, then the **RoninMahjong** target, then **Signing & Capabilities**, and choose
   your **Team**. If Xcode says the bundle identifier is taken, change it to one of your own.
3. Connect the iPhone and choose it as the destination next to the scheme.
4. On the phone, turn on **Settings → Privacy & Security → Developer Mode**. The switch appears once
   the phone has been connected to Xcode.
5. Press **Run** (⌘R). If the phone does not trust the app yet, allow it in **Settings → General →
   VPN & Device Management**.

With a free Apple ID the app stops opening after 7 days. Run it from Xcode again to renew it.

## How to play

* **Play vs bots:** seats you with three bots. Pick the game length and bot strength, then start.
* **Host a room:** creates a room that everybody nearby can see. The open seat also shows a QR code; tap
  it to make it larger. The host can fill empty seats with bots.
* **Join a room:** tap one of the rooms nearby. You can also scan the host's QR code with the iPhone
  camera or in the app, open an invite link, or type the room code.

Tap the name plate on the home page to change your name or character. In a room, the host taps a seat to
choose a friend, a bot or an AI agent for it.

### AI agents

An AI agent is a character whose moves are chosen by Apple's language model on your device. Tap a seat
as the host, also in **Play vs bots**, and choose **AI agent**.

* It needs iOS, iPadOS or macOS 26 or later and a device and region with Apple Intelligence. Elsewhere
  the app does not show the option.
* If Apple Intelligence is turned off, the seat tells you so. Turn it on in the system settings. The
  model may have to be downloaded first.
* In a room with others the host's device does the thinking. Guests do not need Apple Intelligence.
* If the model does not answer, or not in time, a hard bot makes the move.

### Rooms

* Everybody has to be nearby with Wi-Fi turned on. It works best in the same network. Without one, or
  in a guest network that keeps devices apart, Apple devices can also connect by direct Wi-Fi.
* When the system asks for access to the local network, allow it. The app cannot find anybody without
  it. You can change that later in the system settings under **Privacy & Security → Local Network**.
* Everybody nearby who has the app can see an open room and join it. The host can take a seat away
  again before the game starts.
* Invite links and QR codes (`roninmahjong://room/…`) open the app and go straight to the room. Where a
  chat app does not let you tap the link, copy the message and use **Paste** under **Join a room**.
* The host's phone runs the bots, so it has to stay in the app. If the host switches to another app
  for more than a few seconds, the game waits and goes on when they come back. Guests can leave and
  return in the same way.
* When a player does not come back, the host can tap **Offline** under their portrait and let a bot
  take over. The current hand is aborted then, because it cannot go on without that player's keys.
* A game with others cannot be continued once the app was closed. A game against bots can.

## How it works

The app has two parts: the screens in SwiftUI, and the engine in `Engine`, a Swift package with the
rules, the bots and the rooms. The app sends the engine commands and shows the snapshots of the
table that it gets back (`Engine.swift`, `Snapshot.swift`).

There is no dealer to trust, so all players deal together. Every seat encrypts and shuffles the wall in
turn, and a tile can only be read with the keys of all four. The others give out their keys for the
tiles you draw, but only you have the last one. When a hand is over, everybody publishes their keys, and
every device goes through the hand again. If somebody has swapped or doubled a tile, or given out a
wrong key, all devices find out who, and that player pays a penalty. The encryption is based on
[Curve25519](https://en.wikipedia.org/wiki/Curve25519) (`TileCipher.swift`).

There is no referee either. Each device keeps the whole state of the game and checks every move against
the rules. For that, all of them have to see the same events in the same order. The players agree on it
with the Raft algorithm, and notice if one of them tells the others different things. That is what
[swift-dandelion-mesh](https://github.com/predatorray/swift-dandelion-mesh) does. It also connects the
devices, with Bonjour and Apple's Network framework.

This protects the game from one cheating player. It has limits:

* Two players who work together can tell each other their tiles, like at a real table.
* The host's device plays the bots and AI agents, so a host with a modified app could see their tiles.
* Nobody can force a modified app to go on. It can hold up a game by not sending its keys.

For an AI agent the engine works out which moves make sense and describes them to the model as a numbered
list (`AgentPrompt.swift`). `AgentModel.swift` puts the question to Apple's
[Foundation Models](https://developer.apple.com/documentation/foundationmodels) framework, which can only
answer with one of the numbers. Xcode 26 or later is needed to build this part; Xcode 16 leaves it out.

## Development

Xcode loads the packages by itself when you open the project. The engine has tests, which play whole
games, also with several devices over a simulated network. They need no iOS simulator and also run on
Linux:

```bash
swift test --package-path Engine
```

### Project layout

| Path | What |
|------|------|
| `RoninMahjong/UI` | The screens, in SwiftUI. The tiles on the table are Core Animation layers. |
| `RoninMahjong/App` | App state, settings, characters, sound and vibration |
| `RoninMahjong/Localization` | All texts, one file for each language |
| `RoninMahjong/Resources` | Art, voices, sounds and music |
| `Engine` | The game engine, a Swift package: rules, bots, AI agents, the encrypted deal and the rooms |
| `tools/assets` | Scripts that made the art, sounds and music |

## Credits

The tile artwork is from [FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles)
(public domain, CC0). The characters and their voices are those of the web version and are
AI-generated.

The background music is in the public domain (CC0) as well:

* [Hot Springs Town](https://opengameart.org/content/hot-springs-town) by Kistol
* [Asianoriental1](https://opengameart.org/content/asianoriental1) by Tozan
* [Oriental flute](https://freesound.org/s/553217/) by t-man95
* [Self Discipline](https://opengameart.org/content/self-discipline) by Tsorthan Grove
* [Tokyo - Festival Drums and Flute](https://freesound.org/s/315888/) by manuke

## License

[MIT](LICENSE)
