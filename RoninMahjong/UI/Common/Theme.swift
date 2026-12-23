import SwiftUI
import UIKit

extension Color {
    /// 0xRRGGBB
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }

    static let plum = Color(hex: 0x5b2245)
    static let plumSoft = Color(hex: 0x95607e)
    static let rose = Color(hex: 0xf0407e)
    static let cream = Color(hex: 0xfffaf5)
    static let blush = Color(hex: 0xffe9f1)
    static let gold = Color(hex: 0xffc83d)
    static let jade = Color(hex: 0x17a97b)
}

extension Character {
    var lightColor: Color { Color(hex: light) }
    var deepColor: Color { Color(hex: deep) }
    var accentColor: Color { Color(hex: accent) }
}

extension Font {
    /// The rounded system font, which has all the languages of the app.
    static func cute(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Colours of a glossy button.
struct Candy: Equatable {
    var top: Color
    var bottom: Color
    /// The rim under the button, which gives it height.
    var lip: Color
    var text = Color.white

    static let pink = Candy(top: Color(hex: 0xff86b1), bottom: Color(hex: 0xf23d7c), lip: Color(hex: 0xb51f58))
    static let mint = Candy(top: Color(hex: 0x6fe0b4), bottom: Color(hex: 0x1fae83), lip: Color(hex: 0x0e7a5a))
    static let sky = Candy(top: Color(hex: 0x83c9ff), bottom: Color(hex: 0x3a86ec), lip: Color(hex: 0x1f58ac))
    static let grape = Candy(top: Color(hex: 0xc6a3ff), bottom: Color(hex: 0x8a58e0), lip: Color(hex: 0x5a30a6))
    static let honey = Candy(top: Color(hex: 0xffd873), bottom: Color(hex: 0xffa424), lip: Color(hex: 0xc26a07))
    static let cherry = Candy(top: Color(hex: 0xff7d6e), bottom: Color(hex: 0xe5283f), lip: Color(hex: 0x99122b))
    static let milk = Candy(top: .white, bottom: Color(hex: 0xffeef4), lip: Color(hex: 0xe3a9c0), text: .plum)
}

/// The body of a glossy button: gradient, highlight, white rim and a lip that a press pushes in.
struct CandyBody: View {
    var candy: Candy
    var radius: CGFloat
    var depth: CGFloat
    var pressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(candy.lip)
                .offset(y: depth)
                .shadow(color: candy.lip.opacity(0.35), radius: depth * 1.4, y: depth)
            ZStack {
                shape.fill(LinearGradient(colors: [candy.top, candy.bottom], startPoint: .top, endPoint: .bottom))
                GeometryReader { g in
                    RoundedRectangle(cornerRadius: radius * 0.72, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(0, g.size.width - depth * 2.6), height: g.size.height * 0.42)
                        .position(x: g.size.width / 2, y: g.size.height * 0.21 + depth * 0.9)
                }
                shape.strokeBorder(.white.opacity(0.92), lineWidth: max(1.5, depth * 0.55))
            }
            .offset(y: pressed ? depth * 0.8 : 0)
        }
    }
}

/// Puts the label on a glossy body, and lets it squish.
struct CandyButtonStyle: ButtonStyle {
    var candy: Candy
    var radius: CGFloat
    var depth: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(candy.text)
            .offset(y: configuration.isPressed ? depth * 0.8 : 0)
            .background(CandyBody(candy: candy, radius: radius, depth: depth, pressed: configuration.isPressed))
            .padding(.bottom, depth)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .saturation(isEnabled ? 1 : 0.25)
            .opacity(isEnabled ? 1 : 0.6)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// A glossy button with a text and, if wanted, a symbol.
struct CandyButton: View {
    var title: String
    var symbol: String?
    var candy = Candy.pink
    var size: CGFloat = 17
    /// Take all the width there is.
    var wide = false
    /// The symbol comes after the text, for buttons that lead on.
    var symbolLast = false
    let action: () -> Void
    @Environment(\.metrics) private var m

