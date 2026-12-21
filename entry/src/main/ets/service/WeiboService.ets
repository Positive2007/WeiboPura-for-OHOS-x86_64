import { formatWeiboTime, stripHtml } from '../common/Constants';
import { rcp } from '../compat/rcp';
import { WeiboHttpClient } from '../network/WeiboHttpClient';
import { WeiboArticleCard, WeiboChatMessage, WeiboChatSession, WeiboComment, WeiboCommentsPage, WeiboHotTopic, WeiboNotification, WeiboPost, WeiboSuggestion, WeiboTimelinePage, WeiboUser } from '../model/WeiboModel';
import { WeiboAuthManager } from './WeiboAuthManager';
import { WeiboVisitorSession } from './WeiboVisitorSession';
import { WeiboAlcRenewManager } from './WeiboAlcRenewManager';

interface WeiboApiResponse {
  ok?: number;
  msg?: string;
  // Desktop ajax endpoints use `message` (not `msg`) for errors and `url` for
  // the SSO/login redirect. Reading only `msg` swallowed every real error and
  // turned it into a generic "接口暂不可用".
  message?: string;
  url?: string;
  data?: WeiboResponseData;
}

/** The mobile status endpoint returns a post directly in its data field. */
interface WeiboStatusApiResponse {
  ok?: number;
  data?: WeiboPostJson;
}

/** Authenticated mobile configuration exposes the UID for the current Cookie. */
interface WeiboConfigResponse {
  ok?: number;
  msg?: string;
  data?: WeiboConfigData;
}

interface WeiboConfigData {
  login?: boolean;
  uid?: string;
}

/** Desktop web's authenticated friends feed is not wrapped in a `data` object. */
interface WeiboFollowingTimelineResponse {
  ok?: number;
  msg?: string;
  message?: string;
  url?: string;
  statuses?: WeiboPostJson[];
  max_id?: string | number;
}

/** Desktop message-center responses. Each type has its own data-list key:
 *  @me -> data.statuses[], comments -> data.comments[], likes -> data.attitudes[]. */
interface WeiboNotificationJson {
  id?: string | number;
  created_at?: string;
  text?: string;
  raw_text?: string;
  user?: WeiboUserJson;
  sender?: WeiboUserJson;
  status?: WeiboPostJson;
  mid?: string | number;
  idstr?: string;
  // Comment notices nest the author under `user` and the source post under `status`.
  // Attitude notices may expose the object as `object_id` / `object_title`.
  object_id?: string | number;
  object_title?: string;
}
interface WeiboNotificationDataJson {
  statuses?: WeiboNotificationJson[];
  comments?: WeiboNotificationJson[];
  attitudes?: WeiboNotificationJson[];
  items?: WeiboNotificationJson[];
}
interface WeiboNotificationResponse {
  ok?: number;
  msg?: string;
  message?: string;
  url?: string;
  data?: WeiboNotificationDataJson;
}

interface WeiboChatTextJson {
  text?: string;
}

/** m.weibo.cn/message/msglist: one entry per DM, group chat or system notice. */
interface WeiboChatSessionJson {
  id?: string | number;
  user?: WeiboUserJson;
  group?: WeiboUserJson;
  chat_group?: WeiboUserJson;
  text?: string | WeiboChatTextJson;
  created_at?: string | number;
  unread?: string | number;
  scheme?: string;
}

interface WeiboChatListDataJson {
  list?: WeiboChatSessionJson[];
  msgs?: WeiboChatSessionJson[];
}

interface WeiboChatListResponse {
  ok?: number;
  msg?: string;
  message?: string;
  data?: WeiboChatSessionJson[] | WeiboChatListDataJson;
}

/** m.weibo.cn/api/chat/list and /api/groupchat/list share this message shape. */
interface WeiboChatMessageJson {
  id?: string | number;
  mid?: string | number;
  sender_id?: string | number;
  from?: string | number;
  text?: string | WeiboChatTextJson;
  content?: string;
  created_at?: string | number;
  media_type?: string | number;
  thumbnail_pic?: string;
  bmiddle_pic?: string;
  original_pic?: string;
  user?: WeiboUserJson;
  sender?: WeiboUserJson;
}

interface WeiboChatMessagesDataJson {
  msgs?: WeiboChatMessageJson[];
  users?: WeiboUserJson[] | Record<string, WeiboUserJson>;
}

interface WeiboChatMessagesResponse {
  ok?: number;
  msg?: string;
  message?: string;
  error?: string;
  data?: WeiboChatMessagesDataJson;
}

interface WeiboResponseData {
  cards?: WeiboCardJson[];
  userInfo?: WeiboUserJson;
  data?: WeiboCommentJson[];
  max_id?: string;
  realtime?: WeiboHotTopicJson[];
  hotquery?: WeiboSuggestionJson[];
}

interface WeiboHotTopicJson {
  rank?: number;
  realpos?: number;
  word?: string;
  num?: number;
  label_name?: string;
  word_scheme?: string;
}

interface WeiboSuggestionJson {
  suggestion?: string;
  count?: number;
  top_flag?: number;
}

interface WeiboCardJson {
  card_type?: number;
  mblog?: WeiboPostJson;
  card_group?: WeiboCardJson[];
}

interface WeiboUserJson {
  /** Weibo returns numeric IDs on some timeline surfaces and strings on others. */
  id?: string | number;
  screen_name?: string;
  description?: string;
  avatar_hd?: string;
  avatar_large?: string;
  profile_image_url?: string;
  cover_image_phone?: string;
  followers_count?: string | number;
  follow_count?: string | number;
  statuses_count?: string | number;
  verified?: boolean;
  verified_reason?: string;
}

