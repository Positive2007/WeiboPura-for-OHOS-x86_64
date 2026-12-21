/**
 * Ephemeral anonymous session obtained from the visible Web runtime.
 * It is deliberately never written to CacheManager: closing the process or
 * destroying the incognito Web component discards it.
 */
export class WeiboVisitorSession {
  private static instance: WeiboVisitorSession | null = null;
  private cookie: string = '';

  static getInstance(): WeiboVisitorSession {
    if (WeiboVisitorSession.instance === null) {
      WeiboVisitorSession.instance = new WeiboVisitorSession();
    }
    return WeiboVisitorSession.instance;
  }

  update(cookie: string): void {
    const cleanCookie: string = cookie.trim();
    // The anonymous visitor handshake (genvisitor2) issues only SUB/SUBP — it
    // has no XSRF-TOKEN. Requiring one here discarded every valid visitor
    // cookie, so public endpoints (recommend/search/profile/detail) fell back
    // to no cookie and returned ok:-100 / "接口暂不可用". Accept any cookie
    // carrying a visitor SUB; the account cookie live in WeiboAuthManager.
    if (/(?:^|;\s*)SUB=/.test(cleanCookie)) {
      this.cookie = cleanCookie;
    }
  }

  getCookie(): string {
    return this.cookie;
  }

  isReady(): boolean {
    return this.cookie.length > 0;
  }

  clear(): void {
    this.cookie = '';
  }
}
