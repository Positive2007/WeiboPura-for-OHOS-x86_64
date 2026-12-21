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

  private async captureLoginCookie(): Promise<void> {
    if (this.checking) {
      return;
    }
    this.checking = true;
    try {
      const mobileCookie: string = await webview.WebCookieManager.fetchCookie(COOKIE_URL, false);
      if (!mobileCookie.includes('SUB=')) {
        this.statusText = '尚未检测到登录态，请完成登录后重试';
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
      this.getUIContext().getPromptAction().showToast({ message: '微博登录成功' });
      this.getUIContext().getRouter().back();
    } catch (error) {
      this.statusText = '读取登录态失败，请稍后重试';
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
      // x86 ArkWeb lays weibo's passport page out with a fixed desktop canvas.
      // On a full-screen 1643vp window the QR <img> lands at x~1937 (off-screen)
      // and the captcha controls shift out of reach. Constraining the WebView
      // to a narrow width restores the same two-column layout that worked at
      // v0.10's small window, so QR code and captcha render correctly.
      Stack() {
        Web({ src: this.webSrc, controller: this.controller, incognitoMode: false })
          .layoutWeight(1)
          .width('100%')
          .constraintSize({ maxWidth: 680 })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .onControllerAttached(() => {
          // Use the SAME mobile UA as the upstream client. With the desktop UA
          // passport keeps the session on weibo.com and never cross-domain
          // sets the m.weibo.cn SUB, so onPageEnd could not detect login and
          // the user had to tap "done" manually (x86 bug). Mobile UA restores
          // the automatic login-completion flow.
          this.controller.setCustomUserAgent(
            'Mozilla/5.0 (Linux; HarmonyOS) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36 WeiboPura/1.0');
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
      .layoutWeight(1)
      .alignContent(Alignment.Center)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.bg(this.isDark))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