interface WeiboPictureJson {
  url?: string;
  large?: WeiboPictureSizeJson;
  largest?: WeiboPictureSizeJson;
  mw2000?: WeiboPictureSizeJson;
  original?: WeiboPictureSizeJson;
}

interface WeiboPictureSizeJson {
  url?: string;
}

/** The video URL variants used by the mobile status API. */
interface WeiboVideoUrlsJson {
  mp4_1080p_60fps?: string;
  mp4_1080p_mp4?: string;
  mp4_hd_mp4?: string;
  mp4_720p_mp4?: string;
  mp4_sd_mp4?: string;
  mp4_ld_mp4?: string;
}

interface WeiboVideoMediaInfoJson {
  stream_url_hd?: string;
  stream_url?: string;
  stream_url_h5?: string;
  mp4_hd_mp4?: string;
  mp4_720p_mp4?: string;
}

interface WeiboPagePictureJson {
  url?: string;
}

interface WeiboPageInfoJson {
  type?: string;
  urls?: WeiboVideoUrlsJson;
  media_info?: WeiboVideoMediaInfoJson;
  page_pic?: WeiboPagePictureJson;
  page_title?: string;
  content1?: string;
  content2?: string;
  object_title?: string;
  object_summary?: string;
  author?: string;
}

interface WeiboPostJson {
  /** Desktop timelines may use numbers while mobile endpoints use strings. */
  id?: string | number;
  mid?: string | number;
  text?: string;
  created_at?: string;
  source?: string;
  attitudes_count?: number;
  comments_count?: number;
  reposts_count?: number;
  attitudes_status?: number;
  user?: WeiboUserJson;
  pics?: WeiboPictureJson[];
  page_info?: WeiboPageInfoJson;
  video_url?: string;
  thumbnail_pic?: string;
  retweeted_status?: WeiboPostJson;
}

interface WeiboCommentJson {
  id?: string;
  text?: string;
  created_at?: string;
  like_count?: number;
  user?: WeiboUserJson;
}

/**
 * Adapter for public mobile containers and user-initiated post actions.
 * Endpoint responses are deliberately mapped to small app-owned models, so UI
 * code is insulated from undocumented response-shape changes.
 */
export class WeiboService {
  private static instance: WeiboService | null = null;
  private recentPost: WeiboPost | null = null;
  /** One detail page can consume the comment request already started by its card. */
  private recentCommentsPostId: string = '';
  private recentComments: WeiboCommentsPage | null = null;
  private pendingCommentsPostId: string = '';
  private pendingComments: Promise<WeiboCommentsPage> | null = null;

  static getInstance(): WeiboService {
    if (WeiboService.instance === null) {
      WeiboService.instance = new WeiboService();
    }
    return WeiboService.instance;
  }

  /** Warms the API 24 RCP connection while local auth/settings initialization is running. */
  preconnectTimeline(): void {
    WeiboHttpClient.preconnectMobile();
  }

  async fetchUserProfile(userId: string): Promise<WeiboUser> {
    const escapedUserId: string = encodeURIComponent(userId.trim());
    const raw: string = await this.get(`https://m.weibo.cn/api/container/getIndex?containerid=100505${escapedUserId}`);
    const response: WeiboApiResponse = this.parseResponse(raw);
    const user: WeiboUserJson | undefined = response.data?.userInfo;
    if (user === undefined) {
      throw new Error('微博没有返回用户资料');
    }
    return this.toUser(user);
  }

  /** Resolve the profile, including the HD avatar, for the account in the saved Cookie. */
  async fetchCurrentUserProfile(): Promise<WeiboUser> {
    const cookie: string = this.requireAccountCookie();
    const raw: string = await WeiboHttpClient.get('https://m.weibo.cn/api/config', cookie);
    let config: WeiboConfigResponse;
    try {
      config = JSON.parse(raw) as WeiboConfigResponse;
    } catch (error) {
      throw new Error('微博返回了无法解析的登录资料');
    }
    const data: WeiboConfigData | undefined = config.data;
    const uid: string = data?.uid?.trim() ?? '';
    if (config.ok !== 1 || data === undefined || !data.login || uid.length === 0) {
      const message: string = config.msg?.trim() ?? '';
      throw new Error(message.length > 0 ? message : '微博未接受当前登录态，请重新登录后再试');
    }
    return await this.fetchUserProfile(uid);
  }

  async fetchUserTimeline(userId: string, page: number): Promise<WeiboPost[]> {
    const escapedUserId: string = encodeURIComponent(userId.trim());
    const safePage: number = page < 1 ? 1 : page;
    const raw: string = await this.get(
      `https://m.weibo.cn/api/container/getIndex?containerid=230413${escapedUserId}&page=${safePage}&count=20`);
    const response: WeiboApiResponse = this.parseResponse(raw);
    const cards: WeiboCardJson[] = response.data?.cards ?? [];
    const posts: WeiboPost[] = [];
    for (let index: number = 0; index < cards.length; index++) {
      const card: WeiboCardJson = cards[index];
      if (card.card_type === 9 && card.mblog !== undefined) {
        posts.push(this.toPost(card.mblog));
      }
    }
    return posts;
  }

  /** Public recommendation timeline used by the first tab. */
  async fetchRecommendTimeline(page: number): Promise<WeiboPost[]> {
    const safePage: number = page < 1 ? 1 : page;
    const raw: string = await this.get(
      `https://m.weibo.cn/api/container/getIndex?containerid=102803&page=${safePage}`);
    return this.postsFromResponse(raw);
  }

