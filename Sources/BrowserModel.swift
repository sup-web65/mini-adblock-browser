import AVFoundation
import Combine
import Foundation
import UIKit
import WebKit

final class BrowserModel: NSObject, ObservableObject {
    @Published var urlText: String = ""
    @Published var showingHome: Bool = true
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var progress: Double = 0
    @Published var bookmarks: [BookmarkItem] = []
    @Published var showingHomeSettings: Bool = false
    @Published var customHomeURL: String {
        didSet {
            UserDefaults.standard.set(customHomeURL, forKey: Self.customHomeURLKey)
        }
    }
    @Published var adBlockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(adBlockEnabled, forKey: "adBlockEnabled")
            applyContentRulesAndScripts(reload: !showingHome)
        }
    }
    @Published var backgroundPlayEnabled: Bool {
        didSet {
            UserDefaults.standard.set(backgroundPlayEnabled, forKey: "backgroundPlayEnabled")
            configureAudioSession()
            applyContentRulesAndScripts(reload: !showingHome)
        }
    }
    @Published var desktopModeEnabled: Bool {
        didSet {
            UserDefaults.standard.set(desktopModeEnabled, forKey: "desktopModeEnabled")
            applyUserAgent(reload: !showingHome)
        }
    }

    let webView: WKWebView
    private var ruleList: WKContentRuleList?
    private var observations: [NSKeyValueObservation] = []
    private var notificationObservers: [NSObjectProtocol] = []
    private var bgTask: UIBackgroundTaskIdentifier = .invalid

    private static let bookmarksStorageKey = "savedBookmarksV1"
    private static let customHomeURLKey = "customHomeURLV1"
    private static let desktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    private static let defaultBookmarks: [BookmarkItem] = [
        BookmarkItem(title: "YouTube", url: "https://m.youtube.com"),
        BookmarkItem(title: "Google", url: "https://www.google.com"),
        BookmarkItem(title: "Wikipedia", url: "https://www.wikipedia.org")
    ]

    override init() {
        let savedAdBlock = UserDefaults.standard.object(forKey: "adBlockEnabled") as? Bool ?? true
        let savedBgPlay = UserDefaults.standard.object(forKey: "backgroundPlayEnabled") as? Bool ?? true
        let savedDesktop = UserDefaults.standard.object(forKey: "desktopModeEnabled") as? Bool ?? false
        let savedHome = UserDefaults.standard.string(forKey: Self.customHomeURLKey) ?? ""
        self.adBlockEnabled = savedAdBlock
        self.backgroundPlayEnabled = savedBgPlay
        self.desktopModeEnabled = savedDesktop
        self.customHomeURL = savedHome

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        self.bookmarks = Self.loadBookmarks()
        configureAudioSession()
        applyUserAgent(reload: false)
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        setupObservers()
        setupLifecycleObservers()

        AdBlockRules.compile { [weak self] list in
            guard let self = self else { return }
            self.ruleList = list
            self.applyContentRulesAndScripts(reload: false)
            if !self.customHomeURL.isEmpty {
                self.openURLString(self.customHomeURL)
            }
        }
    }

    deinit {
        notificationObservers.forEach { NotificationCenter.default.removeObserver($0) }
        endBackgroundTask()
    }

    // MARK: - Home URL

    func setCustomHomeURL(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            customHomeURL = ""
            showDefaultHome()
        } else {
            let normalized = Self.normalizedURLString(trimmed)
            customHomeURL = normalized
        }
    }

    func showDefaultHome() {
        showingHome = true
        urlText = ""
    }

    // MARK: - Bookmarks

    private static func loadBookmarks() -> [BookmarkItem] {
        guard let data = UserDefaults.standard.data(forKey: bookmarksStorageKey),
              let decoded = try? JSONDecoder().decode([BookmarkItem].self, from: data) else {
            return defaultBookmarks
        }
        return decoded
    }

    private func saveBookmarks() {
        if let encoded = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(encoded, forKey: Self.bookmarksStorageKey)
        }
    }

    private static func normalizedURLString(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), url.scheme != nil {
            return trimmed
        }
        return "https://\(trimmed)"
    }

    func addBookmark(title: String, url: String) {
        let normalized = Self.normalizedURLString(url)
        bookmarks.append(BookmarkItem(title: title, url: normalized))
        saveBookmarks()
    }

    func updateBookmark(id: UUID, title: String, url: String) {
        guard let index = bookmarks.firstIndex(where: { $0.id == id }) else { return }
        bookmarks[index].title = title
        bookmarks[index].url = Self.normalizedURLString(url)
        saveBookmarks()
    }

    func deleteBookmark(id: UUID) {
        bookmarks.removeAll { $0.id == id }
        saveBookmarks()
    }

    // MARK: - Audio & WebView

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            if backgroundPlayEnabled {
                try session.setCategory(.playback, mode: .default, options: [])
                try session.setActive(true)
            } else {
                try session.setCategory(.ambient, mode: .default, options: [])
            }
        } catch {
            print("Failed to configure AVAudioSession: \(error.localizedDescription)")
        }
    }

    private func applyUserAgent(reload: Bool) {
        webView.customUserAgent = desktopModeEnabled ? Self.desktopUserAgent : nil
        if reload {
            webView.reload()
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
                    guard let self = self, !self.showingHome else { return }
                    if let absolute = view.url?.absoluteString {
                        self.urlText = absolute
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

        let didBecomeActive = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.endBackgroundTask()
            self?.configureAudioSession()
            self?.webView.evaluateJavaScript("window.__miniClearBackground && window.__miniClearBackground();", completionHandler: nil)
        }

        let interruption = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self, self.backgroundPlayEnabled,
                  let info = notification.userInfo,
                  let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }

            if type == .ended {
                try? AVAudioSession.sharedInstance().setActive(true)
            }
        }

        notificationObservers = [willResign, didBecomeActive, interruption]
    }

    private func handleEnteringBackground() {
        guard backgroundPlayEnabled else { return }

        webView.evaluateJavaScript("window.__miniMarkBackground && window.__miniMarkBackground();", completionHandler: nil)

        if bgTask == .invalid {
            bgTask = UIApplication.shared.beginBackgroundTask(withName: "MiniBrowserAudioResume") { [weak self] in
                self?.endBackgroundTask()
            }
        }

        let resumeJS = """
        (() => {
          if (typeof window.__miniResumeUntil === 'number' && Date.now() < window.__miniResumeUntil) {
            document.querySelectorAll('video, audio').forEach((m) => {
              if (window.__miniMutedByAdSkip && !window.__miniAdShowingNow) {
                m.muted = false;
                window.__miniMutedByAdSkip = false;
              }
              if (m.paused && !m.ended) {
                const p = m.play();
                if (p && typeof p.catch === 'function') p.catch(() => {});
              }
            });
          }
        })();
        """

        for delay in [0.25, 0.7] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self, self.backgroundPlayEnabled else { return }
                try? AVAudioSession.sharedInstance().setActive(true)
                self.webView.evaluateJavaScript(resumeJS, completionHandler: nil)
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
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

        controller.addUserScript(BrowserScripts.makeYouTubeAutoUnmuteScript())

        if reload {
            webView.reload()
        }
    }

    // MARK: - Navigation

    func loadInput() {
        openURLString(urlText)
    }

    func openURLString(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let targetURL: URL
        if let direct = URL(string: trimmed), direct.scheme != nil {
            targetURL = direct
        } else if trimmed.contains(".") && !trimmed.contains(" "),
                  let httpsURL = URL(string: "https://\(trimmed)") {
            targetURL = httpsURL
        } else {
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            targetURL = URL(string: "https://www.google.com/search?q=\(encoded)")!
        }

        showingHome = false
        urlText = targetURL.absoluteString
        webView.load(URLRequest(url: targetURL))
    }

    func loadHome() {
        if !customHomeURL.isEmpty {
            openURLString(customHomeURL)
        } else {
            showDefaultHome()
        }
    }

    func goBack() {
        if showingHome { return }
        if webView.canGoBack {
            webView.goBack()
        } else {
            showDefaultHome()
        }
    }

    func goForward() {
        if showingHome {
            if webView.url != nil {
                showingHome = false
                urlText = webView.url?.absoluteString ?? ""
            }
            return
        }
        if webView.canGoForward {
            webView.goForward()
        }
    }

    func reloadOrStop() {
        if showingHome { return }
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
