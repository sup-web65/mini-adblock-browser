import AVFoundation
import Combine
import Foundation
import UIKit
import WebKit

final class BrowserModel: NSObject, ObservableObject {
    @Published var urlText: String = "https://duckduckgo.com"
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var progress: Double = 0
    @Published var adBlockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(adBlockEnabled, forKey: "adBlockEnabled")
            applyContentRulesAndScripts(reload: true)
        }
    }
    @Published var backgroundPlayEnabled: Bool {
        didSet {
            UserDefaults.standard.set(backgroundPlayEnabled, forKey: "backgroundPlayEnabled")
            configureAudioSession()
            applyContentRulesAndScripts(reload: true)
        }
    }

    let webView: WKWebView
    private var ruleList: WKContentRuleList?
    private var observations: [NSKeyValueObservation] = []
    private var notificationObservers: [NSObjectProtocol] = []
    private var bgTask: UIBackgroundTaskIdentifier = .invalid

    static let homeURL = URL(string: "https://duckduckgo.com")!

    override init() {
        let savedAdBlock = UserDefaults.standard.object(forKey: "adBlockEnabled") as? Bool ?? true
        let savedBgPlay = UserDefaults.standard.object(forKey: "backgroundPlayEnabled") as? Bool ?? true
        self.adBlockEnabled = savedAdBlock
        self.backgroundPlayEnabled = savedBgPlay

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        configureAudioSession()
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        setupObservers()
        setupLifecycleObservers()

        AdBlockRules.compile { [weak self] list in
            guard let self = self else { return }
            self.ruleList = list
            self.applyContentRulesAndScripts(reload: false)
            self.loadHome()
        }
    }

    deinit {
        notificationObservers.forEach { NotificationCenter.default.removeObserver($0) }
        endBackgroundTask()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            if backgroundPlayEnabled {
                try session.setCategory(.playback, mode: .moviePlayback, options: [])
                try session.setActive(true)
            } else {
                try session.setCategory(.ambient, mode: .default, options: [])
            }
        } catch {
            print("Failed to configure AVAudioSession: \(error.localizedDescription)")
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

    private func setupLifecycleObservers() {
        let center = NotificationCenter.default

        let willResign = center.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleEnteringBackground()
        }

        let didEnterBg = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleEnteringBackground()
        }

        let didBecomeActive = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.endBackgroundTask()
            self?.webView.evaluateJavaScript("window.__miniClearBackground && window.__miniClearBackground();", completionHandler: nil)
        }

        notificationObservers = [willResign, didEnterBg, didBecomeActive]
    }

    private func handleEnteringBackground() {
        guard backgroundPlayEnabled else { return }

        try? AVAudioSession.sharedInstance().setActive(true)
        webView.evaluateJavaScript("window.__miniMarkBackground && window.__miniMarkBackground();", completionHandler: nil)

        if bgTask == .invalid {
            bgTask = UIApplication.shared.beginBackgroundTask(withName: "MiniBrowserAudioResume") { [weak self] in
                self?.endBackgroundTask()
            }
        }

        // Backup native resume triggers in case iOS WebKit pauses the video element on lock
        let resumeJS = """
        (() => {
          if (typeof window.__miniResumeUntil === 'number' && Date.now() < window.__miniResumeUntil) {
            document.querySelectorAll('video, audio').forEach((m) => {
              if (m.paused && !m.ended) {
                const p = m.play();
                if (p && typeof p.catch === 'function') p.catch(() => {});
              }
            });
          }
        })();
        """

        for delay in [0.3, 0.8, 1.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self, self.backgroundPlayEnabled else { return }
                self.webView.evaluateJavaScript(resumeJS, completionHandler: nil)
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        if bgTask != .invalid {
            UIApplication.shared.endBackgroundTask(bgTask)
            bgTask = .invalid
        }
    }

    private func applyContentRulesAndScripts(reload: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        controller.removeAllUserScripts()

        if adBlockEnabled {
            if let ruleList = ruleList {
                controller.add(ruleList)
            }
            controller.addUserScript(BrowserScripts.makeAdSkipScript())
        }

        if backgroundPlayEnabled {
            controller.addUserScript(BrowserScripts.makeBackgroundPlayScript())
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