  /**
   * Resolve the current account's numeric uid from the authenticated mobile
   * config. The desktop "following" timeline requires it to build `list_id`.
   * Returns an empty string when the session is not a valid login.
   */
  private async resolveCurrentUid(cookie: string): Promise<string> {
    try {
      const raw: string = await WeiboHttpClient.get('https://m.weibo.cn/api/config', cookie);
      const config: WeiboConfigResponse = JSON.parse(raw) as WeiboConfigResponse;
      return config.data?.uid?.trim() ?? '';
    } catch (error) {
      return '';
    }
  }

  /**
   * The logged-in account's following timeline.
   * Endpoint/parameters follow the working View 1.7.0 client: the "following"
   * tab uses `unreadfriendstimeline` with `list_id=10001{uid}`, while
   * `friendstimeline` is the separate "latest" feed. WeiboPura previously
   * called friendstimeline without the required `list_id`, so the server
   * rejected it as "接口不可用".
   */
  async fetchFollowingTimeline(maxId: string): Promise<WeiboTimelinePage> {
    const cookie: string = this.requireAccountCookie();
    const cursor: string = maxId.trim().length > 0 ? maxId.trim() : '0';
    const uid: string = await this.resolveCurrentUid(cookie);
    // Primary: the SAME endpoint the upstream mobile client uses. It calls
    // weibo.com/ajax/feed/friendstimeline with the single m.weibo.cn login
    // cookie and works. The earlier unreadfriendstimeline + list_id variant
    // came from the View endpoint list and returned ok=-100 on x86.
    let primaryMessage: string = '微博关注动态接口暂不可用，请稍后重试';
    try {
      const raw: string = await WeiboHttpClient.getDesktop(
        `https://weibo.com/ajax/feed/friendstimeline?count=20&max_id=${encodeURIComponent(cursor)}`,
        cookie);
      return this.followingPageFromResponse(raw, cursor);
    } catch (primaryError) {
      primaryMessage = (primaryError as Error).message ?? primaryMessage;
      // x86 容灾：桌面 /ajax/feed/* 需要 .weibo.com 域登录态（实测访客 SUB 返回
      // 403 {"ok":0,"message":"请登录后使用"}）。回退到移动端关注容器，用同一
      // 账号 Cookie 读取。容器 ID 必须是 `231093_-_selffollowed`；裸 `231093`
      // 实测返回 ok:0「这里还没有内容」。
      let mobileMessage: string = '';
      try {
        const mobileRaw: string = await WeiboHttpClient.get(
          `https://m.weibo.cn/api/container/getIndex?containerid=231093_-_selffollowed&page=1`, cookie);
        const posts: WeiboPost[] = this.postsFromResponse(mobileRaw);
        if (posts.length > 0) {
          return { items: posts, nextMaxId: '', hasMore: false };
        }
        mobileMessage = '移动端关注容器为空';
      } catch (mobileError) {
        mobileMessage = (mobileError as Error).message ?? '移动端关注容器请求失败';
      }
      // 明确的诊断：把服务端真实错误、uid、Cookie 关键字段有无都暴露出来，
      // 不再吞成「接口暂不可用」。
      const cookieDiag: string = this.cookieDiagnostics(cookie);
      const detail: string = `uid=${uid || '无'} | ${cookieDiag} | 桌面:${primaryMessage} | 移动:${mobileMessage}`;
      this.tryRenewOnAuthFailure();
      throw new Error(`关注动态读取失败（${detail}）`);
    }
  }

  /** Non-secret Cookie field report for diagnostics: field presence only, never values. */
  private cookieDiagnostics(cookie: string): string {
    const fields: string[] = ['SUB', 'SUBP', 'XSRF-TOKEN', 'ALC', 'ALF', 'SSOLoginState', 'SCF'];
    const present: string[] = [];
    const absent: string[] = [];
    for (const field of fields) {
      const pattern: RegExp = new RegExp('(?:^|;\\s*)' + field.replace('-', '\\-') + '=');
      if (pattern.test(cookie)) {
        present.push(field);
      } else {
        absent.push(field);
      }
    }
    return `Cookie有[${present.join(',') || '无'}] 缺[${absent.join(',') || '无'}]`;
  }

  /**
   * Search posts through Weibo's mobile search container. It uses the same
   * account-or-visitor session as the timeline, so public results work before
   * login and a saved Cookie can return the user's normal search results.
   */
  async fetchSearchPosts(query: string, page: number): Promise<WeiboPost[]> {
    const cleanQuery: string = query.trim();
    if (cleanQuery.length === 0) {
      return [];
    }
    const safePage: number = page < 1 ? 1 : page;
    const containerId: string = `100103type%3D1%26q%3D${encodeURIComponent(cleanQuery)}`;
    const raw: string = await this.get(
      `https://m.weibo.cn/api/container/getIndex?containerid=${containerId}&page_type=searchall&page=${safePage}`);
    return this.postsFromResponse(raw);
  }

  /**
   * Resolves a single post for a routed detail page. The in-memory copy makes
   * the transition immediate; this endpoint is the fallback after recreation.
   */
  async fetchPost(postId: string): Promise<WeiboPost> {
    const id: string = postId.trim();
    if (id.length === 0) {
      throw new Error('微博信息不完整，无法打开详情');
    }
    const raw: string = await this.get(`https://m.weibo.cn/statuses/show?id=${encodeURIComponent(id)}`);
    this.parseResponse(raw);
    const response: WeiboStatusApiResponse = JSON.parse(raw) as WeiboStatusApiResponse;
    if (response.data === undefined) {
      throw new Error('微博没有返回帖子详情');
    }
    const post: WeiboPost = this.toPost(response.data);
    this.recentPost = post;
    return post;
  }

  rememberPost(post: WeiboPost): void {
    this.recentPost = post;
  }

