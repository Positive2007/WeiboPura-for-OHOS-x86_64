/*
 * WeiboAlcRenewManager - long-lived Weibo login session renewal (ALC/ALF).
 *
 * Ported behaviour from the OpenHarmony client "View" (com.wuqiangroy.weiboplus):
 * Weibo web login issues a short-lived SUB (~1 week) and long-lived ALC/ALF
 * (~1 year) cookies across several domains. Replaying the standard SSO link
 * with the long-lived cookies lets the server mint a fresh SUB, so the user
 * stays logged in for roughly a year instead of a week.
 *
 * This is an independent ArkTS implementation of that public Web SSO protocol.
 * It does not copy any View source code (none is published).
 *
 * GPLv3 - part of the WeiboPura x86 port.
 */

import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { CacheManager } from '../cache/CacheManager';
import { WeiboAuthManager } from './WeiboAuthManager';

// Domains that hold the shared long-lived login cookies (web side).
const WEB_COOKIE_DOMAINS: string[] = [
  'https://weibo.com',
  'https://passport.weibo.com',
  'https://login.sina.com.cn',
  'https://passport.sina.com.cn',
  'https://sina.com.cn',
];
// Domains that hold host-only mobile cookies.
const MOBILE_COOKIE_DOMAINS: string[] = [
  'https://m.weibo.cn',
  'https://passport.weibo.cn',
];
// All domains, used when injecting the merged cookie back into the WebView jar.
const ALL_COOKIE_DOMAINS: string[] = [
  'https://weibo.com',
  'https://passport.weibo.com',
  'https://m.weibo.cn',
  'https://passport.weibo.cn',
  'https://login.sina.com.cn',
  'https://passport.sina.com.cn',
  'https://sina.com.cn',
];

const LAST_ALC_RENEW_KEY: string = 'weibo_last_alc_renew_at';
const LAST_ALC_ATTEMPT_KEY: string = 'weibo_last_alc_attempt_at';

// 12 days proactive renewal, 30 days ALC lifetime, 1 day retry cooldown.
const ALC_RENEW_INTERVAL_MS: number = 12 * 24 * 60 * 60 * 1000;
const ALC_LIFETIME_MS: number = 30 * 24 * 60 * 60 * 1000;
const ALC_RENEW_RETRY_MS: number = 24 * 60 * 60 * 1000;

/** Signal consumed by the hidden AlcRenewWeb component to start a renewal pass. */
export const ALC_RENEW_TRIGGER_KEY: string = 'alcRenewTrigger';

const SSO_LOGIN_URL: string = 'https://login.sina.com.cn/sso/login.php';
const SSO_TARGET: string = 'https://weibo.com/';
const CLIENT_VERSION: string = '4119';
const DESKTOP_UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
const MOBILE_UA: string =
  'Mozilla/5.0 (Linux; HarmonyOS) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36 WeiboPura/1.0';

/**
 * Owns the long-lived ALC/ALF session: collects cookies from every Weibo
 * domain, keeps only the persistent login tickets, decides when to renew, and
 * drives the hidden WebView SSO replay.
 */
export class WeiboAlcRenewManager {
  private static instance: WeiboAlcRenewManager | null = null;
  private initialized: boolean = false;
  private renewing: boolean = false;

  static getInstance(): WeiboAlcRenewManager {
    if (WeiboAlcRenewManager.instance === null) {
      WeiboAlcRenewManager.instance = new WeiboAlcRenewManager();
    }
    return WeiboAlcRenewManager.instance;
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    await CacheManager.getInstance().init(context);
    this.initialized = true;
  }

  private static mergeInto(base: string, incoming: string): string {
    const map: Map<string, string> = new Map<string, string>();
    const feed = (raw: string): void => {
      const parts: string[] = raw.split(';');
      for (const part of parts) {
        const trimmed: string = part.trim();
        if (trimmed.length === 0) {
          continue;
        }
        const eq: number = trimmed.indexOf('=');
        if (eq <= 0) {
          continue;
        }
        map.set(trimmed.substring(0, eq).trim(), trimmed.substring(eq + 1).trim());
      }
    };
    feed(base);
    feed(incoming);
    const result: string[] = [];
    map.forEach((value: string, key: string): void => {
      result.push(key + '=' + value);
    });
    return result.join('; ');
  }

