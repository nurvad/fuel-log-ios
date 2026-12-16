import Foundation
import UIKit
import UniformTypeIdentifiers
import WebKit

final class FilesBridge: NSObject {

    private let js: JSBridge
    private let presenter: () -> UIViewController?

    private let allowedHosts: Set<String> = [
        "raw.githubusercontent.com", "github.com", "api.github.com", "objects.githubusercontent.com"
    ]
    private let allowedShareMimes: Set<String> = [
        "image/png", "image/jpeg", "application/json", "text/plain"
    ]

    private var activePickerDelegate: DocumentPickerDelegate?
    private var printer: HtmlPrinter?

    init(js: JSBridge, presenter: @escaping () -> UIViewController?) {
        self.js = js
        self.presenter = presenter
        super.init()
    }

    func handle(_ body: [String: Any]) {
        let op = body["op"] as? String ?? ""
        switch op {
        case "save":
            save(name: body["name"] as? String, base64: body["data"] as? String)
        case "safSave":
            safSave(name: body["name"] as? String, text: body["text"] as? String)
        case "safOpen":
            safOpen()
        case "shareFile":
            shareFile(name: body["name"] as? String, mime: body["mime"] as? String, base64: body["data"] as? String)
        case "shareText":
            shareText(text: body["text"] as? String)
        case "emailText":
            emailText(to: body["to"] as? String, subject: body["subject"] as? String, text: body["text"] as? String)
        case "printHtml":
            printHtml(base64: body["data"] as? String)
        case "fetchText":
            fetchText(callback: body["callback"] as? String, urlString: body["url"] as? String)
        case "openUrl":
            openUrl(body["url"] as? String)
        default:
            break
        }
    }

    // MARK: - Имена и временные файлы

    private static func safeFileName(_ name: String?, fallback: String) -> String {
        var base = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let forbidden = CharacterSet(charactersIn: "\\/:*?\"<>|").union(.controlCharacters)
        base = base.components(separatedBy: forbidden).joined(separator: "_")
        base = base.replacingOccurrences(of: "..", with: "_")
        while base.hasPrefix(".") { base.removeFirst() }
        if base.isEmpty { base = fallback }
        if base.count > 80 { base = String(base.suffix(80)) }
        return base
    }