  getRememberedPost(postId: string): WeiboPost | null {
    if (this.recentPost === null || this.recentPost.id !== postId) {
      return null;
    }
    return this.recentPost;
  }

  async fetchComments(postId: string, page: number): Promise<WeiboCommentsPage> {
    const id: string = postId.trim();
    const safePage: number = page < 1 ? 1 : page;
    if (safePage === 1 && this.recentComments !== null && this.recentCommentsPostId === id) {
      return this.recentComments;
    }
    if (safePage === 1 && this.pendingComments !== null && this.pendingCommentsPostId === id) {
      return await this.pendingComments;
    }
    const request: Promise<WeiboCommentsPage> = this.fetchCommentsPage(id, safePage);
    if (safePage !== 1) {
      return await request;
    }
    this.pendingCommentsPostId = id;
    this.pendingComments = request;
    try {
      const result: WeiboCommentsPage = await request;
      this.recentCommentsPostId = id;
      this.recentComments = result;
      return result;
    } finally {
      if (this.pendingCommentsPostId === id) {
        this.pendingCommentsPostId = '';
        this.pendingComments = null;
      }
    }
  }

  /** Starts comments during the route transition; failures remain silent until the detail page needs them. */
  prefetchComments(postId: string): void {
    const id: string = postId.trim();
    if (id.length === 0 || (this.recentComments !== null && this.recentCommentsPostId === id)
      || (this.pendingComments !== null && this.pendingCommentsPostId === id)) {
      return;
    }
    const task: Promise<WeiboCommentsPage> = this.fetchComments(id, 1);
    task.then(
      (): void => {},
      (): void => {}
    );
  }

  private async fetchCommentsPage(postId: string, page: number): Promise<WeiboCommentsPage> {
    const raw: string = await this.get(
      `https://m.weibo.cn/api/comments/show?id=${encodeURIComponent(postId)}&page=${page}`);
    const response: WeiboApiResponse = this.parseResponse(raw);
    const source: WeiboCommentJson[] = response.data?.data ?? [];
    const items: WeiboComment[] = [];
    for (let index: number = 0; index < source.length; index++) {
      items.push(this.toComment(source[index]));
    }
    const maxId: string = response.data?.max_id ?? '';
    return { items: items, nextMaxId: maxId, hasMore: maxId.length > 0 && maxId !== '0' };
  }

  /** Like or cancel a like. This is never called automatically. */
  async setLike(postId: string, like: boolean): Promise<void> {
    const id: string = postId.trim();
    const cookie: string = this.requireAccountCookie();
    if (id.length === 0) {
      throw new Error('微博信息不完整，无法点赞');
    }
    const form: rcp.Form = new rcp.Form({ id: id });
    form.keys = ['id'];
    const endpoint: string = like
      ? 'https://weibo.com/ajax/statuses/setLike'
      : 'https://weibo.com/ajax/statuses/cancelLike';
    const raw: string = await WeiboHttpClient.postForm(endpoint, cookie, form);
    this.parseResponse(raw);
  }

  /** Publish one user-authored comment after the user presses Send. */
  async publishComment(postId: string, content: string): Promise<void> {
    const id: string = postId.trim();
    const cleanContent: string = content.trim();
    const cookie: string = this.requireAccountCookie();
    if (id.length === 0 || cleanContent.length === 0) {
      throw new Error('评论内容不能为空');
    }
    const form: rcp.Form = new rcp.Form({ id: id, content: cleanContent });
    form.keys = ['id', 'content'];
    const raw: string = await WeiboHttpClient.postForm('https://m.weibo.cn/api/comments/create', cookie, form);
    this.parseResponse(raw);
  }

  /**
   * Message-center notifications for the logged-in account.
   * type: 0 = @me, 1 = comments on my posts, 2 = likes.
   * Endpoints follow the working View 1.7.0 client (verified reachable: HTTP 200):
   *   @me     GET weibo.com/ajax/statuses/mentions   -> data.statuses[]
   *   comment GET weibo.com/ajax/message/cmt         -> data.comments[]
   *   like    GET weibo.com/ajax/message/attitudes   -> data.attitudes[]
   * WeiboPura previously called /message/mentionsAt and /message/mentionsCmt,
   * which are dead paths (HTTP 404) on the current server.
   */
  async fetchNotifications(type: number): Promise<WeiboNotification[]> {
    const cookie: string = this.requireAccountCookie();
    const endpoints: string[] = [
      'https://weibo.com/ajax/statuses/mentions',
      'https://weibo.com/ajax/message/cmt',
      'https://weibo.com/ajax/message/attitudes',
    ];
    const dataKeys: string[] = ['statuses', 'comments', 'attitudes'];
    const safeType: number = type >= 0 && type < endpoints.length ? type : 0;
    const raw: string = await WeiboHttpClient.getDesktop(`${endpoints[safeType]}?page=1`, cookie);
    // Detect the visitor-SSO HTML redirect before JSON.parse so every HTML
    // response maps to a clear login error, not a parse failure.
    const trimmed: string = raw.trim();
    if (trimmed.startsWith('<') || trimmed.includes('visitor.passport.weibo.cn')
      || trimmed.includes('passport.weibo.com')) {
      this.tryRenewOnAuthFailure();
      throw new Error('微博未接受当前登录态，请重新登录或更新 Cookie 后重试');
    }
    let response: WeiboNotificationResponse;
    try {
      response = JSON.parse(raw) as WeiboNotificationResponse;
    } catch (error) {
      throw new Error('微博消息数据解析失败');
    }
    if (response.ok !== 1) {
      // Desktop ajax uses `message`; ok:-100 + url=login.php means the SUB was
      // rejected (expired or wrong-domain). Surface it instead of a generic hint.
      const message: string = (response.message ?? response.msg ?? '').trim();
      const url: string = response.url ?? '';
      this.tryRenewOnAuthFailure();
      if (response.ok === -100 || url.includes('login.php') || url.includes('passport')) {
        throw new Error(`微博未接受当前登录态（ok=${response.ok}${message.length > 0 ? '，' + message : ''}），请在“我的”里重新登录`);
      }
      const cookieDiag: string = this.cookieDiagnostics(cookie);
      throw new Error(`微博消息接口返回 ok=${response.ok}${message.length > 0 ? '，' + message : ''}（${cookieDiag}）`);
    }
    const data: WeiboNotificationDataJson = response.data ?? {};
    let items: WeiboNotificationJson[];
    if (safeType === 0) {
      items = data.statuses ?? [];
    } else if (safeType === 1) {
      items = data.comments ?? data.items ?? [];
    } else {
      items = data.attitudes ?? [];
    }
    const result: WeiboNotification[] = [];
    for (let index: number = 0; index < items.length; index++) {
      const item: WeiboNotificationJson = items[index];
      // @me notices are plain statuses; comment/like notices nest the source post.
      const source: WeiboPostJson | undefined = item.status;
      const user: WeiboUserJson = item.user ?? item.sender ?? (source?.user ?? {});
      const rawText: string = item.text ?? item.raw_text ?? source?.text ?? item.object_title ?? '';
      const text: string = stripHtml(rawText);
      const id: string = item.idstr ?? (item.id === undefined ? '' : `${item.id}`);
      const sourceId: string = item.mid !== undefined
        ? `${item.mid}`
        : (source?.id !== undefined ? `${source.id}` : (item.object_id === undefined ? '' : `${item.object_id}`));
      result.push({
        id: id,
        type: safeType,
        userName: user.screen_name ?? '',
        userAvatar: user.profile_image_url ?? '',
        text: text,
        time: formatWeiboTime(item.created_at ?? ''),
        sourcePostId: sourceId,
      });
    }
    return result;
  }

