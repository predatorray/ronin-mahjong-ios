import UIKit
import WebKit

/// Runs the game engine: the rules, bots and network code of the web version (ronin-core.html, built
/// from `core/`) in a web view that shows nothing.
///
/// Online, every device replays the same log of encrypted events and has to arrive at the same
/// table, so the app runs the very code the browsers run. The web view also provides WebRTC, which
/// iOS offers nowhere else.
@MainActor
final class EngineHost: NSObject, WKNavigationDelegate {
    /// Has to be part of the window: iOS slows down web views that are not.
    let webView: WKWebView
    var onMessage: (EngineMessage) -> Void = { _ in }

    private let relay = MessageRelay()
    private var ready = false
    private var waiting: [EngineCommand] = []

    /// The page never leaves the device. An https origin gives it WebCrypto and lasting storage.
    private static let origin = URL(string: "https://app.ronin-mahjong.invalid/")!

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.inactiveSchedulingPolicy = .none
        configuration.userContentController.add(relay, name: "ronin")
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        super.init()
        relay.receive = { [weak self] in self?.received($0) }
        webView.navigationDelegate = self
        webView.isUserInteractionEnabled = false
        webView.accessibilityElementsHidden = true
        #if DEBUG
        webView.isInspectable = true
        #endif
    }

    func load() {
        ready = false
        guard let url = Bundle.main.url(forResource: "ronin-core", withExtension: "html"),
              let page = try? String(contentsOf: url, encoding: .utf8) else {
            fatalError("ronin-core.html is missing: run `npm run build` in core/")
        }
        webView.loadHTMLString(page, baseURL: EngineHost.origin)
    }

    /// Commands sent before the engine is up are delivered as soon as it is.
    func send(_ command: EngineCommand) {
        guard ready else {
            waiting.append(command)
            return
        }
        guard let json = try? JSONEncoder().encode(command),
              let argument = try? JSONEncoder().encode(String(decoding: json, as: UTF8.self)) else { return }
        webView.evaluateJavaScript("window.ronin.send(\(String(decoding: argument, as: UTF8.self)))") { _, error in
            if let error { print("engine:", error) }
        }
    }

    private func received(_ body: String) {
        let message: EngineMessage
        do {
            message = try JSONDecoder().decode(EngineMessage.self, from: Data(body.utf8))
        } catch {
            print("engine: cannot read message:", error)
            return
        }
        if case .hello = message {
            ready = true
            onMessage(message)
            let commands = waiting
            waiting = []
            commands.forEach(send)
            return
        }
        onMessage(message)
    }

    /// iOS ended the web view's process, usually to free memory. The game is stored: start again.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        load()
    }
}

/// The web view keeps its message handler alive, so the handler must not be the host itself.
@MainActor
private final class MessageRelay: NSObject, WKScriptMessageHandler {
    var receive: (String) -> Void = { _ in }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? String else { return }
        receive(body)
    }
}
