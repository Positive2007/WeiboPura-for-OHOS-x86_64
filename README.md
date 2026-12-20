# WeiboPura · 开鸿 OS x86 版

> 一个可以在 **开鸿 OS / OpenHarmony x86_64（PC / 2in1）** 上运行的第三方微博浏览客户端。

本项目把开源微博客户端 WeiboPura 移植到了 x86_64 架构的开源鸿蒙桌面系统上，目标 API 23，适配 PC 桌面窗口形态。它面向的是"开源鸿蒙 PC 上缺少可用的微博客户端"这一现实问题：开箱即装、登录一次长期可用、界面按桌面窗口重新调整。

- 系统要求：开鸿 OS / OpenHarmony **x86_64**，API 23 及以上
- 设备形态：PC / 2in1（也兼容平板、手机）
- 当前版本：**v0.5**（`1.0.3`）
- 许可证：[GPL-3.0](LICENSE)

> 本项目为个人技术验证，与微博及其关联方无任何关系。微博商标、内容、接口与服务规则均归其权利人所有。请遵守微博服务条款与当地法律使用。

## 界面预览

以下截图来自 MateBook Pro（PC / 2in1）模拟器实机运行：

<p align="center">
  <img src="docs/screenshots/01-pc-home.jpg" alt="PC 桌面窗口下的首页信息流" width="45%" />
  <img src="docs/screenshots/02-pc-follow.jpg" alt="关注时间线" width="45%" />
</p>

<p align="center">
  <img src="docs/screenshots/04-search.jpg" alt="搜索页" width="30%" />
  <img src="docs/screenshots/05-notifications.jpg" alt="消息通知" width="30%" />
  <img src="docs/screenshots/03-pc-welcome.jpg" alt="欢迎页" width="30%" />
</p>

可以看到 PC 上保留了系统标题栏与底部任务栏，应用内导航完整显示在窗口内，没有被任务栏遮挡。

## 功能

- **浏览**：首页推荐 / 关注时间线、图文微博、文章卡片（标题 + 摘要 + 封面，不裁切）、用户主页、帖子详情与评论。
- **发现**：无需登录即可查看公开热搜榜；关键词搜索与结果流。
- **消息**：`@我的` / `评论` / `赞` 三类通知，点击条目直达原帖。
- **登录**：在应用内可见的微博页面自行登录，登录态仅保存在本机应用存储；不自动登录、不绕过验证码、不规避频率限制。
- **长期登录**：内置 ALC / ALF 自动续期，登录一次后可长期保持（详见下文）。
- **桌面适配**：PC / 2in1 下使用标准窗口，交还系统标题栏与任务栏；手机 / 平板仍保留沉浸式布局。
- **互动由用户掌控**：点赞、评论、分享等写操作只在用户当前页面明确点击后发起，不提供任何自动化、定时或批量操作。

## 安装

从 [Releases](https://github.com/Positive2007/WeiboPura-for-OHOS-x86_64/releases) 下载最新的签名 HAP（也可在源码树的 `releases/` 目录找到），传到 x86 开鸿设备后安装：

```bash
hdc install -r WeiboPura-x86_64-v0.5-cookiefix-signed.hap
```

也可以用 DevEco Studio 的「Run」安装到设备。若设备上装过不同签名的同包名应用，先卸载再装。

> 若你想从源码自行构建，见下方「从源码构建」。自构建产物为 unsigned，需要你自己的签名材料。

## 使用

1. 首次启动阅读数据使用说明并点「同意并继续」；确认前不会发起微博请求。
2. 「首页」可直接浏览推荐动态；「发现」看热搜；「搜索」查关键词。
3. 想用关注、消息等账户能力时，到「我的」登录微博，或在「我的 → 设置」粘贴你自己的 Cookie。
4. 关注流在桌面接口不可用时会自动回退到移动端关注容器，用同一份登录态读取。

## 关于登录与 ALC / ALF 续期

微博的长期登录依赖一组跨 `weibo.com` / `m.weibo.cn` 等域的 Cookie（`SUB`、`SUBP`、`ALF`、`ALC`、`SSOLoginState`、`XSRF-TOKEN` 等）。本项目实现了一套自动续期机制：

- 定期（约 12 天）用一个隐藏 WebView 走微博官方的 SSO 换发流程，刷新 `SUB` / `ALC` / `ALF`；
- 收集并合并 Web 域与移动域的 Cookie 后回写到本机存储；
- 登录态失效时也会触发一次续期，成功后界面自动重试。

目的是让"登录一次"尽可能长期有效，而不是让凭据在几天内失效。凭据只保存在本机，除发往微博服务外不会上传给任何第三方。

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

- 微博移动端接口不是稳定的公开 API，返回字段、风控策略与可用性都可能变化；加载失败时请稍后重试，本项目不会尝试绕过限制。
- **消息 / 关注需要 `weibo.com` 域凭证**：这两个功能走微博桌面 ajax 接口（`weibo.com/ajax/*`），需要 Cookie 中含 `XSRF-TOKEN` 等 weibo.com 域信息。若只在 m.weibo.cn 登录或粘贴的 Cookie 缺这些字段，接口会拒绝访问。v0.5 起会明确提示缺哪项凭证，请到「我的」重新登录或粘贴完整 Cookie。这属于微博服务端策略，第三方客户端无法绕过。
- **为什么手机官方 App 能用、这里可能不行**：官方 App 走 OAuth（`api.weibo.com/2/*` + 内置 App Key），本项目走 H5/桌面接口 + Cookie，两者是两套风控；开鸿 x86 的网络层实现与手机 HarmonyOS 也有差异。第三方客户端在非原生环境里本就脆弱，稳定的只有官方客户端。
- 部分能力需要真实登录态：关注流真实数据、消息通知、文章卡片完整渲染、以及 ALC 续期全链路，都依赖你自己的微博 Cookie / 网络环境。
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
