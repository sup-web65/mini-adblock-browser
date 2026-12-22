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
          if (!media || !media.isConnected || media.ended) return;
          // Ensure our own ad-skipper didn't leave the media muted
          if (window.__miniMutedByAdSkip && !window.__miniAdShowingNow) {
            media.muted = false;
            window.__miniMutedByAdSkip = false;
          }
          if (media.paused) {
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

        window.__miniResumeUntil = Date.now() + 5000;
        [200, 500, 1000].forEach((delay) => {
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
    /// fast-forwards unskippable video ads without leaving the video muted.
    static let adSkipSource: String = """
    (() => {
      if (window.__miniAdSkipInstalled) return;
      window.__miniAdSkipInstalled = true;

      window.__miniMutedByAdSkip = false;
      window.__miniAdShowingNow = false;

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

      let savedPlaybackRate = 1;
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
        const adShowing = Boolean(
          player && (
            player.classList.contains('ad-showing') ||
            player.classList.contains('ad-interrupting')
          )
        );
        window.__miniAdShowingNow = adShowing;

        const video = document.querySelector('video');
        if (!video) return;

        if (adShowing) {
          if (!window.__miniMutedByAdSkip) {
            savedMuted = video.muted;
            savedPlaybackRate = video.playbackRate > 0 && video.playbackRate <= 4 ? video.playbackRate : 1;
            window.__miniMutedByAdSkip = true;
          }
          video.muted = true;
          video.playbackRate = 16;
          if (isFinite(video.duration) && video.duration > 0 && video.currentTime < video.duration - 0.1) {
            try { video.currentTime = video.duration - 0.05; } catch (e) {}
          }
        } else if (window.__miniMutedByAdSkip) {
          window.__miniMutedByAdSkip = false;
          video.muted = savedMuted;
          if (video.volume === 0) {
            video.volume = 1;
          }
          video.playbackRate = savedPlaybackRate || 1;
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

    /// Automatically unmutes YouTube videos once per clip/playback start
    /// (unless an ad is currently being skipped).
    static let youtubeAutoUnmuteSource: String = """
    (() => {
      if (window.__miniAutoUnmuteInstalled) return;
      if (!/(^|\\.)youtube\\.com$/i.test(location.hostname)) return;
      window.__miniAutoUnmuteInstalled = true;

      const unmuteSelectors = [
        '.ytp-unmute',
        '.ytp-mute-button[aria-label*="Unmute"]',
        '.ytp-mute-button[aria-label*="unmute"]',
        '.ytp-mute-button[aria-label*="เปิดเสียง"]',
        'button.ytm-mute-button[aria-label*="Unmute"]',
        'button.ytm-mute-button[aria-label*="เปิดเสียง"]',
        '[aria-label*="Tap to unmute"]',
        '[aria-label*="แตะเพื่อเปิดเสียง"]'
      ];

      let lastHandledKey = '';

      function clickUnmuteButton() {
        for (const sel of unmuteSelectors) {
          const nodes = document.querySelectorAll(sel);
          for (const el of nodes) {
            if (el && el.offsetParent !== null && typeof el.click === 'function') {
              try { el.click(); return true; } catch (e) {}
            }
          }
        }
        return false;
      }

      function checkAutoUnmute() {
        if (window.__miniAdShowingNow || window.__miniMutedByAdSkip) return;

        const video = document.querySelector('video');
        if (!video) return;

        const key = location.href + '|' + (video.currentSrc || video.src || '');
        if (!key || key === lastHandledKey) return;

        if (video.muted || video.volume === 0) {
          clickUnmuteButton();
          try {
            video.muted = false;
            if (video.volume === 0) video.volume = 1;
          } catch (e) {}
          lastHandledKey = key;
        } else if (!video.paused) {
          lastHandledKey = key;
        }
      }

      for (const evt of ['play', 'playing', 'loadeddata']) {
        document.addEventListener(evt, checkAutoUnmute, true);
      }

      setInterval(checkAutoUnmute, 500);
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

    static func makeYouTubeAutoUnmuteScript() -> WKUserScript {
        WKUserScript(
            source: youtubeAutoUnmuteSource,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
    }
}
