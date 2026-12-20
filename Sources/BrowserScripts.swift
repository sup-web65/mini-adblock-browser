import WebKit

enum BrowserScripts {
    /// Prevents websites (such as YouTube mobile web) from detecting that the
    /// screen is locked or the app moved to the background, and automatically
    /// resumes playback if iOS WebKit sends an unexpected pause during lock.
    static let backgroundPlaySource: String = """
    (() => {
      if (window.__miniBgPlayInstalled) return;
      window.__miniBgPlayInstalled = true;

      try {
        Object.defineProperty(document, 'hidden', { get: () => false, configurable: true });
        Object.defineProperty(document, 'webkitHidden', { get: () => false, configurable: true });
        Object.defineProperty(document, 'visibilityState', { get: () => 'visible', configurable: true });
        Object.defineProperty(document, 'webkitVisibilityState', { get: () => 'visible', configurable: true });
      } catch (e) {}

      const blockedEvents = ['visibilitychange', 'webkitvisibilitychange', 'pagehide'];
      for (const evt of blockedEvents) {
        document.addEventListener(evt, (e) => {
          e.stopImmediatePropagation();
        }, true);
        window.addEventListener(evt, (e) => {
          e.stopImmediatePropagation();
        }, true);
      }

      document.onvisibilitychange = null;

      let lastUserTapAt = 0;
      const markUserInteraction = () => {
        lastUserTapAt = Date.now();
      };
      for (const evt of ['touchstart', 'pointerdown', 'click', 'keydown']) {
        document.addEventListener(evt, markUserInteraction, true);
      }

      const bgMediaSet = new Set();
      window.__miniResumeUntil = 0;

      function resumeMarkedMedia() {
        if (Date.now() > window.__miniResumeUntil) return;
        bgMediaSet.forEach((media) => {
          if (media && media.isConnected && media.paused && !media.ended) {
            try {
              const p = media.play();
              if (p && typeof p.catch === 'function') p.catch(() => {});
            } catch (e) {}
          }
        });
      }

      window.__miniMarkBackground = () => {
        const mediaNodes = document.querySelectorAll('video, audio');
        let hasPlaying = false;
        mediaNodes.forEach((media) => {
          if (!media.paused && !media.ended) {
            bgMediaSet.add(media);
            hasPlaying = true;
          }
        });
        if (!hasPlaying && bgMediaSet.size === 0) return;

        // Only auto-resume during the short transition window when locking screen
        window.__miniResumeUntil = Date.now() + 5000;
        [150, 400, 800, 1400].forEach((delay) => {
          setTimeout(resumeMarkedMedia, delay);
        });
      };

      window.__miniClearBackground = () => {
        window.__miniResumeUntil = 0;
        bgMediaSet.clear();
      };

      document.addEventListener('pause', (e) => {
        const target = e.target;
        if (!target || (target.tagName !== 'VIDEO' && target.tagName !== 'AUDIO')) return;
        const userJustTapped = (Date.now() - lastUserTapAt) < 1200;
        if (!userJustTapped && bgMediaSet.has(target) && Date.now() < window.__miniResumeUntil) {
          setTimeout(resumeMarkedMedia, 80);
        }
      }, true);
    })();
    """

    /// Automatically clicks Skip Ad buttons, dismisses overlay ads, and
    /// fast-forwards unskippable video ads when an ad player state is detected.
    static let adSkipSource: String = """
    (() => {
      if (window.__miniAdSkipInstalled) return;
      window.__miniAdSkipInstalled = true;

      const skipSelectors = [
        '.ytp-ad-skip-button',
        '.ytp-ad-skip-button-modern',
        '.ytp-skip-ad-button',
        'button.ytp-ad-skip-button-container',
        '.videoAdUiSkipButton',
        '[aria-label*="Skip Ad"]',
        '[aria-label*="Skip ad"]',
        '[aria-label*="ข้ามโฆษณา"]'
      ];

      const closeSelectors = [
        '.ytp-ad-overlay-close-button',
        '.ytp-ad-preview-container'
      ];

      let wasAdPlaying = false;
      let savedMuted = false;

      function tryClick(selectors) {
        for (const sel of selectors) {
          const nodes = document.querySelectorAll(sel);
          for (const el of nodes) {
            if (el && el.offsetParent !== null && typeof el.click === 'function') {
              try { el.click(); } catch (e) {}
            }
          }
        }
      }

      function handleVideoAds() {
        tryClick(skipSelectors);
        tryClick(closeSelectors);

        const player = document.querySelector('#movie_player, .html5-video-player');
        const adShowing = player && (
          player.classList.contains('ad-showing') ||
          player.classList.contains('ad-interrupting')
        );

        const video = document.querySelector('video');
        if (!video) return;

        if (adShowing) {
          if (!wasAdPlaying) {
            savedMuted = video.muted;
            wasAdPlaying = true;
          }
          video.muted = true;
          video.playbackRate = 16;
          if (isFinite(video.duration) && video.duration > 0 && video.currentTime < video.duration - 0.1) {
            try { video.currentTime = video.duration - 0.05; } catch (e) {}
          }
        } else if (wasAdPlaying) {
          wasAdPlaying = false;
          video.muted = savedMuted;
          if (video.playbackRate > 4) {
            video.playbackRate = 1;
          }
        }
      }

      const observer = new MutationObserver(() => handleVideoAds());
      const startObserver = () => {
        if (document.documentElement) {
          observer.observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['class'] });
        }
      };

      if (document.documentElement) {
        startObserver();
      } else {
        document.addEventListener('DOMContentLoaded', startObserver, { once: true });
      }

      setInterval(handleVideoAds, 300);
    })();
    """

    static func makeBackgroundPlayScript() -> WKUserScript {
        WKUserScript(
            source: backgroundPlaySource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
    }

    static func makeAdSkipScript() -> WKUserScript {
        WKUserScript(
            source: adSkipSource,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
    }
}