    private func tempDirectory(_ sub: String) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(sub, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        } catch {
            return nil
        }
    }

    private func writeTempFile(name: String, data: Data, subdir: String) -> URL? {
        guard let dir = tempDirectory(subdir) else { return nil }
        let file = dir.appendingPathComponent(name)
        do {
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            return nil
        }
    }

    private func cleanup(_ dir: URL, keeping keepName: String) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-24 * 3600)
        for url in items where url.lastPathComponent != keepName {
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let date = date, date < cutoff {
                try? fm.removeItem(at: url)
            }
        }
    }

    // MARK: - Системный выбор файлов

    private func presentPicker(
        _ picker: UIDocumentPickerViewController,
        onPick: @escaping ([URL]) -> Void,
        onCancel: @escaping () -> Void
    ) {
        guard let host = presenter() else {
            onCancel()
            return
        }
        let delegate = DocumentPickerDelegate(
            onPick: { [weak self] urls in
                self?.activePickerDelegate = nil
                onPick(urls)
            },
            onCancel: { [weak self] in
                self?.activePickerDelegate = nil
                onCancel()
            }
        )
        activePickerDelegate = delegate
        picker.delegate = delegate
        host.present(picker, animated: true)
    }

    private func save(name: String?, base64: String?) {
        guard let base64 = base64, let data = Data(base64Encoded: base64) else { return }
        let fileName = Self.safeFileName(name, fallback: "fuel-log.txt")
        guard let url = writeTempFile(name: fileName, data: data, subdir: "export") else { return }
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        presentPicker(picker, onPick: { _ in }, onCancel: { })
    }

    private func safSave(name: String?, text: String?) {
        guard let text = text else { return }
        let fileName = Self.safeFileName(name, fallback: "FuelLog_Backup.json")
        guard let url = writeTempFile(name: fileName, data: Data(text.utf8), subdir: "backup") else {
            js.callFunction("__flSafExportDone", arguments: [false, "write"])
            return
        }
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        presentPicker(picker, onPick: { [weak self] _ in
            self?.js.callFunction("__flSafExportDone", arguments: [true, NSNull()])
        }, onCancel: { [weak self] in
            self?.js.callFunction("__flSafExportDone", arguments: [false, "cancel"])
        })
    }

    private func safOpen() {
        let types: [UTType] = [.json, .plainText, .data]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        presentPicker(picker, onPick: { [weak self] urls in
            guard let self = self else { return }
            guard let url = urls.first else {
                self.js.callFunction("__flSafImportError", arguments: ["read"])
                return
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                    self.js.callFunction("__flSafImportText", arguments: [text])
                } else {
                    self.js.callFunction("__flSafImportError", arguments: ["read"])
                }
            } catch {
                self.js.callFunction("__flSafImportError", arguments: ["read"])
            }
        }, onCancel: { [weak self] in
            self?.js.callFunction("__flSafImportError", arguments: ["cancel"])
        })
    }

    // MARK: - Поделиться, почта, ссылки, печать

    private func presentActivity(items: [Any]) {
        guard let host = presenter() else { return }
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = host.view
            popover.sourceRect = CGRect(
                x: host.view.bounds.midX,
                y: host.view.bounds.midY,
                width: 0,
                height: 0
            )
        }
        host.present(activity, animated: true)
    }

    private func shareFile(name: String?, mime: String?, base64: String?) {
        guard let base64 = base64, !base64.isEmpty, let data = Data(base64Encoded: base64) else { return }
        let safeMime = (mime ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard allowedShareMimes.contains(safeMime) else { return }
        let fallback = safeMime == "application/json" ? "fuel-log.json" : "fuel-log.png"
        let fileName = Self.safeFileName(name, fallback: fallback)
        guard let dir = tempDirectory("share") else { return }
        cleanup(dir, keeping: fileName)
        let file = dir.appendingPathComponent(fileName)
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            return
        }
        presentActivity(items: [file])
    }

    private func shareText(text: String?) {
        let body = text ?? ""
        guard !body.isEmpty else { return }
        presentActivity(items: [body])
    }

    private func emailText(to: String?, subject: String?, text: String?) {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = (to ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var items: [URLQueryItem] = []
        if let subject = subject, !subject.isEmpty {
            items.append(URLQueryItem(name: "subject", value: subject))
        }
        if let text = text, !text.isEmpty {
            items.append(URLQueryItem(name: "body", value: text))
        }
        components.queryItems = items.isEmpty ? nil : items
        guard let url = components.url else { return }
        DispatchQueue.main.async { UIApplication.shared.open(url) }
    }

    private func printHtml(base64: String?) {
        guard let base64 = base64,
              let data = Data(base64Encoded: base64),
              let html = String(data: data, encoding: .utf8),
              let host = presenter() else { return }
        let printer = HtmlPrinter()
        self.printer = printer
        printer.print(html: html, from: host) { [weak self] in
            self?.printer = nil
        }
    }

    private func openUrl(_ urlString: String?) {
        guard let urlString = urlString,
              let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto", "tel"].contains(scheme) else { return }
        DispatchQueue.main.async { UIApplication.shared.open(url) }
    }

    // MARK: - Сеть

    private func fetchText(callback: String?, urlString: String?) {
        guard let callback = callback,
              JSBridge.isValidIdentifier(callback),
              let urlString = urlString,
              let url = URL(string: urlString),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              allowedHosts.contains(host) else {
            if let callback = callback, JSBridge.isValidIdentifier(callback) {
                js.callFunction(callback, arguments: [NSNull(), "host not allowed"])
            }
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("text/plain, application/vnd.github.raw, application/json", forHTTPHeaderField: "Accept")
        request.setValue("fuel-log", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            let text: Any
            let err: Any
            if let error = error {
                text = NSNull()
                err = error.localizedDescription
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                text = NSNull()
                err = "http \(http.statusCode)"
            } else if let data = data, let body = String(data: data, encoding: .utf8) {
                text = body
                err = NSNull()
            } else {
                text = NSNull()
                err = "decode"
            }
            DispatchQueue.main.async {
                self?.js.callFunction(callback, arguments: [text, err])
            }
        }.resume()
    }
}

final class DocumentPickerDelegate: NSObject, UIDocumentPickerDelegate {

    private let onPick: ([URL]) -> Void
    private let onCancel: () -> Void

    init(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
        self.onPick = onPick
        self.onCancel = onCancel
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        onPick(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        onCancel()
    }
}

final class HtmlPrinter: NSObject, WKNavigationDelegate {

    private var webView: WKWebView?
    private var completion: (() -> Void)?

    func print(html: String, from host: UIViewController, completion: @escaping () -> Void) {
        self.completion = completion
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 595, height: 842))
        wv.alpha = 0.01
        wv.isUserInteractionEnabled = false
        wv.navigationDelegate = self
        self.webView = wv
        host.view.insertSubview(wv, at: 0)
        wv.loadHTMLString(html, baseURL: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = "Топливо — отчёт"
        info.orientation = .portrait
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printFormatter = webView.viewPrintFormatter()
        controller.present(animated: true) { [weak self] _, _, _ in
            self?.finish()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish()
    }

    private func finish() {
        webView?.removeFromSuperview()
        webView = nil
        let done = completion
        completion = nil
        done?()
    }
}
