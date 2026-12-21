import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { curves, LengthMetrics, SymbolGlyphModifier } from '@kit.ArkUI';
// x86 移植：UIDesignKit 在开鸿 OpenHarmony 不可用，改用标准 Navigation / Tabs。
import { CacheManager } from '../cache/CacheManager';
import { ImmBlur, ImmMaterial, MaterialManager, Radius, Spacing, Theme, fs, initDarkMode, isDarkMode } from '../common/Theme';
import { UsageHabitsManager } from '../service/UsageHabitsManager';
import { WeiboAuthManager } from '../service/WeiboAuthManager';
import { WeiboAlcRenewManager } from '../service/WeiboAlcRenewManager';
import { AlcRenewWeb } from '../components/AlcRenewWeb';
import { WeiboNotifications } from '../components/WeiboNotifications';
import { AppSettingsStore, DEFAULT_HOME_TAB_MATERIAL_LEVEL } from '../service/AppSettingsStore';
import { WeiboService } from '../service/WeiboService';
import { WeiboPost, WeiboUser } from '../model/WeiboModel';
import { WeiboHomeTab, WeiboTimelineMode } from './WeiboHomeTab';
import { WeiboPostDetailBuilder, WeiboPostDetailRouteParam } from './WeiboPostDetail';
import { WeiboUserProfileBuilder, WeiboUserProfileRouteParam } from './WeiboUserProfile';
import { WeiboHotSearch } from './WeiboHotSearch';
import { WeiboSearch } from './WeiboSearch';
import { WeiboVisitorBootstrap } from '../components/WeiboVisitorBootstrap';
import {
  syncWeiboSplitNavigation,
  WEIBO_BREAKPOINT_KEY,
  WEIBO_CONTENT_DESTINATION_OPEN_KEY,
  WeiboResponsiveLayout
} from '../common/WeiboNavigationLayout';

const PRIVACY_KEY: string = 'weibopura_privacy_agreed_v1';
const LOGIN_PROMPT_KEY: string = 'weibopura_login_prompt_shown_v1';
const HDS_TAB_BAR_HEIGHT: number = 56;
const HOME_TAB_DOUBLE_TAP_WINDOW_MS: number = 360;

/** Mirrors TiebaPura's five-slot root navigation; every slot is backed by Weibo data. */
enum WeiboTab {
  Home = 0,
  Discover = 1,
  Search = 2,
  Messages = 3,
  Mine = 4,
}

type TabAnimationDirection = 'left' | 'right';

@Entry
@Component
struct Index {
  @State selectedTab: number = WeiboTab.Home;
  @State page1Enter: number = 0;
  @State page1Exit: number = 0;
  @State page2Enter: number = 0;
  @State page2Exit: number = 0;
  @State page3Enter: number = 0;
  @State page3Exit: number = 0;
  @State @Watch('onMessagesEnter') page4Enter: number = 0;
  @State @Watch('onMessagesExit') page4Exit: number = 0;
  @State @Watch('onMineEnter') page5Enter: number = 0;
  @State @Watch('onMineExit') page5Exit: number = 0;
  @State messagesTranslateX: number = 0;
  @State messagesOpacity: number = 1;
  @State messagesAnimating: boolean = false;
  @State mineTranslateX: number = 0;
  @State mineOpacity: number = 1;
  @State mineAnimating: boolean = false;
  @State homeMode: WeiboTimelineMode = WeiboTimelineMode.Recommend;
  /** Phone client's Messages tab: 0 = chronological following feed, 1 = message entries. */
  @State messagesSection: number = 0;
  @State messagesDynamicRefreshTick: number = 0;
  @StorageLink('weiboChatOpen') chatOpenGlobal: boolean = false;
  /** Search entry provenance: hot-topic jumps keep the query, normal tab taps reset it. */
  @State searchFromHot: boolean = false;
  @State searchOriginTab: number = WeiboTab.Discover;
  @State privacyReady: boolean = false;
  @State privacyAccepted: boolean = false;
  @State isDark: boolean = isDarkMode();
  @State weiboReady: boolean = false;
  @State cookieConfigured: boolean = false;
  @Provide('weiboNavStack') weiboNavStack: NavPathStack = new NavPathStack();
  /** The source/destination layout follows the live window width, like HarmonyX. */
  @StorageLink(WEIBO_BREAKPOINT_KEY) @Watch('onBreakpointChange')
  breakpoint: string = WeiboResponsiveLayout.BREAKPOINT_SM;
  @StorageLink(WEIBO_CONTENT_DESTINATION_OPEN_KEY) @Watch('onContentDestinationChange')
  contentDestinationOpen: boolean = false;
  @State mainNavigationMode: NavigationMode = NavigationMode.Stack;
  @State accountProfile: WeiboUser | null = null;
  @State accountLoading: boolean = false;
  @StorageLink('fontScale') fontScale: number = 1.0;
  @StorageLink('darkTick') @Watch('onDarkTick') darkTick: number = 0;
  @StorageLink('weiboAuthTick') @Watch('onWeiboAuthTick') weiboAuthTick: number = 0;
  @StorageLink('appAccentColor') @Watch('onAccentChanged') accentColor: string = '#E6162D';
  @StorageLink('appAccentTick') @Watch('onAccentTick') appAccentTick: number = 0;
  @StorageLink('homeTabMaterialLevel') @Watch('onHomeTabMaterialChanged')
  homeTabMaterialLevel: number = DEFAULT_HOME_TAB_MATERIAL_LEVEL;
  @StorageLink('weiboSearchQuery') weiboSearchText: string = '';
  @State searchFocusScale: number = 1;
  @State searchFocusOpacity: number = 0.92;
  @StorageLink('weibo.top_rect_height') topRectHeight: number = 0;
  @StorageLink('weibo.status_bar_height') statusBarHeight: number = 0;
  @StorageLink('weibo.navigation_indicator_height') navigationIndicatorHeight: number = 0;
  private context: common.UIAbilityContext | null = null;
  private hdsTabsController: TabsController = new TabsController();
  /** Changes the keyed home subtree so ArkUI destroys and recreates both feeds. */
  @State homeFeedRebuildVersion: number = 0;
  private lastHomeTabTapAt: number = 0;
  private lastMessagesDynamicTapAt: number = 0;
  private discoverScroller: Scroller = new Scroller();
  private searchScroller: Scroller = new Scroller();
  private messagesScroller: Scroller = new Scroller();
  private mineScroller: Scroller = new Scroller();