  /**
   * Conversation list shown beneath the @me/comment/like entries on the
   * phone client's Messages page. Endpoint verified from View 1.7.0:
   * GET m.weibo.cn/message/msglist?page=1 -> data[] of DM / group / system notices.
   */
  async fetchChatSessions(): Promise<WeiboChatSession[]> {
    const cookie: string = this.requireAccountCookie();
    const raw: string = await WeiboHttpClient.get('https://m.weibo.cn/message/msglist?page=1', cookie);
    const trimmed: string = raw.trim();
    if (trimmed.startsWith('<') || trimmed.includes('passport.weibo.com')) {
      throw new Error('微博未接受当前登录态，请重新登录后再试');
    }
    let response: WeiboChatListResponse;
    try {
      response = JSON.parse(raw) as WeiboChatListResponse;
    } catch (error) {
      throw new Error('微博会话列表解析失败');
    }
    if (response.ok !== 1) {
      const message: string = (response.msg ?? response.message ?? '').trim();
      throw new Error(message.length > 0 ? message : `微博会话列表返回 ok=${response.ok}`);
    }
    let items: WeiboChatSessionJson[] = [];
    if (Array.isArray(response.data)) {
      items = response.data;
    } else {
      items = response.data?.list ?? response.data?.msgs ?? [];
    }
    const result: WeiboChatSession[] = [];
    for (let index: number = 0; index < items.length; index++) {
      const item: WeiboChatSessionJson = items[index];
      const user: WeiboUserJson = item.user ?? item.group ?? item.chat_group ?? {};
      const scheme: string = item.scheme ?? '';
      // m.weibo.cn keeps group chats in `user` too; the scheme is the reliable
      // discriminator: /message/chat?gid=... vs /message/chat?uid=...
      const gidMatch: RegExpExecArray | null = /[?&]gid=(\d+)/.exec(scheme);
      const uidMatch: RegExpExecArray | null = /[?&]uid=(\d+)/.exec(scheme);
      const isGroup: boolean = gidMatch !== null || item.group !== undefined || item.chat_group !== undefined;
      const peerId: string = gidMatch !== null
        ? gidMatch[1]
        : (uidMatch !== null
          ? uidMatch[1]
          : (user.id === undefined ? (item.id === undefined ? '' : `${item.id}`) : `${user.id}`));
      const rawText: string = typeof item.text === 'string'
        ? item.text
        : (item.text?.text ?? '');
      const rawTime: string = typeof item.created_at === 'number'
        ? `${item.created_at}`
        : (item.created_at ?? '');
      const unread: number = typeof item.unread === 'number'
        ? item.unread
        : Number.parseInt(item.unread ?? '0', 10);
      const id: string = item.id === undefined ? '' : `${item.id}`;
      result.push({
        id: id,
        peerId: peerId,
        name: user.screen_name ?? '',
        avatar: user.profile_image_url ?? user.avatar_hd ?? user.avatar_large ?? '',
        text: stripHtml(rawText),
        time: formatWeiboTime(rawTime),
        unread: Number.isNaN(unread) ? 0 : unread,
        scheme: scheme,
        isGroup: isGroup,
      });
    }
    return result;
  }

