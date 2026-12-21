/*
 * Chat conversation page for the x86 WeiboPura port.
 * Uses the View 1.7.0 endpoints m.weibo.cn/api/chat/list and
 * /api/groupchat/list for history, and the matching send endpoints for writes.
 */

import { WeiboChatMessage } from '../model/WeiboModel';
import { WeiboService } from '../service/WeiboService';
import { Theme, Radius, Spacing, fs, isDarkMode } from '../common/Theme';
import { EmptyView, ErrorView, LoadingView } from './CommonComponents';

enum ChatLoadState {
  Idle,
  Loading,
  Success,
  Error,
}

@Component
export struct WeiboChatDetail {
  @StorageLink('fontScale') fontScale: number = 1.0;
  @StorageLink('weiboAuthTick') @Watch('onAuthTick') weiboAuthTick: number = 0;
  @Prop peerId: string = '';
  @Prop peerName: string = '';
  @Prop peerAvatar: string = '';
  @Prop isGroup: boolean = false;
  @State isDark: boolean = false;
  @State messages: WeiboChatMessage[] = [];
  @State loadState: ChatLoadState = ChatLoadState.Idle;
  @State errorMessage: string = '';
  @State draft: string = '';
  @State sending: boolean = false;
  private scroller: Scroller = new Scroller();
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.isDark = isDarkMode();
    this.load();
  }

  onAuthTick(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.loadState = ChatLoadState.Loading;
    this.errorMessage = '';
    try {
      this.messages = await WeiboService.getInstance().fetchChatMessages(this.peerId, this.isGroup, 1);
      this.loadState = ChatLoadState.Success;
      this.scrollToBottom();
    } catch (error) {
      this.errorMessage = (error as Error).message ?? '聊天记录加载失败';
      this.loadState = ChatLoadState.Error;
    }
  }

  private async send(): Promise<void> {
    if (this.sending || this.draft.trim().length === 0) {
      return;
    }
    const text: string = this.draft.trim();
    this.sending = true;
    try {
      await WeiboService.getInstance().sendChatMessage(this.peerId, this.isGroup, text);
      this.draft = '';
      await this.load();
    } catch (error) {
      const message: string = (error as Error).message ?? '发送失败';
      this.getUIContext().getPromptAction().showToast({ message: message });
    } finally {
      this.sending = false;
    }
  }

  private scrollToBottom(): void {
    setTimeout((): void => {
      this.scroller.scrollTo({ xOffset: 0, yOffset: 1000000, animation: { duration: 0 } });
    }, 60);
  }

  @Builder
  MessageBubble(item: WeiboChatMessage) {
    Row() {
      if (item.isSelf) {
        Column({ space: 4 }) {
          if (item.senderName.length > 0) {
            Text(item.senderName)
              .fontSize(fs(12, this.fontScale))
              .fontColor(Theme.textTertiary(this.isDark))
          }
          Column({ space: 4 }) {
            if (item.text.length > 0) {
              Text(item.text)
                .fontSize(fs(15, this.fontScale))
                .fontColor(Color.White)
                .copyOption(CopyOptions.InApp)
            }
            if (item.imageUrl.length > 0) {
              Image(item.imageUrl)
                .width(180)
                .height(180)
                .borderRadius(Radius.md)
                .objectFit(ImageFit.Cover)
            }
          }
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(Theme.brand())
          .borderRadius(Radius.lg)
          .constraintSize({ maxWidth: 560 })
          Text(item.time)
            .fontSize(fs(11, this.fontScale))
            .fontColor(Theme.textTertiary(this.isDark))
        }
        .alignItems(HorizontalAlign.End)
      } else {
        Row({ space: 10 }) {
          if (item.avatar.length > 0) {
            Image(item.avatar)
              .width(36)
              .height(36)
              .borderRadius(18)
              .objectFit(ImageFit.Cover)
          } else {
            Stack() {
              Text(item.senderName.length > 0 ? item.senderName.charAt(0) : '微')
                .fontSize(fs(16, this.fontScale))
                .fontColor(Color.White)
            }
            .width(36)
            .height(36)
            .borderRadius(18)
            .backgroundColor('#6B7280')
            .alignContent(Alignment.Center)
          }
          Column({ space: 4 }) {
            if (item.senderName.length > 0) {
              Text(item.senderName)
                .fontSize(fs(12, this.fontScale))
                .fontColor(Theme.textTertiary(this.isDark))
            }
            Column({ space: 4 }) {
              if (item.text.length > 0) {
                Text(item.text)
                  .fontSize(fs(15, this.fontScale))
                  .fontColor(Theme.textPrimary(this.isDark))
                  .copyOption(CopyOptions.InApp)
              }
              if (item.imageUrl.length > 0) {
                Image(item.imageUrl)
                  .width(180)
                  .height(180)
                  .borderRadius(Radius.md)
                  .objectFit(ImageFit.Cover)
              }
            }
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(Theme.bgCard(this.isDark))
            .border({ width: 0.5, color: Theme.manualGlassBorder() })
            .borderRadius(Radius.lg)
            .constraintSize({ maxWidth: 560 })
            Text(item.time)
              .fontSize(fs(11, this.fontScale))
              .fontColor(Theme.textTertiary(this.isDark))
          }
          .alignItems(HorizontalAlign.Start)
        }
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .justifyContent(item.isSelf ? FlexAlign.End : FlexAlign.Start)
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 6, bottom: 6 })
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Text('<')
          .fontSize(fs(24, this.fontScale))
          .fontColor(Theme.textPrimary(this.isDark))
          .width(40)
          .textAlign(TextAlign.Center)
          .onClick((): void => { this.onBack(); })
        if (this.peerAvatar.length > 0) {
          Image(this.peerAvatar)
            .width(34)
            .height(34)
            .borderRadius(17)
            .objectFit(ImageFit.Cover)
        }
        Column({ space: 2 }) {
          Text(this.peerName)
            .fontSize(fs(16, this.fontScale))
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.textPrimary(this.isDark))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.isGroup) {
            Text('群聊')
              .fontSize(fs(11, this.fontScale))
              .fontColor(Theme.textTertiary(this.isDark))
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height(56)
      .padding({ left: Spacing.md, right: Spacing.lg })
      .border({ width: { bottom: 0.5 }, color: Theme.manualGlassBorder() })

      if (this.loadState === ChatLoadState.Loading) {
        LoadingView({ message: '聊天记录加载中...' })
          .layoutWeight(1)
      } else if (this.loadState === ChatLoadState.Error) {
        ErrorView({
          message: this.errorMessage,
          onRetry: (): void => { this.load(); }
        })
          .layoutWeight(1)
      } else if (this.messages.length === 0) {
        EmptyView({ message: '暂无聊天记录', icon: '💬' })
          .layoutWeight(1)
      } else {
        Scroll(this.scroller) {
          Column() {
            ForEach(this.messages, (item: WeiboChatMessage): void => {
              this.MessageBubble(item)
            }, (item: WeiboChatMessage): string => item.id)
          }
          .width('100%')
          .padding({ top: Spacing.sm, bottom: Spacing.md })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      }

      Row({ space: Spacing.sm }) {
        TextInput({
          placeholder: '输入消息',
          text: this.draft
        })
          .layoutWeight(1)
          .height(48)
          .fontSize(fs(15, this.fontScale))
          .backgroundColor(Theme.bgCard(this.isDark))
          .fontColor(Theme.textPrimary(this.isDark))
          .placeholderColor(Theme.textSecondary(this.isDark))
          .border({ width: 1, color: Theme.manualGlassBorder() })
          .borderRadius(Radius.lg)
          .padding({ left: Spacing.md, right: Spacing.md })
          .focusable(true)
          .onChange((value: string): void => { this.draft = value; })
          .onSubmit((): void => { this.send(); })
        Button(this.sending ? '发送中' : '发送')
          .height(48)
          .fontSize(fs(15, this.fontScale))
          .backgroundColor(Theme.brand())
          .fontColor(Color.White)
          .borderRadius(Radius.lg)
          .enabled(!this.sending)
          .onClick((): void => { this.send(); })
      }
      .width('100%')
      .padding({ left: Spacing.lg, right: Spacing.lg, top: 8, bottom: Spacing.lg })
      .backgroundColor(Theme.bg(this.isDark))
    }
    .width('100%')
    .height('100%')
    // Tabs use barOverlap(true), so reserve their height or the composer hides.
    .padding({ bottom: 72 })
    .backgroundColor(Theme.bg(this.isDark))
  }
}