  async aboutToAppear(): Promise<void> {
    syncWeiboSplitNavigation(this.weiboNavStack);
    this.updateNavigationMode();
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    MaterialManager.init();
    await AppSettingsStore.getInstance().init(this.context);
    AppStorage.setOrCreate<string>('weiboSearchQuery', '');
    AppStorage.setOrCreate<number>('weiboSearchRequestTick', 0);
    this.configureHdsTabs();
    this.bindBuiltInTabScrollers();
    const systemDark: boolean = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    this.isDark = systemDark;
    initDarkMode(systemDark);
    const cache: CacheManager = CacheManager.getInstance();
    await cache.init(this.context);
    this.privacyAccepted = (await cache.get(PRIVACY_KEY)) === '1';
    this.privacyReady = true;
    if (this.privacyAccepted) {
      await this.initAfterPrivacyConsent();
    }
  }

  private async initAfterPrivacyConsent(): Promise<void> {
    if (this.context === null) {
      return;
    }
    await UsageHabitsManager.getInstance().init(this.context);
    const followSystem: boolean = UsageHabitsManager.getInstance().isFollowSystemDark();
    const systemDark: boolean = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    this.isDark = followSystem ? systemDark : UsageHabitsManager.getInstance().isDarkModeManual();
    initDarkMode(this.isDark);
    await WeiboAuthManager.getInstance().init(this.context);
    await WeiboAlcRenewManager.getInstance().init(this.context);
    AppStorage.setOrCreate<number>('weiboAuthTick', AppStorage.get<number>('weiboAuthTick') ?? 0);
    // Silent ALC/ALF renewal: refresh the short-lived SUB on cold start when due.
    WeiboAlcRenewManager.getInstance().maybeRenew();
    this.refreshWeiboAccount();
    this.weiboReady = true;
    this.maybePromptLoginOnce();
  }

  /**
   * First-run guidance: ask once (after privacy consent) when no account is
   * configured, and jump straight to the login page on confirmation. The flag
   * is persisted so later launches never repeat the prompt.
   */
  private maybePromptLoginOnce(): void {
    if (this.cookieConfigured) {
      return;
    }
    const cache: CacheManager = CacheManager.getInstance();
    cache.get(LOGIN_PROMPT_KEY).then((value: string | undefined): void => {
      if (value === '1') {
        return;
      }
      AlertDialog.show({
        title: '尚未登录微博',
        message: '关注、消息和私信需要登录微博账号。现在前往登录？',
        primaryButton: {
          value: '前往登录',
          action: (): void => {
            cache.put(LOGIN_PROMPT_KEY, '1').catch((): void => {});
            this.getUIContext().getRouter().pushUrl({ url: 'pages/WeiboLogin' }).catch((): void => {});
          }
        },
        secondaryButton: {
          value: '稍后再说',
          action: (): void => {
            cache.put(LOGIN_PROMPT_KEY, '1').catch((): void => {});
          }
        }
      });
    }).catch((): void => {});
  }

  private async acceptPrivacy(): Promise<void> {
    await CacheManager.getInstance().put(PRIVACY_KEY, '1');
    this.privacyAccepted = true;
    await this.initAfterPrivacyConsent();
  }

  private onDarkTick(): void {
    this.isDark = isDarkMode();
  }

  private onAccentChanged(): void {
    this.configureHdsTabs();
  }

  private onAccentTick(): void {
    this.configureHdsTabs();
  }

  private onBreakpointChange(): void {
    this.updateNavigationMode();
  }

  private onContentDestinationChange(): void {
    this.updateNavigationMode();
  }

  /** Keep the root content and its routed destination side by side only when both fit. */
  private updateNavigationMode(): void {
    this.mainNavigationMode = WeiboResponsiveLayout.isWide(this.breakpoint) && this.contentDestinationOpen
      ? NavigationMode.Split : NavigationMode.Stack;
  }

  /** HarmonyX routing order: prepare the root split before adding a child destination. */
  private openContentDestination(): void {
    this.contentDestinationOpen = true;
    AppStorage.setOrCreate<boolean>(WEIBO_CONTENT_DESTINATION_OPEN_KEY, true);
    this.updateNavigationMode();
  }

  private openPostDetail(post: WeiboPost): void {
    WeiboService.getInstance().rememberPost(post);
    WeiboService.getInstance().prefetchComments(post.id);
    const param: WeiboPostDetailRouteParam = { postId: post.id };
    this.openContentDestination();
    this.weiboNavStack.pushPath({ name: 'WeiboPostDetail', param: param });
  }

  private openUserProfile(userId: string, userName: string): void {
    const param: WeiboUserProfileRouteParam = { userId: userId, userName: userName };
    this.openContentDestination();
    this.weiboNavStack.pushPath({ name: 'WeiboUserProfile', param: param });
  }

  private onHomeTabMaterialChanged(): void {
    this.configureHdsTabs();
  }

  aboutToDisappear(): void {
  }

  private onWeiboAuthTick(): void {
    this.refreshWeiboAccount();
    if (this.selectedTab === WeiboTab.Mine) {
      this.loadAccountProfile();
    }
  }

  private refreshWeiboAccount(): void {
    this.cookieConfigured = WeiboAuthManager.getInstance().hasCookie();
  }

  /** Loads the account represented by the saved Cookie; public feeds remain usable when it fails. */
  private async loadAccountProfile(): Promise<void> {
    if (!this.cookieConfigured || this.accountLoading) {
      if (!this.cookieConfigured) {
        this.accountProfile = null;
      }
      return;
    }
    this.accountLoading = true;
    try {
      this.accountProfile = await WeiboService.getInstance().fetchCurrentUserProfile();
    } catch (error) {
      this.accountProfile = null;
    } finally {
      this.accountLoading = false;
    }
  }

