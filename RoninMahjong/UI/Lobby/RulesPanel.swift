import SwiftUI

extension RuleConfig {
    /// Whether everything but the length and the timers is as in most online rooms.
    var isStandard: Bool {
        var plain = self
        let standard = RuleConfig()
        plain.length = standard.length
        plain.turnSeconds = standard.turnSeconds
        plain.callSeconds = standard.callSeconds
        plain.sraBits = standard.sraBits
        return plain == standard
    }
}

/// The rules of the next game. For the host.
struct RulesPanel: View {
    @Bindable var model: AppModel
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private static let common: [(String, WritableKeyPath<RuleConfig, Bool>)] = [
        ("redFives", \.redFives), ("openTanyao", \.openTanyao), ("doubleRon", \.doubleRon), ("bust", \.bust),
    ]
    private static let advanced: [(String, WritableKeyPath<RuleConfig, Bool>)] = [
        ("abortiveDraws", \.abortiveDraws), ("nagashiMangan", \.nagashiMangan), ("doubleYakuman", \.doubleYakuman),
        ("kiriageMangan", \.kiriageMangan), ("agariYame", \.agariYame),
    ]

    private var rules: RuleConfig { model.snapshot?.rules ?? model.settings.rules }

    var body: some View {
        PanelView(title: t("lobby.rules"), width: 640, height: 360, close: { model.panel = nil }) {
            ScrollView {
                VStack(spacing: m(8)) {
                    FormRow(title: t("lobby.turnTimer")) {
                        ChoiceBar(
                            options: [10, 20, 40, 0].map { ($0, $0 == 0 ? t("lobby.unlimited") : t("lobby.seconds", ["s": $0])) },
                            selection: binding(\.turnSeconds))
                    }
                    section("lobby.rulesCommon", RulesPanel.common)
                    section("lobby.rulesAdvanced", RulesPanel.advanced)
                    CandyButton(title: t("lobby.rulesReset"), symbol: "arrow.counterclockwise", candy: .milk, size: 14) {
                        var standard = RuleConfig()
                        standard.length = rules.length
                        model.setRules(standard)
                    }
                    .disabled(rules.isStandard)
                    .padding(.top, m(4))
                }
                .padding(m(14))
            }
        }
    }

    private func section(_ key: String, _ rows: [(String, WritableKeyPath<RuleConfig, Bool>)]) -> some View {
        VStack(alignment: .leading, spacing: m(6)) {
            Text(t(key)).font(.cute(m(12), .heavy)).foregroundStyle(Color.rose).padding(.leading, m(6)).padding(.top, m(4))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: m(8)), GridItem(.flexible(), spacing: m(8))], spacing: m(8)) {
                ForEach(rows, id: \.0) { name, path in
                    FormRow(title: t("rule.\(name)"), help: t("ruleHelp.\(name)")) {
                        Toggle(t("rule.\(name)"), isOn: binding(path)).labelsHidden().tint(.rose)
                    }
                }
            }
        }
    }

    private func binding<Value>(_ path: WritableKeyPath<RuleConfig, Value>) -> Binding<Value> {
        Binding(get: { rules[keyPath: path] }, set: { value in
            var new = rules
            new[keyPath: path] = value
            model.setRules(new)
        })
    }
}
