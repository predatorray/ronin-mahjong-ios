import SwiftUI

/// The home page: the player's character in front of a landscape, and the ways into a game.
struct HomeView: View {
    @Bindable var model: AppModel
    @State private var arrived = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    /// Everything the page shows, to be decoded before it opens.
    static func art(_ character: Character, _ language: Language) -> [String] {
        ["art_rays", "art_hills", "art_emblem", "art_clouds", "art_branch", "art_petal1", "art_petal2",
         "char_\(character.id)_bust", "logo_\(language.rawValue)", "tile_ivory_chun", "tile_ivory_hatsu", "tile_ivory_ton"]
    }

    var body: some View {
        let focus: CGFloat = m.roomy ? 0.29 : 0.3
        ZStack(alignment: .topLeading) {
            Scenery(character: model.character, focus: focus)
            CharacterStage(model: model)
                .frame(width: m.size.width * focus * 2, height: m.size.height)
                .id(model.character.id)
                .transition(.opacity)
            corner
            nameplate
            menu
        }
        .frame(width: m.size.width, height: m.size.height)
        .animation(.easeInOut(duration: 0.35), value: model.character)
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.72).delay(0.1)) { arrived = true } }
        .task(id: model.settings.tileStyle) { await Art.preload(CalculatorPanel.art(model.settings.tileStyle)) }
    }

    private var corner: some View {
        VStack(spacing: m(9)) {
            RoundButton(symbol: "gearshape.fill", label: t("common.settings")) { model.panel = .settings }
            RoundButton(symbol: "info", label: t("guide.title")) { model.panel = .about }
            languageMenu
            RoundButton(symbol: "plus.forwardslash.minus", label: t("calc.title")) { model.panel = .calculator }
        }
        .padding(.top, max(m(14), m.safe.top))
        .padding(.leading, max(m(14), m.safe.leading * 0.85))
    }

    private var languageMenu: some View {
        Menu {
            Picker(t("settings.language"), selection: $model.settings.language) {
                Text(t("lang.auto")).tag(Language?.none)
                ForEach(Language.allCases) { Text($0.label).tag(Language?.some($0)) }
            }
        } label: {
            Image(systemName: "globe")
                .font(.system(size: m(18), weight: .bold))
                .foregroundStyle(Color.plum)
                .frame(width: m(40), height: m(40))
                .background(CandyBody(candy: .milk, radius: m(20), depth: m(3)))
                .padding(.bottom, m(3))
        }
        .accessibilityLabel(t("settings.language"))
    }

    /// Name and character, bottom left; opens the character picker.
    private var nameplate: some View {
        Button { model.panel = .characters } label: {
            HStack(spacing: m(9)) {
                VStack(alignment: .leading, spacing: -m(1)) {
                    Text(model.playerName).font(.cute(m(17), .heavy)).lineLimit(1)
                    Text(model.character.text(model.language).title)
                        .font(.cute(m(11), .semibold))
                        .foregroundStyle(Color.plumSoft)
                        .lineLimit(1)
                }
                .frame(maxWidth: m(170), alignment: .leading)
                .fixedSize()
                HStack(spacing: m(4)) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text(t("home.changeCharacter"))
                }
                .font(.cute(m(11), .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, m(10))
                .padding(.vertical, m(6))
                .background(Capsule().fill(model.character.accentColor))
            }
            .foregroundStyle(Color.plum)
            .padding(.leading, m(16))
            .padding(.trailing, m(8))
            .padding(.vertical, m(6))
        }
        .buttonStyle(CandyButtonStyle(candy: .milk, radius: m(22), depth: m(3)))
        .padding(.leading, max(m(14), m.safe.leading * 0.85))
        .padding(.bottom, max(m(12), m.safe.bottom * 0.8))
        .frame(width: m.size.width, height: m.size.height, alignment: .bottomLeading)
    }

    private var menu: some View {
        let width = min(m(372), m.size.width * 0.46)
        return VStack(spacing: m(12)) {
            Art.image("logo_\(model.language.rawValue)")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: width * 0.86)
                .frame(maxHeight: m(m.roomy ? 190 : 118))
                .shadow(color: Color.plum.opacity(0.25), radius: m(6), y: m(4))
                .accessibilityLabel(t("app.name"))
            if let saved = model.saved {
                Button { model.resume() } label: {
                    HStack(spacing: m(8)) {
                        Image(systemName: "play.circle.fill").font(.system(size: m(22)))
                        Text(saved.mode == .online ? t("home.continueRoom", ["code": (saved.room ?? "").uppercased()]) : t("home.continue"))
                            .font(.cute(m(16), .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, m(18))
                    .frame(maxWidth: .infinity)
                    .frame(height: m(42))
                }
                .buttonStyle(CandyButtonStyle(candy: .honey, radius: m(21), depth: m(4)))
            }
            ModeButton(title: t("home.playLocal"), text: t("home.playLocalText"), tile: "chun", candy: .pink, big: true) { model.begin(.local) }
            HStack(spacing: m(12)) {
                ModeButton(title: t("home.host"), text: t("home.hostText"), tile: "hatsu", candy: .mint) { model.begin(.host) }
                ModeButton(title: t("home.joinRoom"), text: t("home.joinRoomText"), tile: "ton", candy: .sky) { model.panel = .join }
            }
        }
        .frame(width: width)
        .offset(x: arrived ? 0 : width * 0.4)
        .opacity(arrived ? 1 : 0)
        .padding(.trailing, m.sideInset + m(m.roomy ? 20 : 4))
        .frame(width: m.size.width, height: m.size.height, alignment: .trailing)
    }
}

