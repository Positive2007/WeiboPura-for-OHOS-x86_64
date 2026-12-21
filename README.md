# WeiboPura · 开鸿 OS x86 版

> 一个可以在 **开鸿 OS / OpenHarmony x86_64（PC / 2in1）** 上运行的第三方微博浏览客户端。

本项目把开源微博客户端 WeiboPura 移植到 x86_64 架构的开源鸿蒙桌面系统，目标 API 23，按 PC 桌面窗口重新调整界面。它面向的是“开源鸿蒙 PC 上缺少可用微博客户端”这一现实问题：开箱即装、登录一次长期可用、界面适配桌面窗口。

- 系统要求：开鸿 OS / OpenHarmony **x86_64**，API 23 及以上
- 设备形态：PC / 2in1（也兼容平板、手机）
- 当前版本：**v0.24**（`1.0.3`）
- 许可证：[GPL-3.0](LICENSE)

> 本项目为个人技术验证，与微博及其关联方无任何关系。微博商标、内容、接口与服务规则均归其权利人所有。请遵守微博服务条款与当地法律使用。

## 界面预览

以下截图来自 MateBook Pro（PC / 2in1）模拟器实机运行：

<p align="center">
  <img src="docs/screenshots/01-pc-home.jpg" alt="首页：推荐/关注标签居中，信息流完整显示" width="45%" />
  <img src="docs/screenshots/02-pc-discover.jpg" alt="发现页：两列热搜卡片" width="45%" />
</p>

<p align="center">
  <img src="docs/screenshots/04-search.jpg" alt="搜索页" width="30%" />
  <img src="docs/screenshots/05-notifications.jpg" alt="消息页会话列表" width="30%" />
  <img src="docs/screenshots/06-pc-chat.jpg" alt="聊天页" width="30%" />
</p>

## 功能

- **浏览**：首页推荐 / 关注时间线、图文微博、文章卡片、用户主页、帖子详情与评论。推荐 / 关注标签居中放在信息流上方，点击可切换。
- **发现**：无需登录即可查看公开热搜榜；热搜改为两列卡片，点击任意条目直接跳转到搜索页并自动搜索该关键词。
- **搜索**：关键词搜索与联想建议；搜索框有明确边框和更大的点击区域；从热搜跳转进来时可用左侧返回箭头回到来源页，从底部 Tab 进入时会自动清空上一次的关键词和结果。
- **消息**：顶部“动态 / 消息”双栏。动态是按时间排序的关注账号内容，双击“动态”或在列表顶部下拉即可刷新；消息包含 `@我的` / `评论` / `赞` 三个入口，以及私信、群聊、系统通知的会话列表。
- **聊天**：点击会话进入聊天页，可读取单聊 / 群聊的真实历史记录（文字、图片、时间），底部可输入并发送消息。
- **登录**：首次启动在隐私说明之后，若检测到未登录会提示“前往登录”，点确定直接跳到登录页（该提示只出现一次）。也可随时在“我的”中登录或退出登录。登录页保持桌面版 passport 布局，二维码与图形验证码均可点击；用户在可见页面完成登录后，应用通过静默轮询在 1～2 秒内自动完成登录态检测，凭据只保存在本机。
- **长期登录**：内置 ALC / ALF 自动续期，登录一次后可长期保持（详见下文）。
- **桌面适配**：PC / 2in1 下使用标准窗口，交还系统标题栏与任务栏；隐藏空标题栏槽，五个栏目顶部不再留白；手机 / 平板仍保留沉浸式布局。
- **互动由用户掌控**：点赞、评论、分享等写操作只在用户当前页面明确点击后发起，不提供任何自动化、定时或批量操作。

## 安装

