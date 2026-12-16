import UIKit
import WebKit

final class WebBridge: NSObject, WKScriptMessageHandler {

    let js = JSBridge()

    private let files: FilesBridge
    private let voice: VoiceBridge
    private var pageLoaded = false
    private var observer: NSObjectProtocol?

    init(presenter: @escaping () -> UIViewController?) {
        self.files = FilesBridge(js: js, presenter: presenter)
        self.voice = VoiceBridge(js: js)
        super.init()
        observer = NotificationCenter.default.addObserver(
            forName: .pendingActionsChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.deliverPending()
        }
    }

    deinit {
        if let observer = observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func attach(to webView: WKWebView) {
        js.webView = webView
        NotifyBridge.shared.js = js
        let controller = webView.configuration.userContentController
        controller.add(self, name: "iosFiles")
        controller.add(self, name: "iosNotify")
        controller.add(self, name: "iosVoice")
        controller.add(self, name: "iosWidget")
    }

    func pageDidFinishLoad() {
        pageLoaded = true
        deliverPending()
    }

    func deliverPending() {
        guard pageLoaded else { return }
        PendingActions.shared.deliver(via: js)
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        let body = message.body as? [String: Any] ?? [:]
        switch message.name {
        case "iosFiles":
            files.handle(body)
        case "iosNotify":
            NotifyBridge.shared.handle(body)
        case "iosVoice":
            voice.handle(body)
        case "iosWidget":
            WidgetBridge.shared.handle(body)
        default:
            break
        }
    }
}
