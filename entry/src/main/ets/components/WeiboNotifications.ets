/*
 * Weibo message center for the x86 OpenHarmony port.
 * Mirrors the phone client's "消息" section: @me / comments / likes entries on
 * top, followed by the conversation list (DMs, group chats and system notices)
 * from m.weibo.cn/message/msglist. Each of the three entries drills into its
 * real weibo.com/ajax/message/* list.
 */

import { WeiboChatSession, WeiboNotification } from '../model/WeiboModel';
import { WeiboService } from '../service/WeiboService';
import { Theme, Radius, Spacing, fs, isDarkMode } from '../common/Theme';
import { EmptyView, ErrorView, LoadingView } from './CommonComponents';
import { WeiboChatDetail } from './WeiboChatDetail';

enum LoadState {
  Idle,
  Loading,
  Success,
  Error,
}

const TAB_AT: number = 0;
const TAB_COMMENT: number = 1;
const TAB_LIKE: number = 2;

@Component
export struct WeiboNotifications {
  @StorageLink('fontScale') fontScale: number = 1.0;
  @StorageLink('weiboAuthTick') @Watch('onAuthTick') weiboAuthTick: number = 0;
  @Prop topInset: number = 0;
  @State isDark: boolean = false;
  /** -1 shows the entry list; 0/1/2 drill into @me / comments / likes. */
  @State detailTab: number = -1;
  @State items: WeiboNotification[] = [];
  @State loadState: LoadState = LoadState.Idle;
  @State errorMessage: string = '';
  @State sessions: WeiboChatSession[] = [];
  @State sessionsState: LoadState = LoadState.Idle;
  @StorageLink('weiboChatOpen') chatOpen: boolean = false;
  @State chatPeerId: string = '';
  @State chatPeerName: string = '';
  @State chatPeerAvatar: string = '';
  @State chatIsGroup: boolean = false;
  onOpenPost: (postId: string) => void = () => {};

  aboutToAppear(): void {
    this.isDark = isDarkMode();
    this.loadSessions();
  }

  onAuthTick(): void {
    this.loadSessions();
    if (this.detailTab >= 0) {
      this.load();
    }
  }

  private async loadSessions(): Promise<void> {
    this.sessionsState = LoadState.Loading;
    try {
      this.sessions = await WeiboService.getInstance().fetchChatSessions();
      this.sessionsState = LoadState.Success;
    } catch (error) {
      this.sessions = [];
      this.sessionsState = LoadState.Error;
    }
  }

  private async load(): Promise<void> {
    if (this.detailTab < 0) {
      return;
    }
    this.loadState = LoadState.Loading;
    this.errorMessage = '';
    this.items = [];
    try {
      const result: WeiboNotification[] = await WeiboService.getInstance().fetchNotifications(this.detailTab);
      this.items = result;
      this.loadState = LoadState.Success;
    } catch (error) {
      this.errorMessage = (error as Error).message ?? '微博消息加载失败';
      this.loadState = LoadState.Error;
    }
  }

  private detailTitle(): string {
    if (this.detailTab === TAB_AT) {
      return '@我的';
    }
    if (this.detailTab === TAB_COMMENT) {
      return '评论';
    }
    return '赞';
  }

  private openDetail(tab: number): void {
    this.detailTab = tab;
    this.load();
  }

  private backToEntries(): void {
    this.detailTab = -1;
    this.items = [];
    this.loadState = LoadState.Idle;
  }

  @Builder
  EntryRow(icon: string, label: string, tab: number) {
    Row({ space: 14 }) {
      Stack() {
        Text(icon)
          .fontSize(fs(21, this.fontScale))
          .fontColor(Color.White)
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor(Theme.brand())
      .alignContent(Alignment.Center)

      Text(label)
        .fontSize(fs(16, this.fontScale))
        .fontColor(Theme.textPrimary(this.isDark))
        .layoutWeight(1)

      Text('›')
        .fontSize(fs(22, this.fontScale))
        .fontColor(Theme.textTertiary(this.isDark))
    }
    .width('100%')
    .padding({ top: 13, bottom: 13, left: Spacing.lg, right: Spacing.lg })
    .backgroundColor(Theme.bgCard(this.isDark))
    .borderRadius(Radius.lg)
    .onClick((): void => { this.openDetail(tab); })
  }

  @Builder
  SessionRow(item: WeiboChatSession) {
    Row({ space: 12 }) {
      if (item.avatar.length > 0) {
        Image(item.avatar)
          .width(46)
          .height(46)
          .borderRadius(23)
          .objectFit(ImageFit.Cover)
      } else {
        Stack() {
          Text(item.name.length > 0 ? item.name.charAt(0) : '微')
            .fontSize(fs(19, this.fontScale))
            .fontColor(Color.White)
        }
        .width(46)
        .height(46)
        .borderRadius(23)
        .backgroundColor(item.isGroup ? '#6B7280' : Theme.brand())
        .alignContent(Alignment.Center)
      }
      Column({ space: 4 }) {
        Row() {
          Text(item.name)
            .fontSize(fs(15, this.fontScale))
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.textPrimary(this.isDark))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(item.time)
            .fontSize(fs(11, this.fontScale))
            .fontColor(Theme.textTertiary(this.isDark))
        }
        .width('100%')
        Row() {
          Text(item.text)
            .fontSize(fs(13, this.fontScale))
            .fontColor(Theme.textSecondary(this.isDark))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (item.unread > 0) {
            Stack() {
              Text('')
                .width(8)
                .height(8)
                .borderRadius(4)
                .backgroundColor(Theme.brand())
            }
            .width(14)
            .height(14)
            .alignContent(Alignment.Center)
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12, left: Spacing.lg, right: Spacing.lg })
    .onClick((): void => {
      if (item.peerId.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: '系统通知暂不支持回复' });
        return;
      }
      this.chatPeerId = item.peerId;
      this.chatPeerName = item.name;
      this.chatPeerAvatar = item.avatar;
      this.chatIsGroup = item.isGroup;
      this.chatOpen = true;
    })
  }