从 [Releases](https://github.com/Positive2007/WeiboPura-for-OHOS-x86_64/releases) 下载最新的签名 HAP（也可在源码树的 `releases/` 目录找到），传到 x86 开鸿设备后安装：

```bash
hdc install -r WeiboPura-x86_64-v0.24-msgrefresh-signed.hap
```

也可以用 DevEco Studio 的「Run」安装到设备。若设备上装过不同签名的同包名应用，先卸载再装。

> 若你想从源码自行构建，见下方「从源码构建」。自构建产物为 unsigned，需要你自己的签名材料。

## 使用

1. 首次启动阅读数据使用说明并点「同意并继续」；确认前不会发起微博请求。
2. 如果尚未登录，会弹一次提示：点「前往登录」进入微博登录页，点「稍后再说」先以访客身份浏览。之后启动不再重复提示。
3. 「首页」可直接浏览推荐动态；「发现」看热搜，点热搜会直接搜索；「搜索」输入关键词查找内容。
4. 「消息 → 动态」看关注账号按时间排序的内容，双击“动态”或在列表顶部下拉可刷新；「消息 → 消息」看 `@我的` / `评论` / `赞` 和会话列表，点会话进入聊天。
5. 想用关注、消息等账户能力时，到「我的」登录微博，或在「我的 → 设置」粘贴你自己的 Cookie。退出登录也在「我的」中。

## 关于登录与 ALC / ALF 续期

微博的长期登录依赖一组跨 `weibo.com` / `m.weibo.cn` 等域的 Cookie（`SUB`、`SUBP`、`ALF`、`ALC`、`SSOLoginState`、`XSRF-TOKEN` 等）。本项目实现了一套自动续期机制：

- 定期（约 12 天）用一个隐藏 WebView 走微博官方的 SSO 换发流程，刷新 `SUB` / `ALC` / `ALF`；
- 登录页使用桌面版 passport 布局，保证二维码和图形验证码可点击；登录后静默轮询检测跨域写入的 `SUB`，并用单一主 Cookie 访问关注 / 消息接口，避免多域 Cookie 混用导致接口被拒；
- 凭据只保存在本机应用存储，除发往微博服务外不会上传给任何第三方。

## 从源码构建

工程为标准 Hvigor / OHPM 结构，SDK 版本已固定为 API 23：

- `compileSdkVersion` / `targetSdkVersion` / `compatibleSdkVersion` 均为 `23`
- `runtimeOS` 为 `OpenHarmony`
- 设备类型为 `default`（OpenHarmony 不识别 `phone`）

步骤：

1. 用 DevEco Studio（配套 API 23 的 OpenHarmony SDK）打开仓库根目录。
2. 等待 OHPM 依赖同步完成；在 `local.properties` 中配置你的 SDK 路径（该文件已加入 `.gitignore`，不会入库）。
3. 选择 `default` 产品 / `debug` 或 `release` 构建，生成 `entry/build/default/outputs/default/` 下的 HAP。
4. 用你自己的签名材料对 HAP 签名后再安装。

命令行编译示例（需 DevEco 自带的 node 与 JDK）：

```powershell
$env:JAVA_HOME = "D:\Program Files\Huawei\DevEco Studio\jbr"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
& "D:\Program Files\Huawei\DevEco Studio\tools\node\node.exe" `
  "D:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.js" `
  assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --analyze=false --no-daemon
```

> 移植相关的大量技术细节（API 23 缺失 kit 的替换、HarmonyOS→OpenHarmony 配置改动、PC 窗口适配等）见 [PORT_X86.md](PORT_X86.md)。

## 已知限制

- 微博移动端 / 桌面接口不是稳定的公开 API，返回字段、风控策略与可用性都可能变化；加载失败时请稍后重试，本项目不会尝试绕过限制。
- **消息 / 关注需要有效登录态**：这两个功能走微博接口，需要完整的登录 Cookie。若只在 `m.weibo.cn` 登录或粘贴的 Cookie 缺字段，接口会拒绝访问，请到「我的」重新登录。
- **为什么手机官方 App 能用、这里可能不行**：官方 App 走 OAuth（`api.weibo.com/2/*` + 内置 App Key），本项目走 H5 / 桌面接口 + Cookie，两者是两套风控；开鸿 x86 的网络层实现与手机 HarmonyOS 也有差异。
- 聊天读取历史记录已实测可用；**发送按钮尚未对真实联系人 / 群做实发测试**，参数按上游客户端接口对齐，首次使用请先确认发送对象。
- 自动续期依赖微博官方流程，若其策略调整可能失效；届时可重新登录。
- 未登录状态下公开内容可尝试访问，但可能遇到验证码或访问限制。

## 权限

声明的权限见 [`entry/src/main/module.json5`](entry/src/main/module.json5)：

| 权限 | 用途 |
| --- | --- |
| `ohos.permission.INTERNET` | 读取微博内容、热搜与搜索结果 |
| `ohos.permission.VIBRATE` | 交互触感反馈 |
| `ohos.permission.DETECT_GESTURE` | 系统可用时的手势分享 |
| `ohos.permission.KEEP_BACKGROUND_RUNNING` | 已声明的后台数据传输场景 |

## 许可与免责声明

- 本工程采用 [GPL-3.0](LICENSE) 许可证，衍生自同样采用 GPLv3 的开源项目；请遵守其对源码开放与衍生作品的要求。
- 本项目是第三方非官方客户端，与微博及其关联方无关，未获任何授权或背书。
- Cookie、登录态等凭据属于你的个人账号信息，请自行妥善保管，不要分享给他人。
