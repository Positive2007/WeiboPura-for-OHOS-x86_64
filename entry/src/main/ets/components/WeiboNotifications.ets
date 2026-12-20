/*
 * Weibo message-center notifications for the x86 OpenHarmony port.
 * Shows @me / comments / likes from weibo.com/ajax/message/* endpoints.
 * Mirrors the phone client's "消息" tab structure with three sub-tabs.
 */

import { WeiboNotification, WeiboPost } from '../model/WeiboModel';
import { WeiboService } from '../service/WeiboService';
import { Theme, Radius, Spacing, fs, isDarkMode } from '../common/Theme';
import { EmptyView, ErrorView, LoadingView } from './CommonComponents';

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
  @State activeTab: number = TAB_AT;
  @State items: WeiboNotification[] = [];
  @State loadState: LoadState = LoadState.Idle;
  @State errorMessage: string = '';
  onOpenPost: (postId: string) => void = () => {};

  aboutToAppear(): void {
    this.isDark = isDarkMode();
    this.load();
  }

  onAuthTick(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.loadState = LoadState.Loading;
    this.errorMessage = '';
    this.items = [];
    try {
      const result: WeiboNotification[] = await WeiboService.getInstance().fetchNotifications(this.activeTab);
      this.items = result;
      this.loadState = LoadState.Success;
    } catch (error) {
      this.errorMessage = (error as Error).message ?? '微博消息加载失败';
      this.loadState = LoadState.Error;
    }
  }

  private switchTab(tab: number): void {
    if (tab === this.activeTab) {
      return;
    }
    this.activeTab = tab;
    this.load();
  }

  @Builder
  TabChip(label: string, tab: number) {
    Text(label)
      .fontSize(fs(14, this.fontScale))
      .fontWeight(this.activeTab === tab ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.activeTab === tab ? Theme.brand() : Theme.textSecondary(this.isDark))
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .borderRadius(Radius.full)
      .backgroundColor(this.activeTab === tab ? Theme.sheetGlass(this.isDark) : Color.Transparent)
      .onClick(() => { this.switchTab(tab); })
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
      Row({ space: Spacing.sm }) {
        this.TabChip('@我的', TAB_AT)
        this.TabChip('评论', TAB_COMMENT)
        this.TabChip('赞', TAB_LIKE)
      }
      .width('100%')
      .padding({ left: Spacing.lg, right: Spacing.lg, top: 8, bottom: 8 })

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
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .backgroundColor(Theme.bg(this.isDark))
  }
}
