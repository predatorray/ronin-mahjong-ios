# Ronin Mahjong for iPhone and iPad

The iOS version of [Ronin Mahjong](https://github.com/predatorray/ronin-mahjong): riichi mahjong
against bots, or online with friends. The two versions speak the same protocol, so people in the app
and people in a browser can sit at the same table.

* SwiftUI, landscape only, from iPhone SE to the 13-inch iPad. Needs iOS 17.
* English, 简体中文, 繁體中文 and 日本語. The language follows the system and can be changed in the app.
* Three strengths of bots. AI agents that need an API key are left out; one that a browser host has
  seated still plays.

## Run it on your iPhone

You need a Mac with Xcode 16 or later (it has to support the iOS version on your phone) and an Apple
ID. A paid developer account is not needed.

1. Open `RoninMahjong.xcodeproj`.
2. Select the project, then the **RoninMahjong** target, then **Signing & Capabilities**, and choose
   your **Team**. If Xcode says the bundle identifier is taken, change it to one of your own.
3. Connect the iPhone and choose it as the destination next to the scheme.
4. On the phone, turn on **Settings → Privacy & Security → Developer Mode**. The switch appears once
   the phone has been connected to Xcode.
5. Press **Run** (⌘R). If the phone does not trust the app yet, allow it in **Settings → General →
   VPN & Device Management**.

With a free Apple ID the app stops opening after 7 days. Run it from Xcode again to renew it.

The first online game asks for access to the local network. Allow it: without it, players on the same
Wi-Fi may fail to connect to each other.

## Online games

The host's phone runs the bots, so it has to stay in the app. If the host switches to another app for
more than a few seconds, the game waits and goes on when they come back. Guests can leave and return
in the same way.

By default players find each other through the free PeerJS cloud, as in the browser. Your own PeerJS
and TURN servers can be entered in **Settings → Network**. Everybody in a room needs the same
signalling server, and it has to support TLS.

## How it is built

| Path | What |
|------|------|
| `RoninMahjong/UI` | The screens, in SwiftUI. The tiles on the table are Core Animation layers. |
| `RoninMahjong/App` | App state, settings, characters, sound and vibration |
| `RoninMahjong/Engine` | Runs the game engine and translates its messages |
| `RoninMahjong/Localization` | All texts, one file for each language |
| `RoninMahjong/Resources` | Art, voices, sounds, and the built engine |
| `core` | The engine: TypeScript, built into `Resources/Engine/ronin-core.html` |
| `tools/assets` | Scripts that made the art and sounds |

The rules, the bots and the network code are the ones of the web version, unchanged, in `core/vendor`.
Every player in a game replays the same log of encrypted events and has to arrive at the same table,
which a second implementation in Swift would put at risk. The app runs them in a hidden web view,
which is also where WebRTC comes from. Everything you see is native.

Swift sends commands (`core/src/bridge.ts`, `EngineMessages.swift`) and gets back snapshots of the
table (`core/src/snapshot.ts`, `Snapshot.swift`). When you change one side, change the other.

### Working on the engine

The built engine is part of the repository, so Xcode alone is enough unless you change `core`.

```bash
cd core
npm install
npm test
npm run build
```

To take over changes from the web version:

```bash
npm run sync -- ../../ronin-mahjong
```

To play the built engine against the web version in Chromium, which needs Playwright and a checkout
of the web version after `npm ci && npx vite build`:

```bash
node e2e/interop.mjs ../../ronin-mahjong
```

## Credits

The tile artwork is from
[FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles) (public
domain, CC0). The characters and their voices are those of the web version and are AI-generated.

## License

[MIT](LICENSE)
