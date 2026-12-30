import SwiftUI
import UIKit

/// A card in the middle of the screen, over a dimmed background. A tap outside closes it.
struct PanelView<Content: View>: View {
    var title: String
    var width: CGFloat
    /// nil: as high as the content.
    var height: CGFloat?
    /// Text fields go to the top, where the keyboard does not cover them.
    var atTop = false
    var close: (() -> Void)?
    @ViewBuilder var content: Content
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        ZStack(alignment: atTop ? .top : .center) {
            Color.plum.opacity(0.45)
                .contentShape(Rectangle())
                .onTapGesture { close?() }
            card
                .padding(.vertical, m(10))
        }
        .ignoresSafeArea(.keyboard)
    }

    private var card: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.cute(m(18), .heavy))
                    .foregroundStyle(.white)
                    .shadow(color: Candy.pink.lip.opacity(0.6), radius: 0, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, m(52))
                if let close {
                    HStack {
                        Spacer()
                        RoundButton(symbol: "xmark", label: t("common.close"), size: 28, action: close)
                    }
                    .padding(.trailing, m(10))
                }
            }
            .frame(height: m(46))
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [Candy.pink.top, Candy.pink.bottom], startPoint: .top, endPoint: .bottom))
            content
                .foregroundStyle(Color.plum)
                .frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity)
        }
        .frame(width: min(m(width), m.size.width - m.sideInset * 2))
        .frame(height: height.map { min(m($0), m.size.height - m(20)) })
        .background(Color.cream)
        .clipShape(RoundedRectangle(cornerRadius: m(24), style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m(24), style: .continuous).strokeBorder(.white, lineWidth: m(3)))
        .shadow(color: Color.plum.opacity(0.4), radius: m(18), y: m(8))
    }
}

/// A part of a panel that is too large for one page.
protocol PanelTab: CaseIterable, Hashable {
    var symbol: String { get }
    /// The key of its name.
    var title: String { get }
}

/// The tabs of a panel, on its left side.
struct TabColumn<Tab: PanelTab>: View {
    @Binding var selection: Tab
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        VStack(spacing: m(6)) {
            ForEach(Array(Tab.allCases), id: \.self) { item in
                let on = item == selection
                Button { selection = item } label: {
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
    }
}

/// A question with up to three answers.
struct QuestionPanel: View {
    struct Answer {
        var title: String
        var candy: Candy
        var action: () -> Void
    }

    var title: String
    var text: String
    var answers: [Answer]
    var close: () -> Void
    @Environment(\.metrics) private var m

    var body: some View {
        PanelView(title: title, width: 400, close: close) {
            VStack(spacing: m(18)) {
                Text(text)
                    .font(.cute(m(15), .semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: m(12)) {
                    ForEach(answers.indices, id: \.self) { i in
                        CandyButton(title: answers[i].title, candy: answers[i].candy, size: 15, wide: true, action: answers[i].action)
                    }
                }
            }
            .padding(m(20))
        }
    }
}

/// A row of a form: title, optional explanation, and a control on the right.
struct FormRow<Control: View>: View {
    var title: String
    var help: String?
    @ViewBuilder var control: Control
    @Environment(\.metrics) private var m

    var body: some View {
        HStack(spacing: m(12)) {
            VStack(alignment: .leading, spacing: m(1)) {
                Text(title).font(.cute(m(14)))
                if let help {
                    Text(help)
                        .font(.cute(m(11), .medium))
                        .foregroundStyle(Color.plumSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.horizontal, m(14))
        .padding(.vertical, m(8))
        .frame(minHeight: m(44))
        .background(RoundedRectangle(cornerRadius: m(14), style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: m(14), style: .continuous).strokeBorder(Color.blush, lineWidth: 1.5))
    }
}

/// One of several choices next to each other.
struct ChoiceBar<Value: Hashable>: View {
    var options: [(value: Value, title: String)]
    @Binding var selection: Value
    /// Take all the width there is.
    var wide = false
    @Environment(\.metrics) private var m

    var body: some View {
        HStack(spacing: m(3)) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let on = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.cute(m(13), on ? .heavy : .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Color.white : Color.plumSoft)
                        .padding(.horizontal, m(wide ? 6 : 12))
                        .frame(maxWidth: wide ? .infinity : nil)
                        .frame(height: m(30))
                        .background(Capsule().fill(on ? Color.rose : Color.clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(m(3))
        .background(Capsule().fill(Color.blush))
    }
}

/// A text field in the style of the app.
struct CuteField: View {
    var prompt: String
    @Binding var text: String
    var keyboard = UIKeyboardType.default
    @Environment(\.metrics) private var m

    var body: some View {
        TextField(prompt, text: $text)
            .textFieldStyle(.plain)
            .font(.cute(m(16)))
            .foregroundStyle(Color.plum)
            .keyboardType(keyboard)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .submitLabel(.done)
            .padding(.horizontal, m(14))
            .frame(height: m(42))
            .background(RoundedRectangle(cornerRadius: m(14), style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: m(14), style: .continuous).strokeBorder(Color(hex: 0xf9b6cd), lineWidth: 2))
    }
}
