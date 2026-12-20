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
      // Collect cookies from every Weibo domain so the long-lived ALF/ALC
      // tickets (which live on .weibo.com / login.sina.com.cn) are kept too.
      const renewManager: WeiboAlcRenewManager = WeiboAlcRenewManager.getInstance();
      const allCookies: string = renewManager.collectFromWebview();
      const saved: string = allCookies.includes('SUB=') ? allCookies : mobileCookie;
      await WeiboAuthManager.getInstance().setCookie(saved);
      AppStorage.setOrCreate<number>('weiboAuthTick', (AppStorage.get<number>('weiboAuthTick') ?? 0) + 1);
      // Replay SSO once right after login to mint a fresh SUB from ALC/ALF.
      renewManager.trigger();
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
      Web({ src: LOGIN_URL, controller: this.controller, incognitoMode: false })
        .layoutWeight(1)
        .width('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .onControllerAttached(() => {
          // Standard desktop UA so passport.weibo.com issues the long-lived
          // ALF/ALC tickets on .weibo.com (a spoofed UA may withhold them).
          this.controller.setCustomUserAgent(
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36');
        })
        .onPageEnd(() => { this.captureLoginCookie(); })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.bg(this.isDark))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
