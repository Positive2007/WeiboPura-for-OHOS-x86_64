import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { ImmBlur, ImmMaterial, Radius, Spacing, Theme, fs, isDarkMode } from '../common/Theme';
import { WeiboAuthManager } from '../service/WeiboAuthManager';
import { WeiboAlcRenewManager } from '../service/WeiboAlcRenewManager';

const LOGIN_URL: string = 'https://passport.weibo.com/';
// Feed requests target m.weibo.cn. Reading cookies for that exact URL keeps
// host-only mobile cookies in addition to the shared .weibo.com login cookie.
const COOKIE_URL: string = 'https://m.weibo.cn/';

/** Visible first-party Web login. The app only reads the resulting session cookie after a successful login. */
@Entry
@Component
struct WeiboLogin {
  private controller: webview.WebviewController = new webview.WebviewController();
  @State isDark: boolean = isDarkMode();
  @State checking: boolean = false;
  // Poll for the login cookie instead of relying solely on onPageEnd. With the
  // desktop UA, passport sets the cross-domain m.weibo.cn SUB asynchronously
  // AFTER the visible login finishes; if no navigation follows, onPageEnd never
  // fires again and detection stalls for tens of seconds. A short silent poll
  // catches the SUB as soon as it appears (~1-2s) with no manual "done" tap.
  private pollTimer: number = -1;
  @State statusText: string = '请在下方页面登录微博';
  // The login URL is loaded directly; onControllerAttached clears the stale
  // WebView session and force-reloads, so passport shows a real login form
  // instead of auto-SSO'ing with the residual cookie (which used to grab the
  // OLD cookie on onPageEnd and leave the x86 desktop SUB broken).
  @State webSrc: string = LOGIN_URL;
  @StorageLink('fontScale') fontScale: number = 1.0;

  async aboutToAppear(): Promise<void> {
    try {
      webview.WebCookieManager.setLazyInitializeWebEngine(true);
    } catch (error) {
    }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await WeiboAuthManager.getInstance().init(context);
    await WeiboAlcRenewManager.getInstance().init(context);
    // Keep polling while this page is visible so login completion is detected
    // promptly even when passport does not navigate after setting the cookie.
    if (this.pollTimer < 0) {
      this.pollTimer = setInterval(() => {
        this.captureLoginCookie(true);
      }, 1500);
    }
  }

  aboutToDisappear(): void {
    if (this.pollTimer >= 0) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
  }

  /** One-shot clear of both the WebView session jar and the app-saved login
   *  state. The user can then perform a genuinely fresh login, which lets
   *  weibo.com and m.weibo.cn each issue their own SUB (needed by the desktop
   *  ajax endpoints). Mirrors the mobile client's "clear login state" action. */
  private async clearLoginState(): Promise<void> {
    try {
      webview.WebCookieManager.clearAllCookiesSync(false);
      this.controller.clearHistory();
    } catch (error) {
      // Cookie jar may not be initialised yet; still clear the app-side state.
    }
    const auth: WeiboAuthManager = WeiboAuthManager.getInstance();
    await auth.setCookie('');
    await auth.setDesktopCookie('');
    await auth.setTargetUserId('');
    AppStorage.setOrCreate<number>('weiboAuthTick', (AppStorage.get<number>('weiboAuthTick') ?? 0) + 1);
    this.statusText = '已清除登录状态，请在下方重新登录';
    this.getUIContext().getPromptAction().showToast({ message: '已清除登录状态' });
    // Force a clean reload of the login page with no residual session.
    try {
      this.controller.loadUrl(LOGIN_URL);
    } catch (error) {
    }
  }

