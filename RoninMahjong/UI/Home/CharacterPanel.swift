import SwiftUI

/// Choose a name and a character.
struct CharacterPanel: View {
    @Bindable var model: AppModel
    @State private var name = ""
    @State private var chosen = ""
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let character = Character.find(chosen.isEmpty ? model.settings.avatar : chosen)
        PanelView(title: t("home.chooseCharacter"), width: 720, height: 370, atTop: true, close: close) {
            HStack(spacing: 0) {
                preview(character)
                    .frame(width: m(236))
                VStack(spacing: m(9)) {
                    HStack(spacing: m(10)) {
                        Text(t("home.yourName")).font(.cute(m(13), .heavy))
                        CuteField(prompt: t("home.defaultName"), text: $name)
                            .onChange(of: name) { if name.count > 16 { name = String(name.prefix(16)) } }
                    }
                    grid
                    CandyButton(title: t("home.select", ["name": character.name(t.language)]), symbol: "heart.fill", size: 17, wide: true, action: close)
                }
                .padding(m(12))
            }
        }
        .onAppear {
            name = model.settings.name
            chosen = model.settings.avatar
        }
    }

    private func close() {
        var settings = model.settings
        settings.name = name.trimmingCharacters(in: .whitespaces)
        if !chosen.isEmpty { settings.avatar = chosen }
        model.settings = settings
        model.panel = nil
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: m(8)), count: 4), spacing: m(8)) {
            ForEach(Character.all) { c in
                let on = c.id == chosen
                Button {
                    chosen = c.id
                    model.feedback.play(.tap, model.settings)
                    model.feedback.speak(c.id, .pon, model.settings)
                } label: {
                    VStack(spacing: 0) {
                        Art.image("char_\(c.id)_\(on ? "happy" : "neutral")")
                            .resizable()
                            .scaledToFill()
                            .frame(height: m(65))
                            .frame(maxWidth: .infinity)
                            .clipped()
                        Text(c.name(t.language))
                            .font(.cute(m(12), .heavy))
                            .foregroundStyle(on ? .white : Color.plum)
                            .frame(maxWidth: .infinity)
                            .frame(height: m(21))
                            .background(on ? c.accentColor : .white)
                    }
                    .background(LinearGradient(colors: [c.lightColor, c.deepColor], startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: m(15), style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: m(15), style: .continuous).strokeBorder(on ? c.accentColor : .white, lineWidth: m(on ? 3 : 2)))
                    .shadow(color: c.accentColor.opacity(on ? 0.4 : 0.12), radius: m(4), y: m(2))
                    // the portrait is larger than what is shown of it
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(c.name(t.language))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func preview(_ c: Character) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [c.lightColor, c.deepColor], startPoint: .top, endPoint: .bottom)
            Color.clear.overlay(alignment: .top) { Bust(character: c, height: m(340)).padding(.top, m(4)) }
            VStack(spacing: 0) {
                Text(c.name(t.language)).font(.cute(m(20), .black))
                Text(c.text(t.language).title).font(.cute(m(12), .semibold))
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.4), radius: m(2), y: 1)
            .frame(maxWidth: .infinity)
            .padding(.top, m(26))
            .padding(.bottom, m(8))
            .background(LinearGradient(colors: [c.accentColor.opacity(0), c.accentColor.opacity(0.9)], startPoint: .top, endPoint: .bottom))
        }
        .frame(maxHeight: .infinity)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture { model.feedback.speak(c.id, .win, model.settings) }
    }
}
