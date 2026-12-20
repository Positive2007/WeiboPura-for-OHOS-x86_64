/*
 * AlcRenewWeb - hidden WebView that silently replays the Weibo SSO chain to
 * mint a fresh SUB from the long-lived ALC/ALF cookies. Ported behaviour from
 * the "View" client's AlcRenewWeb component, reimplemented in ArkTS.
 *
 * Two legs:
 *   1) desktop UA -> login.sina.com.cn/sso/login.php (ALC/ALF exchange)
 *   2) mobile UA  -> m.weibo.cn (host-only mobile cookies refresh)
 * Then cookies are collected from the WebView jar and merged back.
 *
 * GPLv3 - part of the WeiboPura x86 port.
 */

import { webview } from '@kit.ArkWeb';
import { WeiboAlcRenewManager, ALC_RENEW_TRIGGER_KEY } from '../service/WeiboAlcRenewManager';

const LEG_TIMEOUT_MS: number = 12000;

/**
 * Invisible Web component. Mounted once in Index; idle until
 * ALC_RENEW_TRIGGER_KEY changes in AppStorage.
 */
@Component
export struct AlcRenewWeb {
  private controller: webview.WebviewController = new webview.WebviewController();
  private manager: WeiboAlcRenewManager = WeiboAlcRenewManager.getInstance();
  private leg: number = 0;
  private running: boolean = false;
  private legTimer: number = -1;

  @StorageLink(ALC_RENEW_TRIGGER_KEY) @Watch('onTrigger') renewTrigger: number = 0;

  aboutToAppear(): void {
    try {
      webview.WebCookieManager.setLazyInitializeWebEngine(true);
    } catch (error) {
      // Engine may already be initialized by the login page.
    }
  }

  aboutToDisappear(): void {
    this.clearLegTimer();
  }

  private clearLegTimer(): void {
    if (this.legTimer >= 0) {
      clearTimeout(this.legTimer);
      this.legTimer = -1;
    }
  }

  onTrigger(): void {
    if (this.renewTrigger <= 0 || this.running) {
      return;
    }
    this.start();
  }

  private start(): void {
    this.running = true;
    this.leg = 1;
    try {
      this.controller.setCustomUserAgent(this.manager.getDesktopUserAgent());
      this.controller.loadUrl(this.manager.buildFirstLegUrl());
    } catch (error) {
      this.finishPass();
      return;
    }
    // Bound the first leg so a stalled SSO page cannot hang the component.
    this.clearLegTimer();
    this.legTimer = setTimeout((): void => {
      if (this.running && this.leg === 1) {
        this.startMobileLeg();
      }
    }, LEG_TIMEOUT_MS);
  }

  private startMobileLeg(): void {
    if (!this.running) {
      return;
    }
    this.leg = 2;
    try {
      this.controller.setCustomUserAgent(this.manager.getMobileUserAgent());
      this.controller.loadUrl(this.manager.getMobileLegUrl());
    } catch (error) {
      this.finishPass();
      return;
    }
    this.clearLegTimer();
    this.legTimer = setTimeout((): void => {
      if (this.running && this.leg === 2) {
        this.finishPass();
      }
    }, LEG_TIMEOUT_MS);
  }

  private finishPass(): void {
    this.clearLegTimer();
    if (!this.running) {
      return;
    }
    this.running = false;
    this.leg = 0;
    let collected: string = '';
    try {
      collected = this.manager.collectFromWebview();
    } catch (error) {
      // Cookie collection is best-effort; a failure simply means "no refresh".
    }
    this.manager.finish(collected);
  }

  build() {
    Web({ src: 'about:blank', controller: this.controller, incognitoMode: false })
      .width(1)
      .height(1)
      .opacity(0.01)
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .onControllerAttached(() => {
        // UA is set per leg in start()/startMobileLeg().
      })
      .onPageEnd(() => {
        if (!this.running) {
          return;
        }
        if (this.leg === 1) {
          // Desktop SSO leg finished; switch to the mobile leg to refresh
          // host-only m.weibo.cn cookies.
          this.startMobileLeg();
        } else if (this.leg === 2) {
          this.finishPass();
        }
      })
      // No onError on API23 WebAttribute: the LEG_TIMEOUT_MS timers above
      // advance the state machine when a page cannot load (e.g. no network).
  }
}