  /** Programmatic selection is shared by the title-bar search shortcut and HdsTabs. */
  private switchTab(index: number): void {
    if (index === this.selectedTab) {
      return;
    }
    if (index === WeiboTab.Search) {
      this.searchOriginTab = this.selectedTab;
      if (!this.searchFromHot) {
        // A normal tab tap starts a fresh search; only hot-topic jumps carry a query.
        this.weiboSearchText = '';
        AppStorage.setOrCreate<number>('weiboSearchRequestTick',
          (AppStorage.get<number>('weiboSearchRequestTick') ?? 0) + 1);
      }
      this.searchFromHot = false;
    }
    this.selectedTab = index;
    if (index === WeiboTab.Mine) {
      this.refreshWeiboAccount();
      this.loadAccountProfile();
    }
  }

  /** HdsTabs reports the current and destination indices before its content transition begins. */
  private onTabAnimationStart(currentIndex: number, targetIndex: number, _event: TabsAnimationEvent): void {
    if (currentIndex === targetIndex) {
      return;
    }
    const direction: TabAnimationDirection = targetIndex > currentIndex ? 'left' : 'right';
    AppStorage.setOrCreate<string>('animationDirection', direction);
    this.triggerExit(currentIndex);
    setTimeout((): void => {
      this.triggerEnter(targetIndex);
    }, 1);
  }

  private triggerEnter(index: number): void {
    if (index === WeiboTab.Home) {
      this.page1Enter++;
    } else if (index === WeiboTab.Discover) {
      this.page2Enter++;
    } else if (index === WeiboTab.Search) {
      this.page3Enter++;
    } else if (index === WeiboTab.Messages) {
      this.page4Enter++;
    } else if (index === WeiboTab.Mine) {
      this.page5Enter++;
    }
  }

  private triggerExit(index: number): void {
    if (index === WeiboTab.Home) {
      this.page1Exit++;
    } else if (index === WeiboTab.Discover) {
      this.page2Exit++;
    } else if (index === WeiboTab.Search) {
      this.page3Exit++;
    } else if (index === WeiboTab.Messages) {
      this.page4Exit++;
    } else if (index === WeiboTab.Mine) {
      this.page5Exit++;
    }
  }

  private animationDirection(): TabAnimationDirection {
    const storedDirection: string | undefined = AppStorage.get<string>('animationDirection');
    return storedDirection === 'right' ? 'right' : 'left';
  }

  private onMessagesEnter(): void {
    if (this.page4Enter > 0) {
      this.messagesAnimating = false;
      this.playMessagesEnterAnimation(this.animationDirection());
    }
  }

  private onMessagesExit(): void {
    if (this.page4Exit > 0) {
      this.playMessagesExitAnimation(this.animationDirection());
    }
  }

  private playMessagesExitAnimation(direction: TabAnimationDirection): void {
    if (this.messagesAnimating) {
      return;
    }
    this.messagesAnimating = true;
    const endX: number = direction === 'left' ? -350 : 350;
    this.getUIContext().animateTo({
      duration: 250,
      curve: Curve.EaseIn,
      onFinish: (): void => { this.messagesAnimating = false; }
    }, (): void => {
      this.messagesTranslateX = endX;
      this.messagesOpacity = 0;
    });
  }

  private playMessagesEnterAnimation(direction: TabAnimationDirection): void {
    if (this.messagesAnimating) {
      return;
    }
    this.messagesAnimating = true;
    const startX: number = direction === 'left' ? 350 : -350;
    this.messagesTranslateX = startX;
    this.messagesOpacity = 0;
    setTimeout((): void => {
      this.getUIContext().animateTo({ duration: 300, curve: curves.springMotion() }, (): void => {
        this.messagesTranslateX = 0;
        this.messagesOpacity = 1;
      });
    }, 0);
    setTimeout((): void => { this.messagesAnimating = false; }, 600);
  }

  private onMineEnter(): void {
    if (this.page5Enter > 0) {
      this.mineAnimating = false;
      this.playMineEnterAnimation(this.animationDirection());
    }
  }

  private onMineExit(): void {
    if (this.page5Exit > 0) {
      this.playMineExitAnimation(this.animationDirection());
    }
  }

  private playMineExitAnimation(direction: TabAnimationDirection): void {
    if (this.mineAnimating) {
      return;
    }
    this.mineAnimating = true;
    const endX: number = direction === 'left' ? -350 : 350;
    this.getUIContext().animateTo({
      duration: 250,
      curve: Curve.EaseIn,
      onFinish: (): void => { this.mineAnimating = false; }
    }, (): void => {
      this.mineTranslateX = endX;
      this.mineOpacity = 0;
    });
  }

  private playMineEnterAnimation(direction: TabAnimationDirection): void {
    if (this.mineAnimating) {
      return;
    }
    this.mineAnimating = true;
    const startX: number = direction === 'left' ? 350 : -350;
    this.mineTranslateX = startX;
    this.mineOpacity = 0;
    setTimeout((): void => {
      this.getUIContext().animateTo({ duration: 300, curve: curves.springMotion() }, (): void => {
        this.mineTranslateX = 0;
        this.mineOpacity = 1;
      });
    }, 0);
    setTimeout((): void => { this.mineAnimating = false; }, 600);
  }

  /** Rebuild only when the already-selected Home tab receives a double tap. */
  private onTabBarClick(index: number): void {
    if (index !== WeiboTab.Home) {
      this.lastHomeTabTapAt = 0;
      return;
    }
    const now: number = Date.now();
    const withinDoubleTapWindow: boolean = now - this.lastHomeTabTapAt <= HOME_TAB_DOUBLE_TAP_WINDOW_MS;
    if (this.selectedTab === WeiboTab.Home && withinDoubleTapWindow) {
      this.homeFeedRebuildVersion++;
      this.lastHomeTabTapAt = 0;
      return;
    }
    this.lastHomeTabTapAt = now;
  }

  /** Double tapping the Messages "动态" title refreshes its retained following feed. */
  private onMessagesSectionTap(section: number): void {
    this.messagesSection = section;
    if (section !== 0) {
      this.lastMessagesDynamicTapAt = 0;
      return;
    }
    const now: number = Date.now();
    if (now - this.lastMessagesDynamicTapAt <= HOME_TAB_DOUBLE_TAP_WINDOW_MS) {
      this.lastMessagesDynamicTapAt = 0;
      this.messagesDynamicRefreshTick += 1;
      this.getUIContext().getPromptAction().showToast({ message: '正在刷新动态' });
      return;
    }
    this.lastMessagesDynamicTapAt = now;
  }