  @Builder
  NotificationRow(item: WeiboNotification) {
    Row({ space: Spacing.sm }) {
      if (item.userAvatar.length > 0) {
        Image(item.userAvatar)
          .width(40)
          .height(40)
          .borderRadius(20)
          .objectFit(ImageFit.Cover)
      } else {
        Stack() {
          Text(item.userName.length > 0 ? item.userName.charAt(0) : '微')
            .fontSize(fs(18, this.fontScale))
            .fontColor(Color.White)
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(Theme.brand())
        .alignContent(Alignment.Center)
      }
      Column({ space: 4 }) {
        Text(item.userName)
          .fontSize(fs(14, this.fontScale))
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.textPrimary(this.isDark))
        Text(item.text)
          .fontSize(fs(13, this.fontScale))
          .fontColor(Theme.textSecondary(this.isDark))
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(item.time)
          .fontSize(fs(11, this.fontScale))
          .fontColor(Theme.textTertiary(this.isDark))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(Spacing.lg)
    .backgroundColor(Theme.bgCard(this.isDark))
    .borderRadius(Radius.postCard)
    .margin({ top: Spacing.sm })
    .onClick(() => {
      if (item.sourcePostId.length > 0) {
        this.onOpenPost(item.sourcePostId);
      }
    })
  }

  build() {
    Column() {
      if (this.chatOpen) {
        WeiboChatDetail({
          peerId: this.chatPeerId,
          peerName: this.chatPeerName,
          peerAvatar: this.chatPeerAvatar,
          isGroup: this.chatIsGroup,
          onBack: (): void => { this.chatOpen = false; }
        })
          .width('100%')
          .layoutWeight(1)
      } else if (this.detailTab < 0) {
        Scroll() {
          Column({ space: Spacing.sm }) {
            this.EntryRow('@', '@我的', TAB_AT)
            this.EntryRow('💬', '评论', TAB_COMMENT)
            this.EntryRow('👍', '赞', TAB_LIKE)

            if (this.sessionsState === LoadState.Loading) {
              LoadingView({ message: '会话加载中...' })
                .height(120)
            } else if (this.sessionsState === LoadState.Error) {
              ErrorView({
                message: '会话列表加载失败',
                onRetry: (): void => { this.loadSessions(); }
              })
                .height(120)
            } else if (this.sessionsState === LoadState.Success && this.sessions.length === 0) {
              EmptyView({ message: '暂无会话', icon: '💬' })
                .height(120)
            } else if (this.sessionsState === LoadState.Success) {
              ForEach(this.sessions, (item: WeiboChatSession): void => {
                this.SessionRow(item)
              }, (item: WeiboChatSession): string => item.id + item.name)
            }
          }
          .width('100%')
          .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.md, bottom: 120 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      } else {
        Row({ space: 8 }) {
          Text('<')
            .fontSize(fs(24, this.fontScale))
            .fontColor(Theme.textPrimary(this.isDark))
            .width(40)
            .textAlign(TextAlign.Center)
            .onClick((): void => { this.backToEntries(); })
          Text(this.detailTitle())
            .fontSize(fs(18, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.textPrimary(this.isDark))
            .layoutWeight(1)
        }
        .width('100%')
        .height(48)
        .padding({ left: Spacing.lg, right: Spacing.lg })

        if (this.loadState === LoadState.Loading) {
          LoadingView({ message: '消息加载中...' })
            .layoutWeight(1)
        } else if (this.loadState === LoadState.Error) {
          ErrorView({
            message: this.errorMessage,
            onRetry: (): void => { this.load(); }
          })
            .layoutWeight(1)
        } else if (this.items.length === 0) {
          EmptyView({ message: '暂无消息', icon: '💬' })
            .layoutWeight(1)
        } else {
          Scroll() {
            Column() {
              ForEach(this.items, (item: WeiboNotification): void => {
                this.NotificationRow(item)
              }, (item: WeiboNotification): string => item.id)
            }
            .width('100%')
            .padding({ left: Spacing.lg, right: Spacing.lg, bottom: 120 })
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        }
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .backgroundColor(Theme.bg(this.isDark))
  }
}