  /**
   * Chat history. Paths and request parameters follow View 1.7.0:
   * GET m.weibo.cn/api/chat/list?uid=..&page=.. and
   * GET m.weibo.cn/api/groupchat/list?gid=..&count=20.
   * The View client walks data.msgs[] backwards, so we do the same to show
   * oldest messages first.
   */
  async fetchChatMessages(peerId: string, isGroup: boolean, page: number): Promise<WeiboChatMessage[]> {
    const peer: string = peerId.trim();
    if (peer.length === 0) {
      throw new Error('该会话没有可用的聊天对象 ID');
    }
    const cookie: string = this.requireAccountCookie();
    const safePage: number = page < 1 ? 1 : page;
    const url: string = isGroup
      ? `https://m.weibo.cn/api/groupchat/list?gid=${encodeURIComponent(peer)}&count=20`
      : `https://m.weibo.cn/api/chat/list?uid=${encodeURIComponent(peer)}&page=${safePage}`;
    const raw: string = await WeiboHttpClient.get(url, cookie);
    let response: WeiboChatMessagesResponse;
    try {
      response = JSON.parse(raw) as WeiboChatMessagesResponse;
    } catch (error) {
      throw new Error('聊天记录解析失败');
    }
    if (response.ok !== undefined && response.ok !== 1 && response.ok !== 0) {
      const message: string = (response.msg ?? response.message ?? response.error ?? '').trim();
      throw new Error(message.length > 0 ? message : `微博聊天接口返回 ok=${response.ok}`);
    }
    const source: WeiboChatMessageJson[] = response.data?.msgs ?? [];
    const users: WeiboUserJson[] | Record<string, WeiboUserJson> | undefined = response.data?.users;
    const currentUid: string = await this.resolveCurrentUid(cookie);
    const result: WeiboChatMessage[] = [];
    for (let index: number = source.length - 1; index >= 0; index--) {
      const item: WeiboChatMessageJson = source[index];
      const senderId: string = item.sender_id === undefined
        ? (item.from === undefined ? '' : `${item.from}`)
        : `${item.sender_id}`;
      const rawText: string = typeof item.text === 'string'
        ? item.text
        : (item.text?.text ?? item.content ?? '');
      const sender: WeiboUserJson = item.user ?? item.sender ?? this.userForId(users, senderId);
      const isSelf: boolean = currentUid.length > 0 && senderId === currentUid;
      const imageUrl: string = item.bmiddle_pic ?? item.thumbnail_pic ?? item.original_pic ?? '';
      const id: string = item.id === undefined
        ? (item.mid === undefined ? `${index}` : `${item.mid}`)
        : `${item.id}`;
      result.push({
        id: id,
        senderId: senderId,
        senderName: isSelf ? '我' : (sender.screen_name ?? ''),
        avatar: sender.profile_image_url ?? sender.avatar_hd ?? sender.avatar_large ?? '',
        text: stripHtml(rawText),
        time: formatWeiboTime(item.created_at === undefined ? '' : `${item.created_at}`),
        isSelf: isSelf,
        imageUrl: imageUrl,
      });
    }
    return result;
  }

  private userForId(users: WeiboUserJson[] | Record<string, WeiboUserJson> | undefined,
    id: string): WeiboUserJson {
    if (users === undefined || id.length === 0) {
      return {};
    }
    if (Array.isArray(users)) {
      for (let index: number = 0; index < users.length; index++) {
        const user: WeiboUserJson = users[index];
        if (user.id !== undefined && `${user.id}` === id) {
          return user;
        }
      }
      return {};
    }
    return (users as Record<string, WeiboUserJson>)[id] ?? {};
  }

  /** Send a DM or group message. Group form fields mirror View 1.7.0 exactly. */
  async sendChatMessage(peerId: string, isGroup: boolean, content: string): Promise<void> {
    const peer: string = peerId.trim();
    const text: string = content.trim();
    if (peer.length === 0) {
      throw new Error('该会话没有可用的聊天对象 ID');
    }
    if (text.length === 0) {
      throw new Error('请输入消息内容');
    }
    const cookie: string = this.requireAccountCookie();
    const form: rcp.Form = new rcp.Form();
    if (isGroup) {
      form.set('id', peer);
      form.set('content', text);
      form.set('media_type', '0');
      form.set('is_encoded', '0');
      form.set('annotations', encodeURIComponent('{"webchat":1}'));
    } else {
      form.set('uid', peer);
      form.set('content', text);
    }
    const url: string = isGroup
      ? 'https://api.weibo.com/webim/groupchat/send_message.json'
      : 'https://m.weibo.cn/api/chat/send';
    const raw: string = await WeiboHttpClient.postForm(url, cookie, form);
    if (!isGroup) {
      let response: WeiboChatMessagesResponse;
      try {
        response = JSON.parse(raw) as WeiboChatMessagesResponse;
      } catch (error) {
        throw new Error('发送结果解析失败');
      }
      if (response.ok !== 1) {
        const message: string = (response.msg ?? response.message ?? response.error ?? '').trim();
        throw new Error(message.length > 0 ? message : `发送失败 ok=${response.ok}`);
      }
    }
  }

  /**
   * Public hot-search board. It is intentionally kept separate from the mobile
   * session endpoints, so it can work without the user's account cookie.
   */
  async fetchHotTopics(limit: number): Promise<WeiboHotTopic[]> {
    const raw: string = await WeiboHttpClient.getDesktop('https://weibo.com/ajax/side/hotSearch');
    const response: WeiboApiResponse = this.parseResponse(raw);
    const source: WeiboHotTopicJson[] = response.data?.realtime ?? [];
    const result: WeiboHotTopic[] = [];
    const safeLimit: number = limit > 0 ? limit : source.length;
    for (let index: number = 0; index < source.length && index < safeLimit; index++) {
      const item: WeiboHotTopicJson = source[index];
      const word: string = item.word?.trim() ?? '';
      if (word.length === 0) {
        continue;
      }
      result.push({
        rank: item.rank ?? item.realpos ?? index + 1,
        word: word,
        heat: item.num ?? 0,
        label: item.label_name ?? '',
        query: item.word_scheme ?? word,
      });
    }
    return result;
  }

