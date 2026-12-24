import SwiftUI
import UIKit

/// Preferences: game, sound, language and network.
struct SettingsPanel: View {
    private enum Tab: String, CaseIterable, Identifiable {
        case game, sound, language, network
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .game: return "gamecontroller.fill"
            case .sound: return "speaker.wave.2.fill"
            case .language: return "globe"
            case .network: return "network"
            }
        }
        var title: String {
            switch self {
            case .game: return "settings.tabGameplay"
            case .sound: return "settings.tabSound"
            case .language: return "settings.language"
            case .network: return "settings.tabNetwork"
            }
        }
    }

    @Bindable var model: AppModel
    @State private var tab = Tab.game
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        PanelView(title: t("common.settings"), width: 680, height: 362, atTop: true, close: { model.panel = model.table == nil ? nil : .menu }) {
            HStack(spacing: 0) {
                VStack(spacing: m(6)) {
                    ForEach(Tab.allCases) { item in
                        let on = item == tab
                        Button { tab = item } label: {
                            HStack(spacing: m(8)) {
                                Image(systemName: item.symbol).frame(width: m(20))
                                Text(t(item.title)).lineLimit(1).minimumScaleFactor(0.7)
                                Spacer(minLength: 0)
                            }
                            .font(.cute(m(13), .heavy))
                            .foregroundStyle(on ? .white : Color.plumSoft)
                            .padding(.horizontal, m(12))
                            .frame(height: m(40))
                            .background(Capsule().fill(on ? Color.rose : .clear))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                    Spacer()
                }
                .padding(m(10))
                .frame(width: m(156))
                .background(Color.blush.opacity(0.7))
                ScrollView {
                    VStack(spacing: m(8)) {
                        switch tab {
                        case .game: game
                        case .sound: sound
                        case .language: language
                        case .network: network
                        }
                    }
                    .padding(m(14))
                }
            }
        }
    }

    @ViewBuilder
    private var game: some View {
        FormRow(title: t("settings.tileStyle")) {
            HStack(spacing: m(8)) {
                ForEach(AppSettings.TileStyle.allCases, id: \.self) { style in
                    let on = model.settings.tileStyle == style
                    Button { model.settings.tileStyle = style } label: {
                        HStack(spacing: m(2)) {
                            ForEach([0, 53, 72, 132], id: \.self) { TileFace(id: $0, width: m(20), style: style) }
                        }
                        .padding(m(5))
                        .background(RoundedRectangle(cornerRadius: m(9)).fill(on ? Color.blush : .clear))
                        .overlay(RoundedRectangle(cornerRadius: m(9)).strokeBorder(on ? Color.rose : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t(style == .ivory ? "settings.tileRegular" : "settings.tileBlack"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        toggle("settings.quickDiscard", $model.settings.quickDiscard, help: "settings.quickDiscardHelp")
        toggle("settings.autoRiichi", $model.settings.autoRiichiDiscard, help: "settings.autoRiichiHelp")
        toggle("settings.tileLabels", $model.settings.tileLabels, help: "settings.tileLabelsHelp")
        FormRow(title: t("settings.botSpeed")) {
            ChoiceBar(
                options: [(.slow, t("settings.botSlow")), (.normal, t("settings.botNormal")), (.fast, t("settings.botFast"))],
                selection: $model.settings.botSpeed)
        }
    }

    @ViewBuilder
    private var sound: some View {
        music
        toggle("settings.voices", $model.settings.voices)
        if model.settings.voices {
            volume("settings.voices", $model.settings.voiceVolume) {
                model.feedback.speak(model.character.id, .pon, model.settings)
            }
        }
        toggle("settings.effects", $model.settings.effects)
        if UIDevice.current.userInterfaceIdiom == .phone { toggle("settings.haptics", $model.settings.haptics) }
        note("settings.soundHelp")
    }

    private var music: some View {
        VStack(spacing: m(8)) {
            toggle("settings.music", $model.settings.music, help: "settings.musicHelp")
            if model.settings.music {
                ChoiceBar(
                    options: MusicTrack.allCases.map { ($0, t("music.\($0.rawValue)")) },
                    selection: $model.settings.musicTrack, wide: true)
                volume("settings.music", $model.settings.musicVolume)
            }
        }
        // outside of a game, a change is the first thing to hear
        .onChange(of: model.settings.music) { model.previewsMusic = true }
        .onChange(of: model.settings.musicTrack) { model.previewsMusic = true }
        .onChange(of: model.settings.musicVolume) { model.previewsMusic = true }
        .onDisappear { model.previewsMusic = false }
    }

    private func volume(_ key: String, _ value: Binding<Double>, released: @escaping () -> Void = {}) -> some View {
        HStack(spacing: m(12)) {
            Image(systemName: "speaker.fill")
            Slider(value: value, in: 0...1) { editing in
                if !editing { released() }
            }
            .tint(.rose)
            .accessibilityLabel(t(key))
            Image(systemName: "speaker.wave.3.fill")
        }
        .foregroundStyle(Color.plumSoft)
        .padding(.horizontal, m(16))
        .frame(height: m(44))
    }

    @ViewBuilder
    private var language: some View {
        choice(t("lang.auto"), Language?.none)
        ForEach(Language.allCases) { choice($0.label, $0) }
    }

    private func choice(_ title: String, _ value: Language?) -> some View {
        let on = model.settings.language == value
        return Button { model.settings.language = value } label: {
            HStack {
                Text(title).font(.cute(m(15), on ? .heavy : .semibold))
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.rose : Color(hex: 0xe8c3d2))
                    .font(.system(size: m(18)))
            }
            .foregroundStyle(Color.plum)
            .padding(.horizontal, m(14))
            .frame(height: m(42))
            .background(RoundedRectangle(cornerRadius: m(14), style: .continuous).fill(on ? Color.blush : .white))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var network: some View {
        note("settings.networkHelp")
        field("settings.peerHost", text(\.peerHost), "0.peerjs.com")
        HStack(spacing: m(8)) {
            field("settings.port", port, "443", .numberPad)
            field("settings.path", text(\.peerPath), "/")
        }
        field("settings.turnUrl", text(\.turnUrl), "turn:example.com:3478")
        HStack(spacing: m(8)) {
            field("settings.turnUser", text(\.turnUsername), t("settings.optional"))
            field("settings.turnCredential", text(\.turnCredential), t("settings.optional"), secure: true)
        }
        CandyButton(title: t("settings.networkReset"), symbol: "arrow.counterclockwise", candy: .milk, size: 14) { model.settings.network = NetworkSettings() }
            .disabled(model.settings.network == NetworkSettings())
    }

    /// Empty fields are stored as nil, which means the default.
    private func text(_ path: WritableKeyPath<NetworkSettings, String?>) -> Binding<String> {
        Binding(get: { model.settings.network[keyPath: path] ?? "" }, set: { value in
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            model.settings.network[keyPath: path] = trimmed.isEmpty ? nil : trimmed
        })
    }

    private var port: Binding<String> {
        Binding(get: { model.settings.network.peerPort.map(String.init) ?? "" }, set: { model.settings.network.peerPort = Int($0) })
    }

    private func field(_ key: String, _ value: Binding<String>, _ prompt: String, _ keyboard: UIKeyboardType = .URL, secure: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: m(2)) {
            Text(t(key)).font(.cute(m(11))).foregroundStyle(Color.plumSoft).padding(.leading, m(6))
            CuteField(prompt: prompt, text: value, keyboard: keyboard, secure: secure)
        }
    }

    private func toggle(_ key: String, _ on: Binding<Bool>, help: String? = nil) -> some View {
        FormRow(title: t(key), help: help.map { t($0) }) {
            Toggle(t(key), isOn: on).labelsHidden().tint(.rose)
        }
    }

    private func note(_ key: String) -> some View {
        Text(t(key))
            .font(.cute(m(11.5), .medium))
            .foregroundStyle(Color.plumSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, m(6))
    }
}

/// What this game is.
struct AboutPanel: View {
    @Bindable var model: AppModel
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        PanelView(title: t("home.about"), width: 520, close: { model.panel = nil }) {
            VStack(spacing: m(12)) {
                Art.image("logo_\(t.language.rawValue)").resizable().scaledToFit().frame(height: m(84))
                Text(t("about.text")).font(.cute(m(13), .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(t("about.cross")).font(.cute(m(13), .semibold)).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text(t("about.credits"))
                    Spacer()
                    Text(t("about.version", ["v": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1"]))
                }
                .font(.cute(m(11), .medium))
                .foregroundStyle(Color.plumSoft)
            }
            .padding(m(18))
        }
    }
}
