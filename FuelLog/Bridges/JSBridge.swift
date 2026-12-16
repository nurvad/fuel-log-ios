import Foundation
import WebKit

final class JSBridge {

    weak var webView: WKWebView?

    func eval(_ script: String) {
        DispatchQueue.main.async { [weak self] in
            guard let webView = self?.webView else { return }
            webView.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    func callFunction(_ name: String, arguments: [Any] = []) {
        guard Self.isValidIdentifier(name) else { return }
        let args = arguments.map(Self.jsLiteral).joined(separator: ",")
        eval("try{ if(typeof window.\(name) === 'function'){ window.\(name)(\(args)); } }catch(e){}")
    }

    static func isValidIdentifier(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        return name.range(of: "^[A-Za-z_$][A-Za-z0-9_$]*$", options: .regularExpression) != nil
    }

    static func jsLiteral(_ value: Any) -> String {
        if value is NSNull { return "null" }
        if let string = value as? String { return jsString(string) }
        if let bool = value as? Bool { return bool ? "true" : "false" }
        if let number = value as? NSNumber { return number.stringValue }
        if let int = value as? Int { return String(int) }
        if let double = value as? Double { return String(double) }
        return "null"
    }

    static func jsString(_ string: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [string], options: [])) ?? Data("[\"\"]".utf8)
        guard let raw = String(data: data, encoding: .utf8), raw.count >= 2 else { return "\"\"" }
        var inner = String(raw.dropFirst().dropLast())
        inner = inner.replacingOccurrences(of: "\u{2028}", with: "\\u2028")
        inner = inner.replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return inner
    }
}
