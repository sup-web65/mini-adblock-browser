import Foundation
import WebKit

enum AdBlockRules {
    static let ruleListIdentifier = "mini-browser-adblock-rules-v2"

    /// Default ad & tracker blocking rules in WebKit Content Blocker JSON format.
    /// You can add more domains or CSS selectors here anytime.
    static let defaultRulesJSON: String = """
    [
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?doubleclick\\\\.net/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?googlesyndication\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?googleadservices\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?adservice\\\\.google\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?googletagmanager\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?google-analytics\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://imasdk\\\\.googleapis\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?youtube\\\\.com/(api/stats/ads|pagead/|ptracking).*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?adnxs\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?taboola\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?outbrain\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?criteo\\\\.(com|net)/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?pubmatic\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?rubiconproject\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?openx\\\\.net/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?scorecardresearch\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?popads\\\\.net/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?exoclick\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?juicyads\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?mgid\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?propellerads\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?adsterra\\\\.com/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*://([^/]+\\\\.)?connect\\\\.facebook\\\\.net/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*" },
        "action": {
          "type": "css-display-none",
          "selector": "ins.adsbygoogle, .adsbygoogle, [id^='div-gpt-ad'], [id^='google_ads_'], .ad-banner, .ads-container, .taboola-widget, .outbrain-widget, .ytp-ad-overlay-container, .ytp-ad-text-overlay, ytm-promoted-sparkles-web-renderer, ytm-promoted-video-renderer, ytm-companion-ad-renderer, ytd-ad-slot-renderer, ytd-promoted-sparkles-web-renderer, ytd-display-ad-renderer, ad-slot-renderer"
        }
      }
    ]
    """

    static func compile(completion: @escaping (WKContentRuleList?) -> Void) {
        let store = WKContentRuleListStore.default()
        store?.compileContentRuleList(
            forIdentifier: ruleListIdentifier,
            encodedContentRuleList: defaultRulesJSON
        ) { ruleList, error in
            if let error = error {
                print("Failed to compile adblock rules: \(error.localizedDescription)")
            }
            DispatchQueue.main.async {
                completion(ruleList)
            }
        }
    }
}
