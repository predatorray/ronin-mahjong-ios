import SwiftUI

/// Decides what is on the screen: splash, home, connecting, lobby or table, and the panel over it.
struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { inside in
            #if targetEnvironment(macCatalyst)
            // below the title bar, in a window of any shape
            content(Metrics.fitted(inside.size), EdgeInsets())
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            #else
            GeometryReader { full in content(full.size, inside.safeAreaInsets) }
                .ignoresSafeArea()
            #endif
        }
        .ignoresSafeArea(.keyboard)
        #if targetEnvironment(macCatalyst)
        .background(WindowLimits())
        #endif
        .background(Color.blush)
        .statusBarHidden()
        // tiles can be swiped up right above the edge where the way to the home screen starts
        .defersSystemGestures(on: .bottom)
        .preferredColorScheme(.light)
        .dynamicTypeSize(.large)
        .onOpenURL { model.opened($0) }
        .onChange(of: phase) { _, now in
            switch now {
            case .background: model.backgrounded()
            case .active: model.foregrounded()
            default: break
            }
        }
    }

    private func content(_ size: CGSize, _ safe: EdgeInsets) -> some View {
        ZStack {
            EngineView(host: model.engine)
                .frame(width: 1, height: 1)
                .opacity(0.02)
                .accessibilityHidden(true)
            screen
            panel
            if model.connectError != nil { unreachable }
        }
        .frame(width: size.width, height: size.height)
        .environment(\.metrics, Metrics(size: size, safe: safe))
        .environment(\.localizer, model.localizer)
        .environment(\.locale, Locale(identifier: model.language.rawValue))
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: model.panel)
        .animation(.easeInOut(duration: 0.3), value: model.snapshot?.screen)
        .animation(.easeInOut(duration: 0.35), value: model.started)
    }

    @ViewBuilder
    private var screen: some View {
        if !model.started {
            SplashView(model: model).transition(.opacity)
        } else if let snapshot = model.snapshot {
            switch snapshot.screen {
            case .connecting:
                ConnectingView(model: model, room: snapshot.room ?? "").transition(.opacity)
            case .lobby:
                LobbyView(model: model, snapshot: snapshot).transition(.opacity)
            case .table:
                if let table = snapshot.table {
                    TableView(model: model, snapshot: snapshot, table: table).transition(.opacity)
                }
            }
        } else {
            HomeView(model: model).transition(.opacity)
        }
    }

    @ViewBuilder
    private var panel: some View {
        if let panel = model.panel {
            PanelSwitch(model: model, panel: panel)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
                .zIndex(1)
        }
    }

    private var unreachable: some View {
        let t = model.localizer
        let taken = model.connectError?.contains("is taken") ?? false
        return QuestionPanel(
            title: t("error.connectTitle"), text: t(taken ? "error.taken" : "error.connectText"),
            answers: [
                .init(title: t("common.back"), candy: .milk) { model.leave() },
                .init(title: t("common.retry"), candy: .pink) { model.reconnect() },
            ],
            close: { model.leave() })
            .zIndex(2)
    }
}

/// The panels that can be open over a screen.
struct PanelSwitch: View {
    @Bindable var model: AppModel
    var panel: AppModel.Panel
    @Environment(\.localizer) private var t

    var body: some View {
        switch panel {
        case .characters: CharacterPanel(model: model)
        case .join: JoinPanel(model: model)
        case .scan: ScanPanel(model: model)
        case .invite: InvitePanel(model: model)
        case .settings: SettingsPanel(model: model)
        case .about: AboutPanel(model: model)
        case .rules: RulesPanel(model: model)
        case .menu: TableMenu(model: model)
        case .seat(let index): SeatPanel(model: model, index: index)
        case .offline(let seat): offline(seat)
        case .newGame(let start): replace(start)
        case .leaveLobby:
            QuestionPanel(
                title: t("lobby.leave"), text: t("lobby.leaveHost"),
                answers: [
                    .init(title: t("common.cancel"), candy: .milk) { model.panel = nil },
                    .init(title: t("lobby.leave"), candy: .cherry) { model.leave() },
                ],
                close: { model.panel = nil })
        case .endGame:
            QuestionPanel(
                title: t("table.end"), text: t(model.snapshot?.mode == .online && model.snapshot?.isHost == true ? "table.endHostText" : "table.endText"),
                answers: [
                    .init(title: t("common.cancel"), candy: .milk) { model.panel = .menu },
                    .init(title: t("table.end"), candy: .cherry) { model.leave() },
                ],
                close: { model.panel = nil })
        }
    }

    /// An invitation can be opened in the middle of a game; the other ways into one start from home.
    private func replace(_ start: AppModel.Start) -> some View {
        var title = t("home.replaceTitle"), yes = t("home.replaceYes")
        if case .join(let room) = start {
            title = t("home.joinTitle", ["code": room.uppercased()])
            yes = t("home.join")
        }
        return QuestionPanel(
            title: title, text: t(model.snapshot == nil ? "home.replaceText" : "home.replaceCurrent"),
            answers: [
                .init(title: t("common.cancel"), candy: .milk) { model.panel = nil },
                .init(title: yes, candy: .pink) { model.open(start) },
            ],
            close: { model.panel = nil })
    }

    @ViewBuilder
    private func offline(_ p: Int) -> some View {
        if let seat = model.table?.seats[p] {
            let name = seat.player.name
            QuestionPanel(
                title: t("table.offline"), text: t("table.replaceText", ["name": name]),
                answers: [.init(title: t("common.close"), candy: .milk) { model.panel = nil }]
                    + (model.snapshot?.isHost == true
                        ? [.init(title: t("table.useBot"), candy: .grape) {
                            model.engine.send(.replaceWithBot(seat: seat.seat))
                            model.panel = nil
                        }] : []),
                close: { model.panel = nil })
        }
    }
}

/// Waiting for the first contact with a room.
struct ConnectingView: View {
    @Bindable var model: AppModel
    var room: String
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        ZStack {
            Scenery(character: model.character, focus: 0.5)
            VStack(spacing: m(16)) {
                Portrait(character: model.character, face: .wink, size: m(120))
                HStack(spacing: m(10)) {
                    ProgressView().tint(.rose)
                    Text(t("app.connecting", ["code": room.uppercased()])).font(.cute(m(17), .heavy)).foregroundStyle(Color.plum)
                }
                .padding(.horizontal, m(20))
                .padding(.vertical, m(10))
                .background(Capsule().fill(Color.cream))
                CandyButton(title: t("common.cancel"), candy: .milk, size: 15) { model.leave() }
            }
        }
        .frame(width: m.size.width, height: m.size.height)
    }
}

/// The web view of the engine; it has to be in the window to keep running at full speed.
private struct EngineView: UIViewRepresentable {
    var host: EngineHost
    func makeUIView(context: Context) -> UIView { host.webView }
    func updateUIView(_ view: UIView, context: Context) {}
}
