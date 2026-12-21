/*
 * Weibo data models.
 *
 * These models intentionally describe only the fields consumed by the UI.  The
 * mobile endpoint may add fields at any time, so callers must treat omitted
 * fields as empty values.
 */

export interface WeiboUser {
  id: string;
  screenName: string;
  description: string;
  avatarUrl: string;
  coverUrl: string;
  followersCount: string;
  followingCount: number;
  statusesCount: number;
  verified: boolean;
  verifiedReason: string;
}

export interface WeiboPost {
  id: string;
  userId: string;
  userName: string;
  userAvatar: string;
  text: string;
  pictures: string[];
  /** A directly playable MP4 stream supplied by the mobile status endpoint. */
  videoUrl: string;
  /** Poster image for the video stream; used while the player is preparing. */
  videoCoverUrl: string;
  createdAt: string;
  source: string;
  likeCount: number;
  commentCount: number;
  repostCount: number;
  isLiked: boolean;
  repost: WeiboPost | null;
  /** Article/page card attached to the post (title + summary + cover), shown as a compact card. */
  article: WeiboArticleCard | null;
}

/** A link/article card embedded in a Weibo post, e.g. a headline article with a cover image. */
export interface WeiboArticleCard {
  title: string;
  summary: string;
  coverUrl: string;
  source: string;
}

/** One cursor-based page from the logged-in account's following feed. */
export interface WeiboTimelinePage {
  items: WeiboPost[];
  nextMaxId: string;
  hasMore: boolean;
}

export interface WeiboComment {
  id: string;
  userId: string;
  userName: string;
  userAvatar: string;
  text: string;
  createdAt: string;
  likeCount: number;
}

export interface WeiboCommentsPage {
  items: WeiboComment[];
  nextMaxId: string;
  hasMore: boolean;
}

/** A real-time entry from the public Weibo hot-search board. */
export interface WeiboHotTopic {
  rank: number;
  word: string;
  heat: number;
  label: string;
  query: string;
}

/** A public query suggestion from Weibo's desktop search sidebar. */
export interface WeiboSuggestion {
  word: string;
  count: number;
  isHot: boolean;
}

/** A conversation from m.weibo.cn/message/msglist: DM, group chat or system notice. */
export interface WeiboChatSession {
  id: string;
  /** Peer uid for a DM or gid for a group chat, used by chat/list and groupchat/list. */
  peerId: string;
  name: string;
  avatar: string;
  text: string;
  time: string;
  unread: number;
  scheme: string;
  isGroup: boolean;
}

/** One bubble inside a single or group conversation. */
export interface WeiboChatMessage {
  id: string;
  senderId: string;
  senderName: string;
  avatar: string;
  text: string;
  time: string;
  isSelf: boolean;
  imageUrl: string;
}

/** One notification item from the desktop message center (@me / comment / like). */
export interface WeiboNotification {
  id: string;
  type: number;          // 0 = @me, 1 = comment, 2 = like
  userName: string;
  userAvatar: string;
  text: string;
  time: string;
  sourcePostId: string;
}