    var body: some View {
        Button(action: action) {
            HStack(spacing: m(size * 0.4)) {
                if let symbol, !symbolLast { Image(systemName: symbol) }
                Text(title).lineLimit(1).minimumScaleFactor(0.6)
                if let symbol, symbolLast { Image(systemName: symbol) }
            }
            .font(.cute(m(size), .heavy))
            .shadow(color: candy.text == .white ? candy.lip.opacity(0.7) : .clear, radius: 0, y: 1)
            .padding(.horizontal, m(size * 1.15))
            .frame(maxWidth: wide ? .infinity : nil)
            .frame(height: m(size * 2.35))
        }
        .buttonStyle(CandyButtonStyle(candy: candy, radius: m(size * 1.1), depth: m(4)))
    }
}

/// A round button with a symbol, for the corners of a screen.
struct RoundButton: View {
    var symbol: String
    var label: String
    var candy = Candy.milk
    var size: CGFloat = 40
    let action: () -> Void
    @Environment(\.metrics) private var m

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: m(size * 0.44), weight: .bold))
                .frame(width: m(size), height: m(size))
        }
        .buttonStyle(CandyButtonStyle(candy: candy, radius: m(size / 2), depth: m(3)))
        .accessibilityLabel(label)
    }
}

/// A small coloured label.
struct Pill: View {
    var text: String
    var symbol: String?
    var color: Color
    var textColor = Color.white
    var size: CGFloat = 11
    @Environment(\.metrics) private var m

    var body: some View {
        HStack(spacing: m(3)) {
            if let symbol { Image(systemName: symbol) }
            Text(text).lineLimit(1)
        }
        .font(.cute(m(size)))
        .foregroundStyle(textColor)
        .padding(.horizontal, m(size * 0.75))
        .padding(.vertical, m(size * 0.22))
        .background(Capsule().fill(color))
    }
}

/// Art from Resources, decoded once. UIKit reads WebP; the asset catalog does not.
@MainActor
enum Art {
    private static var cache: [String: UIImage] = [:]

    static func uiImage(_ name: String) -> UIImage {
        if let image = cache[name] { return image }
        guard let image = read(name) else {
            assertionFailure("no image \(name)")
            return UIImage()
        }
        cache[name] = image
        return image
    }

    /// Reads and decodes images away from the main thread, so that animations keep running.
    static func preload(_ names: [String]) async {
        await withTaskGroup(of: (String, UIImage?).self) { group in
            for name in names where cache[name] == nil {
                group.addTask(priority: .userInitiated) {
                    let image = read(name)
                    return (name, image?.preparingForDisplay() ?? image)
                }
            }
            for await (name, image) in group where cache[name] == nil { cache[name] = image }
        }
    }

    nonisolated private static func read(_ name: String) -> UIImage? {
        for type in ["webp", "png"] {
            if let url = Bundle.main.url(forResource: name, withExtension: type), let image = UIImage(contentsOfFile: url.path) { return image }
        }
        return nil
    }

    static func image(_ name: String) -> Image { Image(uiImage: uiImage(name)) }
}

/// A character from the chest up, cut out.
struct Bust: View {
    var character: Character
    var height: CGFloat

    var body: some View {
        let image = Art.uiImage("char_\(character.id)_bust")
        Image(uiImage: image)
            .resizable()
            .frame(width: height * image.size.width / max(1, image.size.height), height: height)
    }
}

/// The face of a character in a round frame.
struct Portrait: View {
    var character: Character
    var face = Character.Face.neutral
    var size: CGFloat
    var ring = Color.white

    var body: some View {
        Art.image("char_\(character.id)_\(face.rawValue)")
            .resizable()
            .scaledToFit()
            .background(LinearGradient(colors: [character.lightColor, character.deepColor], startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(ring, lineWidth: max(1.5, size * 0.055)))
            .shadow(color: .black.opacity(0.18), radius: size * 0.05, y: size * 0.03)
    }
}
