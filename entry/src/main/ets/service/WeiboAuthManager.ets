import { common } from '@kit.AbilityKit';
import { CacheManager } from '../cache/CacheManager';

const COOKIE_KEY: string = 'weibo_readonly_cookie';
const DESKTOP_COOKIE_KEY: string = 'weibo_desktop_cookie';
const TARGET_USER_ID_KEY: string = 'weibo_target_user_id';

/** Stores the session returned after the user finishes the visible in-app Weibo login. */
export class WeiboAuthManager {
  private static instance: WeiboAuthManager | null = null;
  private initialized: boolean = false;
  private cookie: string = '';
  // weibo.com and m.weibo.cn issue DIFFERENT SUB values for the same account.
  // Merging them into one string lets the mobile SUB overwrite the desktop one,
  // which makes every weibo.com/ajax/* call return ok=-100 even though the
  // mobile APIs work. Keep the desktop-domain cookie separate.
  private desktopCookie: string = '';
  private targetUserId: string = '';

  static getInstance(): WeiboAuthManager {
    if (WeiboAuthManager.instance === null) {
      WeiboAuthManager.instance = new WeiboAuthManager();
    }
    return WeiboAuthManager.instance;
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    const cache: CacheManager = CacheManager.getInstance();
    await cache.init(context);
    this.cookie = (await cache.get(COOKIE_KEY)) ?? '';
    this.desktopCookie = (await cache.get(DESKTOP_COOKIE_KEY)) ?? '';
    this.targetUserId = (await cache.get(TARGET_USER_ID_KEY)) ?? '';
    this.initialized = true;
  }

  getCookie(): string {
    return this.cookie;
  }

  /** Cookie for weibo.com/ajax/* desktop endpoints.
   *  The upstream mobile client proves a single m.weibo.cn login cookie works
   *  on weibo.com/ajax/* directly. The old "separate desktop SUB" approach
   *  collected passport/sina temporary tickets and returned ok=-100, so the
   *  desktop endpoints simply reuse the primary (mobile-domain) login cookie. */
  getDesktopCookie(): string {
    return this.cookie.length > 0 ? this.cookie : this.desktopCookie;
  }

  hasDesktopCookie(): boolean {
    return this.desktopCookie.includes('SUB=');
  }

  hasCookie(): boolean {
    return this.cookie.includes('SUB=');
  }

  async setCookie(value: string): Promise<void> {
    this.cookie = value.trim();
    await CacheManager.getInstance().put(COOKIE_KEY, this.cookie);
  }

  async setDesktopCookie(value: string): Promise<void> {
    this.desktopCookie = value.trim();
    await CacheManager.getInstance().put(DESKTOP_COOKIE_KEY, this.desktopCookie);
  }

  getTargetUserId(): string {
    return this.targetUserId;
  }

  async setTargetUserId(value: string): Promise<void> {
    this.targetUserId = value.trim();
    await CacheManager.getInstance().put(TARGET_USER_ID_KEY, this.targetUserId);
  }
}