  private configureHdsTabs(): void {
    // x86 移植：标准 Tabs 无 HdsTabsModifier，材质配置移除。
  }

  private resolveHomeTabMaterialLevel(): number {
    return this.homeTabMaterialLevel;
  }

  /** Match PaperTalk: convert the current window's raw top avoid area at layout time. */
  private topAvoidAreaVp(): number {
    return this.getUIContext().px2vp(this.topRectHeight);
  }

  /** The content inset is based on the actual system status-bar avoid area. */
  private contentTopInset(): number {
    return this.topAvoidAreaVp() + 56;
  }

  /** x86 移植：搜索框已内嵌在 Tab 内容顶部，结果需避开状态栏与 72vp 的搜索栏。 */
  private searchContentTopInset(): number {
    return this.topAvoidAreaVp() + 80;
  }

  private submitWeiboSearch(value: string): void {
    const query: string = value.trim();
    this.weiboSearchText = query;
    AppStorage.setOrCreate<number>('weiboSearchRequestTick',
      (AppStorage.get<number>('weiboSearchRequestTick') ?? 0) + 1);
  }

  private setSearchFocused(focused: boolean): void {
    this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 240, 26) }, (): void => {
      this.searchFocusScale = focused ? 1.015 : 1;
      this.searchFocusOpacity = focused ? 1 : 0.92;
    });
  }

  /** Native HDS title content lets the framework place text against the real safe area. */
  private currentHdsTitle(): Resource {
    if (this.selectedTab === WeiboTab.Discover) {
      return $r('app.string.weibo_hot_title');
    }
    if (this.selectedTab === WeiboTab.Search) {
      return $r('app.string.weibo_search_title');
    }
    if (this.selectedTab === WeiboTab.Messages) {
      return $r('app.string.weibo_tab_messages');
    }
    if (this.selectedTab === WeiboTab.Mine) {
      return $r('app.string.weibo_mine_title');
    }
    return $r('app.string.weibo_tab_home');
  }

  /** Mirrors HarmonyX's immersive title material rather than drawing a header in each page. */
  private titleBarStyle(): Object {
    // x86 移植：标准 Navigation 无 HDS 标题栏材质配置。
    return new Object();
  }

  private bindBuiltInTabScrollers(): void {
    // x86 移植：标准 TabsController 无 bindScroller，滚动联动由各页自行处理。
  }

  @Builder
  PrivacyGate() {
    Column({ space: Spacing.lg }) {
      SymbolGlyph($r('sys.symbol.lock_shield'))
        .fontSize(48)
        .fontColor([$r('sys.color.icon_emphasize')])
      Text($r('app.string.weibo_privacy_title'))
        .fontSize(fs(22, this.fontScale))
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.textPrimary(this.isDark))
      Text($r('app.string.weibo_privacy_body'))
        .fontSize(fs(14, this.fontScale))
        .fontColor(Theme.textSecondary(this.isDark))
        .textAlign(TextAlign.Center)
        .lineHeight(fs(22, this.fontScale))
        .padding({ left: Spacing.xl, right: Spacing.xl })
      Button($r('app.string.weibo_privacy_agree'))
        .width('78%')
        .height(48)
        .fontSize(fs(16, this.fontScale))
        .backgroundColor(Theme.manualGlass(this.isDark, true))
        .fontColor(Color.White)
        .border({ width: 0.5, color: Theme.manualGlassBorder() })
        .shadow(Theme.glassShadowStyle())
        .backgroundEffect(ImmBlur.accent())
        .borderRadius(Radius.full)
        .onClick(() => { this.acceptPrivacy(); })
      Button($r('app.string.weibo_privacy_exit'))
        .fontSize(fs(14, this.fontScale))
        .backgroundColor(Color.Transparent)
        .fontColor(Theme.textSecondary(this.isDark))
        .onClick(() => {
          if (this.context !== null) {
            this.context.terminateSelf().catch(() => {});
          }
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(Theme.bg(this.isDark))
  }

  /** Feed switch centred in the empty band below the native title slot. */
  @Builder
  HomeHeaderOverlay() {
    Row({ space: 22 }) {
      Text($r('app.string.weibo_recommend_title'))
        .fontSize(fs(18, this.fontScale))
        .fontWeight(this.homeMode === WeiboTimelineMode.Recommend ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.homeMode === WeiboTimelineMode.Recommend ? this.accentColor : $r('sys.color.font_primary'))
        .backgroundColor(Theme.segGlass(this.isDark, this.homeMode === WeiboTimelineMode.Recommend))
        .border({ width: 0.5, color: Theme.manualGlassBorder() })
        .backgroundBlurStyle(this.homeMode === WeiboTimelineMode.Recommend ? BlurStyle.Regular : BlurStyle.Thin,
          { scale: this.homeMode === WeiboTimelineMode.Recommend ? 0.8 : 0.85 })
        .shadow(Theme.segGlassShadow(this.isDark, this.homeMode === WeiboTimelineMode.Recommend))
        .borderRadius(Radius.full)
        .padding({ left: 28, right: 28, top: 12, bottom: 12 })
        .onClick(() => { this.homeMode = WeiboTimelineMode.Recommend; })
      Text($r('app.string.weibo_following_title'))
        .fontSize(fs(18, this.fontScale))
        .fontWeight(this.homeMode === WeiboTimelineMode.Following ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.homeMode === WeiboTimelineMode.Following ? this.accentColor : $r('sys.color.font_primary'))
        .backgroundColor(Theme.segGlass(this.isDark, this.homeMode === WeiboTimelineMode.Following))
        .border({ width: 0.5, color: Theme.manualGlassBorder() })
        .backgroundBlurStyle(this.homeMode === WeiboTimelineMode.Following ? BlurStyle.Regular : BlurStyle.Thin,
          { scale: this.homeMode === WeiboTimelineMode.Following ? 0.8 : 0.85 })
        .shadow(Theme.segGlassShadow(this.isDark, this.homeMode === WeiboTimelineMode.Following))
        .borderRadius(Radius.full)
        .padding({ left: 28, right: 28, top: 12, bottom: 12 })
        .onClick(() => { this.homeMode = WeiboTimelineMode.Following; })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 18 })
    .backgroundColor(Color.Transparent)
    .hitTestBehavior(HitTestMode.Transparent)
    .zIndex(15)
  }

  @Builder
  HomeFeedContent() {
    ForEach([this.homeFeedRebuildVersion], (_version: number): void => {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack() {
          WeiboHomeTab({
            mode: WeiboTimelineMode.Recommend,
            showHeader: false,
            topInset: 108,
            bottomInset: 128,
            animationTrigger: this.page1Enter,
            exitTrigger: this.page1Exit,
            onOpenPost: (post: WeiboPost): void => this.openPostDetail(post),
            onOpenUserProfile: (userId: string, userName: string): void => this.openUserProfile(userId, userName)
          })
        }
        .width('100%')
        .height('100%')
        .visibility(this.homeMode === WeiboTimelineMode.Recommend ? Visibility.Visible : Visibility.Hidden)
        Stack() {
          WeiboHomeTab({
            mode: WeiboTimelineMode.Following,
            showHeader: false,
            topInset: 108,
            bottomInset: 128,
            animationTrigger: this.page1Enter,
            exitTrigger: this.page1Exit,
            onOpenPost: (post: WeiboPost): void => this.openPostDetail(post),
            onOpenUserProfile: (userId: string, userName: string): void => this.openUserProfile(userId, userName)
          })
        }
        .width('100%')
        .height('100%')
        .visibility(this.homeMode === WeiboTimelineMode.Following ? Visibility.Visible : Visibility.Hidden)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.bg(this.isDark))
    }, (version: number): string => version.toString())
  }

  /** Native title slot keeps only the search entry; the feed switch lives in HomePage. */
  @Builder
  HomeTitleBar() {
    Row() {
      Blank()
      Button() {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontColor([$r('sys.color.icon_primary')])
          .fontSize(fs(20, this.fontScale))
      }
      .width(44)
      .height(44)
      .backgroundColor(Theme.segGlass(this.isDark, false))
      .border({ width: 0.5, color: Theme.manualGlassBorder() })
      .backgroundBlurStyle(BlurStyle.Thin, { scale: 0.85 })
      .shadow(Theme.segGlassShadow(this.isDark, false))
      .borderRadius(Radius.full)
      .accessibilityText($r('app.string.weibo_tab_search'))
      .onClick(() => { this.switchTab(WeiboTab.Search); })
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
  }

  /**
   * Search field pinned at the top of the Search tab.
   * x86/PC fix: use a plain TextInput with no scale/renderGroup/clip transforms.
   * The previous Search-inside-Stack with `.scale()` made the hit region
   * mismatch the painted field on 2in1, so taps never focused the input.
   */
  @Builder
  WeiboSearchBottomBuilder(): void {
    if (this.selectedTab === WeiboTab.Search) {
      Row({ space: Spacing.sm }) {
        Text('<')
          .fontSize(fs(24, this.fontScale))
          .fontColor(Theme.textPrimary(this.isDark))
          .width(32)
          .textAlign(TextAlign.Center)
          .onClick((): void => { this.switchTab(this.searchOriginTab); })
        TextInput({
          placeholder: $r('app.string.weibo_search_placeholder'),
          text: this.weiboSearchText
        })
          .id('weibo_search_input')
          .layoutWeight(1)
          .height(56)
          .fontSize(fs(16, this.fontScale))
          .backgroundColor(Theme.bgSurface(this.isDark))
          .fontColor(Theme.textPrimary(this.isDark))
          .placeholderColor(Theme.textSecondary(this.isDark))
          .borderRadius(Radius.lg)
          // x86/PC: the old 0.5vp glass border was invisible; use a solid,
          // high-contrast outline so the input is obvious on a large screen.
          .border({ width: 1.5, color: Theme.textSecondary(this.isDark) })
          .padding({ left: Spacing.md, right: Spacing.md })
          .focusable(true)
          .onChange((value: string): void => {
            this.weiboSearchText = value;
          })
          .onFocus((): void => { this.setSearchFocused(true); })
          .onBlur((): void => { this.setSearchFocused(false); })
          .onSubmit((): void => this.submitWeiboSearch(this.weiboSearchText))
        Button($r('app.string.weibo_search_action'))
          .height(56)
          .fontSize(fs(15, this.fontScale))
          .backgroundColor(Theme.brand())
          .fontColor(Color.White)
          .borderRadius(Radius.lg)
          .onClick((): void => this.submitWeiboSearch(this.weiboSearchText))
      }
      .width('100%')
      // Limit the field on wide PC windows instead of stretching across the whole tab.
      .constraintSize({ maxWidth: 700 })
      .height(72)
      .padding({ left: Spacing.lg, right: Spacing.lg })
      .justifyContent(FlexAlign.Center)
    }
  }

  @Builder
  HomePage() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.HomeFeedContent()
      this.HomeHeaderOverlay()
      // The native title slot is hidden to remove the empty band above every
      // tab. Keep the search shortcut by floating it in the content layer.
      Row() {
        Blank()
        Button() {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontColor([$r('sys.color.icon_primary')])
            .fontSize(fs(20, this.fontScale))
        }
        .width(44)
        .height(44)
        .backgroundColor(Theme.segGlass(this.isDark, false))
        .border({ width: 0.5, color: Theme.manualGlassBorder() })
        .backgroundBlurStyle(BlurStyle.Thin, { scale: 0.85 })
        .shadow(Theme.segGlassShadow(this.isDark, false))
        .borderRadius(Radius.full)
        .accessibilityText($r('app.string.weibo_tab_search'))
        .onClick(() => { this.switchTab(WeiboTab.Search); })
        .margin({ right: Spacing.lg, top: 10 })
      }
      .width('100%')
      .height(64)
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  MessagesPage() {
    Column() {
      if (!this.chatOpenGlobal) {
      Row({ space: 48 }) {
        Column({ space: 6 }) {
          Text('动态')
            .fontSize(fs(17, this.fontScale))
            .fontWeight(this.messagesSection === 0 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.messagesSection === 0 ? this.accentColor : Theme.textSecondary(this.isDark))
          if (this.messagesSection === 0) {
            Row()
              .width(28)
              .height(2)
              .borderRadius(1)
              .backgroundColor(this.accentColor)
          }
        }
        .padding({ left: 18, right: 18, top: 6, bottom: 6 })
        .onClick((): void => { this.onMessagesSectionTap(0); })
        Column({ space: 6 }) {
          Text('消息')
            .fontSize(fs(17, this.fontScale))
            .fontWeight(this.messagesSection === 1 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.messagesSection === 1 ? this.accentColor : Theme.textSecondary(this.isDark))
          if (this.messagesSection === 1) {
            Row()
              .width(28)
              .height(2)
              .borderRadius(1)
              .backgroundColor(this.accentColor)
          }
        }
        .padding({ left: 18, right: 18, top: 6, bottom: 6 })
        .onClick((): void => { this.onMessagesSectionTap(1); })
      }
      .width('100%')
      .height(48)
      .justifyContent(FlexAlign.Center)
      }

      // Keep both branches mounted: switching sections must not re-fetch the feed.
      Stack() {
        WeiboHomeTab({
          mode: WeiboTimelineMode.Following,
          showHeader: false,
          topFade: false,
          topInset: 8,
          bottomInset: 128,
          enablePullRefresh: true,
          refreshRequest: this.messagesDynamicRefreshTick,
          onOpenPost: (post: WeiboPost): void => this.openPostDetail(post),
          onOpenUserProfile: (userId: string, userName: string): void => this.openUserProfile(userId, userName)
        })
          .visibility(this.messagesSection === 0 ? Visibility.Visible : Visibility.Hidden)
        WeiboNotifications({
          topInset: 0,
          onOpenPost: (postId: string): void => { this.openPostById(postId); }
        })
          .visibility(this.messagesSection === 1 ? Visibility.Visible : Visibility.Hidden)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.chatOpenGlobal ? 0 : this.contentTopInset() })
    .backgroundColor(Theme.bg(this.isDark))
    .translate({ x: this.messagesTranslateX })
    .opacity(this.messagesOpacity)
  }

  /** Open a post detail from a message row by its id (detail page fetches by id). */
  private async openPostById(postId: string): Promise<void> {
    if (postId.length === 0) {
      return;
    }
    const param: WeiboPostDetailRouteParam = { postId: postId };
    this.openContentDestination();
    this.weiboNavStack.pushPath({ name: 'WeiboPostDetail', param: param });
  }

  @Builder
  MineEntry(icon: Resource, title: ResourceStr, note: ResourceStr, onTap: () => void): void {
    Row({ space: Spacing.md }) {
      SymbolGlyph(icon)
        .fontSize(fs(20, this.fontScale))
        .fontColor([Theme.brand()])
        .width(28)
      Column({ space: 3 }) {
        Text(title)
          .fontSize(fs(16, this.fontScale))
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.textPrimary(this.isDark))
        Text(note)
          .fontSize(fs(12, this.fontScale))
          .fontColor(Theme.textSecondary(this.isDark))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(fs(17, this.fontScale))
        .fontColor([Theme.textTertiary(this.isDark)])
    }
    .width('100%')
    .padding(Spacing.lg)
    .backgroundColor(Theme.bgCard(this.isDark))
    .borderRadius(Radius.postCard)
    .onClick(() => { onTap(); })
  }

  private async openMyPosts(): Promise<void> {
    let userId: string = this.accountProfile === null ? '' : this.accountProfile.id;
    if (userId.length === 0 && this.cookieConfigured) {
      try {
        const account: WeiboUser = await WeiboService.getInstance().fetchCurrentUserProfile();
        this.accountProfile = account;
        userId = account.id;
      } catch (error) {
      }
    }
    if (userId.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请先登录并完成账号资料读取' });
      return;
    }
    this.getUIContext().getRouter().pushUrl({
      url: 'pages/WeiboFeed',
      params: { userId: userId, ownProfile: 'true' }
    }).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: '我的微博打开失败，请稍后重试' });
    });
  }

  private openFollowing(): void {
    if (!this.cookieConfigured) {
      this.getUIContext().getPromptAction().showToast({ message: '请先登录微博后查看关注动态' });
      return;
    }
    this.homeMode = WeiboTimelineMode.Following;
    this.selectedTab = WeiboTab.Home;
  }

  private openSettings(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/WeiboSettings' }).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: '设置页打开失败，请稍后重试' });
    });
  }

  private openAboutSoftware(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/AboutSoftware' }).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: '关于软件页面打开失败，请稍后重试' });
    });
  }

  /** Mirrors the mobile client's "退出登录": clears the WebView session jar and
   *  every app-saved cookie so the next login starts from a genuinely clean
   *  state. This is what lets weibo.com and m.weibo.cn each issue their own SUB
   *  again (the desktop ajax endpoints need the weibo.com-domain one). */
  private async logoutWeibo(): Promise<void> {
    try {
      webview.WebCookieManager.clearAllCookiesSync(false);
    } catch (error) {
      // Cookie jar may not be initialised; app-side state is still cleared.
    }
    const auth: WeiboAuthManager = WeiboAuthManager.getInstance();
    await auth.setCookie('');
    await auth.setDesktopCookie('');
    await auth.setTargetUserId('');
    this.accountProfile = null;
    AppStorage.setOrCreate<number>('weiboAuthTick', (AppStorage.get<number>('weiboAuthTick') ?? 0) + 1);
    this.getUIContext().getPromptAction().showToast({ message: '已退出登录' });
  }

  /** Login / re-login entry. Kept near the top of the account card so it is
   *  visible without scrolling to the very bottom (x86/PC usability fix). */
  @Builder
  LoginActionButton() {
    Button(this.cookieConfigured ? $r('app.string.weibo_login_reauth') : $r('app.string.weibo_login_title'))
      .width('100%')
      .height(48)
      .fontSize(fs(15, this.fontScale))
      .backgroundColor(Theme.manualGlass(this.isDark, true))
      .fontColor(Color.White)
      .border({ width: 0.5, color: Theme.manualGlassBorder() })
      .shadow(Theme.glassShadowStyle())
      .backgroundEffect(ImmBlur.accent())
      .borderRadius(Radius.full)
      .onClick(() => {
        this.getUIContext().getRouter().pushUrl({ url: 'pages/WeiboLogin' }).catch(() => {
          this.getUIContext().getPromptAction().showToast({ message: '登录页打开失败，请稍后重试' });
        });
      })
  }

  @Builder
  MinePage() {
    Scroll(this.mineScroller) {
      Column({ space: Spacing.md }) {
        if (this.cookieConfigured && this.accountProfile !== null) {
          Row({ space: Spacing.md }) {
            if (this.accountProfile.avatarUrl.length > 0) {
              Image(this.accountProfile.avatarUrl)
                .width(58)
                .height(58)
                .borderRadius(Radius.full)
                .objectFit(ImageFit.Cover)
            } else {
              Stack() {
                Text(this.accountProfile.screenName.substring(0, 1))
                  .fontSize(fs(22, this.fontScale))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Color.White)
              }
              .width(58)
              .height(58)
              .borderRadius(Radius.full)
              .backgroundColor(Theme.brand())
              .alignContent(Alignment.Center)
            }
            Column({ space: 4 }) {
              Text(this.accountProfile.screenName)
                .fontSize(fs(18, this.fontScale))
                .fontWeight(FontWeight.Bold)
                .fontColor(Theme.textPrimary(this.isDark))
              Text(this.accountProfile.description.length > 0 ? this.accountProfile.description : '已登录微博')
                .fontSize(fs(12, this.fontScale))
                .fontColor(Theme.textSecondary(this.isDark))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(Spacing.lg)
          .backgroundColor(Theme.bgCard(this.isDark))
          .borderRadius(Radius.postCard)

          Row() {
            Column({ space: 3 }) {
              Text(`${this.accountProfile.followingCount}`).fontSize(fs(17, this.fontScale)).fontWeight(FontWeight.Bold)
                .fontColor(Theme.textPrimary(this.isDark))
              Text('关注').fontSize(fs(11, this.fontScale)).fontColor(Theme.textSecondary(this.isDark))
            }.layoutWeight(1)
            Column({ space: 3 }) {
              Text(this.accountProfile.followersCount).fontSize(fs(17, this.fontScale)).fontWeight(FontWeight.Bold)
                .fontColor(Theme.textPrimary(this.isDark))
              Text('粉丝').fontSize(fs(11, this.fontScale)).fontColor(Theme.textSecondary(this.isDark))
            }.layoutWeight(1)
            Column({ space: 3 }) {
              Text(`${this.accountProfile.statusesCount}`).fontSize(fs(17, this.fontScale)).fontWeight(FontWeight.Bold)
                .fontColor(Theme.textPrimary(this.isDark))
              Text('微博').fontSize(fs(11, this.fontScale)).fontColor(Theme.textSecondary(this.isDark))
            }.layoutWeight(1)
          }
          .width('100%')
          .padding(Spacing.lg)
          .backgroundColor(Theme.bgCard(this.isDark))
          .borderRadius(Radius.postCard)
        } else {
          Column({ space: Spacing.sm }) {
            Text(this.accountLoading ? '正在读取微博账号…' :
              (this.cookieConfigured ? '微博账号资料暂不可用' : $r('app.string.weibo_mine_cookie_missing')))
              .fontSize(fs(16, this.fontScale))
              .fontWeight(FontWeight.Medium)
              .fontColor(Theme.textPrimary(this.isDark))
            Text($r('app.string.weibo_mine_cookie_note'))
              .fontSize(fs(13, this.fontScale))
              .fontColor(Theme.textSecondary(this.isDark))
              .lineHeight(fs(19, this.fontScale))
          }
          .width('100%')
          .padding(Spacing.lg)
          .backgroundColor(Theme.bgCard(this.isDark))
          .borderRadius(Radius.postCard)
        }

        // x86/PC: 登录入口紧贴账号卡片，进入"我的"即可见，无需滑到最底部。
        this.LoginActionButton()
        // 对齐手机端：登录态下提供「退出登录」，可清除登录态后用全新会话重新登录。
        if (this.cookieConfigured) {
          Button('退出登录')
            .width('100%')
            .height(44)
            .fontSize(fs(14, this.fontScale))
            .fontColor(Theme.danger())
            .backgroundColor(Color.Transparent)
            .border({ width: 0.5, color: Theme.manualGlassBorder() })
            .borderRadius(Radius.full)
            .onClick(() => { this.logoutWeibo(); })
        }

        this.MineEntry($r('sys.symbol.doc'), '我的微博', '读取当前登录账号发布的微博', () => { this.openMyPosts(); })
        this.MineEntry($r('sys.symbol.person_2'), '关注动态', '查看我关注的用户最新微博', () => { this.openFollowing(); })
        this.MineEntry($r('sys.symbol.star'), '我的收藏', '微博公开接口暂不返回收藏列表', () => {
          this.getUIContext().getPromptAction().showToast({ message: '微博公开接口暂不提供“我的收藏”列表' });
        })
        this.MineEntry($r('sys.symbol.heart'), '我的点赞', '支持在微博详情中点赞或取消点赞', () => {
          this.getUIContext().getPromptAction().showToast({ message: '微博接口支持单条点赞，暂未提供点赞历史列表' });
        })
        this.MineEntry($r('sys.symbol.arrow_clockwise'), '刷新账号资料', '重新读取昵称、头像和统计数据', () => { this.loadAccountProfile(); })
        this.MineEntry($r('sys.symbol.gearshape'), '软件设置', '主题色、应用语言与深浅色模式', () => { this.openSettings(); })
        this.MineEntry($r('sys.symbol.info_circle'), $r('app.string.weibo_software_about_entry'),
          $r('app.string.weibo_software_about_entry_description'), () => { this.openAboutSoftware(); })
      }
      .width('100%')
      .padding({ top: this.contentTopInset(), left: Spacing.lg, right: Spacing.lg, bottom: 120 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .backgroundColor(Theme.bg(this.isDark))
    .translate({ x: this.mineTranslateX })
    .opacity(this.mineOpacity)
  }

  private symbolFor(index: number): Resource {
    if (index === WeiboTab.Discover) {
      return $r('sys.symbol.flame_fill');
    }
    if (index === WeiboTab.Search) {
      return $r('sys.symbol.magnifyingglass');
    }
    if (index === WeiboTab.Messages) {
      return $r('sys.symbol.envelope');
    }
    if (index === WeiboTab.Mine) {
      return $r('sys.symbol.person');
    }
    return $r('sys.symbol.house_fill');
  }

  private hdsTabBar(icon: Resource, label: Resource): BottomTabBarStyle {
    const normalGlyph: SymbolGlyphModifier = new SymbolGlyphModifier(icon)
      .renderingStrategy(SymbolRenderingStrategy.SINGLE);
    normalGlyph.fontColor([$r('sys.color.icon_primary')]);
    const selectedGlyph: SymbolGlyphModifier = new SymbolGlyphModifier(icon)
      .renderingStrategy(SymbolRenderingStrategy.SINGLE);
    selectedGlyph.fontColor([this.accentColor]);
    return BottomTabBarStyle.of({ normal: normalGlyph, selected: selectedGlyph }, label)
      .labelStyle({
        unselectedColor: $r('sys.color.font_primary'),
        selectedColor: this.accentColor
      })
      .padding({ bottom: 0 });
  }

  @Builder
  HdsTabContents() {
    TabContent() {
      this.HomePage()
    }
    .tabBar(this.hdsTabBar(this.symbolFor(WeiboTab.Home), $r('app.string.weibo_tab_home')))

    TabContent() {
      WeiboHotSearch({
        pageScroller: this.discoverScroller,
        topInset: this.contentTopInset(),
        animationTrigger: this.page2Enter,
        exitTrigger: this.page2Exit,
        onSearchWord: (word: string): void => {
          this.searchFromHot = true;
          this.switchTab(WeiboTab.Search);
          this.submitWeiboSearch(word);
        }
      })
    }
    .tabBar(this.hdsTabBar(this.symbolFor(WeiboTab.Discover), $r('app.string.weibo_tab_discover')))

    TabContent() {
      Column() {
        // x86 移植：标准 Navigation 没有 HDS titleBar.bottomBuilder，
        // 这里在搜索 Tab 顶部直接内嵌搜索框，恢复上游的搜索入口。
        this.WeiboSearchBottomBuilder()
        WeiboSearch({
          pageScroller: this.searchScroller,
          topInset: this.searchContentTopInset(),
          animationTrigger: this.page3Enter,
          exitTrigger: this.page3Exit,
          onOpenPost: (post: WeiboPost): void => this.openPostDetail(post),
          onOpenUserProfile: (userId: string, userName: string): void => this.openUserProfile(userId, userName)
        })
          .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
    }
    .tabBar(this.hdsTabBar(this.symbolFor(WeiboTab.Search), $r('app.string.weibo_tab_search')))

    TabContent() {
      this.MessagesPage()
    }
    .tabBar(this.hdsTabBar(this.symbolFor(WeiboTab.Messages), $r('app.string.weibo_tab_messages')))

    TabContent() {
      this.MinePage()
    }
    .tabBar(this.hdsTabBar(this.symbolFor(WeiboTab.Mine), $r('app.string.weibo_tab_mine')))
  }

  /** One native title slot for the tab shell; individual pages only own scrollable content. */
  @Builder
  HdsPageTitle(title: Resource): void {
    Text(title)
      .fontSize(fs(20, this.fontScale))
      .fontWeight(FontWeight.Bold)
      .fontColor(Theme.textPrimary(this.isDark))
  }

  /** One native title slot for the tab shell; individual pages only own scrollable content. */
  @Builder
  HdsTitleBarContent(): void {
    if (this.privacyReady && this.privacyAccepted && this.selectedTab === WeiboTab.Home) {
      this.HomeTitleBar()
    } else {
      Column().width('100%').height(0)
    }
  }

  @Builder
  HdsTabsShell() {
    // x86 移植：标准 Tabs 替代 HdsTabs，移除 HDS 专有材质/动画属性。
    Tabs({ controller: this.hdsTabsController, index: this.selectedTab }) {
      this.HdsTabContents()
    }
    .width('100%')
    .height('100%')
    .barPosition(BarPosition.End)
    .barOverlap(true)
    .scrollable(true)
    .animationDuration(0)
    .backgroundColor(Theme.bg(this.isDark))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onChange((index: number): void => {
      this.switchTab(index);
    })
    .onTabBarClick((index: number): void => {
      this.onTabBarClick(index);
    })
  }

  /** Accent material instances are immutable, so remount the tab shell after a theme-color change. */
  @Builder
  AccentResponsiveTabs(): void {
    if (this.appAccentTick % 2 === 0) {
      this.HdsTabsShell()
    } else {
      this.HdsTabsShell()
    }
  }

  /** HDS route dispatcher: child destinations own their title material and scroll linkage. */
  @Builder
  WeiboNavigationBuilder(name: string): void {
    if (name === 'WeiboPostDetail') {
      WeiboPostDetailBuilder()
    } else if (name === 'WeiboUserProfile') {
      WeiboUserProfileBuilder()
    }
  }

  build() {
    Navigation(this.weiboNavStack) {
      Stack({ alignContent: Alignment.Bottom }) {
        if (!this.privacyReady || !this.privacyAccepted) {
          this.PrivacyGate()
        } else {
          this.AccentResponsiveTabs()
        }
        if (this.weiboReady && !this.cookieConfigured) {
          WeiboVisitorBootstrap()
            .position({ x: -1, y: -1 })
        }
        // Hidden ALC/ALF renewal WebView: idle until a renewal is triggered.
        AlcRenewWeb()
          .position({ x: -1, y: -1 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.bg(this.isDark))
    }
    // x86 移植：标准 Navigation，自定义标题栏承载首页搜索头；搜索页底部栏由页内自行处理。
    .title(this.HdsTitleBarContent)
    .titleMode(NavigationTitleMode.Mini)
    .navDestination(this.WeiboNavigationBuilder)
    .mode(this.mainNavigationMode)
    .navBarWidth(480)
    .minContentWidth(360)
    // Hide the empty Mini title slot: with the feed switch moved into the
    // content layer, the slot held only a search icon yet reserved ~56vp,
    // stacking with each page's content inset and leaving a blank band on top.
    .hideTitleBar(true)
    .hideBackButton(true)
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.bg(this.isDark))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