  /**
   * Collect cookies for all Weibo domains from the WebView jar and merge them
   * into one string. Called right after a visible login so the long-lived
   * ALF/ALC (which live on .weibo.com / login.sina.com.cn) are not lost - the
   * old code only read m.weibo.cn and therefore never kept them.
   */
  collectFromWebview(): string {
    let merged: string = '';
    for (const domain of ALL_COOKIE_DOMAINS) {
      try {
        const cookie: string = webview.WebCookieManager.fetchCookieSync(domain, false);
        if (cookie.length > 0) {
          merged = WeiboAlcRenewManager.mergeInto(merged, cookie);
        }
      } catch (error) {
        // A domain without cookies simply contributes nothing.
      }
    }
    return merged;
  }

  /**
   * Collect ONLY the desktop-domain (.weibo.com) cookies. fetchCookieSync on
   * weibo.com returns just that domain's SUB, which is the one required by
   * weibo.com/ajax/* endpoints. Never merged with the mobile domain here.
   */
  collectDesktopCookie(): string {
    let merged: string = '';
    for (const domain of WEB_COOKIE_DOMAINS) {
      try {
        const cookie: string = webview.WebCookieManager.fetchCookieSync(domain, false);
        if (cookie.length > 0) {
          merged = WeiboAlcRenewManager.mergeInto(merged, cookie);
        }
      } catch (error) {
        // A domain without cookies simply contributes nothing.
      }
    }
    return merged;
  }

  /** Collect ONLY the mobile-domain (.weibo.cn) cookies for m.weibo.cn APIs. */
  collectMobileCookie(): string {
    let merged: string = '';
    for (const domain of MOBILE_COOKIE_DOMAINS) {
      try {
        const cookie: string = webview.WebCookieManager.fetchCookieSync(domain, false);
        if (cookie.length > 0) {
          merged = WeiboAlcRenewManager.mergeInto(merged, cookie);
        }
      } catch (error) {
        // A domain without cookies simply contributes nothing.
      }
    }
    return merged;
  }

  /** Push a saved cookie string back into the WebView jar before replaying SSO. */
  injectToWebview(cookie: string): void {
    if (cookie.length === 0) {
      return;
    }
    for (const domain of ALL_COOKIE_DOMAINS) {
      try {
        // includeHttpOnly=true is required: ALF/ALC are HttpOnly cookies.
        webview.WebCookieManager.configCookieSync(domain, cookie, false, true);
      } catch (error) {
        // Setting an irrelevant cookie on a domain is harmless; keep going.
      }
    }
  }

  hasAlcTicket(cookie: string): boolean {
    return /(?:^|;\s*)ALC=/.test(cookie) || /(?:^|;\s*)ALF=/.test(cookie);
  }

  /** Extract the SUB value only, so renewal can detect a genuinely fresh ticket. */
  static subValue(cookie: string): string {
    const match: RegExpMatchArray | null = cookie.match(/(?:^|;\s*)SUB=([^;]+)/);
    return match === null ? '' : match[1].trim();
  }

  private async readAt(key: string): Promise<number> {
    const raw: string | undefined = await CacheManager.getInstance().get(key);
    if (raw === undefined || raw.length === 0) {
      return 0;
    }
    const value: number = Number(raw);
    return Number.isFinite(value) ? value : 0;
  }

  private async writeAt(key: string, value: number): Promise<void> {
    await CacheManager.getInstance().put(key, String(value));
  }

  getLastAlcRenewAt(): Promise<number> {
    return this.readAt(LAST_ALC_RENEW_KEY);
  }

  getLastAlcAttemptAt(): Promise<number> {
    return this.readAt(LAST_ALC_ATTEMPT_KEY);
  }

  setLastAlcRenewAt(value: number): Promise<void> {
    return this.writeAt(LAST_ALC_RENEW_KEY, value);
  }

  setLastAlcAttemptAt(value: number): Promise<void> {
    return this.writeAt(LAST_ALC_ATTEMPT_KEY, value);
  }