  /** Public search autocomplete. A full result page still requires a user session. */
  async fetchSuggestions(query: string, limit: number): Promise<WeiboSuggestion[]> {
    const cleanQuery: string = query.trim();
    if (cleanQuery.length === 0) {
      return [];
    }
    const raw: string = await WeiboHttpClient.getDesktop(
      `https://weibo.com/ajax/side/search?q=${encodeURIComponent(cleanQuery)}`);
    const response: WeiboApiResponse = this.parseResponse(raw);
    const source: WeiboSuggestionJson[] = response.data?.hotquery ?? [];
    const result: WeiboSuggestion[] = [];
    const safeLimit: number = limit > 0 ? limit : source.length;
    for (let index: number = 0; index < source.length && index < safeLimit; index++) {
      const item: WeiboSuggestionJson = source[index];
      const word: string = item.suggestion?.trim() ?? '';
      if (word.length > 0) {
        result.push({ word: word, count: item.count ?? 0, isHot: item.top_flag === 2 });
      }
    }
    return result;
  }

  private async get(url: string): Promise<string> {
    const accountCookie: string = WeiboAuthManager.getInstance().getCookie();
    const visitorCookie: string = WeiboVisitorSession.getInstance().getCookie();
    const cookie: string = accountCookie.length > 0 ? accountCookie : visitorCookie;
    return WeiboHttpClient.get(url, cookie);
  }

  private postsFromResponse(raw: string): WeiboPost[] {
    const response: WeiboApiResponse = this.parseResponse(raw);
    const cards: WeiboCardJson[] = response.data?.cards ?? [];
    const posts: WeiboPost[] = [];
    this.appendPostsFromCards(cards, posts);
    return posts;
  }

  private followingPageFromResponse(raw: string, requestedMaxId: string): WeiboTimelinePage {
    const trimmed: string = raw.trim();
    if (trimmed.startsWith('<!DOCTYPE') || trimmed.startsWith('<html') || trimmed.includes('passport.weibo.com')) {
      throw new Error('微博未接受当前登录态，请重新登录后再试');
    }
    let response: WeiboFollowingTimelineResponse;
    try {
      response = JSON.parse(raw) as WeiboFollowingTimelineResponse;
    } catch (error) {
      throw new Error('微博返回了无法解析的关注动态');
    }
    if (response.ok !== 1) {
      // Desktop ajax uses `message` (e.g. "请登录后使用"); mobile uses `msg`.
      const message: string = (response.message ?? response.msg ?? '').trim();
      const url: string = response.url ?? '';
      if (response.ok === -100 || url.includes('login.php') || url.includes('passport')) {
        this.tryRenewOnAuthFailure();
        throw new Error(`微博要求登录（ok=${response.ok}${message.length > 0 ? '，' + message : ''}），请重新登录`);
      }
      throw new Error(message.length > 0 ? message : `微博关注动态接口返回 ok=${response.ok}`);
    }
    const source: WeiboPostJson[] = response.statuses ?? [];
    const items: WeiboPost[] = [];
    for (let index: number = 0; index < source.length; index++) {
      items.push(this.toPost(source[index]));
    }
    const cursorValue: string | number | undefined = response.max_id;
    const nextMaxId: string = cursorValue === undefined ? '' : `${cursorValue}`;
    const hasMore: boolean = items.length > 0 && nextMaxId.length > 0
      && nextMaxId !== '0' && nextMaxId !== requestedMaxId;
    return { items: items, nextMaxId: nextMaxId, hasMore: hasMore };
  }

  private appendPostsFromCards(cards: WeiboCardJson[], posts: WeiboPost[]): void {
    for (let index: number = 0; index < cards.length; index++) {
      const card: WeiboCardJson = cards[index];
      if (card.mblog !== undefined && (card.card_type === 9 || card.card_type === undefined)) {
        posts.push(this.toPost(card.mblog));
      }
      const group: WeiboCardJson[] | undefined = card.card_group;
      if (group !== undefined) {
        this.appendPostsFromCards(group, posts);
      }
    }
  }

  private requireAccountCookie(): string {
    const cookie: string = WeiboAuthManager.getInstance().getCookie();
    if (!WeiboAuthManager.getInstance().hasCookie()) {
      throw new Error('请先在“我的”中粘贴你自己的微博登录 Cookie');
    }
    return cookie;
  }

  /**
   * A rejected login cookie (HTML/visitor redirect) may simply mean the short
   * SUB expired. Fire an ALC/ALF renewal in the background; on success the
   * weiboAuthTick bump makes the UI retry transparently.
   */
  private tryRenewOnAuthFailure(): void {
    // Intentionally a no-op on x86. An auth failure here used to trigger an
    // immediate SSO replay, which re-collected a domain-merged cookie, bumped
    // weiboAuthTick and reloaded the page -> "refresh forever" loop. Renewal
    // is owned solely by Index's periodic maybeRenew(); failures now surface a
    // stable inline error instead of spinning.
  }

  private parseResponse(raw: string): WeiboApiResponse {
    const trimmed: string = raw.trim();
    if (trimmed.startsWith('<!DOCTYPE') || trimmed.startsWith('<html') || trimmed.includes('visitor.passport.weibo.cn')) {
      this.tryRenewOnAuthFailure();
      throw new Error('微博未接受当前登录态，请重新登录后再试');
    }
    let response: WeiboApiResponse;
    try {
      response = JSON.parse(raw) as WeiboApiResponse;
    } catch (error) {
      throw new Error('微博返回了无法解析的数据');
    }
    if (response.ok !== 1) {
      const message: string = response.msg?.trim() ?? '';
      const url: string = response.url ?? '';
      if (url.includes('captcha')) {
        throw new Error('微博要求验证码，请在设置中更新 Cookie 后重试');
      }
      if (message.includes('登录') || message.includes('login') || url.includes('passport')) {
        this.tryRenewOnAuthFailure();
      }
      throw new Error(message.length > 0 ? message : '微博接口暂不可用，请稍后重试');
    }
    return response;
  }

