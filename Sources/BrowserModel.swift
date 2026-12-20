import Combine
import Foundation
import WebKit

final class BrowserModel: NSObject, ObservableObject {
    @Published var urlText: String = "https://example.com"
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var progress: Double = 0
    @Published var adBlockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(adBlockEnabled, forKey: "adBlockEnabled")
            applyAdBlockState(reload: true)
        }
    }

    let webView: WKWebView
    private var ruleList: WKContentRuleList?
    private var observations: [NSKeyValueObservation] = []

    static let homeURL = URL(string: "https://duckduckgo.com")!

    override init() {
        let savedAdBlock = UserDefaults.standard.object(forKey: "adBlockEnabled") as? Bool ?? true
        self.adBlockEnabled = savedAdBlock

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        setupObservers()

        AdBlockRules.compile { [weak self] list in
            guard let self = self else { return }
            self.ruleList = list
            self.applyAdBlockState(reload: false)
            self.loadHome()
        }
    }

    private func setupObservers() {
        observations = [
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                DispatchQueue.main.async { self?.canGoBack = view.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                DispatchQueue.main.async { self?.canGoForward = view.canGoForward }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                DispatchQueue.main.async { self?.isLoading = view.isLoading }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                DispatchQueue.main.async { self?.progress = view.estimatedProgress }
            },
            webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                DispatchQueue.main.async {
                    if let absolute = view.url?.absoluteString {
                        self?.urlText = absolute
                    }
                }
            }
        ]
    }

    private func applyAdBlockState(reload: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if adBlockEnabled, let ruleList = ruleList {
            controller.add(ruleList)
        }
        if reload {
            webView.reload()
        }
    }

    func loadInput() {
        let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let targetURL: URL
        if let direct = URL(string: trimmed), direct.scheme != nil {
            targetURL = direct
        } else if trimmed.contains(".") && !trimmed.contains(" "),
                  let httpsURL = URL(string: "https://\(trimmed)") {
            targetURL = httpsURL
        } else {
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            targetURL = URL(string: "https://duckduckgo.com/?q=\(encoded)")!
        }

        webView.load(URLRequest(url: targetURL))
    }

    func loadHome() {
        urlText = Self.homeURL.absoluteString
        webView.load(URLRequest(url: Self.homeURL))
    }

    func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    func reloadOrStop() {
        if webView.isLoading {
            webView.stopLoading()
        } else {
            webView.reload()
        }
    }
}

extension BrowserModel: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("Navigation failed: \(error.localizedDescription)")
    }
}