  /**
   * Decide whether a proactive renewal is due. Renew when a long-lived ticket
   * exists, is younger than its lifetime, at least 12 days passed since the
   * last successful renewal, and no attempt happened in the last day.
   */
  async maybeRenew(): Promise<boolean> {
    if (!this.initialized) {
      return false;
    }
    const cookie: string = WeiboAuthManager.getInstance().getCookie();
    if (!this.hasAlcTicket(cookie)) {
      return false;
    }
    const now: number = Date.now();
    const lastRenew: number = await this.getLastAlcRenewAt();
    if (lastRenew > 0 && now - lastRenew < ALC_RENEW_INTERVAL_MS) {
      return false;
    }
    if (lastRenew > 0 && now - lastRenew >= ALC_LIFETIME_MS) {
      // Ticket is beyond its usable lifetime; a WebView replay cannot help.
      return false;
    }
    const lastAttempt: number = await this.getLastAlcAttemptAt();
    if (lastAttempt > 0 && now - lastAttempt < ALC_RENEW_RETRY_MS) {
      return false;
    }
    return this.trigger();
  }

  /** Force a renewal attempt (used at login and on auth failure). */
  async trigger(): Promise<boolean> {
    if (this.renewing) {
      return false;
    }
    const cookie: string = WeiboAuthManager.getInstance().getCookie();
    if (cookie.length === 0) {
      return false;
    }
    this.renewing = true;
    await this.setLastAlcAttemptAt(Date.now());
    try {
      this.injectToWebview(cookie);
      AppStorage.setOrCreate<number>(ALC_RENEW_TRIGGER_KEY, Date.now());
      return true;
    } finally {
      // The hidden component clears this when its pass finishes; the guard
      // here only prevents duplicate triggers before it starts.
      setTimeout((): void => {
        this.renewing = false;
      }, 8000);
    }
  }

  getDesktopUserAgent(): string {
    return DESKTOP_UA;
  }

  getMobileUserAgent(): string {
    return MOBILE_UA;
  }

  /** First SSO leg: exchange ALC/ALF for a fresh SUB via the passport chain. */
  buildFirstLegUrl(): string {
    return SSO_LOGIN_URL +
      '?url=' + encodeURIComponent(SSO_TARGET) +
      '&_rand=' + Date.now() +
      '&gateway=1&service=miniblog&entry=miniblog' +
      '&useticket=1&returntype=META&sudaref=&_client_version=' + CLIENT_VERSION;
  }

  getMobileLegUrl(): string {
    return 'https://m.weibo.cn/';
  }

  /**
   * Finish a renewal pass: merge freshly collected cookies into the saved
   * session, persist only if a SUB is present, and record the success time.
   */
  async finish(collected: string): Promise<boolean> {
    this.renewing = false;
    if (collected.length === 0 || !collected.includes('SUB=')) {
      return false;
    }
    const auth: WeiboAuthManager = WeiboAuthManager.getInstance();

    // Keep the primary cookie clean. The upstream client uses ONE m.weibo.cn
    // cookie on both mobile and desktop endpoints; merging multiple domains
    // here lets a passport/sina temporary SUB overwrite the real login SUB and
    // breaks every weibo.com/ajax/* call (ok=-100). Only refresh when the
    // WebView actually produced a single m.weibo.cn cookie with a SUB.
    const freshMobile: string = this.collectMobileCookie();
    if (freshMobile.length > 0 && freshMobile.includes('SUB=')) {
      await auth.setCookie(freshMobile);
    }

    // Collect the desktop-domain SUB separately. Merging all domains by name
    // lets m.weibo.cn's SUB overwrite weibo.com's SUB, which is exactly the
    // bug that made every weibo.com/ajax/* call return ok=-100.
    const freshDesktop: string = this.collectDesktopCookie();
    const freshDesktopSub: string = WeiboAlcRenewManager.subValue(freshDesktop);
    if (freshDesktopSub.length === 0) {
      return false;
    }
    const oldDesktopSub: string = WeiboAlcRenewManager.subValue(auth.getDesktopCookie());

    // Critical: the SSO replay often cannot mint a fresh SUB when the account
    // is rejected at the desktop domain (ok=-100). In that case the hidden
    // WebView simply re-collects the SAME injected stale SUB. Bumping
    // weiboAuthTick then reloads the failing page, which calls
    // tryRenewOnAuthFailure again -> an endless refresh loop (user saw the
    // page "spinning forever"). Only treat renewal as success when the DESKTOP
    // SUB value actually changed. Otherwise do NOT bump the tick, so the UI
    // keeps the clear inline error instead of looping.
    if (freshDesktopSub === oldDesktopSub) {
      return false;
    }
    await auth.setDesktopCookie(freshDesktop);
    await this.setLastAlcRenewAt(Date.now());
    AppStorage.setOrCreate<number>('weiboAuthTick', (AppStorage.get<number>('weiboAuthTick') ?? 0) + 1);
    return true;
  }
}