  private toUser(source: WeiboUserJson): WeiboUser {
    const hdAvatar: string = source.avatar_hd?.trim() ?? '';
    const avatar: string = hdAvatar.length > 0 ? hdAvatar : (source.profile_image_url?.trim() ?? '');
    const rawId: string | number | undefined = source.id;
    const rawFollowersCount: string | number | undefined = source.followers_count;
    const rawFollowingCount: string | number | undefined = source.follow_count;
    const rawStatusesCount: string | number | undefined = source.statuses_count;
    const userId: string = rawId === undefined ? '' : `${rawId}`;
    const followersCount: string = rawFollowersCount === undefined ? '' : `${rawFollowersCount}`;
    const followingCount: number = rawFollowingCount === undefined ? 0 : Number(rawFollowingCount);
    const statusesCount: number = rawStatusesCount === undefined ? 0 : Number(rawStatusesCount);
    return {
      id: userId,
      screenName: source.screen_name ?? '',
      description: source.description ?? '',
      avatarUrl: avatar,
      coverUrl: source.cover_image_phone ?? '',
      followersCount: followersCount,
      followingCount: followingCount,
      statusesCount: statusesCount,
      verified: source.verified ?? false,
      verifiedReason: source.verified_reason ?? '',
    };
  }

  private toPost(source: WeiboPostJson): WeiboPost {
    const author: WeiboUser = this.toUser(source.user ?? {});
    const pictures: string[] = [];
    const pictureSource: WeiboPictureJson[] = source.pics ?? [];
    for (let index: number = 0; index < pictureSource.length; index++) {
      const picture: WeiboPictureJson = pictureSource[index];
      // The mobile endpoint normally returns the original file in `original`.
      // Keep high-quality fallbacks for cards whose original field is omitted.
      const imageUrl: string = picture.original?.url
        ?? picture.largest?.url
        ?? picture.mw2000?.url
        ?? picture.large?.url
        ?? picture.url
        ?? '';
      if (imageUrl.length > 0) {
        pictures.push(imageUrl);
      }
    }
    const pageInfo: WeiboPageInfoJson | undefined = source.page_info;
    const mediaInfo: WeiboVideoMediaInfoJson | undefined = pageInfo?.media_info;
    const videoUrls: WeiboVideoUrlsJson | undefined = pageInfo?.urls;
    const videoUrl: string = mediaInfo?.stream_url_hd
      ?? mediaInfo?.stream_url
      ?? videoUrls?.mp4_1080p_60fps
      ?? videoUrls?.mp4_1080p_mp4
      ?? videoUrls?.mp4_hd_mp4
      ?? mediaInfo?.mp4_hd_mp4
      ?? videoUrls?.mp4_720p_mp4
      ?? mediaInfo?.mp4_720p_mp4
      ?? videoUrls?.mp4_sd_mp4
      ?? videoUrls?.mp4_ld_mp4
      ?? source.video_url
      ?? '';
    // Article/link card: a headline article carries page_title/content1 + a page_pic cover.
    // Keep it as a structured card so the UI renders title + summary + cover instead of
    // stretching the cover into a fixed-height Cropped single image.
    const articleTitle: string = stripHtml(pageInfo?.page_title ?? pageInfo?.object_title ?? '');
    const articleSummary: string = stripHtml(pageInfo?.content1 ?? pageInfo?.content2 ?? pageInfo?.object_summary ?? '');
    const articleCover: string = pageInfo?.page_pic?.url ?? '';
    const hasArticle: boolean = (articleTitle.length > 0 || articleSummary.length > 0) && articleCover.length > 0;
    const article: WeiboArticleCard | null = hasArticle
      ? { title: articleTitle, summary: articleSummary, coverUrl: articleCover, source: pageInfo?.author ?? '' }
      : null;
    // When the pic is really an article cover, do not also treat it as a video poster.
    const videoCoverUrl: string = hasArticle ? (source.thumbnail_pic ?? '') : (articleCover.length > 0 ? articleCover : (source.thumbnail_pic ?? ''));
    const repostSource: WeiboPostJson | undefined = source.retweeted_status;
    const rawPostId: string | number | undefined = source.id ?? source.mid;
    const postId: string = rawPostId === undefined ? '' : `${rawPostId}`;
    return {
      id: postId,
      userId: author.id,
      userName: author.screenName,
      userAvatar: author.avatarUrl,
      text: stripHtml(source.text ?? ''),
      pictures: pictures,
      videoUrl: videoUrl,
      videoCoverUrl: videoCoverUrl,
      createdAt: formatWeiboTime(source.created_at ?? ''),
      source: stripHtml(source.source ?? ''),
      likeCount: source.attitudes_count ?? 0,
      commentCount: source.comments_count ?? 0,
      repostCount: source.reposts_count ?? 0,
      isLiked: source.attitudes_status === 1,
      repost: repostSource === undefined ? null : this.toPost(repostSource),
      article: article,
    };
  }

  private toComment(source: WeiboCommentJson): WeiboComment {
    const author: WeiboUser = this.toUser(source.user ?? {});
    return {
      id: source.id ?? '',
      userId: author.id,
      userName: author.screenName,
      userAvatar: author.avatarUrl,
      text: stripHtml(source.text ?? ''),
      createdAt: formatWeiboTime(source.created_at ?? ''),
      likeCount: source.like_count ?? 0,
    };
  }
}