  private async captureLoginCookie(silent: boolean = false): Promise<void> {
    if (this.checking) {
      return;
    }
    this.checking = true;
    try {
      const mobileCookie: string = await webview.WebCookieManager.fetchCookie(COOKIE_URL, false);
      if (!mobileCookie.includes('SUB=')) {
        // In silent poll mode stay completely quiet: only surface the hint on
        // an explicit "done" tap, otherwise the status text would keep changing.
        if (!silent) {
          this.statusText = '尚未检测到登录态，请完成登录后重试';
        }
        return;
      }
      // CRITICAL (x86 port): keep the single clean m.weibo.cn cookie exactly as
      // the upstream mobile client does. Merging every domain here lets the
      // passport/sina temporary SUB overwrite the real login SUB, which made
      // every weibo.com/ajax/* call return ok=-100. The upstream client uses
      // this one cookie on BOTH mobile and desktop endpoints successfully.
      const saved: string = mobileCookie;
      await WeiboAuthManager.getInstance().setCookie(saved);

      // Desktop endpoints reuse the same primary cookie (see getDesktopCookie).
      // Clear any stale separated cookie so it can never shadow the good one.
      await WeiboAuthManager.getInstance().setDesktopCookie('');

      AppStorage.setOrCreate<number>('weiboAuthTick', (AppStorage.get<number>('weiboAuthTick') ?? 0) + 1);
      // Do NOT replay SSO immediately after login: the fresh SUB was just
      // minted by the visible login, and the SSO replay would re-collect a
      // domain-merged cookie that overwrites it with a stale ticket. Renewal is
      // handled by Index's periodic maybeRenew() (12-day cycle) instead.
      const renewManager: WeiboAlcRenewManager = WeiboAlcRenewManager.getInstance();
      this.statusText = renewManager.hasAlcTicket(saved)
        ? '登录态已保存（含长期凭证，可自动续期）'
        : '登录态已保存';
      // Stop the poll before leaving so no extra tick can fire a second back().
      if (this.pollTimer >= 0) {
        clearInterval(this.pollTimer);
        this.pollTimer = -1;
      }
      this.getUIContext().getPromptAction().showToast({ message: '微博登录成功' });
      this.getUIContext().getRouter().back();
    } catch (error) {
      if (!silent) {
        this.statusText = '读取登录态失败，请稍后重试';
      }
    } finally {
      this.checking = false;
    }
  }

  build() {
    Column({ space: Spacing.sm }) {
      Row({ space: Spacing.sm }) {
        Button() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(fs(28, this.fontScale))
            .fontColor([$r('sys.color.icon_primary')])
        }
        .width(44)
        .height(44)
        .backgroundColor(Color.Transparent)
        .borderRadius(Radius.full)
        .onClick(() => { this.getUIContext().getRouter().back(); })
        Column({ space: 2 }) {
          Text($r('app.string.weibo_login_title'))
            .fontSize(fs(18, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.textPrimary(this.isDark))
          Text(this.statusText)
            .fontSize(fs(12, this.fontScale))
            .fontColor(Theme.textSecondary(this.isDark))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Button('清除登录状态')
          .height(36)
          .fontSize(fs(12, this.fontScale))
          .fontColor(Theme.textSecondary(this.isDark))
          .backgroundColor(Color.Transparent)
          .border({ width: 0.5, color: Theme.manualGlassBorder() })
          .borderRadius(Radius.full)
          .onClick(() => { this.clearLoginState(); })
        Button($r('app.string.weibo_login_done'))
          .height(36)
          .fontSize(fs(13, this.fontScale))
          .backgroundColor(Theme.manualGlass(this.isDark, true))
          .fontColor(Color.White)
          .border({ width: 0.5, color: Theme.manualGlassBorder() })
          .shadow(Theme.glassShadowStyle())
          .backgroundEffect(ImmBlur.accent())
          .borderRadius(Radius.full)
          .onClick(() => { this.captureLoginCookie(); })
      }
      .width('100%')
      .padding({ left: Spacing.lg, right: Spacing.lg, top: 44 })
      Web({ src: this.webSrc, controller: this.controller, incognitoMode: false })
        .layoutWeight(1)
        .width('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .onControllerAttached(() => {
          // v0.21 experiment: restore the v0.10 desktop UA. v0.11 switched this
          // to a mobile UA to fix auto-login (passport then cross-domain sets
          // the m.weibo.cn SUB), but that made passport render the phone-narrow
          // layout: first-page QR disappeared and the click captcha became
          // untappable. Desktop UA restores the full two-column layout (QR on
          // the left, form on the right). Auto-login may regress to requiring
          // the manual "done" tap - that is acceptable if QR + captcha work.
          this.controller.setCustomUserAgent(
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36');
          // Clear the residual WebView session and force a fresh load, so
          // passport shows a real login form instead of auto-SSO'ing with the
          // stale cookie captured on a previous (broken) login.
          try {
            webview.WebCookieManager.clearAllCookiesSync(false);
            this.controller.loadUrl(LOGIN_URL);
          } catch (error) {
          }
        })
        .onPageEnd(() => { this.captureLoginCookie(); })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.bg(this.isDark))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