/// A big button for a way to play, with a mahjong tile as its picture.
private struct ModeButton: View {
    var title: String
    var text: String
    var tile: String
    var candy: Candy
    var big = false
    let action: () -> Void
    @Environment(\.metrics) private var m

    var body: some View {
        Button(action: action) {
            HStack(spacing: m(big ? 16 : 9)) {
                Art.image("tile_ivory_\(tile)")
                    .resizable()
                    .frame(width: m(big ? 46 : 31), height: m(big ? 61.3 : 41.3))
                    .shadow(color: candy.lip.opacity(0.7), radius: 0, x: -m(2), y: m(2.5))
                    .rotationEffect(.degrees(big ? -9 : -7))
                VStack(alignment: .leading, spacing: m(big ? 1 : 0)) {
                    Text(title)
                        .font(.cute(m(big ? 24 : 15.5), .black))
                        .shadow(color: candy.lip.opacity(0.75), radius: 0, y: m(1.5))
                    Text(text)
                        .font(.cute(m(big ? 13 : 10.5), .bold))
                        .opacity(0.95)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                if big {
                    Image(systemName: "chevron.right")
                        .font(.system(size: m(18), weight: .black))
                        .opacity(0.85)
                }
            }
            .padding(.horizontal, m(big ? 20 : 11))
            .frame(maxWidth: .infinity)
            .frame(height: m(big ? 84 : 62))
        }
        .buttonStyle(CandyButtonStyle(candy: candy, radius: m(big ? 26 : 22), depth: m(5)))
    }
}

/// The character, large. She breathes, greets the player, and answers a tap.
struct CharacterStage: View {
    @Bindable var model: AppModel
    @State private var breathing = false
    @State private var hop = false
    @State private var words: String?
    @State private var turn = 0
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t
    @Environment(\.accessibilityReduceMotion) private var still

    private static let chat: [Character.Line] = [.win, .riichi, .tsumo, .ron, .lose]

    var body: some View {
        let height = m.size.height * (m.roomy ? 0.98 : 1.1)
        ZStack(alignment: .top) {
            Bust(character: model.character, height: height)
                .shadow(color: model.character.accentColor.opacity(0.35), radius: m(14), y: m(6))
                .scaleEffect(x: 1, y: breathing ? 1.012 : 1, anchor: .bottom)
                .offset(y: breathing ? -m(1.5) : m(1.5))
                .rotationEffect(.degrees(breathing ? 0.4 : -0.4), anchor: .bottom)
                .animation(still ? nil : .easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: breathing)
                .scaleEffect(hop ? 1.03 : 1, anchor: .bottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: m.roomy ? .bottom : .top)
                .contentShape(Rectangle())
                .onTapGesture(perform: talk)
                .accessibilityElement()
                .accessibilityLabel(model.character.name(model.language))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { talk() }
            if let words {
                SpeechBubble(text: words)
                    .frame(maxWidth: m(210))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, m(m.roomy ? 96 : 78) + m.safe.bottom * 0.8)
                    .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            breathing = true
            say(model.localizer("hello.\(Int.random(in: 0...2))", ["name": model.playerName]))
        }
        .task(id: words) {
            guard words != nil else { return }
            try? await Task.sleep(for: .seconds(4.5))
            if !Task.isCancelled { withAnimation { words = nil } }
        }
    }

    private func say(_ text: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { words = text }
    }

    private func talk() {
        let line = CharacterStage.chat[turn % CharacterStage.chat.count]
        turn += 1
        say(model.character.line(line, model.language))
        model.feedback.play(.tap, model.settings)
        model.feedback.speak(model.character.id, line, model.settings)
        withAnimation(.spring(response: 0.16, dampingFraction: 0.5)) { hop = true }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.5).delay(0.14)) { hop = false }
    }
}
